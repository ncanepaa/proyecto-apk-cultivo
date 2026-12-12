import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/data.dart';
import '../../core/preferences.dart';

final _readingsProvider=FutureProvider.family<List<Json>,String>((ref,id)async=>
  List<Json>.from(await db.from('plant_environment_readings')
    .select('temperature_c,humidity_pct,measured_at,notes')
    .eq('plant_id',id).order('measured_at',ascending:false).limit(100)));

class IndoorReadings extends ConsumerWidget {
  final String plantId;
  final bool editable;
  const IndoorReadings({super.key,required this.plantId,required this.editable});
  Future<void> add(BuildContext context,WidgetRef ref)async{
    final imperial=ref.read(imperialUnitsProvider);
    final temp=TextEditingController(),hum=TextEditingController(),notes=TextEditingController();
    final confirm=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Medición ambiental manual'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        const Text('Ingresá valores medidos en tu ambiente interior. No son datos del pronóstico.'),
        const SizedBox(height:12),
        TextField(controller:temp,keyboardType:const TextInputType.numberWithOptions(decimal:true),
          decoration:InputDecoration(labelText:'Temperatura (°${imperial?'F':'C'}) · opcional')),
        TextField(controller:hum,keyboardType:const TextInputType.numberWithOptions(decimal:true),
          decoration:const InputDecoration(labelText:'Humedad relativa (%) · opcional')),
        TextField(controller:notes,maxLines:2,
          decoration:const InputDecoration(labelText:'Observación · opcional')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Guardar'))],
    ));
    if(confirm!=true)return;
    double? parse(String s)=>double.tryParse(s.trim().replaceAll(',','.'));
    final enteredTemp=parse(temp.text),h=parse(hum.text);
    final t=enteredTemp==null?null:storedCelsius(enteredTemp,imperial:imperial);
    if((t==null&&h==null)||(t!=null&&(t< -30||t>65))||(h!=null&&(h<0||h>100))){
      if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('Ingresá al menos una medición válida.')));
      return;
    }
    try{
      await db.from('plant_environment_readings').insert({
        'plant_id':plantId,'created_by':db.auth.currentUser!.id,
        'temperature_c':t,'humidity_pct':h,
        'notes':notes.text.trim().isEmpty?null:notes.text.trim(),
      });
      ref.invalidate(_readingsProvider(plantId));
    }catch(e){
      if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text(friendlyError(e))));
    }
  }
  @override
  Widget build(BuildContext context,WidgetRef ref){
    final records=ref.watch(_readingsProvider(plantId));
    final imperial=ref.watch(imperialUnitsProvider);
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[
        Expanded(child:Text('Ambiente interior (manual)',
          style:Theme.of(context).textTheme.titleMedium)),
        if(editable)TextButton.icon(onPressed:()=>add(context,ref),
          icon:const Icon(Icons.add),label:const Text('Registrar')),
      ]),
      records.when(loading:()=>const LinearProgressIndicator(),
        error:(e,_)=>Text(friendlyError(e)),
        data:(rows)=>rows.isEmpty
          ?const Text('Sin mediciones ambientales registradas.')
          :Column(children:[for(final r in rows)ListTile(
            leading:const Icon(Icons.thermostat),
            title:Text('${formatTemperature(num.tryParse('${r['temperature_c']}'),imperial:imperial)}  ·  ${r['humidity_pct']??'—'}% HR'),
            subtitle:Text('${r['measured_at']?.toString().split('T').first??''}'
              '${r['notes']!=null?' · ${r['notes']}':''}'),
          )]),
      ),
    ]);
  }
}
