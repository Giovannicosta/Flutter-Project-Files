import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:csc322_starter_app/db_helpers/db_user_profile.dart';

void main() {
  test('profile PNG is reduced to a small JPEG for Firestore', () {
    final original = img.Image(width: 720, height: 720);
    img.fill(original, color: img.ColorRgb8(204, 180, 120));
    final png = Uint8List.fromList(img.encodePng(original));

    final result = compressProfileAvatarForFirestore(png);

    expect(result.lengthInBytes, lessThanOrEqualTo(128 * 1024));
    expect(result[0], 0xFF);
    expect(result[1], 0xD8);
    final decoded = img.decodeImage(result);
    expect(decoded, isNotNull);
    expect(decoded!.width, lessThanOrEqualTo(384));
    expect(decoded.height, lessThanOrEqualTo(384));
  });

  test('invalid profile photo data is rejected', () {
    expect(
      () => compressProfileAvatarForFirestore(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<FormatException>()),
    );
  });
}
