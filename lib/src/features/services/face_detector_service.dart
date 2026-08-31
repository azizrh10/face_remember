import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

enum FaceGuidanceState {
  noFace,
  multipleFaces,
  tooFar,
  turnLeft,
  turnRight,
  tiltDown,
  raiseUp,
  straightenTilt,
  straight,
}

class FaceGuidanceInfo {
  final FaceGuidanceState state;
  final String message;
  final bool isStraight;
  final Face? face;

  const FaceGuidanceInfo({
    required this.state,
    required this.message,
    required this.isStraight,
    this.face,
  });
}

class FaceDetectorService {
  late FaceDetector _faceDetector;

  FaceDetectorService() {
    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        performanceMode: FaceDetectorMode.fast,
        enableLandmarks: true,
        enableClassification: true,
        enableTracking: true,
        minFaceSize: 0.15,
      ),
    );
  }

  Future<List<Face>> detectFaces(InputImage inputImage) async {
    try {
      return await _faceDetector.processImage(inputImage);
    } catch (e) {
      debugPrint('Error detecting faces: $e');
      return [];
    }
  }

  /// Evaluates face position, yaw, pitch, and roll to provide live user guidance
  FaceGuidanceInfo evaluateGuidance(
    List<Face> faces, {
    bool isFrontCamera = true,
  }) {
    if (faces.isEmpty) {
      return const FaceGuidanceInfo(
        state: FaceGuidanceState.noFace,
        message: 'Align your face in the frame',
        isStraight: false,
      );
    }

    if (faces.length > 1) {
      return const FaceGuidanceInfo(
        state: FaceGuidanceState.multipleFaces,
        message: 'Only one face allowed in frame',
        isStraight: false,
      );
    }

    final face = faces.first;
    final box = face.boundingBox;
    if (box.width < 70 || box.height < 70) {
      return FaceGuidanceInfo(
        state: FaceGuidanceState.tooFar,
        message: 'Move a bit closer to the camera',
        isStraight: false,
        face: face,
      );
    }

    final double yaw = face.headEulerAngleY ?? 0.0;
    final double pitch = face.headEulerAngleX ?? 0.0;
    final double roll = face.headEulerAngleZ ?? 0.0;

    const double yawThreshold = 10.0;
    const double pitchThreshold = 12.0;
    const double rollThreshold = 10.0;

    // Check Yaw (Left/Right turn)
    if (yaw > yawThreshold) {
      return FaceGuidanceInfo(
        state: isFrontCamera
            ? FaceGuidanceState.turnLeft
            : FaceGuidanceState.turnRight,
        message: isFrontCamera
            ? 'Turn head slightly left'
            : 'Turn head slightly right',
        isStraight: false,
        face: face,
      );
    } else if (yaw < -yawThreshold) {
      return FaceGuidanceInfo(
        state: isFrontCamera
            ? FaceGuidanceState.turnRight
            : FaceGuidanceState.turnLeft,
        message: isFrontCamera
            ? 'Turn head slightly right'
            : 'Turn head slightly left',
        isStraight: false,
        face: face,
      );
    }

    // Check Pitch (Up/Down tilt)
    if (pitch > pitchThreshold) {
      return FaceGuidanceInfo(
        state: FaceGuidanceState.tiltDown,
        message: 'Lower your chin slightly',
        isStraight: false,
        face: face,
      );
    } else if (pitch < -pitchThreshold) {
      return FaceGuidanceInfo(
        state: FaceGuidanceState.raiseUp,
        message: 'Raise your head slightly',
        isStraight: false,
        face: face,
      );
    }

    // Check Roll (Head tilt)
    if (roll.abs() > rollThreshold) {
      return FaceGuidanceInfo(
        state: FaceGuidanceState.straightenTilt,
        message: 'Keep your head upright',
        isStraight: false,
        face: face,
      );
    }

    // Face is positioned straight!
    return FaceGuidanceInfo(
      state: FaceGuidanceState.straight,
      message: 'Hold still... Scanning!',
      isStraight: true,
      face: face,
    );
  }

  /// Converts CameraImage from live camera stream into an ML Kit InputImage
  InputImage? inputImageFromCameraImage({
    required CameraImage image,
    required CameraDescription camera,
    required DeviceOrientation deviceOrientation,
  }) {
    final sensorOrientation = camera.sensorOrientation;
    InputImageRotation? rotation;

    if (Platform.isAndroid) {
      var rotationCompensation = _orientations[deviceOrientation];
      if (rotationCompensation == null) return null;
      if (camera.lensDirection == CameraLensDirection.front) {
        rotationCompensation = (sensorOrientation + rotationCompensation) % 360;
      } else {
        rotationCompensation =
            (sensorOrientation - rotationCompensation + 360) % 360;
      }
      rotation = InputImageRotationValue.fromRawValue(rotationCompensation);
    } else if (Platform.isIOS) {
      rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    }

    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return null;

    if (image.planes.isEmpty) return null;

    Uint8List bytes;
    if (image.planes.length == 1) {
      bytes = image.planes.first.bytes;
    } else {
      final WriteBuffer allBytes = WriteBuffer();
      for (final Plane plane in image.planes) {
        allBytes.putUint8List(plane.bytes);
      }
      bytes = allBytes.done().buffer.asUint8List();
    }

    return InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );
  }

  void dispose() {
    _faceDetector.close();
  }
}

final Map<DeviceOrientation, int> _orientations = {
  DeviceOrientation.portraitUp: 0,
  DeviceOrientation.landscapeLeft: 90,
  DeviceOrientation.portraitDown: 180,
  DeviceOrientation.landscapeRight: 270,
};
