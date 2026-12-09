import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../data/table_repository.dart';
import '../models/table_note_page.dart';

typedef PageDraft = ({String title, String body});

/// A full-screen, distraction-free editor for longer campaign notes.
Future<PageDraft?> showTablePageEditor(
  BuildContext context, {
  TableNotePage? initial,
}) =>
    Navigator.of(context).push<PageDraft>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _PageEditor(initial: initial),
      ),
    );

class _PageEditor extends StatefulWidget {
  const _PageEditor({this.initial});
  final TableNotePage? initial;

  @override
  State<_PageEditor> createState() => _PageEditorState();
}

class _PageEditorState extends State<_PageEditor> {
  late final TextEditingController _title;
  late final TextEditingController _body;
  String? _validation;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.initial?.title ?? '');
    _body = TextEditingController(text: widget.initial?.body ?? '');
    _body.addListener(_updateCharacterCount);
  }

  void _updateCharacterCount() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _title.dispose();
    _body.removeListener(_updateCharacterCount);
    _body.dispose();
    super.dispose();
  }

  void _save() {
    final title = _title.text.trim();
    final body = _body.text;
    if (title.isEmpty || title.length > 120 || body.length > 30000) {
      setState(() {
        _validation = 'Use a title of up to 120 characters and up to 30,000 characters of writing.';
      });
      return;
    }
    Navigator.pop(context, (title: title, body: body));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFFFFAED),
        appBar: AppBar(
          backgroundColor: const Color(0xFF172C49),
          foregroundColor: Colors.white,
          title: Text(widget.initial == null ? 'New writing page' : 'Edit writing page'),
          actions: [
            TextButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.check),
              label: const Text('Save page'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFFFF0BD),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(17, 23, 17, 17),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _title,
                        textCapitalization: TextCapitalization.sentences,
                        maxLength: 120,
                        style: const TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF172C49),
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Title this page',
                          border: InputBorder.none,
                          counterText: '',
                        ),
                      ),
                      const Divider(color: Color(0xFFE8D9B8)),
                      if (_validation != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            _validation!,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ),
                      Expanded(
                        child: TextField(
                          controller: _body,
                          keyboardType: TextInputType.multiline,
                          textCapitalization: TextCapitalization.sentences,
                          expands: true,
                          maxLines: null,
                          minLines: null,
                          textAlignVertical: TextAlignVertical.top,
                          style: const TextStyle(
                            fontSize: 16,
                            height: 1.65,
                            color: Color(0xFF302B27),
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Write your ideas, session notes, lore, or character stories here…',
                            border: InputBorder.none,
                            filled: false,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${_body.text.length} / 30000 characters',
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: Color(0xFF736651),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class TableNotePages extends ConsumerWidget {
  const TableNotePages({
    super.key,
    required this.tableId,
    required this.uid,
    required this.onNewPage,
    required this.onEditPage,
    required this.onDeletePage,
  });

  final String tableId;
  final String uid;
  final VoidCallback onNewPage;
  final ValueChanged<TableNotePage> onEditPage;
  final ValueChanged<TableNotePage> onDeletePage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pages = ref.watch(tablePagesProvider(tableId));
    return pages.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('Could not load pages: $error')),
      data: (items) {
        final mine = items.where((page) => page.createdBy == uid).toList();
        return ColoredBox(
          color: const Color(0xFFFFFAED),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                child: Row(
                  children: [
                    const Icon(Icons.menu_book_rounded,
                        color: Color(0xFF78543B)),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        'Writing pages · ${mine.length}',
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF172C49),
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: onNewPage,
                      icon: const Icon(Icons.add),
                      label: const Text('New page'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF172C49),
                        foregroundColor: const Color(0xFFFFF0BD),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: mine.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.auto_stories_outlined,
                                  size: 62, color: Color(0xFF78543B)),
                              const SizedBox(height: 14),
                              const Text(
                                'Start a new page',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF172C49),
                                ),
                              ),
                              const SizedBox(height: 7),
                              const Text(
                                'Write longer notes, campaign lore and full session logs.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: onNewPage,
                                icon: const Icon(Icons.edit_note),
                                label: const Text('Write a page'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : GridView.builder(
                        key: const PageStorageKey('writing-pages'),
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 26),
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 390,
                          mainAxisExtent: 230,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                        ),
                        itemCount: mine.length,
                        itemBuilder: (context, index) {
                          final page = mine[index];
                          final date = page.updatedAt ?? page.createdAt;
                          return Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            child: InkWell(
                              onTap: () => onEditPage(page),
                              borderRadius: BorderRadius.circular(18),
                              child: Container(
                                padding: const EdgeInsets.all(17),
                                decoration: BoxDecoration(
                                  border: Border.all(
                                      color: const Color(0xFFE8D9B8)),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(Icons.article_outlined,
                                            color: Color(0xFF78543B)),
                                        const SizedBox(width: 8),
                                        const Expanded(
                                          child: Text(
                                            'WRITING PAGE',
                                            style: TextStyle(
                                              color: Color(0xFF78543B),
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.8,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Delete writing page',
                                          onPressed: () => onDeletePage(page),
                                          icon: const Icon(Icons.delete_outline,
                                              color: Color(0xFF9A443D)),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      page.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Color(0xFF172C49),
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 9),
                                    Expanded(
                                      child: Text(
                                        page.body.isEmpty ? 'Blank page' : page.body,
                                        maxLines: 4,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          height: 1.45,
                                          color: Color(0xFF736651),
                                        ),
                                      ),
                                    ),
                                    const Divider(color: Color(0xFFE8D9B8)),
                                    Text(
                                      date == null ? 'Just created' :
                                          'Edited ${DateFormat('MMM d, y').format(date)}',
                                      style: const TextStyle(
                                        color: Color(0xFF736651),
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
