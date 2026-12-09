import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/board_canvas_item.dart';
import 'board_media_encoder.dart';

final boardCanvasRepositoryProvider = Provider<BoardCanvasRepository>((ref) =>
    BoardCanvasRepository(
      FirebaseFirestore.instance,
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

/// User-facing upload failure; Firestore doesn't need Cloud Storage billing.
class BoardMediaUploadException implements Exception {
  const BoardMediaUploadException(this.message);
  final String message;
  @override
  String toString() => message;
}

class BoardCanvasRepository {
  BoardCanvasRepository(this.db, this.auth);

  final FirebaseFirestore db;
  final FirebaseAuth auth;

  String get uid {
    final id = auth.currentUser?.uid;
    if (id == null) throw StateError('Sign in before changing the corkboard.');
    return id;
  }

  CollectionReference<Map<String, dynamic>> mediaBlobs(String tableId) =>
      db.collection('tables').doc(tableId).collection('mediaBlobs');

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

  /// Firestore metadata stays lightweight for realtime board snapshots.
  /// Actual bytes are kept in a separate Firestore document, read only
  /// when the corresponding sticker appears on screen.
  Future<void> addMedia({
    required String tableId,
    required Uint8List bytes,
    required String filename,
    required BoardMediaKind kind,
    required double x,
    required double y,
    int? pageNumber,
  }) async {
    late final PreparedBoardMedia prepared;
    try {
      prepared = await BoardMediaEncoder.prepare(
        bytes: bytes, kind: kind, filename: filename,
      );
    } on FormatException catch (error) {
      throw BoardMediaUploadException(error.message);
    }

    final id = media(tableId).doc().id;
    final metadata = media(tableId).doc(id);
    final binary = mediaBlobs(tableId).doc(id);
    final userId = uid;

    // Both records are atomic: there can be no missing image if this
    // batch succeeds, and no orphaned blob when it fails.
    final batch = db.batch();
    batch.set(metadata, {
      'kind': kind.name,
      'contentSource': 'firestore',
      'mimeType': prepared.mimeType,
      'byteLength': prepared.bytes.lengthInBytes,
      'createdBy': userId,
      'label': filename.length > 100 ? filename.substring(0, 100) : filename,
      'pageNumber': pageNumber,
      'x': x,
      'y': y,
      'width': 240.0,
      'height': kind == BoardMediaKind.documentPage ? 300.0 : 200.0,
      'zIndex': 0,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(binary, {
      'bytes': Blob(prepared.bytes),
      'mimeType': prepared.mimeType,
      'createdBy': userId,
      'createdAt': FieldValue.serverTimestamp(),
    });
    try {
      await batch.commit();
    } on FirebaseException catch (error) {
      throw BoardMediaUploadException(
        'Could not save image to Firestore (${error.code}). '
        'Verify that the new firestore.rules file was deployed '
        'and you are a member of this table.',
      );
    }
  }

  Future<Uint8List> loadMediaBytes(
      String tableId, BoardMediaItem item) async {
    if (!item.isFirestoreContent) {
      throw const BoardMediaUploadException(
        'This older sticker still refers to Firebase Storage. '
        'Re-add it using the new Image / GIF button.',
      );
    }
    final snapshot = await mediaBlobs(tableId).doc(item.id).get();
    final value = snapshot.data()?['bytes'];
    if (value is! Blob) {
      throw const BoardMediaUploadException(
        'This sticker is missing its image data. Please re-add it.',
      );
    }
    return value.bytes;
  }

  Future<void> moveMedia(String tableId, String id, double x, double y) =>
      media(tableId).doc(id).update({'x': x, 'y': y});

  Future<void> resizeMedia(
    String tableId,
    String id,
    double width,
    double height,
  ) =>
      media(tableId).doc(id).update({
        'width': width.clamp(110.0, 900.0).toDouble(),
        'height': height.clamp(100.0, 900.0).toDouble(),
      });

  Future<void> setMediaLayer(
    String tableId,
    String id,
    int zIndex,
  ) =>
      media(tableId).doc(id).update({'zIndex': zIndex});

  Future<void> removeMedia(String tableId, BoardMediaItem item) async {
    final batch = db.batch();
    batch.delete(media(tableId).doc(item.id));
    if (item.isFirestoreContent) {
      batch.delete(mediaBlobs(tableId).doc(item.id));
    }
    await batch.commit();
  }

  Future<void> addString({
    required String tableId,
    required String source,
    required String target,
  }) async {
    if (source == target || source.isEmpty || target.isEmpty) {
      throw ArgumentError('Select two different stickers.');
    }

    // Treat A-B and B-A as the same connection. The deterministic ID also
    // prevents two users from creating duplicate new connections concurrently.
    final ends = [source, target]..sort();
    final deterministicId =
        'pair_${ends[0].replaceAll(':', '_')}_${ends[1].replaceAll(':', '_')}';
    final collection = strings(tableId);

    // Legacy strings used random document IDs: check those as well so an old
    // connection does not permit endless duplicates.
    final existing = await collection.get();
    if (existing.docs.any((doc) {
      final a = doc.data()['source'];
      final b = doc.data()['target'];
      return (a == source && b == target) ||
          (a == target && b == source);
    })) {
      throw StateError('These stickers are already connected.');
    }

    final document = collection.doc(deterministicId);
    await db.runTransaction((tx) async {
      final current = await tx.get(document);
      if (current.exists) {
        throw StateError('These stickers are already connected.');
      }
      tx.set(document, {
        'source': source,
        'target': target,
        'color': defaultBoardStringColor,
        'onTop': true,
        'createdBy': uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> setStringPlacement(
    String tableId,
    String id, {
    required bool onTop,
  }) =>
      strings(tableId).doc(id).update({'onTop': onTop});

  Future<void> setStringColor(
    String tableId,
    String id,
    int color,
  ) {
    if (!boardStringColors.contains(color)) {
      throw ArgumentError('Choose one of the available string colors.');
    }
    return strings(tableId).doc(id).update({'color': color});
  }

  Future<void> removeString(String tableId, String id) =>
      strings(tableId).doc(id).delete();
}
