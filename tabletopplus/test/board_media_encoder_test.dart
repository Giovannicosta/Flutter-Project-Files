import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:csc322_starter_app/features/tables/data/board_media_encoder.dart';
import 'package:csc322_starter_app/features/tables/models/board_canvas_item.dart';

void main() {
  test('small PNGs remain PNGs and fit the Firestore blob limit', () async {
    final picture = img.Image(width: 32, height: 32);
    img.fill(picture, color: img.ColorRgb8(255, 200, 80));
    final bytes = Uint8List.fromList(img.encodePng(picture));

    final media = await BoardMediaEncoder.prepare(
      bytes: bytes,
      kind: BoardMediaKind.image,
      filename: 'sample.png',
    );

    expect(media.mimeType, 'image/png');
    expect(media.bytes, orderedEquals(bytes));
    expect(media.bytes.lengthInBytes, lessThanOrEqualTo(maxBoardMediaBytes));
  });

  test('PDF page previews are converted into small JPEGs', () async {
    final page = img.Image(width: 850, height: 1300);
    img.fill(page, color: img.ColorRgb8(255, 255, 255));
    final bytes = Uint8List.fromList(img.encodePng(page));

    final media = await BoardMediaEncoder.prepare(
      bytes: bytes,
      kind: BoardMediaKind.documentPage,
      filename: 'guide.pdf',
    );

    expect(media.mimeType, 'image/jpeg');
    expect(media.bytes.lengthInBytes, lessThanOrEqualTo(maxBoardMediaBytes));
    expect(media.bytes[0], 0xFF);
    expect(media.bytes[1], 0xD8);
  });

  test('small GIFs keep their original animation data', () async {
    // A known 1x1 valid GIF.
    final gif = Uint8List.fromList([
      71, 73, 70, 56, 57, 97, 1, 0, 1, 0, 128, 0, 0,
      255, 255, 255, 0, 0, 0, 33, 249, 4, 1, 0, 0, 0, 0,
      44, 0, 0, 0, 0, 1, 0, 1, 0, 0, 2, 2, 68, 1, 0, 59,
    ]);
    final media = await BoardMediaEncoder.prepare(
      bytes: gif, kind: BoardMediaKind.gif, filename: 'spark.gif',
    );
    expect(media.mimeType, 'image/gif');
    expect(media.bytes, orderedEquals(gif));
  });

  test('large GIFs are rejected rather than stripping animation', () async {
    final large = Uint8List(maxBoardMediaBytes + 1);
    large.setRange(0, 6, 'GIF89a'.codeUnits);
    expect(
      () => BoardMediaEncoder.prepare(
        bytes: large, kind: BoardMediaKind.gif, filename: 'huge.gif',
      ),
      throwsA(isA<FormatException>()),
    );
  });
}
