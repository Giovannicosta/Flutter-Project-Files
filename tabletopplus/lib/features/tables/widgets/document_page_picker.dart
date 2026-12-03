import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';

typedef SelectedDocumentPage = ({
  Uint8List imageBytes,
  String filename,
  int pageNumber,
});

/// Choose one PDF page; only the rendered image is uploaded to the board.
/// This deliberately does not copy the original PDF into public media storage.
class DocumentPagePicker {
  static Future<SelectedDocumentPage?> pickPdfPage(BuildContext context) async {
    final selection = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      withData: true,
    );
    if (selection == null || selection.files.isEmpty || !context.mounted) {
      return null;
    }
    final file = selection.files.first;
    if (file.size > 20 * 1024 * 1024) {
      throw StateError('PDF imports are limited to 20 MB.');
    }
    final bytes = file.bytes;
    if (bytes == null) throw StateError('Could not read the PDF file.');

    final document = await PdfDocument.openData(bytes);
    try {
      if (!context.mounted) return null;
      final futures = <int, Future<Uint8List>>{};

      Future<Uint8List> render(int number) =>
          futures.putIfAbsent(number, () async {
            final page = await document.getPage(number);
            try {
              // Limit image resolution to keep storage and memory reasonable.
              final ratio = page.height / page.width;
              final result = await page.render(
                width: 950.0,
                height: 950 * ratio,
                format: PdfPageImageFormat.png,
              );
              if (result == null) throw StateError('Unable to render PDF page.');
              return result.bytes;
            } finally {
              await page.close();
            }
          });

      var selected = 1;
      final pageNumber = await showDialog<int>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setModalState) => AlertDialog(
            title: const Text('Select a PDF page'),
            content: SizedBox(
              width: 410,
              height: 490,
              child: Column(
                children: [
                  Text('Page $selected of ${document.pagesCount}'),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'Previous page',
                        onPressed: selected > 1
                            ? () => setModalState(() => selected--)
                            : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      IconButton(
                        tooltip: 'Next page',
                        onPressed: selected < document.pagesCount
                            ? () => setModalState(() => selected++)
                            : null,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: FutureBuilder<Uint8List>(
                      future: render(selected),
                      builder: (context, image) {
                        if (image.hasError) {
                          return Center(child: Text('Cannot preview this page: ${image.error}'));
                        }
                        if (!image.hasData) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        return InteractiveViewer(
                          child: Image.memory(image.data!, fit: BoxFit.contain),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, selected),
                child: const Text('Add this page'),
              ),
            ],
          ),
        ),
      );
      if (pageNumber == null) return null;
      final rendered = await render(pageNumber);
      return (
        imageBytes: rendered,
        filename: file.name,
        pageNumber: pageNumber,
      );
    } finally {
      await document.close();
    }
  }
}
