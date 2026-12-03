# TableTopPlus — Firestore-only multimedia corkboard

## Storage design (no Firebase Cloud Storage or Blaze plan needed)

- **Sticker metadata** is streamed from `tables/{tableId}/media/{id}`.
- **Small image/GIF bytes** are saved separately as Firestore `Blob` fields under `tables/{tableId}/mediaBlobs/{id}`.
- A Firestore **write batch** creates metadata + bytes together. Both are deleted together.
- Only on-screen stickers request binary documents. The infinite board continues to virtualize rendering.
- The same membership, owner, and moderator checks govern reading and editing images.
- Existing sticky notes, links/strings, document-page stickers and their positions are unchanged.

### Limits

- Images and rendered PDF pages: up to **600 KiB after compression**.
- Original image / PDF-page render inputs: up to 16 MiB for processing.
- Static PNG/JPEG files under the limit remain unchanged; larger ones are resized and JPEG-compressed using the pure-Dart `image` package.
- Animated GIFs are preserved if **600 KiB or smaller**. Larger GIFs are rejected with a clear message (no silent animation loss).
- The current document page picker supports **PDF files**. Export Word or Google Docs to PDF first.

Firestore has a **1 MiB per-document hard limit**. The 600 KiB sticker cap leaves room for Firestore overhead. Firestore's free Spark tier has usage quotas (including 1 GiB total storage, 50k reads/day, and 20k writes/day). This is suitable for small boards, not an unlimited free image host.

## Apply the change

From the `tabletopplus` directory:

```powershell
git pull origin master
flutter pub get
flutter analyze
flutter test
firebase deploy --only firestore:rules --project tabletopplus
flutter run
```

**Do not** deploy Firebase Storage rules, enable Firebase Storage, or add billing to use the new media system.

Deploy the accompanying `firestore.rules` before adding images; old rules deny new Firestore media documents. This feature branch also incorporates the corrected shared/personal achievement and red-string rules previously proposed in PR #8; deploy this combined file instead of the broken legacy `master` rules.

## Legacy media

Older media records with a `storagePath` refer to Firebase Cloud Storage. Their binary data is **not migrated automatically**, and the new client will ask you to re-add those images. Metadata remains in Firestore until deleted; existing sticky notes and strings are retained. If no images ever uploaded successfully to Storage, no conversion is necessary.

## Notes for developers

- The client subscribes to all media **metadata** but fetches blob documents individually for visible stickers. Huge boards would benefit from spatial pagination.
- Every image read counts toward the Firestore free quota; even with the 600 KiB limit, many collaborators can consume reads/bandwidth.
- The `mediaBlobs.bytes` field does not need querying. For production use, consider a single-field indexing exemption to reduce index overhead.
- The `firebase_options.dart` generated Storage bucket string may remain; the new corkboard code does not use it.
- No Flutter SDK was available in the editing environment, so the new client and security rules must be compiled and tested locally before relying on them.
