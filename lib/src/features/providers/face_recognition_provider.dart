import 'dart:io';
import 'package:face_remember/src/common/models/person_model.dart';
import 'package:face_remember/src/features/data/database_helper.dart';
import 'package:face_remember/src/features/services/face_detector_service.dart';
import 'package:face_remember/src/features/services/face_embedding_service.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class FaceRecognitionProvider extends ChangeNotifier {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final FaceDetectorService _detectorService = FaceDetectorService();
  final FaceEmbeddingService _embeddingService = FaceEmbeddingService.instance;

  List<PersonModel> _people = [];
  bool _isLoading = false;

  // Scanning & Detection state
  bool _isProcessing = false;
  Face? _detectedFace;
  PersonModel? _matchedPerson;
  double _matchDistance = double.infinity;
  double _matchSimilarity = 0.0;
  bool _isRecognized = false;

  // Temporary captured data for registration
  String? _tempImagePath;
  List<double>? _tempEmbedding;
  img.Image? _tempFaceCrop;

  List<PersonModel> get people => _people;
  bool get isLoading => _isLoading;
  bool get isProcessing => _isProcessing;
  Face? get detectedFace => _detectedFace;
  PersonModel? get matchedPerson => _matchedPerson;
  double get matchDistance => _matchDistance;
  double get matchSimilarity => _matchSimilarity;
  bool get isRecognized => _isRecognized;

  String? get tempImagePath => _tempImagePath;
  List<double>? get tempEmbedding => _tempEmbedding;
  img.Image? get tempFaceCrop => _tempFaceCrop;

  FaceRecognitionProvider() {
    _init();
  }

  Future<void> _init() async {
    await _embeddingService.initialize();
    await loadPeople();
  }

  Future<void> loadPeople() async {
    _isLoading = true;
    notifyListeners();
    try {
      _people = await _dbHelper.getAllPeople();

      // Check and migrate legacy embeddings (e.g. previously saved < 192 dimensions)
      for (int i = 0; i < _people.length; i++) {
        final person = _people[i];
        final hasValidEmbedding = person.embeddings.isNotEmpty &&
            person.embeddings.every((emb) => emb.length == 192);

        if (!hasValidEmbedding &&
            person.imagePath.isNotEmpty &&
            File(person.imagePath).existsSync()) {
          try {
            final fileBytes = await File(person.imagePath).readAsBytes();
            final rawImage = img.decodeImage(fileBytes);
            if (rawImage != null) {
              final oriented = img.bakeOrientation(rawImage);
              final inputImage = InputImage.fromFilePath(person.imagePath);
              final faces = await _detectorService.detectFaces(inputImage);
              if (faces.isNotEmpty) {
                final newEmbedding = await _embeddingService.generateEmbedding(
                  faces.first,
                  oriented,
                );
                final updated = person.copyWith(embeddings: [newEmbedding]);
                await _dbHelper.updatePerson(updated);
                _people[i] = updated;
                debugPrint('Successfully upgraded embedding for "${person.name}" to MobileFaceNet 192-dim vector');
              }
            }
          } catch (e) {
            debugPrint('Error migrating embedding for ${person.name}: $e');
          }
        }
      }
    } catch (e) {
      if (kDebugMode) print('Error loading people from DB: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Reset current face scanning result state
  void resetScanState() {
    _detectedFace = null;
    _matchedPerson = null;
    _matchDistance = double.infinity;
    _matchSimilarity = 0.0;
    _isRecognized = false;
    _tempImagePath = null;
    _tempEmbedding = null;
    _tempFaceCrop = null;
    notifyListeners();
  }

  /// Process an image file captured from camera or gallery
  Future<bool> processImageFile(String filePath) async {
    _isProcessing = true;
    notifyListeners();

    try {
      final inputImage = InputImage.fromFilePath(filePath);
      final faces = await _detectorService.detectFaces(inputImage);

      if (faces.isEmpty) {
        resetScanState();
        _isProcessing = false;
        notifyListeners();
        return false;
      }

      // Pick the largest detected face
      Face largestFace = faces.first;
      double maxArea = 0;
      for (var f in faces) {
        final area = f.boundingBox.width * f.boundingBox.height;
        if (area > maxArea) {
          maxArea = area;
          largestFace = f;
        }
      }

      _detectedFace = largestFace;

      // Read image file using `image` package
      final fileBytes = await File(filePath).readAsBytes();
      final rawImage = img.decodeImage(fileBytes);

      if (rawImage == null) {
        _isProcessing = false;
        notifyListeners();
        return false;
      }

      // CRITICAL: Bake EXIF orientation so pixel coordinates match ML Kit bounding box
      final orientedImage = img.bakeOrientation(rawImage);

      // Crop face bounding area with a 10% margin
      final box = largestFace.boundingBox;
      final marginX = (box.width * 0.10).toInt();
      final marginY = (box.height * 0.10).toInt();

      final cropX = (box.left - marginX).clamp(0, orientedImage.width - 1).toInt();
      final cropY = (box.top - marginY).clamp(0, orientedImage.height - 1).toInt();
      final cropWidth = (box.width + marginX * 2).clamp(1, orientedImage.width - cropX).toInt();
      final cropHeight = (box.height + marginY * 2).clamp(1, orientedImage.height - cropY).toInt();

      final faceCrop = img.copyCrop(
        orientedImage,
        x: cropX,
        y: cropY,
        width: cropWidth,
        height: cropHeight,
      );

      _tempFaceCrop = faceCrop;

      // Save temporary face crop file
      final appDir = await getTemporaryDirectory();
      final tempCropPath = p.join(
        appDir.path,
        'temp_face_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      final encodedJpg = img.encodeJpg(faceCrop, quality: 95);
      await File(tempCropPath).writeAsBytes(encodedJpg);

      _tempImagePath = tempCropPath;

      // Generate deep neural network embedding vector
      final embedding = await _embeddingService.generateEmbedding(
        largestFace,
        faceCrop,
      );
      _tempEmbedding = embedding;

      // Check local database for match
      _findBestMatch(embedding);

      _isProcessing = false;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error processing face image: $e');
      _isProcessing = false;
      notifyListeners();
      return false;
    }
  }

  void _findBestMatch(List<double> embedding) {
    PersonModel? bestMatch;
    double minDistance = double.infinity;
    double maxSimilarity = -1.0;

    // MobileFaceNet matching thresholds for L2-normalized 192-dim vectors
    const double matchThresholdDistance = 0.82;
    const double matchThresholdSimilarity = 0.68;

    for (var person in _people) {
      if (person.embeddings.isEmpty) continue;
      double personMinDist = double.infinity;
      double personMaxSim = -1.0;

      for (final emb in person.embeddings) {
        if (emb.isEmpty || emb.length != embedding.length) continue;

        final dist = _embeddingService.calculateEuclideanDistance(
          embedding,
          emb,
        );
        final sim = _embeddingService.calculateCosineSimilarity(
          embedding,
          emb,
        );

        if (dist < personMinDist) {
          personMinDist = dist;
        }
        if (sim > personMaxSim) {
          personMaxSim = sim;
        }
      }

      debugPrint(
        'Comparing face with "${person.name}" -> Min Dist: ${personMinDist.toStringAsFixed(4)}, Sim: ${(personMaxSim * 100).toStringAsFixed(1)}%',
      );

      if (personMinDist < minDistance) {
        minDistance = personMinDist;
        maxSimilarity = personMaxSim;
        bestMatch = person;
      }
    }

    _matchDistance = minDistance;
    _matchSimilarity = maxSimilarity;

    final isMatched = bestMatch != null &&
        (minDistance <= matchThresholdDistance ||
            maxSimilarity >= matchThresholdSimilarity);

    if (isMatched) {
      _matchedPerson = bestMatch;
      _isRecognized = true;
      debugPrint(
        'Face MATCHED "${bestMatch.name}" (Distance: ${minDistance.toStringAsFixed(4)}, Sim: ${(maxSimilarity * 100).toStringAsFixed(1)}%)',
      );
    } else {
      _matchedPerson = null;
      _isRecognized = false;
      debugPrint(
        'Face UNRECOGNIZED (Best Distance: ${minDistance.toStringAsFixed(4)} > $matchThresholdDistance, Sim: ${(maxSimilarity * 100).toStringAsFixed(1)}%)',
      );
    }
  }

  /// Add a new expression photo embedding sample to an existing person
  Future<bool> addSampleToPerson(
    PersonModel person,
    List<double> newEmbedding,
  ) async {
    try {
      final updatedEmbeddings = List<List<double>>.from(person.embeddings)
        ..add(newEmbedding);
      final updatedPerson = person.copyWith(embeddings: updatedEmbeddings);
      await _dbHelper.updatePerson(updatedPerson);
      await loadPeople();
      return true;
    } catch (e) {
      if (kDebugMode) print('Error adding sample embedding to person: $e');
      return false;
    }
  }

  /// Save new person into database and permanent local directory
  Future<bool> registerNewPerson({
    required String name,
    String post = '',
    String category = '',
    String phone = '',
    String notes = '',
  }) async {
    if (_tempImagePath == null || _tempEmbedding == null) {
      return false;
    }

    try {
      final docDir = await getApplicationDocumentsDirectory();
      final facesFolder = Directory(p.join(docDir.path, 'registered_faces'));
      if (!await facesFolder.exists()) {
        await facesFolder.create(recursive: true);
      }

      final permFileName = 'face_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final permPath = p.join(facesFolder.path, permFileName);

      await File(_tempImagePath!).copy(permPath);

      final person = PersonModel(
        name: name,
        post: post,
        category: post.isNotEmpty ? post : category,
        phone: phone,
        notes: notes,
        imagePath: permPath,
        embedding: _tempEmbedding!,
        createdAt: DateTime.now(),
      );

      final insertedId = await _dbHelper.insertPerson(person);

      await loadPeople();
      resetScanState();
      return insertedId > 0;
    } catch (e) {
      if (kDebugMode) print('Error registering person: $e');
      return false;
    }
  }

  /// Delete person from local SQLite DB and image storage
  Future<void> deletePerson(int id) async {
    try {
      final person = await _dbHelper.getPersonById(id);
      if (person != null && person.imagePath.isNotEmpty) {
        final imgFile = File(person.imagePath);
        if (await imgFile.exists()) {
          await imgFile.delete();
        }
      }
      await _dbHelper.deletePerson(id);
      await loadPeople();
    } catch (e) {
      if (kDebugMode) print('Error deleting person: $e');
    }
  }

  @override
  void dispose() {
    _detectorService.dispose();
    super.dispose();
  }
}
