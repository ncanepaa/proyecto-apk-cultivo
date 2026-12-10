import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

/// Fotografía cenital: el teléfono se coloca paralelo a la planta, apuntando hacia abajo.
/// La app muestra una guía visual; la calidad se valida después de tomar la foto.
class GuidedCameraPage extends StatefulWidget {
  const GuidedCameraPage({super.key});
  @override
  State<GuidedCameraPage> createState()=>_GuidedCameraPageState();
}
class _GuidedCameraPageState extends State<GuidedCameraPage> {
  CameraController? controller;
  bool taking=false;
  String? error;
  @override
  void initState(){super.initState();initialize();}
  Future<void> initialize()async{
    try{
      final all=await availableCameras();
      final camera=all.where((c)=>c.lensDirection==CameraLensDirection.back).isNotEmpty
        ?all.firstWhere((c)=>c.lensDirection==CameraLensDirection.back):all.first;
      final next=CameraController(camera,ResolutionPreset.high,
        enableAudio:false,imageFormatGroup:ImageFormatGroup.jpeg);
      await next.initialize();
      if(!mounted){await next.dispose();return;}
      setState(()=>controller=next);
    }catch(_){
      if(mounted)setState(()=>error='No se pudo abrir la cámara. Verificá los permisos.');
    }
  }
  Future<void> capture()async{
    if(taking||controller?.value.isInitialized!=true)return;
    setState(()=>taking=true);
    try{
      final picture=await controller!.takePicture();
      if(mounted)Navigator.pop(context,picture);
    }catch(_){
      if(mounted)setState((){error='No se pudo tomar la foto. Reintentá.';taking=false;});
    }
  }
  @override
  void dispose(){controller?.dispose();super.dispose();}
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Fotografía desde arriba')),
    body:SafeArea(child:Column(children:[
      const Padding(padding:EdgeInsets.all(14),
        child:Text('Colocá el teléfono paralelo al suelo y apuntá de arriba hacia abajo. '
          'Centrás toda la planta dentro del marco, sin cortarle hojas.',
          textAlign:TextAlign.center)),
      Expanded(child:Center(child:error!=null?Text(error!):
        controller?.value.isInitialized==true
          ?AspectRatio(aspectRatio:controller!.value.aspectRatio,
            child:Stack(fit:StackFit.expand,children:[
              CameraPreview(controller!),
              IgnorePointer(child:CustomPaint(painter:_FramePainter())),
              Positioned(left:12,right:12,bottom:14,
                child:Container(padding:const EdgeInsets.all(8),
                  decoration:BoxDecoration(color:Colors.black54,
                    borderRadius:BorderRadius.circular(8)),
                  child:const Text('Planta completa · Enfoque nítido · Luz uniforme',
                    style:TextStyle(color:Colors.white),textAlign:TextAlign.center))),
            ]))
          :const CircularProgressIndicator())),
      const SizedBox(height:8),
      Padding(padding:const EdgeInsets.all(18),child:FilledButton.icon(
        onPressed:taking?null:capture,icon:const Icon(Icons.camera),
        label:Text(taking?'Guardando foto...':'Tomar fotografía'))),
    ])),
  );
}
class _FramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas,Size size){
    final margin=size.shortestSide*.1;
    final rect=Rect.fromLTWH(margin,margin,size.width-2*margin,size.height-2*margin);
    final line=Paint()..color=Colors.white70..style=PaintingStyle.stroke..strokeWidth=2;
    canvas.drawRRect(RRect.fromRectAndRadius(rect,const Radius.circular(16)),line);
    final thin=Paint()..color=Colors.white38..strokeWidth=1;
    for(var i=1;i<3;i++){
      final dx=rect.left+rect.width*i/3;
      final dy=rect.top+rect.height*i/3;
      canvas.drawLine(Offset(dx,rect.top),Offset(dx,rect.bottom),thin);
      canvas.drawLine(Offset(rect.left,dy),Offset(rect.right,dy),thin);
    }
    final center=rect.center;
    canvas.drawCircle(center,14,line);
    canvas.drawLine(Offset(center.dx-22,center.dy),
      Offset(center.dx+22,center.dy),thin);
    canvas.drawLine(Offset(center.dx,center.dy-22),
      Offset(center.dx,center.dy+22),thin);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate)=>false;
}
