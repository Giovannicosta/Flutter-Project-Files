import 'package:cloud_firestore/cloud_firestore.dart';

/// A long-form page stored separately from the small corkboard sticky notes.
class TableNotePage {
  const TableNotePage({
    required this.id,
    required this.title,
    required this.body,
    required this.createdBy,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String body;
  final String createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory TableNotePage.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data() ?? const <String, dynamic>{};
    return TableNotePage(
      id: snapshot.id,
      title: data['title'] as String? ?? 'Untitled page',
      body: data['body'] as String? ?? '',
      createdBy: data['createdBy'] as String? ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}
