import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/table_repository.dart';

final _docLink = RegExp(
  r'^https://docs\.google\.com/document/(u/[0-9]+/)?d/[A-Za-z0-9_-]+([/?#][^\s]*)?$',
);

Future<DocumentLink?> showDocumentLinkDialog(BuildContext context) {
  final form = GlobalKey<FormState>();
  var title = '';
  var url = '';
  return showDialog<DocumentLink>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Link a Google Doc'),
      content: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Google Docs share link'),
              keyboardType: TextInputType.url,
              autocorrect: false,
              maxLength: 4096,
              onChanged: (value) => url = value.trim(),
              validator: (_) => _docLink.hasMatch(url)
                  ? null : 'Paste a Google Docs document link.',
            ),
            TextFormField(
              decoration: const InputDecoration(labelText: 'Title (optional)'),
              maxLength: 100,
              onChanged: (value) => title = value.trim(),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(context, (title: title, url: url));
            }
          },
          child: const Text('Add link'),
        ),
      ],
    ),
  );
}

Future<void> openTableDocument(BuildContext context, String url) async {
  try {
    if (_docLink.hasMatch(url) &&
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
      return;
    }
  } catch (_) {
    // Some platforms throw when no browser can open the link.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not open this Google Doc.')),
    );
  }
}

class TableDocuments extends ConsumerWidget {
  const TableDocuments({super.key, required this.tableId});

  final String tableId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(tableDocumentsProvider(tableId)).when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(child: Text('Could not load document links.')),
      data: (links) {
        if (links.isEmpty) {
          return const Center(child: Text('Tap + to link a Google Doc.'));
        }
        return ListView.builder(
          itemCount: links.length,
          itemBuilder: (context, index) {
            final link = links[index];
            return ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text(link.title.isEmpty ? 'Google Doc' : link.title),
              subtitle: Text(link.url, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: const Icon(Icons.open_in_new),
              onTap: () => openTableDocument(context, link.url),
            );
          },
        );
      },
    );
  }
}

Future<DocumentLink?> pickActiveDocument(
  BuildContext context,
  List<DocumentLink> links,
) {
  final form = GlobalKey<FormState>();
  int? selected;
  var customTitle = '';
  return showDialog<DocumentLink>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Pin an Active Doc'),
      content: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<int>(
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Document'),
              items: [
                for (var i = 0; i < links.length; i++)
                  DropdownMenuItem(
                    value: i,
                    child: Text(
                      links[i].title.isEmpty ? links[i].url : links[i].title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => selected = value,
              validator: (value) => value == null ? 'Choose a document.' : null,
            ),
            TextFormField(
              decoration: const InputDecoration(labelText: 'Board title (optional)'),
              maxLength: 80,
              onChanged: (value) => customTitle = value.trim(),
              validator: (_) {
                if (selected == null) return null;
                final title = customTitle.isEmpty ? links[selected!].title : customTitle;
                return title.length > 80 ? 'Enter a shorter board title.' : null;
              },
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (!form.currentState!.validate()) return;
            final link = links[selected!];
            final title = customTitle.isEmpty ? link.title : customTitle;
            Navigator.pop(context, (title: title.isEmpty ? 'Google Doc' : title, url: link.url));
          },
          child: const Text('Pin to board'),
        ),
      ],
    ),
  );
}
