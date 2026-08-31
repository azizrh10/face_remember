import 'dart:convert';

class PersonModel {
  final int? id;
  final String name;
  final String post;
  final String category;
  final String phone;
  final String notes;
  final String imagePath;
  final List<List<double>> embeddings;
  final DateTime createdAt;

  PersonModel({
    this.id,
    required this.name,
    String? post,
    String? category,
    this.phone = '',
    this.notes = '',
    required this.imagePath,
    List<double>? embedding,
    List<List<double>>? embeddings,
    DateTime? createdAt,
  })  : post = post ?? category ?? '',
        category = category ?? post ?? '',
        embeddings = embeddings ?? (embedding != null ? [embedding] : []),
        createdAt = createdAt ?? DateTime.now();

  /// Primary vector embedding (returns first vector or empty)
  List<double> get embedding => embeddings.isNotEmpty ? embeddings.first : [];

  Map<String, dynamic> toMap() {
    final effectivePost = post.isNotEmpty ? post : category;
    return {
      if (id != null) 'id': id,
      'name': name,
      'post': effectivePost,
      'category': effectivePost,
      'phone': phone,
      'notes': notes,
      'image_path': imagePath,
      'embedding': jsonEncode(embeddings),
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory PersonModel.fromMap(Map<String, dynamic> map) {
    List<List<double>> parsedEmbeddings = [];
    if (map['embedding'] != null) {
      try {
        final decoded = jsonDecode(map['embedding'] as String);
        if (decoded is List) {
          if (decoded.isNotEmpty && decoded.first is List) {
            // 2D List: List<List<double>>
            parsedEmbeddings = decoded.map((inner) {
              if (inner is List) {
                return inner.map((e) => (e as num).toDouble()).toList();
              }
              return <double>[];
            }).toList();
          } else {
            // 1D List: List<double>
            final single = decoded.map((e) => (e as num).toDouble()).toList();
            parsedEmbeddings = [single];
          }
        }
      } catch (_) {
        parsedEmbeddings = [];
      }
    }

    final categoryVal = map['category'] as String? ?? '';
    final postVal = map['post'] as String? ?? categoryVal;

    return PersonModel(
      id: map['id'] as int?,
      name: map['name'] as String? ?? 'Unknown',
      post: postVal,
      category: categoryVal.isNotEmpty ? categoryVal : postVal,
      phone: map['phone'] as String? ?? '',
      notes: map['notes'] as String? ?? '',
      imagePath: map['image_path'] as String? ?? '',
      embeddings: parsedEmbeddings,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  PersonModel copyWith({
    int? id,
    String? name,
    String? post,
    String? category,
    String? phone,
    String? notes,
    String? imagePath,
    List<double>? embedding,
    List<List<double>>? embeddings,
    DateTime? createdAt,
  }) {
    return PersonModel(
      id: id ?? this.id,
      name: name ?? this.name,
      post: post ?? this.post,
      category: category ?? this.category,
      phone: phone ?? this.phone,
      notes: notes ?? this.notes,
      imagePath: imagePath ?? this.imagePath,
      embeddings: embeddings ?? (embedding != null ? [embedding] : this.embeddings),
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
