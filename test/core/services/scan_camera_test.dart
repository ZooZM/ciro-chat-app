import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:ciro_chat_app/core/services/scan_camera.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class FakeCameraPlatform extends CameraPlatform
    with MockPlatformInterfaceMixin {
  int creates = 0;
  int disposes = 0;
  int streamCancels = 0;
  int streamListens = 0;
  MediaSettings? lastSettings;
  CameraDescription? lastDescription;
  ImageFormatGroup? lastFormat;
  FlashMode? lastFlash;
  List<CameraDescription> cameras = const [
    CameraDescription(
      name: 'front',
      lensDirection: CameraLensDirection.front,
      sensorOrientation: 270,
    ),
    CameraDescription(
      name: 'back',
      lensDirection: CameraLensDirection.back,
      sensorOrientation: 90,
    ),
  ];
  StreamController<CameraImageData>? frames;

  @override
  Future<List<CameraDescription>> availableCameras() async => cameras;

  @override
  Future<int> createCameraWithSettings(
    CameraDescription cameraDescription,
    MediaSettings? mediaSettings,
  ) async {
    creates++;
    lastDescription = cameraDescription;
    lastSettings = mediaSettings;
    return 7;
  }

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) async {
    lastFormat = imageFormatGroup;
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      Stream.value(
        CameraInitializedEvent(
          cameraId,
          1280,
          720,
          ExposureMode.auto,
          false,
          FocusMode.auto,
          false,
        ),
      );

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) =>
      StreamController<CameraErrorEvent>().stream;

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      StreamController<DeviceOrientationChangedEvent>().stream;

  @override
  bool supportsImageStreaming() => true;

  @override
  Stream<CameraImageData> onStreamedFrameAvailable(
    int cameraId, {
    CameraImageStreamOptions? options,
  }) {
    frames = StreamController<CameraImageData>(
      onListen: () => streamListens++,
      onCancel: () => streamCancels++,
    );
    return frames!.stream;
  }

  @override
  Future<void> setFlashMode(int cameraId, FlashMode mode) async {
    lastFlash = mode;
  }

  @override
  Future<void> dispose(int cameraId) async {
    disposes++;
  }

  @override
  Widget buildPreview(int cameraId) => const SizedBox();
}

CameraImageData _frame() => CameraImageData(
      format: const CameraImageFormat(ImageFormatGroup.nv21, raw: 17),
      planes: [
        CameraImagePlane(
          bytes: Uint8List(4),
          bytesPerRow: 2,
          bytesPerPixel: 1,
          width: 2,
          height: 2,
        ),
      ],
      width: 2,
      height: 2,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeCameraPlatform platform;
  late ScanCamera camera;

  setUp(() {
    platform = FakeCameraPlatform();
    CameraPlatform.instance = platform;
    camera = ScanCamera()
      ..isAndroid = true
      ..readPermission = (() async => ph.PermissionStatus.granted);
  });

  test('open() uses back camera, high preset, no audio, nv21 on Android',
      () async {
    await camera.open();
    expect(platform.lastDescription!.name, 'back');
    expect(platform.lastSettings!.resolutionPreset, ResolutionPreset.high);
    expect(platform.lastSettings!.enableAudio, isFalse);
    expect(platform.lastFormat, ImageFormatGroup.nv21);
    expect(camera.sensorOrientation, 90);
    expect(camera.isOpen, isTrue);
  });

  test('open() uses bgra8888 on iOS', () async {
    camera.isAndroid = false;
    await camera.open();
    expect(platform.lastFormat, ImageFormatGroup.bgra8888);
  });

  test('opening twice does nothing the second time', () async {
    await camera.open();
    await camera.open();
    await Future.wait([camera.open(), camera.open()]);
    expect(platform.creates, 1);
  });

  test('concurrent first opens create one controller', () async {
    await Future.wait([camera.open(), camera.open(), camera.open()]);
    expect(platform.creates, 1);
  });

  test('frames() allows one subscription and cancelling stops the stream',
      () async {
    await camera.open();
    final received = <CameraImage>[];
    final sub = camera.frames().listen(received.add);
    await Future<void>.delayed(Duration.zero);
    expect(platform.streamListens, 1);
    platform.frames!.add(_frame());
    await Future<void>.delayed(Duration.zero);
    expect(received, hasLength(1));
    expect(() => camera.frames(), throwsStateError);
    await sub.cancel();
    expect(platform.streamCancels, 1);
    expect(camera.controller.value.isStreamingImages, isFalse);
  });

  test('frames() before open() throws', () {
    expect(() => camera.frames(), throwsStateError);
  });

  test('close() can be called more than once and disposes once', () async {
    await camera.open();
    final sub = camera.frames().listen((_) {});
    await Future<void>.delayed(Duration.zero);
    await camera.close();
    await camera.close();
    await sub.cancel();
    expect(platform.disposes, 1);
    expect(camera.isOpen, isFalse);
    expect(() => camera.controller, throwsStateError);
  });

  test('stopFrames() is idempotent', () async {
    await camera.open();
    await camera.stopFrames();
    camera.frames().listen((_) {});
    await Future<void>.delayed(Duration.zero);
    await camera.stopFrames();
    await camera.stopFrames();
    expect(platform.streamCancels, 1);
  });

  test('setTorch toggles the flash mode', () async {
    await camera.open();
    await camera.setTorch(true);
    expect(platform.lastFlash, FlashMode.torch);
    await camera.setTorch(false);
    expect(platform.lastFlash, FlashMode.off);
  });

  test('a denied permission throws CameraAccessDenied', () async {
    camera.readPermission = () async => ph.PermissionStatus.denied;
    await expectLater(
      camera.open(),
      throwsA(
        isA<CameraAccessDenied>().having((e) => e.permanently, 'p', false),
      ),
    );
    expect(platform.creates, 0);
    // A failed open can be retried once the permission is granted.
    camera.readPermission = () async => ph.PermissionStatus.granted;
    await camera.open();
    expect(platform.creates, 1);
  });

  test('permanently denied is reported as permanent', () async {
    camera.readPermission = () async => ph.PermissionStatus.permanentlyDenied;
    await expectLater(
      camera.open(),
      throwsA(
        isA<CameraAccessDenied>().having((e) => e.permanently, 'p', true),
      ),
    );
  });

  test('requestPermission() maps permission_handler results', () async {
    Future<CameraPermissionResult> ask(ph.PermissionStatus s) {
      camera.askPermission = () async => s;
      return camera.requestPermission();
    }

    expect(await ask(ph.PermissionStatus.granted), CameraPermissionResult.granted);
    expect(await ask(ph.PermissionStatus.denied), CameraPermissionResult.denied);
    expect(
      await ask(ph.PermissionStatus.permanentlyDenied),
      CameraPermissionResult.permanentlyDenied,
    );
    expect(
      await ask(ph.PermissionStatus.restricted),
      CameraPermissionResult.permanentlyDenied,
    );
  });

  test('no back camera throws ScanCameraUnavailable', () async {
    platform.cameras = const [
      CameraDescription(
        name: 'front',
        lensDirection: CameraLensDirection.front,
        sensorOrientation: 270,
      ),
    ];
    await expectLater(camera.open(), throwsA(isA<ScanCameraUnavailable>()));
  });
}
