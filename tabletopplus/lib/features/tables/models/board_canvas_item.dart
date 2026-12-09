import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/widgets.dart';

/// Board metadata is streamed; the image/GIF bytes live in a separate
/// Firestore mediaBlobs document and are fetched only when the item is visible.
enum BoardMediaKind { image, gif, documentPage }

class BoardMediaItem {
  const BoardMediaItem({
    required this.id,
    required this.kind,
    this.storagePath = '',
    this.contentSource = 'firestore',
    this.mimeType = '',
    this.byteLength = 0,
    required this.createdBy,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.zIndex = 0,
    this.label = '',
    this.pageNumber,
  });

  final String id;
  final BoardMediaKind kind;
  /// Legacy (read-only) Firebase Storage reference from older board versions.
  final String storagePath;
  /// New stickers use 'firestore'; legacy entries use 'storage'.
  final String contentSource;
  final String mimeType;
  final int byteLength;
  bool get isFirestoreContent => contentSource == 'firestore';
  final String createdBy;
  final double x;
  final double y;
  final double width;
  final double height;
  final int zIndex;
  final String label;
  final int? pageNumber;

  String get endpoint => 'm:$id';
  Offset get position => Offset(x, y);

  factory BoardMediaItem.fromSnapshot(
      DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data() ?? const <String, dynamic>{};
    return BoardMediaItem(
      id: snapshot.id,
      kind: switch (data['kind']) {
        'gif' => BoardMediaKind.gif,
        'documentPage' => BoardMediaKind.documentPage,
        _ => BoardMediaKind.image,
      },
      storagePath: data['storagePath'] as String? ?? '',
      contentSource: data['contentSource'] as String? ??
          ((data['storagePath'] as String? ?? '').isNotEmpty
              ? 'storage'
              : 'firestore'),
      mimeType: data['mimeType'] as String? ?? '',
      byteLength: (data['byteLength'] as num?)?.toInt() ?? 0,
      createdBy: data['createdBy'] as String? ?? '',
      x: (data['x'] as num?)?.toDouble() ?? 0,
      y: (data['y'] as num?)?.toDouble() ?? 0,
      width: (data['width'] as num?)?.toDouble() ?? 240,
      height: (data['height'] as num?)?.toDouble() ?? 200,
      zIndex: (data['zIndex'] as num?)?.toInt() ?? 0,
      label: data['label'] as String? ?? '',
      pageNumber: (data['pageNumber'] as num?)?.toInt(),
    );
  }
}

class BoardStringConnection {
  const BoardStringConnection({
    required this.id,
    required this.source,
    required this.target,
    required this.createdBy,
    this.colorValue = defaultBoardStringColor,
    this.onTop = true,
  });

  final String id;
  final String source;
  final String target;
  final String createdBy;
  final int colorValue;
  final bool onTop;

  factory BoardStringConnection.fromSnapshot(
      DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data() ?? const <String, dynamic>{};
    return BoardStringConnection(
      id: snapshot.id,
      source: data['source'] as String? ?? '',
      target: data['target'] as String? ?? '',
      createdBy: data['createdBy'] as String? ?? '',
      colorValue: (data['color'] as num?)?.toInt() ?? defaultBoardStringColor,
      onTop: data['onTop'] as bool? ?? true,
    );
  }
}

const int defaultBoardStringColor = 0xFF9C3F33;
const List<int> boardStringColors = [
  defaultBoardStringColor, // red
  0xFF1E3A5F, // navy
  0xFFD2A63A, // gold
  0xFF3C855C, // green
  0xFF8055A5, // violet
  0xFF2F8DB4, // sky blue
  0xFF252525, // charcoal
];
