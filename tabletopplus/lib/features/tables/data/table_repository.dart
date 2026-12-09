import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/provider_auth.dart';
import '../models/board_note.dart';
import '../models/table_achievement.dart';
import '../models/table_model.dart';
import '../models/table_note_page.dart';

final tableRepositoryProvider = Provider<TableRepository>((ref) {
  return TableRepository(FirebaseFirestore.instance, FirebaseAuth.instance);
});

final myTablesProvider = StreamProvider<List<TableModel>>((ref) {
  final user = ref.watch(authUserProvider).asData?.value;
  if (user == null) return Stream.value(const <TableModel>[]);
  return ref.watch(tableRepositoryProvider).watchMyTables(user.uid);
});

final selectedTableProvider = StreamProvider.family<TableModel?, String>((ref, id) {
  return ref.watch(tableRepositoryProvider).watchTable(id);
});

final boardNotesProvider = StreamProvider.family<List<BoardNote>, String>((ref, tableId) {
  return ref.watch(tableRepositoryProvider).watchNotes(tableId);
});

final tableAchievementsProvider =
    StreamProvider.family<List<TableAchievement>, String>((ref, tableId) {
  return ref.watch(tableRepositoryProvider).watchAchievements(tableId);
});

typedef DocumentLink = ({String title, String url});

class SavedDocumentLink {
  const SavedDocumentLink({
    required this.id,
    required this.title,
    required this.url,
    required this.createdBy,
    required this.visibleToPlayers,
  });
  final String id;
  final String title;
  final String url;
  final String createdBy;
  final bool visibleToPlayers;
}

final tablePagesProvider =
    StreamProvider.family<List<TableNotePage>, String>((ref, tableId) {
  return ref.watch(tableRepositoryProvider).watchPages(tableId);
});


final tableDocumentsProvider =
    StreamProvider.autoDispose.family<List<SavedDocumentLink>, String>((ref, tableId) {
  return ref.watch(tableRepositoryProvider).watchDocumentLinks(tableId);
});

final compendiumDocumentsProvider =
    StreamProvider.autoDispose.family<List<SavedDocumentLink>,
        ({String tableId, bool isOwner})>((ref, scope) {
  return ref.watch(tableRepositoryProvider).watchDocumentLinks(
        scope.tableId,
        includePrivate: scope.isOwner,
      );
});

