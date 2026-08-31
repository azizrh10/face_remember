import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

class FaceEmbeddingService {
  static final FaceEmbeddingService instance = FaceEmbeddingService._internal();

  Interpreter? _interpreter;
  bool _isInitialized = false;

  FaceEmbeddingService._internal();

  /// Initialize the TensorFlow Lite interpreter with MobileFaceNet model
  Future<void> initialize() async {
    if (_isInitialized && _interpreter != null) return;
    try {
      final options = InterpreterOptions()..threads = 4;
      _interpreter = await Interpreter.fromAsset(
        'assets/models/mobilefacenet.tflite',
        options: options,
      );
      _isInitialized = true;
      debugPrint('MobileFaceNet TFLite Interpreter loaded successfully');
    } catch (e) {
      debugPrint('Error loading MobileFaceNet interpreter: $e');
    }
  }

  /// Calculates the Euclidean distance between two face embeddings.
  /// Smaller distance means higher similarity.
  double calculateEuclideanDistance(List<double> e1, List<double> e2) {
    if (e1.isEmpty || e2.isEmpty || e1.length != e2.length) {
      return double.maxFinite;
    }

    double sumSquaredDiff = 0.0;
    for (int i = 0; i < e1.length; i++) {
      double diff = e1[i] - e2[i];
      sumSquaredDiff += diff * diff;
    }
    return sqrt(sumSquaredDiff);
  }

  /// Calculates Cosine Similarity between two embeddings.
  /// Value ranges from -1.0 to 1.0. Higher means more similar.
  double calculateCosineSimilarity(List<double> e1, List<double> e2) {
    if (e1.isEmpty || e2.isEmpty || e1.length != e2.length) {
      return 0.0;
    }

    double dotProduct = 0.0;
    double normA = 0.0;
    double normB = 0.0;

    for (int i = 0; i < e1.length; i++) {
      dotProduct += e1[i] * e2[i];
      normA += e1[i] * e1[i];
      normB += e2[i] * e2[i];
    }

    if (normA == 0.0 || normB == 0.0) return 0.0;
    return dotProduct / (sqrt(normA) * sqrt(normB));
  }

  /// Determines if two embeddings match based on a Euclidean distance threshold.
  bool isMatch(List<double> e1, List<double> e2, {double threshold = 0.80}) {
    final dist = calculateEuclideanDistance(e1, e2);
    return dist < threshold;
  }

  /// Generates a 192-dimensional deep neural network feature vector embedding
  /// using MobileFaceNet.
  Future<List<double>> generateEmbedding(Face face, img.Image faceCrop) async {
    if (!_isInitialized || _interpreter == null) {
      await initialize();
    }

    // 1. Face Alignment: Rotate crop based on eye tilt angle (roll)
    final leftEye = face.landmarks[FaceLandmarkType.leftEye]?.position;
    final rightEye = face.landmarks[FaceLandmarkType.rightEye]?.position;

    img.Image alignedCrop = faceCrop;
    double rollAngle = 0.0;

    if (leftEye != null && rightEye != null) {
      final dx = (rightEye.x - leftEye.x).toDouble();
      final dy = (rightEye.y - leftEye.y).toDouble();
      rollAngle = atan2(dy, dx) * (180.0 / pi);
    } else if (face.headEulerAngleZ != null) {
      rollAngle = face.headEulerAngleZ!;
    }

    if (rollAngle.abs() > 3.0 && rollAngle.abs() < 45.0) {
      try {
        alignedCrop = img.copyRotate(faceCrop, angle: -rollAngle);
      } catch (e) {
        if (kDebugMode) print('Face rotation error: $e');
      }
    }

    // 2. Resize image to MobileFaceNet standard input dimensions (112x112 RGB)
    final resized = img.copyResize(alignedCrop, width: 112, height: 112);

    if (_interpreter != null) {
      try {
        // 3. Convert image pixels into 4D tensor [1, 112, 112, 3] with standard MobileFaceNet float normalization
        final input = List.generate(
          1,
          (_) => List.generate(
            112,
            (y) => List.generate(
              112,
              (x) {
                final pixel = resized.getPixel(x, y);
                return [
                  (pixel.r - 127.5) / 128.0,
                  (pixel.g - 127.5) / 128.0,
                  (pixel.b - 127.5) / 128.0,
                ];
              },
            ),
          ),
        );

        // 4. Output tensor: [1, 192]
        final output = List.generate(
          1,
          (_) => List<double>.filled(192, 0.0),
        );

        _interpreter!.run(input, output);

        final rawEmbedding = output[0];

        // 5. L2 Normalization
        double sumSq = 0.0;
        for (final val in rawEmbedding) {
          sumSq += val * val;
        }
        final norm = sqrt(sumSq);
        if (norm > 0) {
          return rawEmbedding.map((v) => v / norm).toList();
        }
        return rawEmbedding;
      } catch (e) {
        debugPrint('Error running MobileFaceNet inference: $e');
      }
    }

    // Graceful fallback if model interpreter is not available
    return _generateFallbackEmbedding(face, alignedCrop);
  }

  List<double> _generateFallbackEmbedding(Face face, img.Image faceCrop) {
    final List<double> embedding = List<double>.filled(192, 0.0);
    final boxWidth = face.boundingBox.width.toDouble();
    final boxHeight = face.boundingBox.height.toDouble();
    final leftEye = face.landmarks[FaceLandmarkType.leftEye]?.position;
    final rightEye = face.landmarks[FaceLandmarkType.rightEye]?.position;
    final noseBase = face.landmarks[FaceLandmarkType.noseBase]?.position;

    int idx = 0;
    if (boxWidth > 0 && boxHeight > 0) {
      embedding[idx++] = boxWidth / boxHeight;
      if (leftEye != null && rightEye != null) {
        final eyeDist = sqrt(
          pow(leftEye.x - rightEye.x, 2) + pow(leftEye.y - rightEye.y, 2),
        );
        embedding[idx++] = eyeDist / boxWidth;
        embedding[idx++] = (leftEye.x - face.boundingBox.left) / boxWidth;
        embedding[idx++] = (leftEye.y - face.boundingBox.top) / boxHeight;
        embedding[idx++] = (rightEye.x - face.boundingBox.left) / boxWidth;
        embedding[idx++] = (rightEye.y - face.boundingBox.top) / boxHeight;
      }
      if (noseBase != null) {
        embedding[idx++] = (noseBase.x - face.boundingBox.left) / boxWidth;
        embedding[idx++] = (noseBase.y - face.boundingBox.top) / boxHeight;
      }
    }

    final resized = img.copyResize(faceCrop, width: 14, height: 12);
    for (int y = 0; y < resized.height; y++) {
      for (int x = 0; x < resized.width; x++) {
        if (idx >= 192) break;
        final pixel = resized.getPixel(x, y);
        embedding[idx++] = (pixel.luminanceNormalized - 0.5) * 2.0;
      }
    }

    double sumSq = 0.0;
    for (final val in embedding) {
      sumSq += val * val;
    }
    final norm = sqrt(sumSq);
    if (norm > 0) {
      for (int i = 0; i < embedding.length; i++) {
        embedding[i] = embedding[i] / norm;
      }
    }
    return embedding;
  }
}
