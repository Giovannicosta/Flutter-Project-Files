import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../providers/provider_auth.dart';
import '../data/table_icon_repository.dart';
import '../data/table_repository.dart';
import '../models/table_model.dart';
import 'screen_corkboard.dart';

/// Warm parchment, brown and navy palette used by the table lobby.
class _LobbyColors {
  static const navy = Color(0xFF172C49);
  static const brown = Color(0xFF78543B);
  static const paper = Color(0xFFFFFAED);
  static const cream = Color(0xFFFFF0BD);
  static const border = Color(0xFFE8D9B8);
  static const muted = Color(0xFF736651);
}

/// First page after authentication: an inviting, responsive campaign library.
class ScreenTableLobby extends ConsumerWidget {
  const ScreenTableLobby({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tables = ref.watch(myTablesProvider);
    final uid = ref.watch(authUserProvider).asData?.value?.uid;
    return ColoredBox(
      color: _LobbyColors.paper,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1160),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 26, 20, 10),
                sliver: SliverToBoxAdapter(
                  child: _LobbyHeader(
                    onCreate: () => _showTableDialog(context, ref, joining: false),
                    onJoin: () => _showTableDialog(context, ref, joining: true),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(22, 23, 22, 12),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      const Icon(Icons.auto_stories_rounded,
                          color: _LobbyColors.brown, size: 23),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Your tables',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                color: _LobbyColors.navy,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ),
                      if (tables.asData != null)
                        Text(
                          '${tables.asData!.value.length} total',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: _LobbyColors.muted,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              ...tables.when(
                loading: () => [
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
                error: (error, _) => [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _ErrorState(
                      message: 'Unable to load your tables. Check your connection.\n$error',
                      onRetry: () => ref.invalidate(myTablesProvider),
                    ),
                  ),
                ],
                data: (items) => items.isEmpty
                    ? [
                        const SliverFillRemaining(
                          hasScrollBody: false,
                          child: _EmptyTables(),
                        ),
                      ]
                    : [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                          sliver: SliverLayoutBuilder(
                            builder: (context, constraints) {
                              final width = constraints.crossAxisExtent;
                              final columns = width >= 1000 ? 3 : width >= 640 ? 2 : 1;
                              return SliverGrid(
                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: columns,
                                  crossAxisSpacing: 16,
                                  mainAxisSpacing: 16,
                                  mainAxisExtent: 224,
                                ),
                                delegate: SliverChildBuilderDelegate(
                                  (context, index) => _TableCard(
                                    table: items[index],
                                    canManage: items[index].isOwner(uid ?? ''),
                                  ),
                                  childCount: items.length,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LobbyHeader extends StatelessWidget {
  const _LobbyHeader({required this.onCreate, required this.onJoin});
  final VoidCallback onCreate;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 27),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_LobbyColors.navy, Color(0xFF294363)],
          ),
          borderRadius: BorderRadius.circular(25),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26172C49),
              blurRadius: 20,
              offset: Offset(0, 9),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.casino_outlined, color: _LobbyColors.cream, size: 21),
                SizedBox(width: 9),
                Expanded(
                  child: FittedBox(
                    alignment: Alignment.centerLeft,
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'TABLETOPPLUS  /  CAMPAIGN LIBRARY',
                      maxLines: 1,
                      style: TextStyle(
                        color: _LobbyColors.cream,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                        letterSpacing: 1.3,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 17),
            Text(
              'Every story starts at a table.',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Pick up an adventure, or create a new space for your party.',
              style: TextStyle(
                color: Color(0xFFE6E6E0),
                fontSize: 14,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 22),
            Wrap(
              spacing: 11,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: onCreate,
                  icon: const Icon(Icons.add_circle_outline),
                  label: const Text('Create a table'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _LobbyColors.cream,
                    foregroundColor: _LobbyColors.navy,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: onJoin,
                  icon: const Icon(Icons.group_add_outlined),
                  label: const Text('Join with code'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFFA9B9CC)),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
}

class _TableCard extends ConsumerStatefulWidget {
  const _TableCard({required this.table, required this.canManage});
  final TableModel table;
  final bool canManage;

  @override
  ConsumerState<_TableCard> createState() => _TableCardState();
}

class _TableCardState extends ConsumerState<_TableCard> {
  bool _saving = false;

  Future<void> _changeIcon() async {
    final selected = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'gif'],
      withData: true,
    );
    if (selected == null || selected.files.isEmpty || !mounted) return;
    final file = selected.files.first;
    if (file.size > 8 * 1024 * 1024 || file.bytes == null) {
      _message('Choose an image smaller than 8 MB.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(tableIconRepositoryProvider).setIcon(
            widget.table.id,
            file.bytes!,
          );
    } catch (error) {
      _message('Could not update table image: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _removeIcon() async {
    setState(() => _saving = true);
    try {
      await ref.read(tableIconRepositoryProvider).clearIcon(widget.table.id);
    } catch (error) {
      _message('Could not remove table image: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final table = widget.table;
    return Material(
      color: const Color(0xFFFFFDF7),
      borderRadius: BorderRadius.circular(21),
      child: InkWell(
        onTap: () => context.push(ScreenCorkboard.pathFor(table.id)),
        borderRadius: BorderRadius.circular(21),
        child: Container(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(21),
            border: Border.all(color: _LobbyColors.border, width: 1.2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: _LobbyColors.cream,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: StreamBuilder<Uint8List?>(
                      stream: ref.read(tableIconRepositoryProvider)
                          .watchIcon(table.id),
                      builder: (context, snapshot) {
                        final bytes = snapshot.data;
                        if (bytes == null) {
                          return const Icon(
                            Icons.auto_stories_rounded,
                            size: 39,
                            color: _LobbyColors.brown,
                          );
                        }
                        return Image.memory(
                          bytes,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => const Icon(
                            Icons.image_not_supported_outlined,
                            color: _LobbyColors.brown,
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            table.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _LobbyColors.navy,
                              fontSize: 18,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            '${table.memberIds.length} member${table.memberIds.length == 1 ? '' : 's'}',
                            style: const TextStyle(
                              color: _LobbyColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (widget.canManage)
                    PopupMenuButton<String>(
                      tooltip: 'Table image options',
                      enabled: !_saving,
                      icon: const Icon(Icons.more_horiz, color: _LobbyColors.brown),
                      onSelected: (value) {
                        if (value == 'change') {
                          _changeIcon();
                        } else if (value == 'remove') {
                          _removeIcon();
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: 'change',
                          child: ListTile(
                            dense: true,
                            leading: Icon(Icons.add_photo_alternate_outlined),
                            title: Text('Set table image'),
                          ),
                        ),
                        PopupMenuItem(
                          value: 'remove',
                          child: ListTile(
                            dense: true,
                            leading: Icon(Icons.hide_image_outlined),
                            title: Text('Remove image'),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const Spacer(),
              if (_saving)
                const LinearProgressIndicator(minHeight: 2),
              const Divider(color: _LobbyColors.border, height: 17),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: _LobbyColors.cream,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      widget.canManage ? 'TABLE OWNER' : 'PARTY MEMBER',
                      style: const TextStyle(
                        fontSize: 10,
                        letterSpacing: 0.5,
                        fontWeight: FontWeight.w800,
                        color: _LobbyColors.brown,
                      ),
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    'Open table',
                    style: TextStyle(
                      color: _LobbyColors.navy,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Icon(Icons.arrow_forward_rounded,
                      color: _LobbyColors.navy, size: 19),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyTables extends StatelessWidget {
  const _EmptyTables();

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: _LobbyColors.cream,
                ),
                child: const Icon(Icons.auto_stories_outlined,
                    color: _LobbyColors.navy, size: 45),
              ),
              const SizedBox(height: 18),
              const Text(
                'Your next adventure awaits',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: _LobbyColors.navy,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Create a table or join one with an invite code.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _LobbyColors.muted),
              ),
            ],
          ),
        ),
      );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: _LobbyColors.brown),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: onRetry,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
}

Future<void> _showTableDialog(
  BuildContext context,
  WidgetRef ref, {
  required bool joining,
}) async {
  final repository = ref.read(tableRepositoryProvider);
  final tableId = await showDialog<String>(
    context: context,
    builder: (_) => _TableEditorDialog(repository: repository, joining: joining),
  );
  if (tableId != null && context.mounted) {
    context.push(ScreenCorkboard.pathFor(tableId));
  }
}

class _TableEditorDialog extends StatefulWidget {
  const _TableEditorDialog({required this.repository, required this.joining});

  final TableRepository repository;
  final bool joining;

  @override
  State<_TableEditorDialog> createState() => _TableEditorDialogState();
}

class _TableEditorDialogState extends State<_TableEditorDialog> {
  final TextEditingController _input = TextEditingController();
  bool _submitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    try {
      final id = widget.joining
          ? await widget.repository.joinTable(_input.text)
          : await widget.repository.createTable(_input.text);
      if (!mounted) return;
      Navigator.of(context).pop(id);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorMessage = error is ArgumentError
            ? error.message.toString()
            : error is StateError
                ? error.message
                : 'Unable to save table. Check your connection and access rules.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(widget.joining ? 'Join a table' : 'Create a table'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.joining
                  ? 'Enter the 20-character code shared by the table creator.'
                  : 'Name your campaign. You can customize its image afterward.'),
              const SizedBox(height: 16),
              TextField(
                controller: _input,
                autofocus: true,
                enabled: !_submitting,
                maxLength: widget.joining ? 20 : 60,
                decoration: InputDecoration(
                  labelText: widget.joining ? 'Invite code' : 'Table name',
                  hintText: widget.joining ? 'Paste invite code' : 'The Lost Mines',
                  errorText: _errorMessage,
                ),
                onSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: _LobbyColors.navy,
              foregroundColor: _LobbyColors.cream,
            ),
            child: _submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(widget.joining ? 'Join' : 'Create'),
          ),
        ],
      );
}
