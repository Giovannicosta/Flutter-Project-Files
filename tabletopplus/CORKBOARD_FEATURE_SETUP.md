# Infinite multimedia corkboard — feature branch

## Implemented in this branch

- Virtual infinite camera supporting negative and very large world coordinates.
- Repeating background dots painted **only in the visible viewport**.
- Existing sticky notes retained, with unbounded positions and live Firestore sync.
- PNG/JPG/GIF stickers uploaded to Firebase Storage (maximum 10 MiB each).
- PDF viewer with page navigation and preview; embeds **only one rendered page image** rather than the original PDF.
- Red-string connections between notes and media. Endpoints follow sticker movement.
- Real-time subscriptions for media and strings, and Firestore/Storage member permissions.

## Not yet included

- **Direct Google Docs browsing/OAuth** and **native Word (.doc/.docx) rendering**. Export a Google Doc or Word document as PDF first, then choose a page. This needs a conversion service or Drive integration before it can be offered securely and reliably.
- Spatial Firestore pagination for boards with tens of thousands of stickers. The UI virtualizes off-screen widgets, but currently still subscribes to all item *metadata*; add a tile/chunk index before using it at huge scale.
- Real-time intermediate cursor/drag movement, conflict-resolution UX, connection editing, resizing and undo history.
- Automated orphan-file cleanup if an owner deletes uploaded media and Storage cleanup fails.

## Setup

From the `tabletopplus` project directory:

1. `flutter pub get` (new dependencies: `file_picker` 10.3.10, `pdfx`).
2. Enable Firebase **Cloud Storage** for the `tabletopplus` project and configure your storage bucket.
3. `firebase deploy --only firestore:rules,storage --project tabletopplus` (or the equivalent two separate deployments). The first cross-service Storage/Firestore rules deployment may ask you to authorize Firebase Rules access to Firestore.
4. `flutter test test/infinite_board_controller_test.dart` and `flutter analyze` before launching. Verify two-account collaboration.
5. For Flutter Web only: run `dart run pdfx:install_web` in the project to install PDF.js. For Windows PDF support also follow `dart run pdfx:install_windows` if your pdfx build needs it.
6. The app uploads selected media; Storage uses authentication/membership checks. Do not change rules to allow all users.

## Important limitations

- Firestore stores sticker metadata only; Firebase Storage contains the bytes. GIFs are shown with Flutter's animated image decoding.
- A user has to be a table member to read the Storage files and to access their database metadata.
- Any generated/previously shared Firebase Storage download token URLs may survive membership removal; this implementation loads bytes with authenticated Storage SDK calls rather than publishing download URLs.
- Storage and Firestore updates are not one atomic transaction. Uploaded binary files are deleted after a failed metadata write when possible.
- Current clients load all sticker metadata, so this is suitable for reasonable shared boards, not arbitrarily large record counts.
- **No Flutter SDK is installed in the editing environment**; runtime compilation and UI tests must be run on a local machine.
