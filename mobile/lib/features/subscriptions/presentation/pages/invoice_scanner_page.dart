import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/l10n/app_strings.dart';

/// Résultat du scan en direct : le texte reconnu en continu
/// (préféré — léger) ou, à défaut, les octets de la photo
/// capturée manuellement pour l'OCR serveur.
class ScanCapture {
  const ScanCapture({this.text, this.bytes, this.filename});

  final String? text;
  final Uint8List? bytes;
  final String? filename;
}

/// Scan de facture en temps réel : le flux caméra passe dans
/// l'OCR embarqué (ML Kit) — aucun déclencheur n'est requis, le
/// texte est détecté automatiquement dès que la facture est
/// stable dans le cadre (3 images consécutives avec du texte).
/// Un bouton d'obturation reste disponible en repli.
class InvoiceScannerPage extends StatefulWidget {
  const InvoiceScannerPage({super.key});

  @override
  State<InvoiceScannerPage> createState() => _InvoiceScannerPageState();
}

class _InvoiceScannerPageState extends State<InvoiceScannerPage>
    with WidgetsBindingObserver {
  CameraController? _controller;
  final _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  bool _initializing = true;
  bool _denied = false;
  bool _processing = false;
  bool _done = false;
  bool _torch = false;

  String _bestText = '';
  int _stableHits = 0;
  int _chars = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  Future<void> _start() async {
    final status = await Permission.camera.request();
    if (!mounted) return;
    if (!status.isGranted) {
      setState(() {
        _denied = true;
        _initializing = false;
      });
      return;
    }
    try {
      final cams = await availableCameras();
      if (!mounted) return;
      if (cams.isEmpty) throw StateError('no camera');
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      // nv21/bgra8888 = un seul plan mémoire → passé tel quel à
      // ML Kit, sans réassemblage YUV.
      final controller = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: defaultTargetPlatform ==
                TargetPlatform.android
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      _controller = controller;
      await controller.startImageStream(_onFrame);
      if (mounted) setState(() => _initializing = false);
    } catch (_) {
      if (mounted) {
        setState(() {
          _denied = true;
          _initializing = false;
        });
      }
    }
  }

  InputImage? _toInputImage(CameraImage image) {
    final desc = _controller?.description;
    if (desc == null || image.planes.isEmpty) return null;
    final rotation =
        InputImageRotationValue.fromRawValue(desc.sensorOrientation) ??
            InputImageRotation.rotation0deg;
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return null;
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(
          image.width.toDouble(),
          image.height.toDouble(),
        ),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  Future<void> _onFrame(CameraImage image) async {
    if (_processing || _done || !mounted) return;
    _processing = true;
    try {
      final input = _toInputImage(image);
      if (input == null) return;
      final result = await _recognizer.processImage(input);
      final text = result.text.trim();
      if (!mounted || _done) return;
      if (text.length > _bestText.length) _bestText = text;
      // Une facture a du contenu : on valide après 3 images
      // consécutives avec assez de texte (anti-flou/transition).
      if (text.length >= 40) {
        _stableHits++;
      } else {
        _stableHits = 0;
      }
      setState(() => _chars = text.length);
      if (_stableHits >= 3 && _bestText.isNotEmpty) {
        _finishText(_bestText);
      }
    } catch (_) {
      // Une frame illisible ne doit pas casser le flux.
    } finally {
      _processing = false;
    }
  }

  Future<void> _finishText(String text) async {
    if (_done) return;
    _done = true;
    try {
      await _controller?.stopImageStream();
    } catch (_) {}
    if (mounted) {
      Navigator.of(context).pop(ScanCapture(text: text));
    }
  }

  /// Obturateur manuel : si le texte a déjà été détecté on le
  /// renvoie ; sinon photo haute résolution → OCR serveur.
  Future<void> _capture() async {
    if (_done) return;
    if (_bestText.length >= 20) {
      await _finishText(_bestText);
      return;
    }
    _done = true;
    try {
      await _controller?.stopImageStream();
      final shot = await _controller?.takePicture();
      if (shot == null) {
        _done = false;
        return;
      }
      final bytes = await shot.readAsBytes();
      if (mounted) {
        Navigator.of(context).pop(
          ScanCapture(bytes: bytes, filename: shot.name),
        );
      }
    } catch (_) {
      _done = false;
    }
  }

  Future<void> _toggleTorch() async {
    try {
      _torch = !_torch;
      await _controller?.setFlashMode(
        _torch ? FlashMode.torch : FlashMode.off,
      );
      if (mounted) setState(() {});
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      c.stopImageStream();
      c.dispose();
      _controller = null;
    } else if (state == AppLifecycleState.resumed && !_done) {
      _start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recognizer.close();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: _initializing
            ? const Center(child: CircularProgressIndicator())
            : _denied
                ? _CameraError(onClose: () => Navigator.pop(context))
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_controller?.value.isInitialized ?? false)
                        CameraPreview(_controller!),
                      _ScanOverlay(found: _chars >= 40),
                      Positioned(
                        top: 12,
                        left: 16,
                        right: 16,
                        child: Row(
                          children: [
                            IconButton.filledTonal(
                              onPressed: () =>
                                  Navigator.of(context).pop(),
                              icon: const Icon(LucideIcons.x),
                            ),
                            const Spacer(),
                            IconButton.filledTonal(
                              onPressed: _toggleTorch,
                              icon: Icon(
                                _torch
                                    ? LucideIcons.zap
                                    : LucideIcons.zapOff,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(
                              24, 20, 24, 24),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black
                                    .withValues(alpha: .75),
                              ],
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _chars >= 40
                                    ? context.tr('scan.found')
                                    : context.tr('scan.searching'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: _chars >= 40
                                      ? cs.primary
                                      : Colors.white70,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                context.tr('scan.align'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets
                                      .symmetric(
                                    horizontal: 32,
                                    vertical: 16,
                                  ),
                                ),
                                onPressed: _capture,
                                icon: const Icon(
                                    LucideIcons.camera),
                                label:
                                    Text(context.tr('scan.capture')),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _ScanOverlay extends StatelessWidget {
  const _ScanOverlay({required this.found});

  final bool found;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: MediaQuery.of(context).size.width * 0.82,
          height: MediaQuery.of(context).size.height * 0.45,
          decoration: BoxDecoration(
            border: Border.all(
              color: found
                  ? Theme.of(context).colorScheme.primary
                  : Colors.white38,
              width: found ? 3 : 1.5,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }
}

class _CameraError extends StatelessWidget {
  const _CameraError({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.cameraOff,
                size: 48, color: Colors.white54),
            const SizedBox(height: 16),
            Text(
              context.tr('scan.cameraDenied'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: onClose,
              child: Text(context.tr('common.cancel')),
            ),
          ],
        ),
      ),
    );
  }
}
