import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../models/board_note.dart';
import '../models/board_canvas_item.dart';
import '../models/table_model.dart';
import 'widget_sticky_note.dart';

/// A finite viewport over unlimited world coordinates.
///
/// Nothing in this widget allocates an infinite bitmap: only the background
/// dots and stickers intersecting the viewport are painted.
class InfiniteBoardController extends ChangeNotifier {
  Offset origin = Offset.zero; // World coordinate at the viewport's top-left.
  double zoom = 1.0;
  Size viewport = const Size(400, 600);

  Offset screenToWorld(Offset screen) => origin + screen / zoom;
  Offset worldToScreen(Offset world) => (world - origin) * zoom;
  Offset get center => screenToWorld(Offset(viewport.width / 2, viewport.height / 2));

  void pan(Offset delta) {
    origin -= delta / zoom;
    notifyListeners();
  }

  void setView({required Offset centerAt, required double newZoom, required Offset focalPoint}) {
    zoom = newZoom.clamp(0.25, 3.0).toDouble();
    origin = centerAt - focalPoint / zoom;
    notifyListeners();
  }

  void reset() {
    origin = Offset.zero;
    zoom = 1;
    notifyListeners();
  }

  void setViewport(Size value) {
    viewport = value;
  }
}

class InfiniteCorkboardCanvas extends StatefulWidget {
  const InfiniteCorkboardCanvas({
    super.key,
    required this.controller,
    required this.table,
    required this.uid,
    required this.notes,
    required this.media,
    required this.strings,
    required this.onCreateNote,
    required this.onPickImage,
    required this.onPickPdf,
    required this.onMoveNote,
    required this.onEditNote,
    required this.onDeleteNote,
    required this.onMoveMedia,
    required this.onDeleteMedia,
    required this.onAddString,
    required this.onDeleteString,
  });

  final InfiniteBoardController controller;
  final TableModel table;
  final String uid;
  final List<BoardNote> notes;
  final List<BoardMediaItem> media;
  final List<BoardStringConnection> strings;
  final Future<void> Function() onCreateNote;
  final Future<void> Function() onPickImage;
  final Future<void> Function() onPickPdf;
  final Future<void> Function(BoardNote, Offset) onMoveNote;
  final void Function(BoardNote) onEditNote;
  final void Function(BoardNote) onDeleteNote;
  final Future<void> Function(BoardMediaItem, Offset) onMoveMedia;
  final Future<void> Function(BoardMediaItem) onDeleteMedia;
  final Future<void> Function(String, String) onAddString;
  final Future<void> Function(String) onDeleteString;

  @override
  State<InfiniteCorkboardCanvas> createState() => InfiniteCorkboardCanvasState();
}

