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

/// Saved document links can be opened normally or swiped left to remove.
class TableDocuments extends ConsumerStatefulWidget {
  const TableDocuments({
    super.key,
    required this.tableId,
    required this.uid,
    required this.canManage,
  });

  final String tableId;
  final String uid;
  final bool canManage;

  @override
  ConsumerState<TableDocuments> createState() => _TableDocumentsState();
}

class _TableDocumentsState extends ConsumerState<TableDocuments> {
  String? _openLinkId;

  Future<void> _deleteLink(SavedDocumentLink link) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove Google Doc?'),
        content: Text('Remove "${link.title.isEmpty ? 'Google Doc' : link.title}" from this table\'s documents? Previously pinned board stickers remain until separately removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(tableRepositoryProvider).deleteDocumentLink(
            widget.tableId, link.id,
          );
      if (mounted) setState(() => _openLinkId = null);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not remove document: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ref.watch(tableDocumentsProvider(widget.tableId)).when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(child: Text('Could not load document links.')),
      data: (links) {
        if (links.isEmpty) {
          return const Center(child: Text('Tap + to link a Google Doc.'));
        }
        return ListView.separated(
          padding: const EdgeInsets.all(14),
          itemCount: links.length,
          separatorBuilder: (_, _) => const SizedBox(height: 9),
          itemBuilder: (context, index) {
            final link = links[index];
            final canDelete =
                widget.canManage || link.createdBy == widget.uid;
            final open = canDelete && _openLinkId == link.id;
            var dragDistance = 0.0;
            return ClipRRect(
              key: ValueKey(link.id),
              borderRadius: BorderRadius.circular(14),
              child: Stack(
                children: [
                  if (canDelete)
                    Positioned.fill(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: SizedBox(
                          width: 116,
                          child: ColoredBox(
                            color: const Color(0xFFFCE7DF),
                            child: TextButton.icon(
                              onPressed: open ? () => _deleteLink(link) : null,
                              icon: const Icon(Icons.delete_outline),
                              label: const Text('Remove'),
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFFA33427),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    transform: Matrix4.translationValues(open ? -116 : 0, 0, 0),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragStart: (_) => dragDistance = 0,
                      onHorizontalDragUpdate: (details) =>
                          dragDistance += details.delta.dx,
                      onHorizontalDragEnd: (details) {
                        if (!canDelete) return;
                        if (dragDistance < -28 ||
                            (details.primaryVelocity ?? 0) < -300) {
                          setState(() => _openLinkId = link.id);
                        } else if (dragDistance > 28 ||
                            (details.primaryVelocity ?? 0) > 300) {
                          setState(() => _openLinkId = null);
                        }
                      },
                      child: Material(
                        color: const Color(0xFFFFFDF8),
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFFFFF0BD),
                            child: Icon(Icons.description_outlined,
                                color: Color(0xFF172C49)),
                          ),
                          title: Text(
                            link.title.isEmpty ? 'Google Doc' : link.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            link.url,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.open_in_new),
                          onTap: () => openTableDocument(context, link.url),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

Future<DocumentLink?> pickActiveDocument(
  BuildContext context,
  List<SavedDocumentLink> links,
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
