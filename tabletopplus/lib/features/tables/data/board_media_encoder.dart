import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../models/board_canvas_item.dart';

/// Keep image documents comfortably below Firestore's hard 1 MiB limit.
/// The rest of each mediaBlobs document stores only a few small fields.
const int maxBoardMediaBytes = 600 * 1024;
const int maxBoardImportBytes = 16 * 1024 * 1024;

class PreparedBoardMedia {
  const PreparedBoardMedia(this.bytes, this.mimeType);
  final Uint8List bytes;
  final String mimeType;
}

class BoardMediaEncoder {
  static Future<PreparedBoardMedia> prepare({
    required Uint8List bytes,
    required BoardMediaKind kind,
    required String filename,
  }) async {
    if (bytes.isEmpty || bytes.lengthInBytes > maxBoardImportBytes) {
      throw const FormatException('Choose a file smaller than 16 MB.');
    }

    if (kind == BoardMediaKind.gif) {
      // Keep the original bytes to preserve every animation frame.
      final header = bytes.length >= 6
          ? String.fromCharCodes(bytes.sublist(0, 6))
          : '';
      if (header != 'GIF87a' && header != 'GIF89a') {
        throw const FormatException('The selected file is not a GIF.');
      }
      if (bytes.lengthInBytes > maxBoardMediaBytes) {
        throw const FormatException(
          'Animated GIFs must be 600 KB or smaller. '
          'Optimize the GIF before adding it.',
        );
      }
      return PreparedBoardMedia(bytes, 'image/gif');
    }

    // Preserve small valid PNG/JPEG uploads and their original transparency.
    // Larger images and PDF page previews are resized and encoded as JPEG.
    final isPng = bytes.length >= 8 &&
        bytes[0] == 137 && bytes[1] == 80 && bytes[2] == 78 &&
        bytes[3] == 71 && bytes[4] == 13 && bytes[5] == 10;
    final isJpeg = bytes.length >= 2 &&
        bytes[0] == 0xFF && bytes[1] == 0xD8;
    if (kind != BoardMediaKind.documentPage &&
        bytes.lengthInBytes <= maxBoardMediaBytes &&
        (isPng || isJpeg)) {
      return PreparedBoardMedia(bytes, isPng ? 'image/png' : 'image/jpeg');
    }

    final result = await compute(_compressStaticRaster, bytes);
    return PreparedBoardMedia(result, 'image/jpeg');
  }
}

/// Pure-Dart work runs on a background isolate on supported platforms.
/// JPEG's lack of alpha is handled by compositing onto white.
Uint8List _compressStaticRaster(Uint8List bytes) {
  final decoded = img.decodeImage(bytes, frame: 0);
  if (decoded == null) {
    throw const FormatException('Could not decode the selected image or PDF page.');
  }

  for (final maxDimension in [1280, 960, 720, 480]) {
    final longest = decoded.width > decoded.height
        ? decoded.width
        : decoded.height;
    final scaled = longest > maxDimension
        ? (decoded.width >= decoded.height
            ? img.copyResize(decoded, width: maxDimension)
            : img.copyResize(decoded, height: maxDimension))
        : decoded;
    final opaque = img.Image(width: scaled.width, height: scaled.height);
    img.fill(opaque, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(opaque, scaled);
    for (final quality in [82, 70, 58]) {
      final encoded = Uint8List.fromList(img.encodeJpg(opaque, quality: quality));
      if (encoded.lengthInBytes <= maxBoardMediaBytes) return encoded;
    }
  }
  throw const FormatException(
    'Could not compress this image below 600 KB. '
    'Try a smaller or simpler image.',
  );
}
