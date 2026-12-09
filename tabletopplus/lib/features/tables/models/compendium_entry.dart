import 'package:cloud_firestore/cloud_firestore.dart';

enum CompendiumKind {
  creature('Creature', 'creatures'),
  spell('Spell', 'spells'),
  item('Item', 'items');

  const CompendiumKind(this.label, this.endpoint);
  final String label;
  final String endpoint;

  static CompendiumKind fromString(String? value) {
    for (final kind in values) {
      if (kind.name == value) return kind;
    }
    return CompendiumKind.creature;
  }
}

/// DM-created, per-table content. Unpublished entries are private to the DM.
class CompendiumEntry {
  const CompendiumEntry({
    required this.id,
    required this.kind,
    required this.title,
    required this.summary,
    required this.details,
    required this.isPublished,
    required this.createdBy,
    this.updatedAt,
  });

  final String id;
  final CompendiumKind kind;
  final String title;
  final String summary;
  final String details;
  final bool isPublished;
  final String createdBy;
  final DateTime? updatedAt;

  factory CompendiumEntry.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data() ?? <String, dynamic>{};
    return CompendiumEntry(
      id: snapshot.id,
      kind: CompendiumKind.fromString(data['kind'] as String?),
      title: data['title'] as String? ?? '',
      summary: data['summary'] as String? ?? '',
      details: data['details'] as String? ?? '',
      isPublished: data['visibleToPlayers'] == true,
      createdBy: data['createdBy'] as String? ?? '',
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}
