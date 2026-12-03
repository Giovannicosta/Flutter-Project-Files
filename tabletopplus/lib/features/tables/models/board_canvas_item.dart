import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/widgets.dart';

/// Media stickers are metadata only. Binary data is stored in Firebase Storage.
enum BoardMediaKind { image, gif, documentPage }

class BoardMediaItem {
  const BoardMediaItem({
    required this.id,
    required this.kind,
    required this.storagePath,
    required this.createdBy,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.label = '',
    this.pageNumber,
  });

  final String id;
  final BoardMediaKind kind;
  final String storagePath;
  final String createdBy;
  final double x;
  final double y;
  final double width;
  final double height;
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
      createdBy: data['createdBy'] as String? ?? '',
      x: (data['x'] as num?)?.toDouble() ?? 0,
      y: (data['y'] as num?)?.toDouble() ?? 0,
      width: (data['width'] as num?)?.toDouble() ?? 240,
      height: (data['height'] as num?)?.toDouble() ?? 200,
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
  });

  final String id;
  final String source;
  final String target;
  final String createdBy;

  factory BoardStringConnection.fromSnapshot(
      DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data() ?? const <String, dynamic>{};
    return BoardStringConnection(
      id: snapshot.id,
      source: data['source'] as String? ?? '',
      target: data['target'] as String? ?? '',
      createdBy: data['createdBy'] as String? ?? '',
    );
  }
}
