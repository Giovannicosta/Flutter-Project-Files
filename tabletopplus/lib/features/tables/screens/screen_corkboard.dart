import 'package:firebase_auth/firebase_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../models/user_profile.dart';
import '../../../providers/provider_auth.dart';
import '../../../providers/provider_user_profile.dart';
import '../../../screens/auth/screen_login_validation.dart';
import '../data/table_repository.dart';
import '../models/board_note.dart';
import '../models/table_achievement.dart';
import '../models/table_model.dart';
import '../models/table_note_page.dart';
import '../widgets/table_note_pages.dart';
import '../data/board_canvas_repository.dart';
import '../models/board_canvas_item.dart';
import '../widgets/document_page_picker.dart';
import '../widgets/table_documents.dart';
import '../widgets/table_compendium.dart';
import '../widgets/infinite_corkboard_canvas.dart';
import '../widgets/widget_achievement_tile.dart';
import '../widgets/table_members_drawer.dart';

class ScreenCorkboard extends ConsumerStatefulWidget {
  const ScreenCorkboard({super.key, required this.tableId});

  static const routePath = '/tables/:tableId';
  static String pathFor(String id) => '/tables/${Uri.encodeComponent(id)}';

  final String tableId;

  @override
  ConsumerState<ScreenCorkboard> createState() => _ScreenCorkboardState();
}

class _ScreenCorkboardState extends ConsumerState<ScreenCorkboard> {
  final InfiniteBoardController _camera = InfiniteBoardController();
  final GlobalKey<InfiniteCorkboardCanvasState> _boardKey =
      GlobalKey<InfiniteCorkboardCanvasState>();
  final GlobalKey<TableCompendiumState> _compendiumKey =
      GlobalKey<TableCompendiumState>();
  int _noteCount = 0;
  // Avoid retrying a rejected name update on every rebuild. The attempt
  // can run again after the screen is reopened or the profile name changes.
  String? _lastMemberNameSyncAttemptKey;
  _CorkboardTab _selectedTab = _CorkboardTab.board;
  bool _showPages = false;
  String? _openAchievementId;
  _AchievementViewFilter _achievementFilter = _AchievementViewFilter.all;
  bool _adding = false;

  @override
  void dispose() {
    _camera.dispose();
    super.dispose();
  }

