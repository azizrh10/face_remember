import 'dart:io';
import 'package:face_remember/src/common/const/global_variable.dart';
import 'package:face_remember/src/common/models/person_model.dart';
import 'package:face_remember/src/common/widgets/custom_search_bar.dart';
import 'package:face_remember/src/features/providers/face_recognition_provider.dart';
import 'package:face_remember/src/router/routes.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

class PersonListScreen extends StatefulWidget {
  const PersonListScreen({super.key});

  @override
  State<PersonListScreen> createState() => _PersonListScreenState();
}

class _PersonListScreenState extends State<PersonListScreen> {
  final TextEditingController _searchController = TextEditingController();
  final String _selectedCategoryFilter = 'All';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {});
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<PersonModel> _filterPeople(List<PersonModel> people) {
    final query = _searchController.text.trim().toLowerCase();
    return people.where((person) {
      final matchesQuery =
          query.isEmpty ||
          person.name.toLowerCase().contains(query) ||
          person.category.toLowerCase().contains(query) ||
          person.notes.toLowerCase().contains(query) ||
          person.phone.toLowerCase().contains(query);

      final matchesCategory =
          _selectedCategoryFilter == 'All' ||
          person.category == _selectedCategoryFilter;

      return matchesQuery && matchesCategory;
    }).toList();
  }

  void _confirmDelete(BuildContext context, PersonModel person) {
    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          title: const Text('Delete Person'),
          content: Text(
            'Are you sure you want to delete "${person.name}" from saved local faces?',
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
    final provider = context.watch<FaceRecognitionProvider>();
    final filteredList = _filterPeople(provider.people);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Saved Directory'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => context.pop(),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          context.pushNamed(AppRoute.scanner);
        },
        backgroundColor: colorScheme(context).primary,
        foregroundColor: colorScheme(context).onPrimary,
        icon: const Icon(Icons.center_focus_strong),
        label: const Text('Scan Face'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Column(
            children: [
              const SizedBox(height: 12),
              // Custom Search Bar
              CustomSearchBar(controller: _searchController),
              const SizedBox(height: 14),

              // Saved People List or Empty State
              Expanded(
                child: provider.isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : (filteredList.isEmpty
                          ? _buildEmptyState(context)
                          : ListView.builder(
                              itemCount: filteredList.length,
                              itemBuilder: (context, index) {
                                final person = filteredList[index];
                                return _buildPersonCard(context, person);
                              },
                            )),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.face_retouching_off_rounded,
            size: 72,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 16),
          Text(
            _searchController.text.isNotEmpty ||
                    _selectedCategoryFilter != 'All'
                ? 'No matching faces found'
                : 'No faces saved in local storage yet',
            style: txtTheme(context).titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Scan someone\'s face with the camera to register their details.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildPersonCard(BuildContext context, PersonModel person) {
    final imageFile = File(person.imagePath);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme(context).outline.withValues(alpha: 0.5),
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: imageFile.existsSync()
              ? Image.file(imageFile, width: 54, height: 54, fit: BoxFit.cover)
              : Container(
                  width: 54,
                  height: 54,
                  color: Colors.grey.shade300,
                  child: const Icon(Icons.person, color: Colors.grey),
                ),
        ),
        title: Text(
          person.name,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            if (person.post.isNotEmpty ||
                (person.category.isNotEmpty && person.category != 'General'))
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colorScheme(context).secondary.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  person.post.isNotEmpty ? person.post : person.category,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colorScheme(context).onSecondary,
                  ),
                ),
              ),
            if (person.phone.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4.0),
                child: Text(
                  person.phone,
                  style: const TextStyle(fontSize: 13, color: Colors.black54),
                ),
              ),
          ],
        ),
        trailing: IconButton(
          icon: const Icon(
            Icons.delete_outline_rounded,
            color: Colors.redAccent,
          ),
          onPressed: () => _confirmDelete(context, person),
        ),
        onTap: () {
          context.pushNamed(AppRoute.personDetail, extra: person);
        },
      ),
    );
  }
}