class InfiniteCorkboardCanvasState extends State<InfiniteCorkboardCanvas> {
  double _gestureStartZoom = 1;
  Offset _gestureWorldFocal = Offset.zero;
  final Map<String, Offset> _pendingNotes = {};
  final Map<String, Offset> _pendingMedia = {};
  String? _selectedEndpoint;
  bool _connectMode = false;
  String? _connectFrom;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_cameraMoved);
  }

  @override
  void didUpdateWidget(covariant InfiniteCorkboardCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_cameraMoved);
      widget.controller.addListener(_cameraMoved);
    }
    for (final note in widget.notes) {
      final p = _pendingNotes[note.id];
      if (p != null && (p.dx - note.x).abs() < 0.01 &&
          (p.dy - note.y).abs() < 0.01) {
        _pendingNotes.remove(note.id);
      }
    }
    for (final item in widget.media) {
      final p = _pendingMedia[item.id];
      if (p != null && (p.dx - item.x).abs() < 0.01 &&
          (p.dy - item.y).abs() < 0.01) {
        _pendingMedia.remove(item.id);
      }
    }
    // If another user deletes the selected sticker, remove stale selection.
    final selection = _selectedEndpoint;
    if (selection != null &&
        !widget.notes.any((note) => 'n:${note.id}' == selection) &&
        !widget.media.any((item) => 'm:${item.id}' == selection)) {
      _selectedEndpoint = null;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_cameraMoved);
    super.dispose();
  }

  void _cameraMoved() {
    if (mounted) setState(() {});
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _run(Future<void> Function() fn) async {
    try {
      await fn();
    } catch (error) {
      _snack('Could not update corkboard: $error');
    }
  }

  bool _canEdit(String createdBy) =>
      createdBy == widget.uid ||
      widget.table.isOwner(widget.uid) ||
      widget.table.isModerator(widget.uid);

  /// Selection is ephemeral UI state and never writes to Firestore.
  void _selectSticker(String endpoint) {
    if (_connectMode) {
      _chooseEndpoint(endpoint);
      return;
    }
    setState(() => _selectedEndpoint = endpoint);
  }

  void _deselect() {
    if (_selectedEndpoint == null && !_connectMode) return;
    setState(() {
      _selectedEndpoint = null;
      _connectMode = false;
      _connectFrom = null;
    });
  }

  void _connectSelected() {
    final chosen = _selectedEndpoint;
    if (chosen == null) return;
    setState(() {
      _selectedEndpoint = null;
      _connectFrom = chosen;
      _connectMode = true;
    });
    _snack('Now tap another sticker to connect them.');
  }

  Offset _notePosition(BoardNote n) => _pendingNotes[n.id] ?? Offset(n.x, n.y);
  Offset _mediaPosition(BoardMediaItem m) => _pendingMedia[m.id] ?? Offset(m.x, m.y);

  void _dragNote(BoardNote note, DragUpdateDetails details) {
    setState(() {
      _selectedEndpoint = 'n:${note.id}';
      _pendingNotes[note.id] =
          _notePosition(note) + details.delta / widget.controller.zoom;
    });
  }

  Future<void> _finishNote(BoardNote note) async {
    final pos = _pendingNotes[note.id];
    if (pos == null) return;
    try {
      await widget.onMoveNote(note, pos);
    } catch (error) {
      if (mounted) setState(() => _pendingNotes.remove(note.id));
      _snack('Could not move note: $error');
    }
  }

  void _dragMedia(BoardMediaItem item, DragUpdateDetails details) {
    setState(() {
      _selectedEndpoint = 'm:${item.id}';
      _pendingMedia[item.id] =
          _mediaPosition(item) + details.delta / widget.controller.zoom;
    });
  }

  Future<void> _finishMedia(BoardMediaItem item) async {
    final pos = _pendingMedia[item.id];
    if (pos == null) return;
    try {
      await widget.onMoveMedia(item, pos);
    } catch (error) {
      if (mounted) setState(() => _pendingMedia.remove(item.id));
      _snack('Could not move image: $error');
    }
  }

  Future<void> _chooseEndpoint(String endpoint) async {
    if (!_connectMode) return;
    if (_connectFrom == null) {
      setState(() => _connectFrom = endpoint);
      _snack('Now tap the sticker you want to connect to.');
      return;
    }
    if (_connectFrom == endpoint) {
      _snack('Choose a different sticker.');
      return;
    }
    final first = _connectFrom!;
    setState(() {
      _connectFrom = null;
      _connectMode = false;
    });
    await _run(() => widget.onAddString(first, endpoint));
  }

  Future<void> _manageStrings() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Corkboard strings')),
            if (widget.strings.isEmpty)
              const ListTile(title: Text('No strings yet.')),
            for (final link in widget.strings)
              ListTile(
                leading: const Icon(Icons.link),
                title: Text('${_endpointLabel(link.source)} → ${_endpointLabel(link.target)}'),
                trailing: _canEdit(link.createdBy)
                    ? IconButton(
                        tooltip: 'Remove string',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          Navigator.pop(sheetContext);
                          await _run(() => widget.onDeleteString(link.id));
                        },
                      )
                    : null,
              ),
          ],
        ),
      ),
    );
  }

  String _endpointLabel(String id) {
    if (id.startsWith('n:')) {
      for (final note in widget.notes) {
        if (note.id == id.substring(2)) return note.title;
      }
    }
    if (id.startsWith('m:')) {
      for (final item in widget.media) {
        if (item.id == id.substring(2)) return item.label;
      }
    }
    return 'Removed sticker';
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final view = Size(constraints.maxWidth, constraints.maxHeight);
        widget.controller.setViewport(view);
        final camera = widget.controller;
        final visible = Rect.fromLTWH(
          camera.origin.dx, camera.origin.dy,
          view.width / camera.zoom, view.height / camera.zoom,
        ).inflate(360 / camera.zoom);

        final notesOnScreen = widget.notes.where((note) {
          final p = _notePosition(note);
          return Rect.fromLTWH(p.dx, p.dy, 220, 184).overlaps(visible);
        }).toList();
        final mediaOnScreen = widget.media.where((item) {
          final p = _mediaPosition(item);
          return Rect.fromLTWH(p.dx, p.dy, item.width, item.height)
              .overlaps(visible);
        }).toList();

        BoardNote? selectedNote;
        BoardMediaItem? selectedMedia;
        final selectedId = _selectedEndpoint;
        if (selectedId != null) {
          for (final note in widget.notes) {
            if (selectedId == 'n:${note.id}') selectedNote = note;
          }
          for (final item in widget.media) {
            if (selectedId == 'm:${item.id}') selectedMedia = item;
          }
        }
        Rect? selectedScreenRect;
        if (selectedNote != null) {
          final position = camera.worldToScreen(_notePosition(selectedNote));
          selectedScreenRect = Rect.fromLTWH(
            position.dx, position.dy, 220 * camera.zoom, 184 * camera.zoom,
          );
        } else if (selectedMedia != null) {
          final position = camera.worldToScreen(_mediaPosition(selectedMedia));
          selectedScreenRect = Rect.fromLTWH(
            position.dx, position.dy,
            selectedMedia.width * camera.zoom,
            selectedMedia.height * camera.zoom,
          );
        }

        final endpoints = <String, Offset>{};
        for (final note in widget.notes) {
          endpoints['n:${note.id}'] =
              _notePosition(note) + const Offset(110, 92);
        }
        for (final item in widget.media) {
          endpoints['m:${item.id}'] =
              _mediaPosition(item) + Offset(item.width / 2, item.height / 2);
        }

        return Listener(
          onPointerSignal: (signal) {
            if (signal is PointerScrollEvent) {
              final anchor = camera.screenToWorld(signal.localPosition);
              final factor = signal.scrollDelta.dy > 0 ? 0.90 : 1.1;
              camera.setView(
                centerAt: anchor,
                newZoom: camera.zoom * factor,
                focalPoint: signal.localPosition,
              );
            }
          },
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _deselect,
                  onScaleStart: (details) {
                    _gestureStartZoom = camera.zoom;
                    _gestureWorldFocal = camera.screenToWorld(details.localFocalPoint);
                  },
                  onScaleUpdate: (details) {
                    camera.setView(
                      centerAt: _gestureWorldFocal,
                      newZoom: _gestureStartZoom * details.scale,
                      focalPoint: details.localFocalPoint,
                    );
                  },
                  child: CustomPaint(
                    painter: _InfiniteDotsPainter(
                      origin: camera.origin, zoom: camera.zoom,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
              // Connections are independent from sticker positions: moving
              // either endpoint immediately redraws its string.
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _CorkboardStringsPainter(
                      links: widget.strings,
                      anchors: endpoints,
                      origin: camera.origin,
                      zoom: camera.zoom,
                    ),
                  ),
                ),
              ),
              for (final note in notesOnScreen)
                Positioned(
                  key: ValueKey('note-${note.id}'),
                  left: camera.worldToScreen(_notePosition(note)).dx,
                  top: camera.worldToScreen(_notePosition(note)).dy,
                  child: SizedBox(
                    width: 220 * camera.zoom,
                    height: 184 * camera.zoom,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: _selectedEndpoint == 'n:${note.id}'
                              ? const Color(0xFF704321)
                              : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: Transform.scale(
                        alignment: Alignment.topLeft,
                        scale: camera.zoom,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _selectSticker('n:${note.id}'),
                          child: WidgetStickyNote(
                            note: note,
                            canEdit: !_connectMode && _canEdit(note.createdBy),
                            canDelete: !_connectMode && _canEdit(note.createdBy),
                            showInlineActions: false,
                            onDragUpdate: (details) => _dragNote(note, details),
                            onDragEnd: () => _finishNote(note),
                            onEdit: () => widget.onEditNote(note),
                            onDelete: () => widget.onDeleteNote(note),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              for (final item in mediaOnScreen)
                Positioned(
                  key: ValueKey('media-${item.id}'),
                  left: camera.worldToScreen(_mediaPosition(item)).dx,
                  top: camera.worldToScreen(_mediaPosition(item)).dy,
                  child: SizedBox(
                    width: item.width * camera.zoom,
                    height: item.height * camera.zoom,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: _selectedEndpoint == 'm:${item.id}'
                              ? const Color(0xFF704321)
                              : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: Transform.scale(
                        alignment: Alignment.topLeft,
                        scale: camera.zoom,
                        child: _BoardMediaSticker(
                          item: item,
                          canEdit: !_connectMode && _canEdit(item.createdBy),
                          showInlineActions: false,
                          onTap: () => _selectSticker('m:${item.id}'),
                          onDrag: (delta) => _dragMedia(item, delta),
                          onDragEnd: () => _finishMedia(item),
                          onDelete: () => _run(() => widget.onDeleteMedia(item)),
                        ),
                      ),
                    ),
                  ),
                ),
              // One floating toolbar follows the selected sticker's
              // current screen position, including while it is dragged.
              if (!_connectMode &&
                  selectedScreenRect != null &&
                  selectedScreenRect.overlaps(Offset.zero & view))
                Positioned(
                  left: (selectedScreenRect.center.dx - 81)
                      .clamp(8.0, (view.width - 170).clamp(8.0, double.infinity))
                      .toDouble(),
                  top: selectedScreenRect.top >= 58
                      ? selectedScreenRect.top - 51
                      : (selectedScreenRect.bottom + 6)
                          .clamp(6.0, (view.height - 50).clamp(6.0, double.infinity))
                          .toDouble(),
                  child: _selectionToolbar(selectedNote, selectedMedia),
                ),
              if (_connectMode)
                Positioned(
                  left: 12,
                  bottom: 46,
                  right: 12,
                  child: Material(
                    color: Theme.of(context).colorScheme.inverseSurface,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _connectFrom == null
                                  ? 'Tap the first sticker to attach the string.'
                                  : 'Tap the second sticker.',
                              style: TextStyle(color: Theme.of(context).colorScheme.onInverseSurface),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Cancel connection',
                            onPressed: () => setState(() {
                              _connectMode = false;
                              _connectFrom = null;
                            }),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              // String management stays accessible, but creating items now
              // happens exclusively through the bottom-center Add button.
              if (widget.strings.isNotEmpty)
                Positioned(
                  left: 12,
                  top: 12,
                  child: IconButton.filledTonal(
                    tooltip: 'Manage connections',
                    onPressed: _manageStrings,
                    icon: const Icon(Icons.link_outlined, size: 20),
                  ),
                ),
              Positioned(
                left: 12,
                bottom: 12,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text('Pan to explore • Pinch/scroll to zoom • ${(camera.zoom * 100).round()}%',
                        style: Theme.of(context).textTheme.labelSmall),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _selectionToolbar(BoardNote? note, BoardMediaItem? media) {
    final canEdit = note != null
        ? _canEdit(note.createdBy)
        : media != null && _canEdit(media.createdBy);

    return Material(
      key: const ValueKey('selected-sticker-toolbar'),
      elevation: 7,
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(13),
      child: SizedBox(
        width: 162,
        height: 44,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (note != null && canEdit)
              IconButton(
                tooltip: 'Edit sticky note',
                icon: const Icon(Icons.edit_outlined, size: 20),
                visualDensity: VisualDensity.compact,
                onPressed: () => widget.onEditNote(note),
              ),
            IconButton(
              tooltip: 'Connect with string',
              icon: const Icon(Icons.timeline_outlined, size: 20),
              visualDensity: VisualDensity.compact,
              onPressed: _connectSelected,
            ),
            if (canEdit)
              IconButton(
                tooltip: 'Delete sticker',
                icon: const Icon(Icons.delete_outline, size: 20),
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  setState(() => _selectedEndpoint = null);
                  if (note != null) {
                    widget.onDeleteNote(note);
                  } else if (media != null) {
                    _run(() => widget.onDeleteMedia(media));
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

}

class _BoardMediaSticker extends StatefulWidget {
  const _BoardMediaSticker({
    required this.item,
    required this.canEdit,
    required this.onDrag,
    required this.onDragEnd,
    required this.onTap,
    required this.onDelete,
    this.showInlineActions = true,
  });

  final BoardMediaItem item;
  final bool canEdit;
  final ValueChanged<DragUpdateDetails> onDrag;
  final VoidCallback onDragEnd;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final bool showInlineActions;

  @override
  State<_BoardMediaSticker> createState() => _BoardMediaStickerState();
}

class _BoardMediaStickerState extends State<_BoardMediaSticker> {
  late Future<Uint8List> _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _data = FirebaseStorage.instance.ref(widget.item.storagePath)
        .getData(10 * 1024 * 1024)
        .then((bytes) => bytes ?? (throw StateError('Image not found.')));
  }

  @override
  void didUpdateWidget(covariant _BoardMediaSticker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.storagePath != widget.item.storagePath) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: widget.item.width,
        height: widget.item.height,
        child: Column(
          children: [
            GestureDetector(
              onTap: widget.onTap,
              onPanUpdate: widget.canEdit ? widget.onDrag : null,
              onPanEnd: widget.canEdit ? (_) => widget.onDragEnd() : null,
              child: Container(
                height: 36,
                color: const Color(0xFFEEDCB6),
                child: Row(
                  children: [
                    if (widget.canEdit)
                      const Icon(Icons.drag_indicator, size: 19),
                    Expanded(
                      child: Text(
                        widget.item.pageNumber == null
                            ? widget.item.label
                            : '${widget.item.label} • p.${widget.item.pageNumber}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    if (widget.canEdit && widget.showInlineActions)
                      IconButton(
                        tooltip: 'Delete media',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: widget.onDelete,
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: GestureDetector(
                onTap: widget.onTap,
                child: FutureBuilder<Uint8List>(
                  future: _data,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Center(child: Icon(Icons.broken_image_outlined));
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return Image.memory(
                      snapshot.data!,
                      width: widget.item.width,
                      height: widget.item.height - 36,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfiniteDotsPainter extends CustomPainter {
  const _InfiniteDotsPainter({required this.origin, required this.zoom});
  final Offset origin;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xFFDFCBAB), BlendMode.src);
    final spacing = 28.0 * zoom;
    // Keep the number of dots bounded even when zoomed very far out.
    if (spacing < 10) return;
    final startX = ((origin.dx / 28).floor() * 28 - origin.dx) * zoom;
    final startY = ((origin.dy / 28).floor() * 28 - origin.dy) * zoom;
    final paint = Paint()..color = const Color(0x665A4632);
    for (var x = startX; x < size.width; x += spacing) {
      for (var y = startY; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1.0, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _InfiniteDotsPainter other) =>
      other.origin != origin || other.zoom != zoom;
}

class _CorkboardStringsPainter extends CustomPainter {
  const _CorkboardStringsPainter({
    required this.links, required this.anchors,
    required this.origin, required this.zoom,
  });

  final List<BoardStringConnection> links;
  final Map<String, Offset> anchors;
  final Offset origin;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF9C3F33)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    for (final link in links) {
      final start = anchors[link.source];
      final end = anchors[link.target];
      if (start == null || end == null) continue;
      final a = (start - origin) * zoom;
      final b = (end - origin) * zoom;
      final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2 + (a.dx - b.dx).abs() * .025);
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(mid.dx, mid.dy, b.dx, b.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CorkboardStringsPainter old) =>
      old.links != links || old.anchors != anchors ||
      old.origin != origin || old.zoom != zoom;
}