class TableRepository {
  const TableRepository(this._db, this._auth);

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Please sign in first.');
    return uid;
  }

  CollectionReference<Map<String, dynamic>> get _tables => _db.collection('tables');

  Stream<List<SavedDocumentLink>> watchDocumentLinks(
    String tableId, {
    bool includePrivate = false,
  }) {
    final collection = _tables.doc(tableId).collection('documentLinks');
    final query = includePrivate
        ? collection
        : collection.where('visibleToPlayers', isEqualTo: true);
    return query.snapshots().map((snapshot) {
      final links = snapshot.docs.map((doc) => SavedDocumentLink(
        id: doc.id,
        title: doc.data()['title'] as String? ?? '',
        url: doc.data()['url'] as String? ?? '',
        createdBy: doc.data()['createdBy'] as String? ?? '',
        visibleToPlayers: doc.data()['visibleToPlayers'] == true,
      )).toList();
      links.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      return links;
    });
  }

  Future<void> addDocumentLink(
    String tableId,
    DocumentLink document, {
    bool visibleToPlayers = false,
  }) async {
    await _tables.doc(tableId).collection('documentLinks').add({
      'title': document.title,
      'url': document.url,
      'visibleToPlayers': visibleToPlayers,
      'createdBy': _uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> setDocumentVisibility(
    String tableId,
    String linkId, {
    required bool visibleToPlayers,
  }) =>
      _tables.doc(tableId).collection('documentLinks').doc(linkId).update({
        'visibleToPlayers': visibleToPlayers,
      });

  Future<void> deleteDocumentLink(String tableId, String linkId) =>
      _tables.doc(tableId).collection('documentLinks').doc(linkId).delete();

  CollectionReference<Map<String, dynamic>> _pages(String tableId) =>
      _tables.doc(tableId).collection('pages');

  Stream<List<TableNotePage>> watchPages(String tableId) =>
      _pages(tableId)
          .orderBy('updatedAt', descending: true)
          .snapshots()
          .map((snapshot) => snapshot.docs
              .map(TableNotePage.fromSnapshot).toList());

  Future<void> createPage({
    required String tableId,
    required String title,
    required String body,
  }) async {
    _validatePage(title, body);
    await _pages(tableId).add({
      'title': title.trim(),
      'body': body,
      'createdBy': _uid,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updatePage({
    required String tableId,
    required String pageId,
    required String title,
    required String body,
  }) async {
    _validatePage(title, body);
    await _pages(tableId).doc(pageId).update({
      'title': title.trim(),
      'body': body,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deletePage(String tableId, String pageId) =>
      _pages(tableId).doc(pageId).delete();

  static void _validatePage(String title, String body) {
    if (title.trim().isEmpty || title.trim().length > 120) {
      throw ArgumentError('Page title must be between 1 and 120 characters.');
    }
    if (body.length > 30000) {
      throw ArgumentError('A page cannot exceed 30,000 characters.');
    }
  }

  static String _shortName(String name) =>
      name.length > 60 ? name.substring(0, 60) : name;

  // User-facing names live in user_profiles, not FirebaseAuth.displayName.
  // Only fetch the signed-in user's private profile; don't expose other
  // members' emails or full profile documents.
  Future<String> _loadMemberName() async {
    try {
      final document = await _db.collection('user_profiles').doc(_uid).get();
      final first = (document.data()?['first_name'] as String? ?? '').trim();
      final last = (document.data()?['last_name'] as String? ?? '').trim();
      final profileName = [first, last].where((part) => part.isNotEmpty).join(' ');
      if (profileName.isNotEmpty) return _shortName(profileName);
    } on FirebaseException {
      // Profile may be unavailable offline; use a safe fallback.
    }
    final user = _auth.currentUser;
    final displayName = user?.displayName?.trim() ?? '';
    if (displayName.isNotEmpty) return _shortName(displayName);
    return 'Member';
  }

  // Existing tables may not have memberNames. Refresh only your own entry,
  // so everyone sees your current profile name through the table stream.
  Future<void> syncMemberName(String tableId, String profileName) async {
    final name = _shortName(profileName.trim());
    if (name.isEmpty) return;
    await _tables.doc(tableId).update({
      FieldPath(['memberNames', _uid]): name,
    });
  }

  Future<void> _ownerAction(String tableId, String targetUid, String action) async {
    final uid = _uid;
    if (uid == targetUid) throw StateError('You cannot moderate your own account.');
    final table = _tables.doc(tableId);
    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(table);
      if (!snapshot.exists) throw StateError('Table not found.');
      final data = snapshot.data()!;
      final isOwner = data['ownerId'] == uid;
      final members = List<String>.from(data['memberIds'] as List? ?? []);
      final moderators = List<String>.from(data['moderatorIds'] as List? ?? []);
      final banned = List<String>.from(data['bannedIds'] as List? ?? []);
      final isModerator = moderators.contains(uid) && members.contains(uid);
      // Moderators can only kick regular members. Ban, unban and all
      // role changes remain owner-only.
      if (!isOwner) {
        if (action != 'kick' || !isModerator) {
          throw StateError('Only the owner may perform this action.');
        }
        if (!members.contains(targetUid) ||
            targetUid == data['ownerId'] ||
            moderators.contains(targetUid)) {
          throw StateError('Moderators can only kick regular members.');
        }
      }
      if (action == 'kick' || action == 'ban') {
        members.remove(targetUid);
        moderators.remove(targetUid);
        if (action == 'ban' && !banned.contains(targetUid)) banned.add(targetUid);
      } else if (action == 'promote') {
        if (!members.contains(targetUid)) throw StateError('User is not a member.');
        if (!moderators.contains(targetUid)) moderators.add(targetUid);
      } else if (action == 'demote') {
        moderators.remove(targetUid);
      } else if (action == 'unban') {
        banned.remove(targetUid);
      }
      transaction.update(table, {
        'memberIds': members,
        'moderatorIds': moderators,
        'bannedIds': banned,
      });
    });
  }

  Future<void> kickMember(String tableId, String memberUid) =>
      _ownerAction(tableId, memberUid, 'kick');
  Future<void> banMember(String tableId, String memberUid) =>
      _ownerAction(tableId, memberUid, 'ban');
  Future<void> setModerator(String tableId, String memberUid, bool enabled) =>
      _ownerAction(tableId, memberUid, enabled ? 'promote' : 'demote');
  Future<void> unbanMember(String tableId, String memberUid) =>
      _ownerAction(tableId, memberUid, 'unban');

  CollectionReference<Map<String, dynamic>> _notes(String tableId) =>
      _tables.doc(tableId).collection('notes');

  Stream<List<TableModel>> watchMyTables(String uid) => _tables
      .where('memberIds', arrayContains: uid)
      .snapshots()
      .map((snapshot) {
        final tables = snapshot.docs.map(TableModel.fromSnapshot).toList();
        tables.sort((a, b) {
          final aDate = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bDate = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          return bDate.compareTo(aDate);
        });
        return tables;
      });

  Stream<TableModel?> watchTable(String id) => _tables.doc(id).snapshots().map(
        (snapshot) => snapshot.exists ? TableModel.fromSnapshot(snapshot) : null,
      );

  Stream<List<BoardNote>> watchNotes(String tableId) => _notes(tableId)
      .orderBy('createdAt')
      .snapshots()
      .map((snapshot) => snapshot.docs.map(BoardNote.fromSnapshot).toList());

  CollectionReference<Map<String, dynamic>> _achievements(String tableId) =>
      _tables.doc(tableId).collection('achievements');

  Stream<List<TableAchievement>> watchAchievements(String tableId) =>
      _achievements(tableId)
          .orderBy('createdAt', descending: true)
          .snapshots()
          .map((snapshot) =>
              snapshot.docs.map(TableAchievement.fromSnapshot).toList());

  Future<void> createAchievement({
    required String tableId,
    required String title,
    required String body,
  }) async {
    await _achievements(tableId).add({
      'title': title.trim(),
      'body': body.trim(),
      'createdBy': _uid,
      'createdAt': FieldValue.serverTimestamp(),
      'completed': false,
    });
  }

  Future<void> setAchievementCompleted(
    String tableId,
    String achievementId, {
    required bool completed,
  }) =>
      _achievements(tableId)
          .doc(achievementId)
          .update({'completed': completed});

  Future<void> deleteAchievement(String tableId, String achievementId) =>
      _achievements(tableId).doc(achievementId).delete();

  Future<String> createTable(String name) async {
    final normalized = name.trim();
    if (normalized.isEmpty || normalized.length > 60) {
      throw ArgumentError('Table name must be between 1 and 60 characters.');
    }
    final uid = _uid;
    final memberName = await _loadMemberName();
    // Firestore's auto-generated ID is high-entropy and acts as an invite code.
    final table = _tables.doc();
    await table.set({
      'name': normalized,
      'ownerId': uid,
      'memberIds': [uid],
      'memberNames': {uid: memberName},
      'moderatorIds': <String>[],
      'bannedIds': <String>[],
      'createdAt': FieldValue.serverTimestamp(),
    });
    return table.id;
  }

  Future<String> joinTable(String inviteCode) async {
    final id = inviteCode.trim();
    if (!RegExp(r'^[A-Za-z0-9]{20}$').hasMatch(id)) {
      throw ArgumentError('Enter the 20-character invite code.');
    }
    final uid = _uid;
    final memberName = await _loadMemberName();
    final table = _tables.doc(id);
    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(table);
      if (!snapshot.exists) {
        throw StateError('No table exists with that invite code.');
      }
      final members = List<String>.from(
        snapshot.data()?['memberIds'] as List<dynamic>? ?? const [],
      );
      final banned = List<String>.from(snapshot.data()?['bannedIds'] as List<dynamic>? ?? const []);
      if (banned.contains(uid)) throw StateError('You are banned from this table.');
      if (members.contains(uid)) return;
      final names = Map<String, dynamic>.from(snapshot.data()?['memberNames'] as Map? ?? {});
      names[uid] = memberName;
      transaction.update(table, {
        'memberIds': FieldValue.arrayUnion([uid]),
        'memberNames': names,
      });
    });
    return id;
  }

  Future<void> createNote({
    required String tableId,
    required String title,
    required String body,
    required int colorValue,
    required double x,
    required double y,
    String? documentUrl,
    int zIndex = 0,
  }) async {
    _validateNote(title, body, colorValue);
    await _notes(tableId).add({
      if (documentUrl != null) 'documentUrl': documentUrl,
      'title': title.trim(),
      'body': body.trim(),
      'color': colorValue,
      'x': x,
      'y': y,
      'width': 220.0,
      'height': 184.0,
      'zIndex': zIndex,
      'createdBy': _uid,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> editNote({
    required String tableId,
    required String noteId,
    required String title,
    required String body,
    required int colorValue,
  }) async {
    _validateNote(title, body, colorValue);
    await _notes(tableId).doc(noteId).update({
      'title': title.trim(),
      'body': body.trim(),
      'color': colorValue,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> moveNote(String tableId, String noteId, double x, double y) async {
    // World coordinates are unbounded on the infinite corkboard.
    await _notes(tableId).doc(noteId).update({
      'x': x,
      'y': y,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> resizeNote(
    String tableId,
    String noteId,
    double width,
    double height,
  ) async {
    await _notes(tableId).doc(noteId).update({
      'width': width.clamp(160.0, 900.0).toDouble(),
      'height': height.clamp(140.0, 900.0).toDouble(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> setNoteLayer(
    String tableId,
    String noteId,
    int zIndex,
  ) =>
      _notes(tableId).doc(noteId).update({
        'zIndex': zIndex,
        'updatedAt': FieldValue.serverTimestamp(),
      });

  Future<void> deleteNote(String tableId, String noteId) =>
      _notes(tableId).doc(noteId).delete();

  static void _validateNote(String title, String body, int colorValue) {
    if (title.trim().isEmpty || title.trim().length > 80) {
      throw ArgumentError('Note title must be between 1 and 80 characters.');
    }
    if (body.trim().length > 2000) {
      throw ArgumentError('Note body cannot exceed 2,000 characters.');
    }
    if (!noteColorValues.contains(colorValue)) {
      throw ArgumentError('Choose a supported note color.');
    }
  }
}
