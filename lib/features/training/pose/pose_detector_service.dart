import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../engine/geometry.dart';

class PoseFrame {
  const PoseFrame(this.landmarks, this.uprightSize);
  final Landmarks? landmarks; // null nếu không thấy người
  final Size uprightSize; // kích thước ảnh sau khi xoay thẳng
}

/// Bọc ML Kit Pose Detection (BlazePose 33 điểm) chạy trên thiết bị.
class PoseDetectorService {
  PoseDetectorService()
      : _detector = PoseDetector(
          options: PoseDetectorOptions(
            mode: PoseDetectionMode.stream,
            model: PoseDetectionModel.base, // nhẹ hơn accurate, đủ 15-30 FPS
          ),
        );

  final PoseDetector _detector;

  static const _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  Future<PoseFrame?> process(
    CameraImage image,
    CameraDescription camera,
    DeviceOrientation deviceOrientation,
  ) async {
    final rotation = _rotation(camera, deviceOrientation);
    if (rotation == null) return null;
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null ||
        (Platform.isAndroid && format != InputImageFormat.nv21) ||
        (Platform.isIOS && format != InputImageFormat.bgra8888) ||
        image.planes.length != 1) {
      return null;
    }
    final plane = image.planes.first;
    final input = InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
    final swapped = rotation == InputImageRotation.rotation90deg ||
        rotation == InputImageRotation.rotation270deg;
    final upright = swapped
        ? Size(image.height.toDouble(), image.width.toDouble())
        : Size(image.width.toDouble(), image.height.toDouble());

    final poses = await _detector.processImage(input);
    if (poses.isEmpty) return PoseFrame(null, upright);
    return PoseFrame(
      {
        for (final e in poses.first.landmarks.entries)
          e.key.name: Lm(e.value.x, e.value.y, z: e.value.z, likelihood: e.value.likelihood),
      },
      upright,
    );
  }

  InputImageRotation? _rotation(CameraDescription camera, DeviceOrientation orientation) {
    final sensor = camera.sensorOrientation;
    if (Platform.isIOS) return InputImageRotationValue.fromRawValue(sensor);
    final comp = _orientations[orientation];
    if (comp == null) return null;
    final deg = camera.lensDirection == CameraLensDirection.front
        ? (sensor + comp) % 360
        : (sensor - comp + 360) % 360;
    return InputImageRotationValue.fromRawValue(deg);
  }

  Future<void> close() => _detector.close();
}

/// Thứ tự 33 landmark (để ghi chuỗi khung xương gửi server).
final poseLandmarkNames = [for (final t in PoseLandmarkType.values) t.name];
