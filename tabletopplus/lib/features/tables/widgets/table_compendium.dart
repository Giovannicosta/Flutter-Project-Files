import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/compendium_repository.dart';
import '../data/open5e_client.dart';
import '../data/table_repository.dart';
import '../models/compendium_entry.dart';
import 'table_documents.dart';

typedef PinCompendiumReference = Future<void> Function({
  required String title,
  required String body,
  String? documentUrl,
});

class _CompendiumColors {
  static const navy = Color(0xFF172C49);
  static const brown = Color(0xFF78543B);
  static const yellow = Color(0xFFFFF0BD);
  static const paper = Color(0xFFFFFAED);
  static const border = Color(0xFFE8D9B8);
}

/// Replaces the old Documents tab. One tab for public Open5e searches,
/// one for DM-owned content and one for DM-controlled Google Docs.
class TableCompendium extends ConsumerStatefulWidget {
  const TableCompendium({
    super.key,
    required this.tableId,
    required this.isOwner,
    required this.onPinReference,
  });

  final String tableId;
  final bool isOwner;
  final PinCompendiumReference onPinReference;

  @override
  ConsumerState<TableCompendium> createState() => TableCompendiumState();
}

class TableCompendiumState extends ConsumerState<TableCompendium>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final TextEditingController _search = TextEditingController();
  CompendiumKind _openKind = CompendiumKind.creature;
  CompendiumKind? _dmFilter;
  List<Open5eEntry> _results = const [];
  String? _searchError;
  bool _searching = false;
  int _searchSerial = 0;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchOpen5e();
    });
  }

  @override
  void dispose() {
    _searchSerial++;
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  void _error(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Compendium: $error')),
    );
  }

  Future<void> _searchOpen5e() async {
    if (!mounted) return;
    final serial = ++_searchSerial;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final items = await ref.read(open5eClientProvider).search(
            _openKind,
            query: _search.text,
          );
      if (!mounted || serial != _searchSerial) return;
      setState(() => _results = items);
    } catch (error) {
      if (!mounted || serial != _searchSerial) return;
      setState(() {
        _results = const [];
        _searchError = error.toString();
      });
    } finally {
      if (mounted && serial == _searchSerial) {
        setState(() => _searching = false);
      }
    }
  }

  String _shortBody(String text) {
    if (text.length <= 1900) return text;
    return '${text.substring(0, 1897)}...';
  }

  Future<void> _pinOpen5e(Open5eEntry entry) async {
    try {
      await widget.onPinReference(
        title: entry.title,
        body: entry.pinBody,
      );
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _pinCustom(CompendiumEntry entry) async {
    if (!entry.isPublished) {
      _error('Publish this entry before pinning it to a shared board.');
      return;
    }
    final text = [
      if (entry.summary.isNotEmpty) entry.summary,
      if (entry.details.isNotEmpty) entry.details,
      'Source: Table Compendium / DM homebrew',
    ].join('\n\n');
    try {
      await widget.onPinReference(
        title: entry.title,
        body: _shortBody(text),
      );
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _pinDocument(SavedDocumentLink document) async {
    if (!document.visibleToPlayers) {
      _error('Publish the document before pinning it to the shared board.');
      return;
    }
    try {
      await widget.onPinReference(
        title: document.title.isEmpty ? 'Google Doc' : document.title,
        body: 'Shared document from the DM Compendium',
        documentUrl: document.url,
      );
    } catch (error) {
      _error(error);
    }
  }

  Future<void> openCreateMenu() async {
    if (!widget.isOwner) return;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Create for your table',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('Only the DM can create and publish shared content.'),
            ),
            for (final kind in CompendiumKind.values)
              ListTile(
                leading: Icon(_kindIcon(kind)),
                title: Text('New ${kind.label.toLowerCase()}'),
                onTap: () => Navigator.pop(sheetContext, kind.name),
              ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Link a Google Doc'),
              onTap: () => Navigator.pop(sheetContext, 'document'),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'document') {
      _tabs.animateTo(2);
      await _createDocument();
      return;
    }
    final kind = CompendiumKind.fromString(action);
    _tabs.animateTo(1);
    await _editCustom(kind: kind);
  }

  Future<void> _editCustom({
    CompendiumKind kind = CompendiumKind.creature,
    CompendiumEntry? initial,
  }) async {
    if (!widget.isOwner) return;
    final draft = await showDialog<_CustomEntryDraft>(
      context: context,
      builder: (_) => _CustomEntryDialog(
        initial: initial,
        kind: initial?.kind ?? kind,
      ),
    );
    if (draft == null || !mounted) return;
    try {
      final repository = ref.read(compendiumRepositoryProvider);
      if (initial == null) {
        await repository.createEntry(
          tableId: widget.tableId,
          kind: draft.kind,
          title: draft.title,
          summary: draft.summary,
          details: draft.details,
          visibleToPlayers: draft.published,
        );
      } else {
        await repository.updateEntry(
          tableId: widget.tableId,
          entryId: initial.id,
          kind: draft.kind,
          title: draft.title,
          summary: draft.summary,
          details: draft.details,
          visibleToPlayers: draft.published,
        );
      }
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _publishCustom(CompendiumEntry entry) async {
    try {
      await ref.read(compendiumRepositoryProvider).setVisibility(
            widget.tableId,
            entry.id,
            visibleToPlayers: !entry.isPublished,
          );
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _removeCustom(CompendiumEntry entry) async {
    if (!widget.isOwner) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete homebrew entry?'),
        content: Text('"${entry.title}" will be removed from the Compendium. Existing pinned notes are unchanged.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(compendiumRepositoryProvider).removeEntry(
            widget.tableId,
            entry.id,
          );
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _createDocument() async {
    if (!widget.isOwner) return;
    final document = await showDocumentLinkDialog(context);
    if (document == null || !mounted) return;
    try {
      await ref.read(tableRepositoryProvider).addDocumentLink(
            widget.tableId,
            document,
            visibleToPlayers: false,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Doc added privately. Publish it when ready.')),
        );
      }
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _publishDocument(SavedDocumentLink link) async {
    try {
      await ref.read(tableRepositoryProvider).setDocumentVisibility(
            widget.tableId,
            link.id,
            visibleToPlayers: !link.visibleToPlayers,
          );
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _removeDocument(SavedDocumentLink link) async {
    if (!widget.isOwner) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove Google Doc?'),
        content: Text('Remove "${link.title.isEmpty ? 'Google Doc' : link.title}" from the Compendium? Existing pinned stickers will remain.'),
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
    if (ok != true || !mounted) return;
    try {
      await ref.read(tableRepositoryProvider).deleteDocumentLink(
            widget.tableId,
            link.id,
          );
    } catch (error) {
      _error(error);
    }
  }

  /// Detailed reference reading lives in a tall draggable sheet. Drag up
  /// to nearly full screen or down to dismiss, without shrinking the list.
  void _showDetails({
    required String title,
    required String subtitle,
    required String details,
    required String source,
    required bool canPin,
    required VoidCallback onPin,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: _CompendiumColors.paper,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.84,
        minChildSize: 0.45,
        maxChildSize: 0.96,
        builder: (sheetContext, scrollController) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(24, 3, 24, 20),
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: _CompendiumColors.navy,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            color: _CompendiumColors.brown,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      const Divider(color: _CompendiumColors.border),
                      const SizedBox(height: 12),
                      SelectableText(
                        details.isEmpty
                            ? 'No additional description available.'
                            : details,
                        style: const TextStyle(
                          color: _CompendiumColors.navy,
                          height: 1.65,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 25),
                      Text(
                        'Source: $source',
                        style: const TextStyle(
                          fontSize: 12,
                          color: _CompendiumColors.brown,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  decoration: const BoxDecoration(
                    color: _CompendiumColors.paper,
                    border: Border(
                      top: BorderSide(color: _CompendiumColors.border),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(17, 10, 17, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        child: const Text('Close'),
                      ),
                      if (canPin) ...[
                        const SizedBox(width: 9),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: _CompendiumColors.navy,
                            foregroundColor: _CompendiumColors.yellow,
                          ),
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            onPin();
                          },
                          icon: const Icon(Icons.push_pin_outlined),
                          label: const Text('Pin to board'),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _CompendiumColors.paper,
      child: Column(
        children: [
          // The table app bar already says "Compendium"; use the freed space
          // for the library tabs. DM controls remain available on the right.
          Row(
            children: [
              Expanded(
                child: TabBar(
                  controller: _tabs,
                  labelColor: _CompendiumColors.navy,
                  indicatorColor: _CompendiumColors.brown,
                  unselectedLabelColor: _CompendiumColors.brown,
                  tabs: const [
                    Tab(text: 'Open5e'),
                    Tab(text: 'DM Library'),
                    Tab(text: 'Documents'),
                  ],
                ),
              ),
              if (widget.isOwner)
                Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: IconButton.filledTonal(
                    tooltip: 'Add DM entry or Google Doc',
                    onPressed: openCreateMenu,
                    icon: const Icon(Icons.add),
                  ),
                ),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _buildOpen5e(),
                _buildDmLibrary(),
                _buildDocuments(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The search field, categories, and source note scroll away together with
  /// the results. After a swipe, almost the whole tab is available to read.
  Widget _buildOpen5e() {
    return CustomScrollView(
      key: const PageStorageKey('compendium-open5e-scroll'),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 3),
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _searchOpen5e(),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Search ${_openKind.endpoint}...',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: _CompendiumColors.border,
                      ),
                    ),
                    suffixIcon: IconButton(
                      tooltip: 'Search Open5e',
                      onPressed: _searchOpen5e,
                      icon: const Icon(Icons.arrow_forward),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 5, 12, 5),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SegmentedButton<CompendiumKind>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: const [
                      ButtonSegment(
                        value: CompendiumKind.creature,
                        label: Text('Creatures'),
                        icon: Icon(Icons.pets_outlined),
                      ),
                      ButtonSegment(
                        value: CompendiumKind.spell,
                        label: Text('Spells'),
                        icon: Icon(Icons.auto_fix_high_outlined),
                      ),
                      ButtonSegment(
                        value: CompendiumKind.item,
                        label: Text('Items'),
                        icon: Icon(Icons.inventory_2_outlined),
                      ),
                    ],
                    selected: {_openKind},
                    onSelectionChanged: (next) {
                      setState(() => _openKind = next.first);
                      _searchOpen5e();
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!_searching && _searchError == null && _results.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 3, 16, 7),
              child: Row(
                children: [
                  const Icon(
                    Icons.auto_stories_outlined,
                    size: 15,
                    color: _CompendiumColors.brown,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${_results.length} references · Powered by Open5e',
                    style: const TextStyle(
                      fontSize: 11,
                      color: _CompendiumColors.brown,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (_searching)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_searchError != null)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _MessagePane(
              icon: Icons.wifi_off_outlined,
              title: 'Could not load Open5e',
              body: _searchError!,
              actionLabel: 'Retry',
              onPressed: _searchOpen5e,
            ),
          )
        else if (_results.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: _MessagePane(
              icon: Icons.search_off_outlined,
              title: 'No matches',
              body: 'Try another search or a different category.',
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 22),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final entry = _results[index];
                  return Card(
                    color: Colors.white,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                      leading: CircleAvatar(
                        backgroundColor: _CompendiumColors.yellow,
                        child: Icon(
                          _kindIcon(entry.kind),
                          color: _CompendiumColors.navy,
                        ),
                      ),
                      title: Text(
                        entry.title,
                        style: const TextStyle(
                          color: _CompendiumColors.navy,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      subtitle: Text(
                        [
                          if (entry.summary.isNotEmpty) entry.summary,
                          if (entry.details.isNotEmpty) entry.details,
                        ].join('\n'),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(height: 1.4),
                      ),
                      isThreeLine: true,
                      trailing: IconButton(
                        tooltip: 'Pin to corkboard',
                        icon: const Icon(Icons.push_pin_outlined),
                        onPressed: () => _pinOpen5e(entry),
                      ),
                      onTap: () => _showDetails(
                        title: entry.title,
                        subtitle: entry.summary,
                        details: entry.details,
                        source: 'Open5e / ${entry.source}',
                        canPin: true,
                        onPin: () => _pinOpen5e(entry),
                      ),
                    ),
                  );
                },
                childCount: _results.length,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDmLibrary() {
    final entriesAsync = ref.watch(customCompendiumProvider((
      tableId: widget.tableId,
      isOwner: widget.isOwner,
    )));
    return entriesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _MessagePane(
        icon: Icons.error_outline,
        title: 'Unable to load DM library',
        body: error.toString(),
      ),
      data: (entries) {
        final filtered = _dmFilter == null
            ? entries
            : entries.where((entry) => entry.kind == _dmFilter).toList();
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 5),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Homebrew & DM references',
                      style: TextStyle(
                        color: _CompendiumColors.navy,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  if (widget.isOwner)
                    TextButton.icon(
                      onPressed: () => _editCustom(),
                      icon: const Icon(Icons.add),
                      label: const Text('New'),
                    ),
                ],
              ),
            ),
            if (widget.isOwner)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 3),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Publishing lets players browse and pin. Pins are shared copies and remain on the board if you unpublish later.',
                    style: TextStyle(fontSize: 11, color: _CompendiumColors.brown),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip('All', _dmFilter == null,
                        () => setState(() => _dmFilter = null)),
                    for (final kind in CompendiumKind.values)
                      _filterChip(
                        '${kind.label}s',
                        _dmFilter == kind,
                        () => setState(() => _dmFilter = kind),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? _MessagePane(
                      icon: Icons.auto_stories_outlined,
                      title: widget.isOwner
                          ? 'Create your first homebrew entry'
                          : 'Nothing published yet',
                      body: widget.isOwner
                          ? 'Add creatures, spells, and items, then publish them for your players.'
                          : 'Your DM has not published any homebrew content yet. Try Open5e instead.',
                      actionLabel: widget.isOwner ? 'Add entry' : null,
                      onPressed: widget.isOwner ? () => _editCustom() : null,
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 20),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final entry = filtered[index];
                        return Card(
                          color: Colors.white,
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: _CompendiumColors.yellow,
                              child: Icon(_kindIcon(entry.kind),
                                  color: _CompendiumColors.navy),
                            ),
                            title: Text(entry.title,
                                style: const TextStyle(fontWeight: FontWeight.w800)),
                            subtitle: Text(
                              '${entry.kind.label} · ${entry.isPublished ? 'Visible to players' : 'DM only'}'
                              '${entry.summary.isEmpty ? '' : '\n${entry.summary}'}',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                            isThreeLine: true,
                            trailing: widget.isOwner
                                ? PopupMenuButton<String>(
                                    tooltip: 'Entry actions',
                                    onSelected: (action) {
                                      switch (action) {
                                        case 'pin':
                                          _pinCustom(entry);
                                        case 'edit':
                                          _editCustom(initial: entry);
                                        case 'publish':
                                          _publishCustom(entry);
                                        case 'delete':
                                          _removeCustom(entry);
                                      }
                                    },
                                    itemBuilder: (_) => [
                                      if (entry.isPublished)
                                        const PopupMenuItem(
                                          value: 'pin',
                                          child: Text('Pin to board'),
                                        ),
                                      const PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Edit'),
                                      ),
                                      PopupMenuItem(
                                        value: 'publish',
                                        child: Text(entry.isPublished
                                            ? 'Make DM-only' : 'Publish to players'),
                                      ),
                                      const PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Delete'),
                                      ),
                                    ],
                                  )
                                : IconButton(
                                    tooltip: 'Pin to board',
                                    icon: const Icon(Icons.push_pin_outlined),
                                    onPressed: () => _pinCustom(entry),
                                  ),
                            onTap: () => _showDetails(
                              title: entry.title,
                              subtitle: entry.summary,
                              details: entry.details,
                              source: 'DM homebrew • ${entry.kind.label}',
                              canPin: entry.isPublished,
                              onPin: () => _pinCustom(entry),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDocuments() {
    final docsAsync = ref.watch(compendiumDocumentsProvider((
      tableId: widget.tableId,
      isOwner: widget.isOwner,
    )));
    return docsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _MessagePane(
        icon: Icons.error_outline,
        title: 'Unable to load DM documents',
        body: error.toString(),
      ),
      data: (documents) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'DM documents',
                    style: TextStyle(
                      color: _CompendiumColors.navy,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
                if (widget.isOwner)
                  TextButton.icon(
                    onPressed: _createDocument,
                    icon: const Icon(Icons.add_link),
                    label: const Text('Add Doc'),
                  ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 9),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Publishing reveals the link to players; Google Docs access is separate. Pinned copies remain if a document is unpublished.',
                style: TextStyle(fontSize: 11, color: _CompendiumColors.brown),
              ),
            ),
          ),
          Expanded(
            child: documents.isEmpty
                ? _MessagePane(
                    icon: Icons.description_outlined,
                    title: widget.isOwner
                        ? 'No Google Docs linked'
                        : 'No published documents',
                    body: widget.isOwner
                        ? 'Add Google Docs and choose which ones players can see.'
                        : 'Your DM has not published any documents yet.',
                    actionLabel: widget.isOwner ? 'Add Google Doc' : null,
                    onPressed: widget.isOwner ? _createDocument : null,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                    itemCount: documents.length,
                    itemBuilder: (context, index) {
                      final doc = documents[index];
                      final card = Card(
                        color: Colors.white,
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: _CompendiumColors.yellow,
                            child: Icon(Icons.description_outlined,
                                color: _CompendiumColors.navy),
                          ),
                          title: Text(
                            doc.title.isEmpty ? 'Google Doc' : doc.title,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${doc.visibleToPlayers ? 'Visible to players' : 'DM only'}'
                            '\n${doc.url}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          isThreeLine: true,
                          onTap: () => openTableDocument(context, doc.url),
                          trailing: widget.isOwner
                              ? PopupMenuButton<String>(
                                  tooltip: 'Document actions',
                                  onSelected: (value) {
                                    switch (value) {
                                      case 'open':
                                        openTableDocument(context, doc.url);
                                      case 'pin':
                                        _pinDocument(doc);
                                      case 'visibility':
                                        _publishDocument(doc);
                                      case 'delete':
                                        _removeDocument(doc);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(
                                      value: 'open',
                                      child: Text('Open Google Doc'),
                                    ),
                                    if (doc.visibleToPlayers)
                                      const PopupMenuItem(
                                        value: 'pin',
                                        child: Text('Pin to board'),
                                      ),
                                    PopupMenuItem(
                                      value: 'visibility',
                                      child: Text(doc.visibleToPlayers
                                          ? 'Make DM-only'
                                          : 'Publish to players'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Remove'),
                                    ),
                                  ],
                                )
                              : IconButton(
                                  tooltip: 'Pin document to board',
                                  icon: const Icon(Icons.push_pin_outlined),
                                  onPressed: () => _pinDocument(doc),
                                ),
                        ),
                      );
                      if (!widget.isOwner) return card;
                      return Dismissible(
                        key: ValueKey('compendium-document-${doc.id}'),
                        direction: DismissDirection.endToStart,
                        confirmDismiss: (_) async {
                          await _removeDocument(doc);
                          // Firestore stream removes the item; don't dismiss
                          // before the write succeeds or after cancellation.
                          return false;
                        },
                        background: Container(
                          margin: const EdgeInsets.symmetric(vertical: 5),
                          padding: const EdgeInsets.only(right: 24),
                          alignment: Alignment.centerRight,
                          color: const Color(0xFFB74A3C),
                          child: const Icon(
                            Icons.delete_outline,
                            color: Colors.white,
                          ),
                        ),
                        child: card,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, bool selected, VoidCallback onPressed) =>
      Padding(
        padding: const EdgeInsets.only(right: 7),
        child: ChoiceChip(
          label: Text(label),
          selected: selected,
          onSelected: (_) => onPressed(),
        ),
      );
}

IconData _kindIcon(CompendiumKind kind) => switch (kind) {
  CompendiumKind.creature => Icons.pets_outlined,
  CompendiumKind.spell => Icons.auto_fix_high_outlined,
  CompendiumKind.item => Icons.inventory_2_outlined,
};

class _MessagePane extends StatelessWidget {
  const _MessagePane({
    required this.icon,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onPressed,
  });

  final IconData icon;
  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: _CompendiumColors.brown, size: 45),
          const SizedBox(height: 13),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: _CompendiumColors.navy,
            ),
          ),
          const SizedBox(height: 7),
          Text(body, textAlign: TextAlign.center),
          if (actionLabel != null && onPressed != null) ...[
            const SizedBox(height: 15),
            FilledButton(
              onPressed: onPressed,
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    ),
  );
}

typedef _CustomEntryDraft = ({
  CompendiumKind kind,
  String title,
  String summary,
  String details,
  bool published,
});

class _CustomEntryDialog extends StatefulWidget {
  const _CustomEntryDialog({required this.kind, this.initial});
  final CompendiumKind kind;
  final CompendiumEntry? initial;

  @override
  State<_CustomEntryDialog> createState() => _CustomEntryDialogState();
}

class _CustomEntryDialogState extends State<_CustomEntryDialog> {
  final _form = GlobalKey<FormState>();
  late CompendiumKind _kind;
  late final TextEditingController _title;
  late final TextEditingController _summary;
  late final TextEditingController _details;
  late bool _published;

  @override
  void initState() {
    super.initState();
    _kind = widget.initial?.kind ?? widget.kind;
    _title = TextEditingController(text: widget.initial?.title ?? '');
    _summary = TextEditingController(text: widget.initial?.summary ?? '');
    _details = TextEditingController(text: widget.initial?.details ?? '');
    _published = widget.initial?.isPublished ?? false;
  }

  @override
  void dispose() {
    _title.dispose();
    _summary.dispose();
    _details.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, (
      kind: _kind,
      title: _title.text.trim(),
      summary: _summary.text.trim(),
      details: _details.text.trim(),
      published: _published,
    ));
  }

  String get _statsHint => switch (_kind) {
    CompendiumKind.creature => 'CR 2 • AC 13 • HP 45',
    CompendiumKind.spell => 'Level 3 • Evocation • 1 action',
    CompendiumKind.item => 'Rare • 500 gp • Wondrous item',
  };

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.initial == null
        ? 'New homebrew entry'
        : 'Edit homebrew entry'),
    content: SizedBox(
      width: 480,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<CompendiumKind>(
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [
                for (final kind in CompendiumKind.values)
                  DropdownMenuItem(
                    value: kind,
                    child: Text(kind.label),
                  ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _kind = value);
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _title,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Name'),
              validator: (value) => (value?.trim().isEmpty ?? true)
                  ? 'Enter a name.'
                  : null,
            ),
            const SizedBox(height: 4),
            TextFormField(
              controller: _summary,
              maxLength: 160,
              decoration: InputDecoration(
                labelText: 'Quick stats / short summary',
                hintText: _statsHint,
              ),
            ),
            const SizedBox(height: 4),
            TextFormField(
              controller: _details,
              maxLength: 6000,
              maxLines: 7,
              minLines: 4,
              decoration: const InputDecoration(
                labelText: 'Description and details',
                alignLabelWithHint: true,
                hintText: 'Abilities, rules, effects, lore, or item properties...',
              ),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Visible to players'),
              subtitle: const Text('Unpublished entries stay DM-only.'),
              value: _published,
              onChanged: (value) => setState(() => _published = value),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _submit,
        child: Text(widget.initial == null ? 'Create' : 'Save'),
      ),
    ],
  );
}
