import 'dart:io';
import 'package:face_remember/src/common/const/global_variable.dart';
import 'package:face_remember/src/common/models/person_model.dart';
import 'package:face_remember/src/features/providers/face_recognition_provider.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

class PersonDetailScreen extends StatelessWidget {
  final PersonModel person;

  const PersonDetailScreen({super.key, required this.person});

  void _confirmDelete(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          title: const Text('Delete Person Profile'),
          content: Text(
            'Are you sure you want to delete "${person.name}" from local storage?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogCtx);
                if (person.id != null) {
                  Provider.of<FaceRecognitionProvider>(
                    context,
                    listen: false,
                  ).deletePerson(person.id!);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Deleted "${person.name}"')),
                  );
                  context.pop();
                }
              },
              child: const Text('Delete', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final imageFile = File(person.imagePath);

    return Scaffold(
      appBar: AppBar(
        title: Text(person.name),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => context.pop(),
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: Colors.redAccent,
            ),
            onPressed: () => _confirmDelete(context),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Face Picture Card
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: imageFile.existsSync()
                  ? Image.file(
                      imageFile,
                      height: 280,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    )
                  : Container(
                      height: 280,
                      color: Colors.grey.shade300,
                      child: const Icon(
                        Icons.person,
                        size: 80,
                        color: Colors.grey,
                      ),
                    ),
            ),
            const SizedBox(height: 20),

            // Name & Post Badge
            Row(
              children: [
                Expanded(
                  child: Text(
                    person.name,
                    style: txtTheme(
                      context,
                    ).headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                if ((person.post.isNotEmpty || person.category.isNotEmpty) &&
                    (person.post != 'General' && person.category != 'General'))
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme(context).secondary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      person.post.isNotEmpty ? person.post : person.category,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: colorScheme(context).onSecondary,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),

            // Post detail card
            if (person.post.isNotEmpty) ...[
              Card(
                elevation: 0,
                color: colorScheme(
                  context,
                ).surfaceContainerHighest.withValues(alpha: 0.3),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: ListTile(
                  leading: Icon(
                    Icons.work_outline,
                    color: colorScheme(context).primary,
                  ),
                  title: const Text(
                    'Post / Role',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  subtitle: Text(
                    person.post,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Phone detail card
            if (person.phone.isNotEmpty) ...[
              Card(
                elevation: 0,
                color: colorScheme(
                  context,
                ).surfaceContainerHighest.withValues(alpha: 0.3),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: ListTile(
                  leading: Icon(
                    Icons.phone_outlined,
                    color: colorScheme(context).primary,
                  ),
                  title: const Text(
                    'Phone Number',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  subtitle: Text(
                    person.phone,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Face Embedding Security Info Card
            Card(
              elevation: 0,
              color: Colors.blue.withValues(alpha: 0.08),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    const Icon(Icons.security_rounded, color: Colors.blue),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Stored locally with ${person.embeddings.length} expression vector template(s) (${person.embedding.length} dimensions).',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.blue,
                        ),
                      ),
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