  void _showError(Object error) {
    if (!mounted) return;
    final uploadIssue = error is BoardMediaUploadException;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(uploadIssue ? error.message : 'Could not save change: $error'),
        duration: Duration(seconds: uploadIssue ? 10 : 4),
      ),
    );
  }

  Future<void> _onAdd() async {
    if (_adding) return;
    setState(() => _adding = true);
    try {
      switch (_selectedTab) {
        case _CorkboardTab.board:
          break;
        case _CorkboardTab.myNotes:
          if (_showPages) {
            await _createPage();
          } else {
            await _createNote();
          }
        case _CorkboardTab.achievements:
          final draft = await _showNoteEditor(context, achievement: true);
          if (draft == null || !mounted) return;
          await ref.read(tableRepositoryProvider).createAchievement(
            tableId: widget.tableId,
            title: draft.title,
            body: draft.body,
          );
        case _CorkboardTab.compendium:
          final compendium = _compendiumKey.currentState;
          if (compendium != null) await compendium.openCreateMenu();
      }
    } catch (error) {
      _showError(error);
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _createBoardSticker(_BoardStickerType type) async {
    if (_adding) return;
    setState(() => _adding = true);
    try {
      switch (type) {
        case _BoardStickerType.stickyNote:
          await _createNote();
          break;
        case _BoardStickerType.image:
          await _pickBoardImage();
          break;
        case _BoardStickerType.document:
          await _pickDocumentPage();
          break;
        case _BoardStickerType.activeDoc:
          await _pinActiveDoc();
          break;
      }
    } catch (error) {
      _showError(error);
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _pinActiveDoc() async {
    final links = await ref.read(tableRepositoryProvider)
        .watchDocumentLinks(widget.tableId).first;
    if (!mounted) return;
    if (links.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Publish a Google Doc in Compendium first.')),
      );
      return;
    }
    final pin = await pickActiveDocument(context, links);
    if (pin == null || !mounted) return;
    await _pinCompendiumReference(
      title: pin.title,
      body: 'Shared Google Doc from the DM Compendium',
      documentUrl: pin.url,
    );
  }

  Future<void> _pinCompendiumReference({
    required String title,
    required String body,
    String? documentUrl,
  }) async {
    final center = _camera.center;
    final spread = (_noteCount % 5) * 18.0;
    final trimmedTitle = title.trim();
    final safeTitle = trimmedTitle.isEmpty
        ? 'Compendium reference'
        : trimmedTitle.length > 80
            ? trimmedTitle.substring(0, 80)
            : trimmedTitle;
    final safeBody =
        body.length > 2000 ? body.substring(0, 2000) : body;

    // Newly pinned references should appear above existing corkboard stickers.
    final currentNotes =
        ref.read(boardNotesProvider(widget.tableId)).asData?.value ??
            const <BoardNote>[];
    final currentMedia =
        ref.read(boardMediaProvider(widget.tableId)).asData?.value ??
            const <BoardMediaItem>[];
    var topLayer = 0;
    for (final note in currentNotes) {
      if (note.zIndex > topLayer) topLayer = note.zIndex;
    }
    for (final item in currentMedia) {
      if (item.zIndex > topLayer) topLayer = item.zIndex;
    }

    await ref.read(tableRepositoryProvider).createNote(
      tableId: widget.tableId,
      title: safeTitle,
      body: safeBody,
      documentUrl: documentUrl,
      colorValue: documentUrl == null
          ? noteColorValues.first
          : noteColorValues[3],
      zIndex: topLayer + 1,
      x: center.dx - 110 + spread,
      y: center.dy - 92 + spread,
    );
    if (!mounted) return;
    setState(() => _selectedTab = _CorkboardTab.board);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Pinned to the corkboard.')),
    );
  }

  Future<void> _createPage() async {
    final draft = await showTablePageEditor(context);
    if (draft == null || !mounted) return;
    await ref.read(tableRepositoryProvider).createPage(
      tableId: widget.tableId,
      title: draft.title,
      body: draft.body,
    );
  }

  Future<void> _editPage(TableNotePage page) async {
    final draft = await showTablePageEditor(context, initial: page);
    if (draft == null || !mounted) return;
    try {
      await ref.read(tableRepositoryProvider).updatePage(
        tableId: widget.tableId,
        pageId: page.id,
        title: draft.title,
        body: draft.body,
      );
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _deletePage(TableNotePage page) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete writing page?'),
        content: Text('"${page.title}" will be removed from your Notes.'),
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
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(tableRepositoryProvider).deletePage(
        widget.tableId, page.id,
      );
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _createNote() async {
    final draft = await _showNoteEditor(context);
    if (draft == null || !mounted) return;
    final center = _camera.center;
    final spread = (_noteCount % 5) * 18.0;
    await ref.read(tableRepositoryProvider).createNote(
      tableId: widget.tableId,
      title: draft.title,
      body: draft.body,
      colorValue: draft.colorValue,
      x: center.dx - 110 + spread,
      y: center.dy - 92 + spread,
    );
  }

  Future<void> _editNote(BoardNote note) async {
    final draft = await _showNoteEditor(context, initial: note);
    if (draft == null || !mounted) return;
    try {
      await ref.read(tableRepositoryProvider).editNote(
        tableId: widget.tableId,
        noteId: note.id,
        title: draft.title,
        body: draft.body,
        colorValue: draft.colorValue,
      );
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _deleteNote(BoardNote note) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this note?'),
        content: Text('"${note.title}" will be removed for everyone in the table.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(tableRepositoryProvider).deleteNote(widget.tableId, note.id);
    } catch (error) {
      _showError(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    // The authenticated root screen owns email verification / onboarding.
    // Prevent deep links from bypassing that gate.
    final auth = ref.watch(authUserProvider);
    final authUi = ref.watch(providerAuth);
    final userProfile = ref.watch(providerUserProfile);
    final User? user = auth.asData?.value;
    if (user == null ||
        (ENFORCE_EMAIL_VERIFICATION && !user.emailVerified && !authUi.emailVerified) ||
        !userProfile.dataLoaded ||
        userProfile.profile.uid != user.uid ||
        userProfile.profile.accountCreationStep ==
            AccountCreationStep.ACC_STEP_ONBOARDING_PROFILE_CONTACT_INFO) {
      return const ScreenLoginValidation();
    }

    final tableAsync = ref.watch(selectedTableProvider(widget.tableId));
    return tableAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => _BoardMessage(
        title: 'Unable to load this table',
        detail: error.toString(),
        onBack: () => context.go('/'),
      ),
      data: (table) {
        if (table == null || !table.hasMember(user.uid)) {
          return _BoardMessage(
            title: 'Table not available',
            detail: 'You are not a member of this table, or it no longer exists.',
            onBack: () => context.go('/'),
          );
        }
        final profile = userProfile.profile;
        final fullName = [profile.firstName.trim(), profile.lastName.trim()]
            .where((part) => part.isNotEmpty)
            .join(' ');
        final displayedName = fullName.length > 60
            ? fullName.substring(0, 60)
            : fullName;
        final syncKey = '${widget.tableId}:${user.uid}:$displayedName';
        if (displayedName.isNotEmpty &&
            table.memberNames[user.uid] != displayedName &&
            _lastMemberNameSyncAttemptKey != syncKey) {
          // Mark the attempt before scheduling; never clear it in catch.
          // Permission-denied is not transient and must not cause a hot loop.
          _lastMemberNameSyncAttemptKey = syncKey;
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (!mounted) return;
            try {
              await ref.read(tableRepositoryProvider)
                  .syncMemberName(widget.tableId, displayedName);
            } catch (error) {
              // Displaying the corkboard must not fail if name sync fails.
              debugPrint('Unable to synchronize table member name (will not retry until reopening this screen): $error');
            }
          });
        }
        return _buildBoard(context, table, user.uid);
      },
    );
  }

  Widget _buildBoard(BuildContext context, TableModel table, String uid) {
    final notesAsync = ref.watch(boardNotesProvider(widget.tableId));
    final onBoard = _selectedTab == _CorkboardTab.board;
    return Scaffold(
      drawer: TableMembersDrawer(table: table, currentUid: uid),
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.go('/')),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(table.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              onBoard ? 'Corkboard · ${table.memberIds.length} members' : _selectedTab.label,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
        actions: [
          if (onBoard)
            IconButton(
              tooltip: 'Manage strings',
              onPressed: () => _boardKey.currentState?.manageConnections(),
              icon: const Icon(Icons.hub_outlined),
            ),
          if (onBoard)
            IconButton(
              tooltip: 'Reset zoom',
              onPressed: _camera.reset,
              icon: const Icon(Icons.center_focus_strong),
            ),
          Builder(
            builder: (scaffoldContext) => IconButton(
              tooltip: 'Table members',
              onPressed: () => Scaffold.of(scaffoldContext).openDrawer(),
              icon: const Icon(Icons.person_outline),
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: onBoard ? 0 : 1,
        sizing: StackFit.expand,
        children: [
          _buildCanvas(notesAsync, table, uid),
          switch (_selectedTab) {
            _CorkboardTab.board => const SizedBox.shrink(),
            _CorkboardTab.myNotes => _buildMyNotes(notesAsync, uid),
            _CorkboardTab.achievements => _buildAchievements(
              canManage: table.isOwner(uid),
            ),
            _CorkboardTab.compendium => TableCompendium(
              key: _compendiumKey,
              tableId: widget.tableId,
              isOwner: table.isOwner(uid),
              onPinReference: _pinCompendiumReference,
            ),
          },
        ],
      ),
      bottomNavigationBar: Builder(
        builder: (barContext) => _CorkboardNavigationBar(
          selectedTab: _selectedTab,
          onSelected: (tab) => setState(() {
            _selectedTab = tab;
            _openAchievementId = null;
          }),
          onAdd: _adding ||
                  (_selectedTab == _CorkboardTab.compendium &&
                      !table.isOwner(uid))
              ? null
              : _onAdd,
          onCreateBoardItem: _adding ? null : _createBoardSticker,
        ),
      ),
    );
  }

  Widget _buildMyNotes(AsyncValue<List<BoardNote>> notes, String uid) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.sticky_note_2_outlined),
                label: Text('Sticky notes'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.auto_stories_outlined),
                label: Text('Pages'),
              ),
            ],
            selected: {_showPages},
            onSelectionChanged: (next) =>
                setState(() => _showPages = next.first),
          ),
        ),
        Expanded(
          child: _showPages
              ? TableNotePages(
                  tableId: widget.tableId,
                  uid: uid,
                  onNewPage: () => _createPage().catchError(_showError),
                  onEditPage: _editPage,
                  onDeletePage: _deletePage,
                )
              : _buildStickyNotes(notes, uid),
        ),
      ],
    );
  }

  Widget _buildStickyNotes(AsyncValue<List<BoardNote>> notes, String uid) {
    return notes.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(child: Text('Could not load your notes.')),
      data: (items) {
        final mine = items.where((note) =>
            note.createdBy == uid && note.documentUrl == null).toList();
        if (mine.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.sticky_note_2_outlined,
                      color: Color(0xFF78543B), size: 54),
                  SizedBox(height: 15),
                  Text('Your notes belong here',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF172C49),
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      )),
                  SizedBox(height: 7),
                  Text('Create a sticky note to see its preview and details.',
                      textAlign: TextAlign.center),
                ],
              ),
            ),
          );
        }
        return ColoredBox(
          color: const Color(0xFFFFFAED),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(19, 19, 19, 11),
                child: Row(
                  children: [
                    const Icon(Icons.note_alt_rounded,
                        color: Color(0xFF78543B), size: 26),
                    const SizedBox(width: 9),
                    const Expanded(
                      child: Text(
                        'Your sticky notes',
                        style: TextStyle(
                          color: Color(0xFF172C49),
                          fontWeight: FontWeight.w800,
                          fontSize: 19,
                        ),
                      ),
                    ),
                    Text(
                      '${mine.length} note${mine.length == 1 ? '' : 's'}',
                      style: const TextStyle(color: Color(0xFF78543B)),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: GridView.builder(
                  key: const PageStorageKey('my-notes'),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 480,
                    mainAxisExtent: 191,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                  ),
                  itemCount: mine.length,
                  itemBuilder: (context, index) => _NotePreviewCard(
                    note: mine[index],
                    onTap: () => _editNote(mine[index]),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _toggleAchievementCompletion(TableAchievement achievement) async {
    setState(() => _openAchievementId = null);
    try {
      await ref.read(tableRepositoryProvider).setAchievementCompleted(
        widget.tableId,
        achievement.id,
        completed: !achievement.completed,
      );
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _deleteAchievement(TableAchievement achievement) async {
    setState(() => _openAchievementId = null);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete achievement?'),
        content: Text('Are you sure you want to delete "${achievement.title}"?'),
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
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(tableRepositoryProvider).deleteAchievement(
        widget.tableId,
        achievement.id,
      );
    } catch (error) {
      _showError(error);
    }
  }

  /// A scrollable milestone dashboard: the hero and filters collapse out of
  /// view as the member browses, leaving the whole tab for achievement cards.
  Widget _buildAchievements({required bool canManage}) {
    final achievements = ref.watch(tableAchievementsProvider(widget.tableId));
    return achievements.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(child: Text('Could not load achievements.')),
      data: (items) {
        final completed = items.where((item) => item.completed).toList();
        final locked = items.where((item) => !item.completed).toList();
        final total = items.length;
        final progress = total == 0 ? 0.0 : completed.length / total;
        final visible = switch (_achievementFilter) {
          _AchievementViewFilter.all => [...locked, ...completed],
          _AchievementViewFilter.locked => locked,
          _AchievementViewFilter.unlocked => completed,
        };

        return ColoredBox(
          color: const Color(0xFFFFFAED),
          child: CustomScrollView(
            key: const PageStorageKey('achievements'),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(13, 13, 13, 4),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(17, 15, 17, 14),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFF172C49),
                          Color(0xFF2C4464),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(19),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1F172C49),
                          blurRadius: 11,
                          offset: Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF0BD),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.workspace_premium_rounded,
                                color: Color(0xFF78543B),
                                size: 30,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Your party\'s progress',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 17,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    total == 0
                                        ? 'Create milestones for your party'
                                        : completed.length == total
                                            ? 'Every milestone unlocked!'
                                            : 'Your party is making progress',
                                    style: const TextStyle(
                                      color: Color(0xFFE3DED5),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x334B6789),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${(progress * 100).round()}%',
                                style: const TextStyle(
                                  color: Color(0xFFFFF0BD),
                                  fontWeight: FontWeight.w900,
                                  fontSize: 17,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: progress),
                          duration: const Duration(milliseconds: 550),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, child) => ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: LinearProgressIndicator(
                              value: value,
                              backgroundColor: const Color(0xFF57708A),
                              color: const Color(0xFFFFD580),
                              minHeight: 8,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Text(
                              '${completed.length} unlocked',
                              style: const TextStyle(
                                color: Color(0xFFFFF0BD),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${locked.length} remaining',
                              style: const TextStyle(
                                color: Color(0xFFEAE9E7),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 9, 14, 6),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _achievementFilterChip(
                          'All ($total)',
                          _AchievementViewFilter.all,
                        ),
                        _achievementFilterChip(
                          'To unlock (${locked.length})',
                          _AchievementViewFilter.locked,
                        ),
                        _achievementFilterChip(
                          'Unlocked (${completed.length})',
                          _AchievementViewFilter.unlocked,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (canManage && total > 0)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(18, 0, 18, 7),
                    child: Text(
                      'Swipe a card left or tap its menu to complete or delete.',
                      style: TextStyle(
                        color: Color(0xFF736651),
                        fontSize: 11,
                      ),
                    ),
                  ),
                ),
              if (visible.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(26),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.emoji_events_outlined,
                            color: Color(0xFF78543B),
                            size: 54,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            total == 0
                                ? 'Your next achievement awaits'
                                : 'No achievements in this category',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF172C49),
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            total == 0
                                ? 'Use the + button to add a new milestone for the party.'
                                : 'Choose another filter to see more milestones.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF736651),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(13, 0, 13, 24),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final item = visible[index];
                        return AchievementTile(
                          key: ValueKey(item.id),
                          achievement: item,
                          actionsOpen:
                              canManage && _openAchievementId == item.id,
                          onActionsChanged: canManage
                              ? (open) => setState(
                                  () => _openAchievementId =
                                      open ? item.id : null,
                                )
                              : null,
                          onToggleCompletion: canManage
                              ? () => _toggleAchievementCompletion(item)
                              : null,
                          onDelete: canManage
                              ? () => _deleteAchievement(item)
                              : null,
                        );
                      },
                      childCount: visible.length,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _achievementFilterChip(
      String label, _AchievementViewFilter filter) {
    final selected = _achievementFilter == filter;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        visualDensity: VisualDensity.compact,
        label: Text(label),
        selected: selected,
        selectedColor: const Color(0xFF172C49),
        backgroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFFE6D6BD)),
        labelStyle: TextStyle(
          color: selected ? Colors.white : const Color(0xFF172C49),
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        onSelected: (_) => setState(() {
          _achievementFilter = filter;
          _openAchievementId = null;
        }),
      ),
    );
  }

  Future<void> _pickBoardImage() async {
    final files = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'gif'],
      withData: true,
    );
    if (files == null || !mounted) return;
    final file = files.files.first;
    final bytes = file.bytes;
    if (bytes == null) throw StateError('Unable to read the selected image.');
    final lower = file.name.toLowerCase();
    await ref.read(boardCanvasRepositoryProvider).addMedia(
      tableId: widget.tableId,
      bytes: bytes,
      filename: file.name,
      kind: lower.endsWith('.gif') ? BoardMediaKind.gif : BoardMediaKind.image,
      x: _camera.center.dx - 120,
      y: _camera.center.dy - 100,
    );
  }

  Future<void> _pickDocumentPage() async {
    final selected = await DocumentPagePicker.pickPdfPage(context);
    if (selected == null || !mounted) return;
    await ref.read(boardCanvasRepositoryProvider).addMedia(
      tableId: widget.tableId,
      bytes: selected.imageBytes,
      filename: selected.filename,
      kind: BoardMediaKind.documentPage,
      pageNumber: selected.pageNumber,
      x: _camera.center.dx - 120,
      y: _camera.center.dy - 150,
    );
  }

  Future<void> _moveMedia(BoardMediaItem item, Offset position) =>
      ref.read(boardCanvasRepositoryProvider).moveMedia(
        widget.tableId, item.id, position.dx, position.dy,
      );

  Future<void> _deleteMedia(BoardMediaItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this image?'),
        content: const Text('This removes the sticker for everyone in this table.'),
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
    if (confirmed != true || !mounted) return;
    await ref.read(boardCanvasRepositoryProvider).removeMedia(widget.tableId, item);
  }

  Widget _buildCanvas(
    AsyncValue<List<BoardNote>> notesAsync,
    TableModel table,
    String uid,
  ) {
    final mediaAsync = ref.watch(boardMediaProvider(widget.tableId));
    final stringsAsync = ref.watch(boardStringsProvider(widget.tableId));

    if (notesAsync.isLoading || mediaAsync.isLoading || stringsAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = notesAsync.asError?.error ??
        mediaAsync.asError?.error ?? stringsAsync.asError?.error;
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Unable to load corkboard: $error', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () {
                  ref.invalidate(boardNotesProvider(widget.tableId));
                  ref.invalidate(boardMediaProvider(widget.tableId));
                  ref.invalidate(boardStringsProvider(widget.tableId));
                },
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final notes = notesAsync.asData?.value ?? const <BoardNote>[];
    final media = mediaAsync.asData?.value ?? const <BoardMediaItem>[];
    final strings = stringsAsync.asData?.value ?? const <BoardStringConnection>[];
    _noteCount = notes.length;

    return InfiniteCorkboardCanvas(
      key: _boardKey,
      controller: _camera,
      table: table,
      uid: uid,
      notes: notes,
      media: media,
      strings: strings,
      onMoveNote: (note, position) =>
          ref.read(tableRepositoryProvider).moveNote(
              widget.tableId, note.id, position.dx, position.dy),
      onResizeNote: (note, size) =>
          ref.read(tableRepositoryProvider).resizeNote(
              widget.tableId, note.id, size.width, size.height),
      onSetNoteLayer: (note, zIndex) =>
          ref.read(tableRepositoryProvider).setNoteLayer(
              widget.tableId, note.id, zIndex),
      onEditNote: _editNote,
      onDeleteNote: _deleteNote,
      onMoveMedia: _moveMedia,
      onResizeMedia: (item, size) =>
          ref.read(boardCanvasRepositoryProvider).resizeMedia(
              widget.tableId, item.id, size.width, size.height),
      onSetMediaLayer: (item, zIndex) =>
          ref.read(boardCanvasRepositoryProvider).setMediaLayer(
              widget.tableId, item.id, zIndex),
      onLoadMediaBytes: (item) =>
          ref.read(boardCanvasRepositoryProvider)
              .loadMediaBytes(widget.tableId, item),
      onDeleteMedia: _deleteMedia,
      onAddString: (source, target) =>
          ref.read(boardCanvasRepositoryProvider).addString(
              tableId: widget.tableId, source: source, target: target),
      onDeleteString: (id) =>
          ref.read(boardCanvasRepositoryProvider).removeString(widget.tableId, id),
      onSetStringColor: (link, color) =>
          ref.read(boardCanvasRepositoryProvider).setStringColor(
              widget.tableId, link.id, color),
      onSetStringPlacement: (link, onTop) =>
          ref.read(boardCanvasRepositoryProvider).setStringPlacement(
              widget.tableId, link.id, onTop: onTop),
    );
  }

}

/// A compact preview of the actual sticky note, with readable details.
class _NotePreviewCard extends StatelessWidget {
  const _NotePreviewCard({required this.note, required this.onTap});

  final BoardNote note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final body = note.body.trim();
    final words = body.isEmpty
        ? 0
        : body.split(RegExp(r'\s+')).where((word) => word.isNotEmpty).length;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE7DAC0)),
          ),
          padding: const EdgeInsets.all(13),
          child: Row(
            children: [
              Container(
                width: 117,
                decoration: BoxDecoration(
                  color: Color(note.colorValue),
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x26000000),
                      blurRadius: 8,
                      offset: Offset(1, 4),
                    ),
                  ],
                ),
                padding: const EdgeInsets.fromLTRB(10, 13, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Center(
                      child: Icon(Icons.push_pin,
                          color: Color(0xFF78543B), size: 16),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      note.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: Color(0xFF2C2A25),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Expanded(
                      child: Text(
                        body,
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          height: 1.3,
                          color: Color(0xFF35322D),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.note_alt_outlined,
                            color: Color(0xFF78543B), size: 16),
                        SizedBox(width: 5),
                        Text(
                          'STICKY NOTE',
                          style: TextStyle(
                            color: Color(0xFF78543B),
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    Text(
                      note.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                        color: Color(0xFF172C49),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      body.isEmpty ? 'No description yet' : body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF736651),
                        fontSize: 12,
                      ),
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$words words · ${note.width.round()} × ${note.height.round()}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF736651),
                              fontSize: 10,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.edit_outlined,
                            color: Color(0xFF172C49), size: 19),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _AchievementViewFilter { all, locked, unlocked }

enum _CorkboardTab {
  board('Board', Icons.note_alt_outlined, 'Add note'),
  myNotes('My notes', Icons.description_outlined, 'Add note'),
  achievements('Achievements', Icons.workspace_premium_outlined, 'Add achievement'),
  compendium('Compendium', Icons.menu_book_outlined, 'Add reference');

  const _CorkboardTab(this.label, this.icon, this.addLabel);

  final String label;
  final IconData icon;
  final String addLabel;
}

enum _BoardStickerType { stickyNote, image, document, activeDoc }

class _BoardStickerOption {
  const _BoardStickerOption(this.kind, this.label, this.icon);

  final _BoardStickerType kind;
  final String label;
  final IconData icon;
}

/// A fixed bottom nav with a horizontal popup directly above its add button.
/// The popup is an OverlayEntry so the corkboard does not change size.
class _CorkboardNavigationBar extends StatefulWidget {
  const _CorkboardNavigationBar({
    required this.selectedTab,
    required this.onSelected,
    required this.onAdd,
    required this.onCreateBoardItem,
  });

  final _CorkboardTab selectedTab;
  final ValueChanged<_CorkboardTab> onSelected;
  final VoidCallback? onAdd;
  final ValueChanged<_BoardStickerType>? onCreateBoardItem;

  static const boardOptions = <_BoardStickerOption>[
    _BoardStickerOption(
      _BoardStickerType.stickyNote, 'Sticky', Icons.sticky_note_2_outlined,
    ),
    _BoardStickerOption(
      _BoardStickerType.image, 'Image / GIF', Icons.image_outlined,
    ),
    _BoardStickerOption(
      _BoardStickerType.document, 'Document', Icons.picture_as_pdf_outlined,
    ),
    _BoardStickerOption(_BoardStickerType.activeDoc, 'DM Doc', Icons.link),
  ];

  @override
  State<_CorkboardNavigationBar> createState() =>
      _CorkboardNavigationBarState();
}

class _CorkboardNavigationBarState extends State<_CorkboardNavigationBar> {
  final LayerLink _addButtonLink = LayerLink();
  OverlayEntry? _popup;

  static const Color _popupBackground = Color(0xFFFFF6E6);
  static const Color _popupForeground = Color(0xFF4B3223);
  static const Color _popupAccent = Color(0xFFC97358);

  @override
  void didUpdateWidget(covariant _CorkboardNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedTab != oldWidget.selectedTab ||
        widget.onCreateBoardItem == null) {
      _dismissPopup();
    }
  }

  @override
  void dispose() {
    _dismissPopup();
    super.dispose();
  }

  void _dismissPopup() {
    final entry = _popup;
    _popup = null;
    entry?.remove();
    entry?.dispose();
  }

  void _chooseItem(_BoardStickerType type) {
    _dismissPopup();
    widget.onCreateBoardItem?.call(type);
  }

  void _togglePopup() {
    if (widget.onCreateBoardItem == null) return;
    if (_popup != null) {
      _dismissPopup();
      return;
    }

    final screenWidth = MediaQuery.sizeOf(context).width;
    final popupWidth = (screenWidth - 20).clamp(0.0, 332.0).toDouble();
    _popup = OverlayEntry(
      builder: (overlayContext) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _dismissPopup,
              child: const SizedBox.expand(),
            ),
          ),
          // Fill the overlay for correct hit testing after the follower
          // is transformed to the button near the bottom of the screen.
          Positioned.fill(
            child: Align(
              alignment: Alignment.topLeft,
              child: CompositedTransformFollower(
              link: _addButtonLink,
              showWhenUnlinked: false,
              targetAnchor: Alignment.topCenter,
              followerAnchor: Alignment.bottomCenter,
              offset: const Offset(0, -9),
              child: SizedBox(
                width: popupWidth,
                height: 83,
                child: Material(
                key: const ValueKey('horizontal-sticker-popup'),
                elevation: 9,
                shadowColor: const Color(0x663A2819),
                color: _popupBackground,
                borderRadius: BorderRadius.circular(15),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  children: [
                    for (final option in _CorkboardNavigationBar.boardOptions)
                      Expanded(
                        child: InkWell(
                          key: ValueKey('add-${option.kind.name}'),
                          onTap: () => _chooseItem(option.kind),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 3, vertical: 10,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(option.icon, size: 22, color: _popupAccent),
                                const SizedBox(height: 5),
                                Text(
                                  option.label,
                                  maxLines: 1,
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _popupForeground,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
        ],
      ),
    );
    Overlay.of(context).insert(_popup!);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final background =
        isDark ? const Color(0xFF2B2522) : const Color(0xFFF8F5F0);
    final accent =
        isDark ? const Color(0xFFF1A78F) : const Color(0xFFA7513C);
    final inactive =
        isDark ? const Color(0xFFBFB7B0) : const Color(0xFF626861);

    return Material(
      color: background,
      elevation: 8,
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 88,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final tab in _CorkboardTab.values) ...[
                if (tab == _CorkboardTab.achievements)
                  Expanded(child: _buildAddButton()),
                Expanded(
                  child: _buildTab(
                    tab,
                    widget.selectedTab == tab ? accent : inactive,
                    theme.textTheme.labelSmall,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAddButton() {
    final isBoard = widget.selectedTab == _CorkboardTab.board;
    final enabled =
        isBoard ? widget.onCreateBoardItem != null : widget.onAdd != null;

    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: CompositedTransformTarget(
          link: _addButtonLink,
          child: Tooltip(
            message: isBoard ? 'Add a sticker' : widget.selectedTab.addLabel,
            child: Material(
              color: enabled
                  ? const Color(0xFFC97358)
                  : const Color(0xFF956D61),
              borderRadius: BorderRadius.circular(22),
              elevation: 5,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const ValueKey('bottom-add-button'),
                onTap: enabled
                    ? (isBoard ? _togglePopup : widget.onAdd)
                    : null,
                child: const SizedBox(
                  width: 64,
                  height: 64,
                  child: Icon(Icons.add, color: Colors.white, size: 32),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTab(_CorkboardTab tab, Color color, TextStyle? labelStyle) {
    return Semantics(
      button: true,
      selected: widget.selectedTab == tab,
      child: InkWell(
        onTap: () {
          _dismissPopup();
          widget.onSelected(tab);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(2, 10, 2, 0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(tab.icon, color: color, size: 24),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  tab.label,
                  maxLines: 1,
                  style: labelStyle?.copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BoardBackground extends CustomPainter {
  const _BoardBackground();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFDFCBAB));
    final dotPaint = Paint()..color = const Color(0x665A4632);
    for (double x = 18; x < size.width; x += 28) {
      for (double y = 18; y < size.height; y += 28) {
        canvas.drawCircle(Offset(x, y), 1, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BoardMessage extends StatelessWidget {
  const _BoardMessage({required this.title, required this.detail, required this.onBack});
  final String title;
  final String detail;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('TableTopPlus')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.info_outline, size: 48),
                const SizedBox(height: 12),
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(detail, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(onPressed: onBack, child: const Text('Back to my tables')),
              ],
            ),
          ),
        ),
      );
}

class _NoteDraft {
  const _NoteDraft(this.title, this.body, this.colorValue);
  final String title;
  final String body;
  final int colorValue;
}

Future<_NoteDraft?> _showNoteEditor(
  BuildContext context, {
  BoardNote? initial,
  bool achievement = false,
}) {
  return showDialog<_NoteDraft>(
    context: context,
    builder: (_) => _NoteEditorDialog(initial: initial, achievement: achievement),
  );
}

// Controllers live for the lifetime of the dialog widget, including its
// closing animation, rather than being disposed as soon as showDialog returns.
class _NoteEditorDialog extends StatefulWidget {
  const _NoteEditorDialog({this.initial, required this.achievement});

  final BoardNote? initial;
  final bool achievement;

  @override
  State<_NoteEditorDialog> createState() => _NoteEditorDialogState();
}

class _NoteEditorDialogState extends State<_NoteEditorDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _bodyController;
  late int _colorValue;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initial?.title ?? '');
    _bodyController = TextEditingController(text: widget.initial?.body ?? '');
    _colorValue = widget.initial?.colorValue ?? noteColorValues.first;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  void _save() {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _errorMessage = 'Enter a title.');
      return;
    }
    Navigator.of(context).pop(_NoteDraft(
      title,
      _bodyController.text.trim(),
      _colorValue,
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(
          widget.achievement
              ? 'New achievement'
              : widget.initial == null
                  ? 'New sticky note'
                  : 'Edit sticky note',
        ),
        content: SizedBox(
          width: 410,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _titleController,
                maxLength: 80,
                decoration: InputDecoration(labelText: 'Title', errorText: _errorMessage),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _bodyController,
                minLines: 3,
                maxLines: 7,
                maxLength: 2000,
                decoration: InputDecoration(
                  labelText: widget.achievement ? 'Description' : 'Note text',
                ),
              ),
              if (!widget.achievement) ...[
                const SizedBox(height: 12),
                const Text('Sticky note color'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  children: [
                    for (final value in noteColorValues)
                      Tooltip(
                        message: 'Color ${noteColorValues.indexOf(value) + 1}',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(50),
                          onTap: () => setState(() => _colorValue = value),
                          child: CircleAvatar(
                            radius: 19,
                            backgroundColor: Color(value),
                            child: _colorValue == value
                                ? const Icon(Icons.check, size: 20, color: Colors.black87)
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          FilledButton(
            onPressed: _save,
            child: Text(
              widget.achievement
                  ? 'Add achievement'
                  : widget.initial == null
                      ? 'Add note'
                      : 'Save changes',
            ),
          ),
        ],
      );
}
