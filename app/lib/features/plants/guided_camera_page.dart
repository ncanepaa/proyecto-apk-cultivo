import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Cámara cenital con fallback de resolución para los dispositivos que no
/// pueden abrir el sensor en su resolución máxima.
class GuidedCameraPage extends StatefulWidget {
  const GuidedCameraPage({super.key});
  @override
  State<GuidedCameraPage> createState() => _GuidedCameraPageState();
}

class _GuidedCameraPageState extends State<GuidedCameraPage> {
  CameraController? controller;
  bool taking = false;
  bool opening = true;
  String? error;

  @override
  void initState() {
    super.initState();
    initialize();
  }

  Future<void> initialize() async {
    if (mounted) setState(() { opening = true; error = null; });
    final previous = controller;
    controller = null;
    await previous?.dispose();
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw StateError('El dispositivo no informó cámaras disponibles.');
      final back = cameras.where((c) => c.lensDirection == CameraLensDirection.back);
      final camera = back.isNotEmpty ? back.first : cameras.first;
      Object? lastCameraError;

      // MAX aprovecha el sensor principal; los siguientes presets permiten
      // abrir la cámara en equipos que no admiten la resolución más alta.
      for (final preset in [ResolutionPreset.max, ResolutionPreset.veryHigh, ResolutionPreset.high]) {
        final next = CameraController(camera, preset, enableAudio: false);
        try {
          await next.initialize();
          if (!mounted) { await next.dispose(); return; }
          setState(() { controller = next; opening = false; error = null; });
          return;
        } catch (e) {
          lastCameraError = e;
          await next.dispose();
        }
      }
      throw lastCameraError ?? StateError('No se pudo inicializar la cámara.');
    } catch (e) {
      if (mounted) setState(() {
        opening = false;
        error = _readableError(e, openingCamera: true);
      });
    }
  }

  String _readableError(Object e, {required bool openingCamera}) {
    if (e is CameraException) {
      final description = e.description?.trim();
      if (description != null && description.isNotEmpty) return description;
      return switch (e.code) {
        'CameraAccessDenied' || 'CameraAccessDeniedWithoutPrompt' =>
          'Dale permiso de cámara a Cultivo Control en Ajustes y volvé a intentar.',
        'CameraAccessRestricted' => 'El sistema restringió el acceso a la cámara.',
        _ => openingCamera
            ? 'La cámara no pudo iniciarse (${e.code}). Cerrá otras apps que la estén usando y reintentá.'
            : 'La cámara no pudo guardar la foto (${e.code}). Reintentá la captura.',
      };
    }
    return openingCamera
        ? 'No se pudo abrir la cámara. Revisá el permiso y cerrá otras apps que la estén usando.'
        : 'No se pudo guardar la foto. Liberá espacio en el teléfono y reintentá.';
  }

  Future<void> capture() async {
    final active = controller;
    if (taking || active?.value.isInitialized != true) return;
    setState(() { taking = true; error = null; });
    try {
      final picture = await active!.takePicture();
      if (mounted) Navigator.pop(context, picture);
    } catch (e) {
      if (mounted) setState(() {
        error = _readableError(e, openingCamera: false);
        taking = false;
      });
    }
  }

  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Foto de seguimiento')),
    body: SafeArea(child: Column(children: [
      const Padding(padding: EdgeInsets.all(14), child: Text(
        'Poné el teléfono paralelo al suelo y apuntá desde arriba. Centrá la planta completa y buscá luz pareja.',
        textAlign: TextAlign.center,
      )),
      Expanded(child: Center(child: error != null
        ? Padding(padding: const EdgeInsets.all(24), child: Column(
            mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.camera_alt_outlined, color: CC.leaf, size: 42),
              const SizedBox(height: 12),
              Text(error!, textAlign: TextAlign.center),
              const SizedBox(height: 14),
              OutlinedButton.icon(onPressed: opening ? null : initialize,
                icon: const Icon(Icons.refresh_rounded), label: const Text('Reintentar cámara')),
            ],
          ))
        : controller?.value.isInitialized == true
          ? LayoutBuilder(builder: (context, constraints) {
              final active = controller!;
              final viewSize = Size(constraints.maxWidth, constraints.maxHeight);
              var scale = viewSize.aspectRatio * active.value.aspectRatio;
              if (scale < 1) scale = 1 / scale;
              return ClipRect(child: Stack(fit: StackFit.expand, children: [
                Transform.scale(
                  scale: scale,
                  child: Center(child: CameraPreview(active)),
                ),
                IgnorePointer(child: CustomPaint(painter: _FramePainter())),
                Positioned(left: 12, right: 12, bottom: 14,
                  child: Container(padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
                    child: const Text('Planta completa  ·  Enfoque nítido  ·  Luz uniforme',
                      style: TextStyle(color: Colors.white), textAlign: TextAlign.center))),
              ]));
            })
          : const CircularProgressIndicator(color: CC.leaf))),
      const SizedBox(height: 8),
      Padding(padding: const EdgeInsets.all(18), child: FilledButton.icon(
        onPressed: taking || controller?.value.isInitialized != true ? null : capture,
        icon: Icon(taking ? Icons.hourglass_top_rounded : Icons.camera_alt_rounded),
        label: Text(taking ? 'Guardando foto…' : 'Tomar fotografía'),
      )),
    ])),
  );
}

class _FramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final margin = size.shortestSide * .1;
    final rect = Rect.fromLTWH(margin, margin, size.width - 2 * margin, size.height - 2 * margin);
    final line = Paint()..color = CC.leaf.withOpacity(.9)..style = PaintingStyle.stroke..strokeWidth = 2;
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(18)), line);
    final thin = Paint()..color = Colors.white54..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final dx = rect.left + rect.width * i / 3;
      final dy = rect.top + rect.height * i / 3;
      canvas.drawLine(Offset(dx, rect.top), Offset(dx, rect.bottom), thin);
      canvas.drawLine(Offset(rect.left, dy), Offset(rect.right, dy), thin);
    }
    final center = rect.center;
    canvas.drawCircle(center, 14, line);
    canvas.drawLine(Offset(center.dx - 22, center.dy), Offset(center.dx + 22, center.dy), thin);
    canvas.drawLine(Offset(center.dx, center.dy - 22), Offset(center.dx, center.dy + 22), thin);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
