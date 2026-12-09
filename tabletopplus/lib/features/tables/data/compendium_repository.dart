import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/compendium_entry.dart';

typedef CompendiumScope = ({String tableId, bool isOwner});

final compendiumRepositoryProvider = Provider<CompendiumRepository>((ref) {
  return CompendiumRepository(
    FirebaseFirestore.instance,
    FirebaseAuth.instance,
  );
});

final customCompendiumProvider =
    StreamProvider.autoDispose.family<List<CompendiumEntry>, CompendiumScope>(
        (ref, scope) {
  return ref.watch(compendiumRepositoryProvider).watchEntries(
        scope.tableId,
        includePrivate: scope.isOwner,
      );
});

/// Table owner authors the custom library. Player reads must be published.
class CompendiumRepository {
  const CompendiumRepository(this._db, this._auth);

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> _entries(String tableId) =>
      _db.collection('tables').doc(tableId).collection('compendiumEntries');

  Stream<List<CompendiumEntry>> watchEntries(
    String tableId, {
    required bool includePrivate,
  }) {
    final collection = _entries(tableId);
    final query = includePrivate
        ? collection
        : collection.where('visibleToPlayers', isEqualTo: true);

    return query.snapshots().map((snapshot) {
      final entries = snapshot.docs.map(CompendiumEntry.fromSnapshot).toList();
      entries.sort((a, b) {
        final da = a.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final db = b.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return db.compareTo(da);
      });
      return entries;
    });
  }

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Sign in before editing the Compendium.');
    return uid;
  }

  static void _validate(String title, String summary, String details) {
    if (title.trim().isEmpty || title.trim().length > 80) {
      throw ArgumentError('Enter a title between 1 and 80 characters.');
    }
    if (summary.length > 160) {
      throw ArgumentError('Quick stats cannot exceed 160 characters.');
    }
    if (details.length > 6000) {
      throw ArgumentError('Details cannot exceed 6,000 characters.');
    }
  }

  Future<void> createEntry({
    required String tableId,
    required CompendiumKind kind,
    required String title,
    required String summary,
    required String details,
    required bool visibleToPlayers,
  }) async {
    _validate(title, summary, details);
    await _entries(tableId).add({
      'kind': kind.name,
      'title': title.trim(),
      'summary': summary.trim(),
      'details': details.trim(),
      'visibleToPlayers': visibleToPlayers,
      'createdBy': _uid,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateEntry({
    required String tableId,
    required String entryId,
    required CompendiumKind kind,
    required String title,
    required String summary,
    required String details,
    required bool visibleToPlayers,
  }) async {
    _validate(title, summary, details);
    await _entries(tableId).doc(entryId).update({
      'kind': kind.name,
      'title': title.trim(),
      'summary': summary.trim(),
      'details': details.trim(),
      'visibleToPlayers': visibleToPlayers,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> setVisibility(
    String tableId,
    String entryId, {
    required bool visibleToPlayers,
  }) =>
      _entries(tableId).doc(entryId).update({
        'visibleToPlayers': visibleToPlayers,
        'updatedAt': FieldValue.serverTimestamp(),
      });

  Future<void> removeEntry(String tableId, String entryId) =>
      _entries(tableId).doc(entryId).delete();
}
