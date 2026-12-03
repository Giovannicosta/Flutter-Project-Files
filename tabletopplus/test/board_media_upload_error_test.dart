import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:csc322_starter_app/features/tables/data/board_canvas_repository.dart';

void main() {
  test('missing Storage objects produce an actionable upload message', () {
    final message = BoardCanvasRepository.describeUploadError(
      FirebaseException(
        plugin: 'firebase_storage',
        code: 'object-not-found',
      ),
      'tabletopplus.firebasestorage.app',
    );

    expect(message, contains('object-not-found'));
    expect(message, contains('tabletopplus.firebasestorage.app'));
    expect(message, contains('Storage > Files'));
  });

  test('Storage permissions are reported separately from missing files', () {
    final message = BoardCanvasRepository.describeUploadError(
      FirebaseException(
        plugin: 'firebase_storage',
        code: 'unauthorized',
      ),
      'tabletopplus.firebasestorage.app',
    );
    expect(message, contains('storage.rules'));
    expect(message, contains('blocked'));
  });
}
