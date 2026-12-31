import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Takes a photo inside JOYN.
///
/// With the phone's own camera app in front, JOYN is in the background and
/// Android may close it to free memory. Here JOYN stays in front.
class InAppCamera extends StatefulWidget {
  const InAppCamera({super.key});

  /// The photo, or null if the user went back. Calls [fallback] if the camera
  /// does not work inside the app.
  static Future<XFile?> takePhoto(
    BuildContext context, {
    required Future<XFile?> Function() fallback,
  }) async {
    final result = await Navigator.of(context, rootNavigator: true)
        .push<Object>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => const InAppCamera(),
          ),
        );
    if (result is! CameraException) return result as XFile?;
    if (result.code.startsWith('CameraAccess')) {
      throw PlatformException(code: 'camera_access_denied');
    }
    debugPrint('InAppCamera: using the phone\'s camera app: $result');
    return fallback();
  }

  @override
  State<InAppCamera> createState() => _InAppCameraState();
}

class _InAppCameraState extends State<InAppCamera> with WidgetsBindingObserver {
  List<CameraDescription> _cameras = const [];
  CameraDescription? _camera;
  CameraController? _controller;
  Future<void> _closing = Future.value();
  XFile? _photo;
  FlashMode _flash = FlashMode.off;
  bool _starting = false;
  bool _taking = false;
  double _minZoom = 1, _maxZoom = 1, _zoom = 1, _zoomAtStart = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller?.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The permission question also makes the app inactive, but then there is no
    // controller yet.
    if (state == AppLifecycleState.inactive && !_taking) {
      _release();
    } else if (state == AppLifecycleState.resumed && _photo == null) {
      unawaited(_start());
    }
  }

  /// Other apps can use the camera while JOYN is not in front.
  void _release() {
    final old = _controller;
    if (old == null) return;
    setState(() => _controller = null);
    _closing = old.dispose().then((_) {}, onError: (_) {});
  }

  Future<void> _start() async {
    if (_starting || _controller != null) return;
    _starting = true;
    CameraController? controller;
    try {
      // Closing the old camera late would stop the new one.
      await _closing;
      if (_cameras.isEmpty) _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        throw CameraException('cameraNotFound', 'No camera');
      }
      _camera ??= _cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => _cameras.first,
      );
      // 1920 x 1080: what is stored anyway, and light on memory.
      controller = CameraController(
        _camera!,
        ResolutionPreset.veryHigh,
        enableAudio: false,
      );
      await controller.initialize();
      _minZoom = await controller.getMinZoomLevel();
      _maxZoom = await controller.getMaxZoomLevel();
      _zoom = 1;
      try {
        await controller.setFlashMode(_flash);
      } on CameraException catch (_) {
        // This camera has no flash.
      }
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } on CameraException catch (e) {
      unawaited(controller?.dispose());
      if (mounted) Navigator.pop(context, e);
    } finally {
      _starting = false;
    }
  }

  Future<void> _take() async {
    final controller = _controller;
    if (controller == null || _taking) return;
    setState(() => _taking = true);
    try {
      final photo = await controller.takePicture();
      if (mounted) setState(() => _photo = photo);
    } on CameraException catch (e) {
      if (mounted) Navigator.pop(context, e);
    } finally {
      if (mounted) setState(() => _taking = false);
    }
  }

  void _retake() {
    final old = _photo;
    setState(() => _photo = null);
    if (old != null) {
      unawaited(File(old.path).delete().then((_) {}, onError: (_) {}));
    }
    unawaited(_start());
  }

  Future<void> _toggleFlash() async {
    final next = _flash == FlashMode.off ? FlashMode.always : FlashMode.off;
    try {
      await _controller?.setFlashMode(next);
      if (mounted) setState(() => _flash = next);
    } on CameraException catch (_) {}
  }

  void _switchCamera() {
    if (_taking || _starting || _controller == null) return;
    final wanted = _camera?.lensDirection == CameraLensDirection.back
        ? CameraLensDirection.front
        : CameraLensDirection.back;
    _camera = _cameras.firstWhere(
      (c) => c.lensDirection == wanted,
      orElse: () => _camera!,
    );
    _release();
    unawaited(_start());
  }

  Future<void> _focus(TapDownDetails details, Size size) async {
    final point = Offset(
      (details.localPosition.dx / size.width).clamp(0, 1),
      (details.localPosition.dy / size.height).clamp(0, 1),
    );
    try {
      await _controller?.setFocusPoint(point);
      await _controller?.setExposurePoint(point);
    } on CameraException catch (_) {}
  }

  void _zoomTo(double scale) {
    _zoom = (_zoomAtStart * scale).clamp(_minZoom, _maxZoom);
    _controller?.setZoomLevel(_zoom).then((_) {}, onError: (_) {});
  }

  Widget _preview(CameraController controller) => CameraPreview(
    controller,
    child: LayoutBuilder(
      builder: (context, box) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => _focus(d, box.biggest),
        onScaleStart: (_) => _zoomAtStart = _zoom,
        onScaleUpdate: (d) => _zoomTo(d.scale),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final photo = _photo;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: 'Close',
                color: Colors.white,
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: Center(
                child: photo != null
                    ? Image.file(File(photo.path), cacheWidth: 1080)
                    : controller != null
                    ? _preview(controller)
                    : const CircularProgressIndicator(color: Colors.white),
              ),
            ),
            SizedBox(
              height: 112,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: photo != null
                    ? [
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                          ),
                          onPressed: _retake,
                          child: const Text('Retake'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(context, photo),
                          child: const Text('Use Photo'),
                        ),
                      ]
                    : [
                        IconButton(
                          tooltip: 'Flash',
                          color: Colors.white,
                          icon: Icon(
                            _flash == FlashMode.off
                                ? Icons.flash_off
                                : Icons.flash_on,
                          ),
                          onPressed: _toggleFlash,
                        ),
                        IconButton(
                          tooltip: 'Take photo',
                          color: Colors.white,
                          disabledColor: Colors.white38,
                          iconSize: 72,
                          icon: const Icon(Icons.camera),
                          onPressed: controller == null || _taking
                              ? null
                              : _take,
                        ),
                        IconButton(
                          tooltip: 'Switch camera',
                          color: Colors.white,
                          icon: const Icon(Icons.cameraswitch_outlined),
                          onPressed: _switchCamera,
                        ),
                      ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
