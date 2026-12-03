import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:csc322_starter_app/features/tables/models/board_note.dart';
import 'package:csc322_starter_app/features/tables/models/table_model.dart';
import 'package:csc322_starter_app/features/tables/widgets/infinite_corkboard_canvas.dart';

void main() {
  Widget buildCanvas({required String userId}) {
    final camera = InfiniteBoardController();
    final note = BoardNote(
      id: 'testnote',
      title: 'Case file',
      body: 'A clue on the corkboard',
      colorValue: noteColorValues.first,
      x: 80,
      y: 110,
      createdBy: 'owner',
    );
    final table = TableModel(
      id: 'table',
      name: 'Demo',
      ownerId: 'owner',
      memberIds: const ['owner', 'reader'],
    );
    return MaterialApp(
      home: Scaffold(
        body: InfiniteCorkboardCanvas(
          controller: camera,
          table: table,
          uid: userId,
          notes: [note],
          media: const [],
          strings: const [],
          onMoveNote: (_, __) async {},
          onEditNote: (_) {},
          onDeleteNote: (_) {},
          onMoveMedia: (_, __) async {},
          onDeleteMedia: (_) async {},
          onAddString: (_, __) async {},
          onDeleteString: (_) async {},
        ),
      ),
    );
  }

  testWidgets('tapping a sticky selects it and empty canvas deselects it',
      (tester) async {
    await tester.pumpWidget(buildCanvas(userId: 'owner'));

    expect(find.byTooltip('Edit note'), findsNothing);
    await tester.tap(find.text('Case file'));
    await tester.pump();

    expect(find.byKey(const ValueKey('selected-sticker-actions')), findsOneWidget);
    expect(find.byTooltip('Edit note'), findsOneWidget);
    expect(find.byTooltip('Delete sticker'), findsOneWidget);
    expect(find.byTooltip('Connect with string'), findsOneWidget);

    await tester.tapAt(const Offset(720, 450));
    await tester.pump();

    expect(find.byKey(const ValueKey('selected-sticker-actions')), findsNothing);
  });

  testWidgets('regular members do not get an edit or delete action',
      (tester) async {
    await tester.pumpWidget(buildCanvas(userId: 'reader'));
    await tester.tap(find.text('Case file'));
    await tester.pump();

    expect(find.byTooltip('Connect with string'), findsOneWidget);
    expect(find.byTooltip('Edit note'), findsNothing);
    expect(find.byTooltip('Delete sticker'), findsNothing);
  });
}
