import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/board_canvas_item.dart';

final boardCanvasRepositoryProvider = Provider<BoardCanvasRepository>((ref) =>
    BoardCanvasRepository(
      FirebaseFirestore.instance,
      FirebaseStorage.instance,
      FirebaseAuth.instance,
    ));

final boardMediaProvider =
    StreamProvider.family<List<BoardMediaItem>, String>((ref, tableId) {
  return ref.watch(boardCanvasRepositoryProvider).watchMedia(tableId);
});

final boardStringsProvider =
    StreamProvider.family<List<BoardStringConnection>, String>((ref, tableId) {
  return ref.watch(boardCanvasRepositoryProvider).watchStrings(tableId);
});

class BoardCanvasRepository {
  BoardCanvasRepository(this.db, this.storage, this.auth);

  final FirebaseFirestore db;
  final FirebaseStorage storage;
  final FirebaseAuth auth;

  String get uid {
    final id = auth.currentUser?.uid;
    if (id == null) throw StateError('Sign in before changing the corkboard.');
    return id;
  }

  CollectionReference<Map<String, dynamic>> media(String tableId) =>
      db.collection('tables').doc(tableId).collection('media');

  CollectionReference<Map<String, dynamic>> strings(String tableId) =>
      db.collection('tables').doc(tableId).collection('strings');

  Stream<List<BoardMediaItem>> watchMedia(String tableId) =>
      media(tableId).snapshots().map((snapshot) =>
          snapshot.docs.map(BoardMediaItem.fromSnapshot).toList());

  Stream<List<BoardStringConnection>> watchStrings(String tableId) =>
      strings(tableId).snapshots().map((snapshot) =>
          snapshot.docs.map(BoardStringConnection.fromSnapshot).toList());

  /// A media file is uploaded once. Firestore stores only its Storage path
  /// and world coordinates, never its full binary contents.
  Future<void> addMedia({
    required String tableId,
    required Uint8List bytes,
    required String filename,
    required BoardMediaKind kind,
    required double x,
    required double y,
    int? pageNumber,
  }) async {
    if (bytes.isEmpty || bytes.lengthInBytes > 10 * 1024 * 1024) {
      throw StateError('Files must be between 1 byte and 10 MB.');
    }

    final ext = kind == BoardMediaKind.gif
        ? 'gif'
        : kind == BoardMediaKind.documentPage
            ? 'png'
            : (filename.toLowerCase().endsWith('.png') ? 'png' : 'jpg');
    final contentType = ext == 'gif'
        ? 'image/gif'
        : ext == 'png'
            ? 'image/png'
            : 'image/jpeg';
    final ref = media(tableId).doc();
    final storagePath = 'tables/$tableId/media/$uid/${ref.id}.$ext';
    final object = storage.ref(storagePath);
    await object.putData(
      bytes,
      SettableMetadata(contentType: contentType),
    );
    try {
      await ref.set({
        'kind': kind.name,
        'storagePath': storagePath,
        'createdBy': uid,
        'label': filename.length > 100 ? filename.substring(0, 100) : filename,
        'pageNumber': pageNumber,
        'x': x,
        'y': y,
        'width': 240.0,
        'height': kind == BoardMediaKind.documentPage ? 300.0 : 200.0,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Avoid orphaning uploads when the metadata write is rejected.
      await object.delete().catchError((Object _) {});
      rethrow;
    }
  }

  Future<void> moveMedia(String tableId, String id, double x, double y) =>
      media(tableId).doc(id).update({'x': x, 'y': y});

  Future<void> removeMedia(String tableId, BoardMediaItem item) async {
    await media(tableId).doc(item.id).delete();
    // Only the original uploader can delete the blob under Storage rules.
    if (item.createdBy == uid && item.storagePath.isNotEmpty) {
      try {
        await storage.ref(item.storagePath).delete();
      } on FirebaseException {
        // The metadata has already been removed. Storage cleanup can
        // additionally be handled by a trusted scheduled backend job.
      }
    }
  }

  Future<void> addString({
    required String tableId,
    required String source,
    required String target,
  }) async {
    if (source == target || source.isEmpty || target.isEmpty) {
      throw ArgumentError('Select two different stickers.');
    }
    await strings(tableId).add({
      'source': source,
      'target': target,
      'createdBy': uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> removeString(String tableId, String id) =>
      strings(tableId).doc(id).delete();
}
