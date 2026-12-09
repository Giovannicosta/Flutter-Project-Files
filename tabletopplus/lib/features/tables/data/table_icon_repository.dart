import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;

/// Table artwork is a tiny Firestore document; Firebase Storage is not needed.
final tableIconRepositoryProvider = Provider<TableIconRepository>((ref) {
  return TableIconRepository(FirebaseFirestore.instance);
});

class TableIconRepository {
  const TableIconRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _icon(String tableId) =>
      _db.collection('tables').doc(tableId).collection('branding').doc('icon');

  Stream<Uint8List?> watchIcon(String tableId) =>
      _icon(tableId).snapshots().map((snapshot) {
        final value = snapshot.data()?['bytes'];
        return value is Blob ? value.bytes : null;
      });

  Future<void> setIcon(String tableId, Uint8List sourceBytes) async {
    final decoded = img.decodeImage(sourceBytes);
    if (decoded == null) {
      throw const FormatException('Please choose a valid PNG, JPG or GIF image.');
    }

    // Square, compressed artwork for a fast lobby; never upload full-size photos.
    final thumbnail = img.copyResizeCropSquare(decoded, size: 160);
    var encoded = img.encodeJpg(thumbnail, quality: 76);
    if (encoded.length > 102400) {
      encoded = img.encodeJpg(
        img.copyResizeCropSquare(decoded, size: 112),
        quality: 64,
      );
    }
    if (encoded.length > 102400) {
      throw const FormatException('The selected image could not be compressed.');
    }

    await _icon(tableId).set({
      'bytes': Blob(Uint8List.fromList(encoded)),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> clearIcon(String tableId) => _icon(tableId).delete();
}
