import 'package:face_remember/src/common/models/person_model.dart';
import 'package:face_remember/src/features/services/face_embedding_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Face Embedding & Distance Calculations', () {
    final service = FaceEmbeddingService.instance;

    test('Identical vector distance should be zero', () {
      final e1 = [0.1, 0.2, 0.3, 0.4, 0.5];
      final e2 = [0.1, 0.2, 0.3, 0.4, 0.5];

      final dist = service.calculateEuclideanDistance(e1, e2);
      expect(dist, equals(0.0));
      expect(service.isMatch(e1, e2), isTrue);
    });

    test('Orthogonal vector cosine similarity should be zero', () {
      final e1 = [1.0, 0.0, 0.0];
      final e2 = [0.0, 1.0, 0.0];

      final sim = service.calculateCosineSimilarity(e1, e2);
      expect(sim, equals(0.0));
      expect(service.isMatch(e1, e2), isFalse);
    });

    test('PersonModel serialization and deserialization', () {
      final person = PersonModel(
        id: 1,
        name: 'Test Subject',
        category: 'Friend',
        phone: '+123456789',
        notes: 'Test note',
        imagePath: '/path/to/image.jpg',
        embedding: [0.1, 0.5, 0.9],
        createdAt: DateTime(2026, 1, 1),
      );

      final map = person.toMap();
      final restored = PersonModel.fromMap(map);

      expect(restored.id, equals(1));
      expect(restored.name, equals('Test Subject'));
      expect(restored.category, equals('Friend'));
      expect(restored.phone, equals('+123456789'));
      expect(restored.embedding, equals([0.1, 0.5, 0.9]));
    });
  });
}
