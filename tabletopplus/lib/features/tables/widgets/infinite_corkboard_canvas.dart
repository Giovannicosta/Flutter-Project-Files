import 'dart:typed_data';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../models/board_note.dart';
import '../models/board_canvas_item.dart';
import '../models/table_model.dart';
import 'widget_sticky_note.dart';
import 'table_documents.dart';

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
    required this.onMoveNote,
    required this.onResizeNote,
    required this.onSetNoteLayer,
    required this.onEditNote,
    required this.onDeleteNote,
    required this.onMoveMedia,
    required this.onResizeMedia,
    required this.onSetMediaLayer,
    required this.onLoadMediaBytes,
    required this.onDeleteMedia,
    required this.onAddString,
    required this.onDeleteString,
    required this.onSetStringColor,
    required this.onSetStringPlacement,
  });

  final InfiniteBoardController controller;
  final TableModel table;
  final String uid;
  final List<BoardNote> notes;
  final List<BoardMediaItem> media;
  final List<BoardStringConnection> strings;
  final Future<void> Function(BoardNote, Offset) onMoveNote;
  final Future<void> Function(BoardNote, Size) onResizeNote;
  final Future<void> Function(BoardNote, int) onSetNoteLayer;
  final void Function(BoardNote) onEditNote;
  final void Function(BoardNote) onDeleteNote;
  final Future<void> Function(BoardMediaItem, Offset) onMoveMedia;
  final Future<void> Function(BoardMediaItem, Size) onResizeMedia;
  final Future<void> Function(BoardMediaItem, int) onSetMediaLayer;
  final Future<Uint8List> Function(BoardMediaItem) onLoadMediaBytes;
  final Future<void> Function(BoardMediaItem) onDeleteMedia;
  final Future<void> Function(String, String) onAddString;
  final Future<void> Function(String) onDeleteString;
  final Future<void> Function(BoardStringConnection, int) onSetStringColor;
  final Future<void> Function(BoardStringConnection, bool) onSetStringPlacement;

  @override
  State<InfiniteCorkboardCanvas> createState() => InfiniteCorkboardCanvasState();
}

class InfiniteCorkboardCanvasState extends State<InfiniteCorkboardCanvas> {
  double _gestureStartZoom = 1;
  Offset _gestureWorldFocal = Offset.zero;
  final Map<String, Offset> _pendingNotes = {};
  final Map<String, Offset> _pendingMedia = {};
  final Map<String, Size> _pendingNoteSizes = {};
  final Map<String, Size> _pendingMediaSizes = {};
  final Map<String, Offset> _dragScreenPositions = {};
  bool _connectMode = false;
  String? _connectFrom;
  String? _selectedEndpoint;
  String? _selectedStringId;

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
      final size = _pendingNoteSizes[note.id];
      if (size != null &&
          (size.width - note.width).abs() < 0.01 &&
          (size.height - note.height).abs() < 0.01) {
        _pendingNoteSizes.remove(note.id);
      }
    }
    for (final item in widget.media) {
      final p = _pendingMedia[item.id];
      if (p != null && (p.dx - item.x).abs() < 0.01 &&
          (p.dy - item.y).abs() < 0.01) {
        _pendingMedia.remove(item.id);
      }
      final size = _pendingMediaSizes[item.id];
      if (size != null &&
          (size.width - item.width).abs() < 0.01 &&
          (size.height - item.height).abs() < 0.01) {
        _pendingMediaSizes.remove(item.id);
      }
    }
    // An item removed by another collaborator cannot remain selected.
    if (_selectedEndpoint != null &&
        !widget.notes.any((note) => 'n:${note.id}' == _selectedEndpoint) &&
        !widget.media.any((item) => 'm:${item.id}' == _selectedEndpoint)) {
      _selectedEndpoint = null;
    }
    if (_selectedStringId != null &&
        !widget.strings.any((link) => link.id == _selectedStringId)) {
      _selectedStringId = null;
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

  Offset _notePosition(BoardNote n) => _pendingNotes[n.id] ?? Offset(n.x, n.y);
  Offset _mediaPosition(BoardMediaItem m) => _pendingMedia[m.id] ?? Offset(m.x, m.y);
  Size _noteSize(BoardNote n) =>
      _pendingNoteSizes[n.id] ?? Size(n.width, n.height);
  Size _mediaSize(BoardMediaItem m) =>
      _pendingMediaSizes[m.id] ?? Size(m.width, m.height);

  void _resizeNote(BoardNote note, DragUpdateDetails details) {
    final size = _noteSize(note);
    final delta = details.delta / widget.controller.zoom;
    setState(() {
      _pendingNoteSizes[note.id] = Size(
        (size.width + delta.dx).clamp(160.0, 900.0).toDouble(),
        (size.height + delta.dy).clamp(140.0, 900.0).toDouble(),
      );
    });
  }

  Future<void> _finishNoteResize(BoardNote note) async {
    final size = _pendingNoteSizes[note.id];
    if (size == null) return;
    try {
      await widget.onResizeNote(note, size);
    } catch (error) {
      if (mounted) setState(() => _pendingNoteSizes.remove(note.id));
      _snack('Could not resize note: $error');
    }
  }

  void _resizeMedia(BoardMediaItem media, DragUpdateDetails details) {
    final size = _mediaSize(media);
    final delta = details.delta / widget.controller.zoom;
    setState(() {
      _pendingMediaSizes[media.id] = Size(
        (size.width + delta.dx).clamp(110.0, 900.0).toDouble(),
        (size.height + delta.dy).clamp(100.0, 900.0).toDouble(),
      );
    });
  }

  Future<void> _finishMediaResize(BoardMediaItem media) async {
    final size = _pendingMediaSizes[media.id];
    if (size == null) return;
    try {
      await widget.onResizeMedia(media, size);
    } catch (error) {
      if (mounted) setState(() => _pendingMediaSizes.remove(media.id));
      _snack('Could not resize image: $error');
    }
  }

  void _startDrag(String endpoint, Offset screenPosition) {
    _dragScreenPositions[endpoint] = screenPosition;
  }

  Offset _dragDelta(String endpoint, DragUpdateDetails details) {
    // globalPosition is always physical screen space. Using details.delta
    // inside Transform.scale caused zoom to be applied a second time.
    final previous = _dragScreenPositions[endpoint];
    _dragScreenPositions[endpoint] = details.globalPosition;
    if (previous == null) return Offset.zero;
    return (details.globalPosition - previous) / widget.controller.zoom;
  }

  void _dragNote(BoardNote note, DragUpdateDetails details) {
    final delta = _dragDelta('n:${note.id}', details);
    if (delta == Offset.zero) return;
    setState(() {
      _pendingNotes[note.id] = _notePosition(note) + delta;
    });
  }

  Future<void> _finishNote(BoardNote note) async {
    _dragScreenPositions.remove('n:${note.id}');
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
    final delta = _dragDelta('m:${item.id}', details);
    if (delta == Offset.zero) return;
    setState(() {
      _pendingMedia[item.id] = _mediaPosition(item) + delta;
    });
  }

  Future<void> _finishMedia(BoardMediaItem item) async {
    _dragScreenPositions.remove('m:${item.id}');
    final pos = _pendingMedia[item.id];
    if (pos == null) return;
    try {
      await widget.onMoveMedia(item, pos);
    } catch (error) {
      if (mounted) setState(() => _pendingMedia.remove(item.id));
      _snack('Could not move image: $error');
    }
  }

  void _clearSelection() {
    if (_selectedEndpoint == null &&
        _selectedStringId == null && !_connectMode) return;
    setState(() {
      _selectedEndpoint = null;
      _selectedStringId = null;
      _connectMode = false;
      _connectFrom = null;
    });
  }

  void _selectSticker(String endpoint) {
    if (_connectMode) {
      _chooseEndpoint(endpoint);
    } else {
      setState(() {
        _selectedEndpoint = endpoint;
        _selectedStringId = null;
      });
    }
  }

  void _beginConnection() {
    final selected = _selectedEndpoint;
    if (selected == null) return;
    setState(() {
      _connectMode = true;
      _connectFrom = selected;
      _selectedEndpoint = null;
      _selectedStringId = null;
    });
    _snack('Tap another sticker to connect a string.');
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
    final alreadyConnected = widget.strings.any((link) =>
        (link.source == first && link.target == endpoint) ||
        (link.source == endpoint && link.target == first));
    setState(() {
      _connectFrom = null;
      _connectMode = false;
    });
    if (alreadyConnected) {
      _snack('Those stickers already have a connection.');
      return;
    }
    await _run(() => widget.onAddString(first, endpoint));
  }

  Future<void> _reorderSelectedSticker({required bool bringToFront}) async {
    final selected = _selectedEndpoint;
    if (selected == null) return;

    BoardNote? selectedNote;
    BoardMediaItem? selectedMedia;
    for (final note in widget.notes) {
      if ('n:${note.id}' == selected) selectedNote = note;
    }
    for (final item in widget.media) {
      if ('m:${item.id}' == selected) selectedMedia = item;
    }
    if (selectedNote == null && selectedMedia == null) return;
    final creator = selectedNote?.createdBy ?? selectedMedia!.createdBy;
    if (!_canEdit(creator)) return;

    final allLayers = <int>[
      for (final note in widget.notes) note.zIndex,
      for (final item in widget.media) item.zIndex,
    ];
    if (allLayers.isEmpty) return;
    final extreme = bringToFront
        ? allLayers.reduce(math.max)
        : allLayers.reduce(math.min);
    final next = (extreme + (bringToFront ? 1 : -1))
        .clamp(-1000000000, 1000000000).toInt();
    if (selectedNote != null) {
      await _run(() => widget.onSetNoteLayer(selectedNote!, next));
    } else if (selectedMedia != null) {
      await _run(() => widget.onSetMediaLayer(selectedMedia!, next));
    }
  }

  Future<void> _chooseStringColor(BoardStringConnection link) async {
    if (!_canEdit(link.createdBy)) return;
    final color = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('String color',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text('Choose a color for this connection.'),
              const SizedBox(height: 20),
              Wrap(
                spacing: 15,
                runSpacing: 15,
                children: [
                  for (final value in boardStringColors)
                    InkWell(
                      key: ValueKey('string-color-$value'),
                      onTap: () => Navigator.pop(sheetContext, value),
                      borderRadius: BorderRadius.circular(30),
                      child: Tooltip(
                        message: value == link.colorValue ? 'Current color' : 'Set string color',
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: Color(value),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: value == link.colorValue
                                  ? const Color(0xFFFFD15C)
                                  : const Color(0xFFBDB5A7),
                              width: value == link.colorValue ? 4 : 1,
                            ),
                          ),
                          child: value == link.colorValue
                              ? const Icon(Icons.check, color: Colors.white)
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (color == null || !mounted || color == link.colorValue) return;
    await _run(() => widget.onSetStringColor(link, color));
  }

  Future<void> _toggleStringPlacement(BoardStringConnection link) async {
    if (!_canEdit(link.createdBy)) return;
    await _run(() => widget.onSetStringPlacement(link, !link.onTop));
  }

  Future<void> _deleteSelectedString(BoardStringConnection link) async {
    if (!_canEdit(link.createdBy)) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove connection?'),
        content: Text('Remove the string from ${_endpointLabel(link.source)} to ${_endpointLabel(link.target)}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove string'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() => _selectedStringId = null);
    await _run(() => widget.onDeleteString(link.id));
  }

  Future<void> manageConnections() async {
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
                leading: Icon(Icons.timeline, color: Color(link.colorValue)),
                title: Text('${_endpointLabel(link.source)} → ${_endpointLabel(link.target)}'),
                subtitle: Text(link.onTop
                    ? 'In front of stickers' : 'Behind stickers'),
                trailing: _canEdit(link.createdBy)
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: link.onTop
                                ? 'Send string behind stickers'
                                : 'Bring string above stickers',
                            icon: Icon(link.onTop
                                ? Icons.flip_to_back
                                : Icons.flip_to_front),
                            onPressed: () {
                              Navigator.pop(sheetContext);
                              _toggleStringPlacement(link);
                            },
                          ),
                          IconButton(
                            tooltip: 'Change string color',
                            icon: const Icon(Icons.palette_outlined),
                            onPressed: () {
                              Navigator.pop(sheetContext);
                              _chooseStringColor(link);
                            },
                          ),
                          IconButton(
                            tooltip: 'Remove string',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () {
                              Navigator.pop(sheetContext);
                              _deleteSelectedString(link);
                            },
                          ),
                        ],
                      )
                    : null,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _previewMedia(BoardMediaItem item) async {
    final bytes = widget.onLoadMediaBytes(item);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(dialogContext).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close preview',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(dialogContext),
                  ),
                ],
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.72,
                ),
                child: FutureBuilder<Uint8List?>(
                  future: bytes,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          'Could not load this sticker: ${snapshot.error}',
                          textAlign: TextAlign.center,
                        ),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Padding(
                        padding: EdgeInsets.all(30),
                        child: CircularProgressIndicator(),
                      );
                    }
                    return InteractiveViewer(
                      child: Image.memory(
                        snapshot.data!,
                        fit: BoxFit.contain,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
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
          return Rect.fromLTWH(p.dx, p.dy,
              _noteSize(note).width, _noteSize(note).height).overlaps(visible);
        }).toList();
        final mediaOnScreen = widget.media.where((item) {
          final p = _mediaPosition(item);
          return Rect.fromLTWH(p.dx, p.dy,
              _mediaSize(item).width, _mediaSize(item).height)
              .overlaps(visible);
        }).toList();

        final orderedStickers =
            <({BoardNote? note, BoardMediaItem? media, int depth, int order})>[
          for (var i = 0; i < notesOnScreen.length; i++)
            (note: notesOnScreen[i], media: null,
             depth: notesOnScreen[i].zIndex, order: i),
          for (var i = 0; i < mediaOnScreen.length; i++)
            (note: null, media: mediaOnScreen[i],
             depth: mediaOnScreen[i].zIndex, order: notesOnScreen.length + i),
        ]..sort((a, b) {
          final z = a.depth.compareTo(b.depth);
          return z != 0 ? z : a.order.compareTo(b.order);
        });

        final behindStrings = widget.strings
            .where((link) => !link.onTop).toList();
        final frontStrings = widget.strings
            .where((link) => link.onTop).toList();

        final endpoints = <String, Offset>{};
        for (final note in widget.notes) {
          endpoints['n:${note.id}'] =
              _notePosition(note) + Offset(_noteSize(note).width / 2, 0);
        }
        for (final item in widget.media) {
          endpoints['m:${item.id}'] =
              _mediaPosition(item) + Offset(_mediaSize(item).width / 2, 0);
        }

        BoardNote? activeNote;
        BoardMediaItem? activeMedia;
        for (final note in widget.notes) {
          if (_selectedEndpoint == 'n:${note.id}') {
            activeNote = note;
            break;
          }
        }
        for (final item in widget.media) {
          if (_selectedEndpoint == 'm:${item.id}') {
            activeMedia = item;
            break;
          }
        }
        final selectionWorld = activeNote != null
            ? _notePosition(activeNote)
            : activeMedia != null
                ? _mediaPosition(activeMedia)
                : null;
        final selectionScreen = selectionWorld == null
            ? null
            : camera.worldToScreen(selectionWorld);
        final selectedSize = activeNote != null
            ? _noteSize(activeNote)
            : activeMedia != null
                ? _mediaSize(activeMedia)
                : Size.zero;
        final selectedHeight = selectedSize.height * camera.zoom;
        final selectedWidth = selectedSize.width * camera.zoom;
        final canChangeSelection = activeNote != null
            ? _canEdit(activeNote.createdBy)
            : activeMedia != null && _canEdit(activeMedia.createdBy);
        final selectedOnScreen = selectionScreen != null &&
            selectionScreen.dx < view.width &&
            selectionScreen!.dy < view.height &&
            selectionScreen.dx > -300 &&
            selectionScreen!.dy + selectedHeight > 0;

        BoardStringConnection? selectedString;
        for (final link in widget.strings) {
          if (link.id == _selectedStringId) {
            selectedString = link;
            break;
          }
        }
        final selectedStringPoint = selectedString == null
            ? null
            : _CorkboardStringsPainter.midpoint(
                selectedString, endpoints, camera.origin, camera.zoom);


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
                  onTap: _clearSelection,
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
              // Behind-layer connections are painted first, underneath cards.
              _buildStringsLayer(behindStrings, endpoints, camera),
              // Shared z-index ordering across notes, documents and images.
              for (final sticker in orderedStickers)
                if (sticker.note != null)
                  _buildPositionedNote(sticker.note!, camera)
                else
                  _buildPositionedMedia(sticker.media!, camera),
              // Front-layer strings are painted last, above every sticker.
              _buildStringsLayer(frontStrings, endpoints, camera),
              // Corner resize handle belongs to the selected sticker and
              // remains touch-friendly at any camera zoom level.
              if (selectedOnScreen && canChangeSelection && !_connectMode)
                Positioned(
                  left: (selectionScreen!.dx + selectedWidth - 24)
                      .clamp(4.0, (view.width - 40).clamp(4.0, double.infinity))
                      .toDouble(),
                  top: (selectionScreen!.dy + selectedHeight - 24)
                      .clamp(4.0, (view.height - 40).clamp(4.0, double.infinity))
                      .toDouble(),
                  child: Tooltip(
                    message: 'Drag to resize sticker',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanUpdate: (details) {
                        if (activeNote != null) {
                          _resizeNote(activeNote, details);
                        } else if (activeMedia != null) {
                          _resizeMedia(activeMedia, details);
                        }
                      },
                      onPanEnd: (_) {
                        if (activeNote != null) {
                          _finishNoteResize(activeNote);
                        } else if (activeMedia != null) {
                          _finishMediaResize(activeMedia);
                        }
                      },
                      child: Material(
                        color: const Color(0xFF172C49),
                        elevation: 6,
                        borderRadius: BorderRadius.circular(11),
                        child: const SizedBox(
                          width: 40,
                          height: 40,
                          child: Icon(Icons.open_in_full,
                              size: 20, color: Color(0xFFFFF0BD)),
                        ),
                      ),
                    ),
                  ),
                ),
              // Contextual actions stay attached to the selected sticker's
              // visible screen position, not to the underlying world bitmap.
              if (selectedOnScreen && !_connectMode)
                Positioned(
                  left: selectionScreen!.dx.clamp(
                    8.0,
                    (view.width - 270).clamp(8.0, double.infinity).toDouble(),
                  ).toDouble(),
                  top: (selectionScreen!.dy >= 56
                          ? selectionScreen!.dy - 51
                          : selectionScreen!.dy + selectedHeight + 7)
                      .clamp(
                        8.0,
                        (view.height - 51).clamp(8.0, double.infinity).toDouble(),
                      )
                      .toDouble(),
                  child: Material(
                    key: const ValueKey('selected-sticker-actions'),
                    color: const Color(0xFFFFF8EC),
                    elevation: 7,
                    shadowColor: const Color(0x552F241B),
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (activeNote != null && canChangeSelection)
                            _selectionButton(
                              icon: Icons.edit_outlined,
                              tooltip: 'Edit note',
                              onPressed: () => widget.onEditNote(activeNote!),
                            ),
                          if (activeMedia != null)
                            _selectionButton(
                              icon: Icons.zoom_in,
                              tooltip: 'Preview image',
                              onPressed: () => _previewMedia(activeMedia!),
                            ),
                          _selectionButton(
                            icon: Icons.timeline_outlined,
                            tooltip: 'Connect with string',
                            onPressed: _beginConnection,
                          ),
                          if (canChangeSelection)
                            _selectionButton(
                              icon: Icons.flip_to_front,
                              tooltip: 'Bring sticker to front',
                              onPressed: () =>
                                  _reorderSelectedSticker(bringToFront: true),
                            ),
                          if (canChangeSelection)
                            _selectionButton(
                              icon: Icons.flip_to_back,
                              tooltip: 'Send sticker to back',
                              onPressed: () =>
                                  _reorderSelectedSticker(bringToFront: false),
                            ),
                          if (canChangeSelection)
                            _selectionButton(
                              icon: Icons.delete_outline,
                              tooltip: 'Delete sticker',
                              onPressed: () {
                                final note = activeNote;
                                final item = activeMedia;
                                _clearSelection();
                                if (note != null) {
                                  widget.onDeleteNote(note);
                                } else if (item != null) {
                                  _run(() => widget.onDeleteMedia(item));
                                }
                              },
                            ),
                          _selectionButton(
                            icon: Icons.close,
                            tooltip: 'Deselect sticker',
                            onPressed: _clearSelection,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (selectedString != null &&
                  selectedStringPoint != null && !_connectMode)
                Positioned(
                  left: selectedStringPoint.dx.clamp(
                    8.0, (view.width - 184).clamp(8.0, double.infinity),
                  ).toDouble(),
                  top: (selectedStringPoint.dy - 60).clamp(
                    8.0, (view.height - 52).clamp(8.0, double.infinity),
                  ).toDouble(),
                  child: Material(
                    key: const ValueKey('selected-string-actions'),
                    color: const Color(0xFFFFF8EC),
                    elevation: 9,
                    borderRadius: BorderRadius.circular(13),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 18,
                            height: 18,
                            margin: const EdgeInsets.symmetric(horizontal: 7),
                            decoration: BoxDecoration(
                              color: Color(selectedString.colorValue),
                              shape: BoxShape.circle,
                              border: Border.all(color: const Color(0xFFBDAE99)),
                            ),
                          ),
                          if (_canEdit(selectedString.createdBy))
                            _selectionButton(
                              icon: Icons.palette_outlined,
                              tooltip: 'Change string color',
                              onPressed: () => _chooseStringColor(selectedString!),
                            ),
                          if (_canEdit(selectedString.createdBy))
                            _selectionButton(
                              icon: selectedString.onTop
                                  ? Icons.flip_to_back
                                  : Icons.flip_to_front,
                              tooltip: selectedString.onTop
                                  ? 'Send string behind stickers'
                                  : 'Bring string above stickers',
                              onPressed: () =>
                                  _toggleStringPlacement(selectedString!),
                            ),
                          if (_canEdit(selectedString.createdBy))
                            _selectionButton(
                              icon: Icons.delete_outline,
                              tooltip: 'Remove connection',
                              onPressed: () => _deleteSelectedString(selectedString!),
                            ),
                          _selectionButton(
                            icon: Icons.close,
                            tooltip: 'Deselect connection',
                            onPressed: _clearSelection,
                          ),
                        ],
                      ),
                    ),
                  ),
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
                    child: Text('Pan to explore • Select a sticker to resize • Pinch/scroll to zoom • ${(camera.zoom * 100).round()}%',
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

  Widget _buildStringsLayer(
    List<BoardStringConnection> links,
    Map<String, Offset> endpoints,
    InfiniteBoardController camera,
  ) {
    if (links.isEmpty) return const SizedBox.shrink();
    final painter = _CorkboardStringsPainter(
      links: links,
      anchors: endpoints,
      origin: camera.origin,
      zoom: camera.zoom,
      selectedId: _selectedStringId,
    );
    if (_connectMode) {
      return Positioned.fill(
        child: IgnorePointer(child: CustomPaint(painter: painter)),
      );
    }
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.deferToChild,
        onTapUp: (details) {
          final link = _CorkboardStringsPainter.findStringAt(
            links, endpoints, camera.origin, camera.zoom,
            details.localPosition,
          );
          if (link != null) {
            setState(() {
              _selectedStringId = link.id;
              _selectedEndpoint = null;
            });
          }
        },
        child: CustomPaint(painter: painter),
      ),
    );
  }

  Widget _buildPositionedNote(BoardNote note, InfiniteBoardController camera) => Positioned(
                  key: ValueKey('note-${note.id}'),
                  left: camera.worldToScreen(_notePosition(note)).dx,
                  top: camera.worldToScreen(_notePosition(note)).dy,
                  child: SizedBox(
                    width: _noteSize(note).width * camera.zoom,
                    height: _noteSize(note).height * camera.zoom,
                    child: OverflowBox(
                      alignment: Alignment.topLeft,
                      minWidth: _noteSize(note).width,
                      maxWidth: _noteSize(note).width,
                      minHeight: _noteSize(note).height,
                      maxHeight: _noteSize(note).height,
                      child: Transform.scale(
                        alignment: Alignment.topLeft,
                        scale: camera.zoom,
                        child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          final url = note.documentUrl;
                          if (!_connectMode && url != null) {
                            openTableDocument(context, url);
                          } else {
                            _selectSticker('n:${note.id}');
                          }
                        },
                        onLongPress: note.documentUrl != null && !_connectMode
                            ? () => _selectSticker('n:${note.id}')
                            : null,
                        child: WidgetStickyNote(
                          note: note,
                          width: _noteSize(note).width,
                          height: _noteSize(note).height,
                          selected: _selectedEndpoint == 'n:${note.id}',
                          showInlineActions: false,
                          canEdit: !_connectMode && _canEdit(note.createdBy),
                          canDelete: !_connectMode && _canEdit(note.createdBy),
                          onDragStart: (details) => _startDrag('n:${note.id}', details.globalPosition),
                          onDragUpdate: (details) => _dragNote(note, details),
                          onDragEnd: () => _finishNote(note),
                          onEdit: () => widget.onEditNote(note),
                          onDelete: () => widget.onDeleteNote(note),
                        ),
                      ),
                    ),
                    ),
                  ),
                );

  Widget _buildPositionedMedia(BoardMediaItem item, InfiniteBoardController camera) => Positioned(
                  key: ValueKey('media-${item.id}'),
                  left: camera.worldToScreen(_mediaPosition(item)).dx,
                  top: camera.worldToScreen(_mediaPosition(item)).dy,
                  child: SizedBox(
                    width: _mediaSize(item).width * camera.zoom,
                    height: _mediaSize(item).height * camera.zoom,
                    child: OverflowBox(
                      alignment: Alignment.topLeft,
                      minWidth: _mediaSize(item).width,
                      maxWidth: _mediaSize(item).width,
                      minHeight: _mediaSize(item).height,
                      maxHeight: _mediaSize(item).height,
                      child: Transform.scale(
                        alignment: Alignment.topLeft,
                        scale: camera.zoom,
                        child: _BoardMediaSticker(
                        item: item,
                        width: _mediaSize(item).width,
                        height: _mediaSize(item).height,
                        selected: _selectedEndpoint == 'm:${item.id}',
                        canEdit: !_connectMode && _canEdit(item.createdBy),
                        onTap: () => _selectSticker('m:${item.id}'),
                        onDragStart: (details) => _startDrag('m:${item.id}', details.globalPosition),
                        onDrag: (delta) => _dragMedia(item, delta),
                        onDragEnd: () => _finishMedia(item),
                        loadBytes: () => widget.onLoadMediaBytes(item),
                      ),
                    ),
                    ),
                  ),
                );

  Widget _selectionButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      icon: Icon(icon, size: 19),
      tooltip: tooltip,
      color: const Color(0xFF65442F),
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      padding: const EdgeInsets.all(7),
      onPressed: onPressed,
    );
  }
}


class _BoardMediaSticker extends StatefulWidget {
  const _BoardMediaSticker({
    required this.item,
    required this.width,
    required this.height,
    required this.loadBytes,
    required this.canEdit,
    this.selected = false,
    required this.onDrag,
    required this.onDragStart,
    required this.onDragEnd,
    required this.onTap,
  });

  final BoardMediaItem item;
  final double width;
  final double height;
  final Future<Uint8List> Function() loadBytes;
  final bool canEdit;
  final bool selected;
  final ValueChanged<DragUpdateDetails> onDrag;
  final ValueChanged<DragStartDetails> onDragStart;
  final VoidCallback onDragEnd;
  final VoidCallback onTap;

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
    _data = widget.loadBytes();
  }

  @override
  void didUpdateWidget(covariant _BoardMediaSticker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.item.contentSource != widget.item.contentSource) {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onPanStart: widget.canEdit ? widget.onDragStart : null,
        onPanUpdate: widget.canEdit ? widget.onDrag : null,
        onPanEnd: widget.canEdit ? (_) => widget.onDragEnd() : null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Only the image itself is displayed: no title bar, card or HUD.
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: FutureBuilder<Uint8List>(
                future: _data,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Tooltip(
                      message: '${snapshot.error}',
                      child: const Center(
                        child: Icon(Icons.broken_image_outlined),
                      ),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(),
                    );
                  }
                  return Image.memory(
                    snapshot.data!,
                    width: widget.width,
                    height: widget.height,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.medium,
                  );
                },
              ),
            ),
            if (widget.selected)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xFF8B4E2E),
                        width: 3,
                      ),
                    ),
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

/// Paints on top of every sticker. Hit testing is constrained to visible
/// curves, allowing taps and drag gestures elsewhere to reach the stickers.
class _CorkboardStringsPainter extends CustomPainter {
  const _CorkboardStringsPainter({
    required this.links,
    required this.anchors,
    required this.origin,
    required this.zoom,
    required this.selectedId,
  });

  final List<BoardStringConnection> links;
  final Map<String, Offset> anchors;
  final Offset origin;
  final double zoom;
  final String? selectedId;

  static Path? pathFor(
    BoardStringConnection link,
    Map<String, Offset> anchors,
    Offset origin,
    double zoom,
  ) {
    final start = anchors[link.source];
    final end = anchors[link.target];
    if (start == null || end == null) return null;
    final a = (start - origin) * zoom;
    final b = (end - origin) * zoom;
    final control = Offset(
      (a.dx + b.dx) / 2,
      (a.dy + b.dy) / 2 + (a.dx - b.dx).abs() * .025,
    );
    return Path()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(control.dx, control.dy, b.dx, b.dy);
  }

  static Offset? midpoint(
    BoardStringConnection link,
    Map<String, Offset> anchors,
    Offset origin,
    double zoom,
  ) {
    final path = pathFor(link, anchors, origin, zoom);
    if (path == null) return null;
    for (final metric in path.computeMetrics()) {
      return metric.getTangentForOffset(metric.length / 2)?.position;
    }
    return null;
  }

  static BoardStringConnection? findStringAt(
    List<BoardStringConnection> links,
    Map<String, Offset> anchors,
    Offset origin,
    double zoom,
    Offset position,
  ) {
    // Last drawn string wins when curves overlap.
    for (final link in links.reversed) {
      final path = pathFor(link, anchors, origin, zoom);
      if (path == null) continue;
      for (final metric in path.computeMetrics()) {
        final samples = math.max(14, (metric.length / 8).ceil());
        Offset? previous;
        for (var index = 0; index <= samples; index++) {
          final tangent = metric.getTangentForOffset(
            metric.length * index / samples,
          );
          final current = tangent?.position;
          if (current == null) continue;
          if ((current - position).distance <= 13) return link;
          if (previous != null) {
            final segment = current - previous;
            final lengthSquared = segment.distanceSquared;
            final t = lengthSquared <= 0.0001
                ? 0.0
                : ((position - previous).dx * segment.dx +
                    (position - previous).dy * segment.dy) /
                    lengthSquared;
            final projected = previous + segment * t.clamp(0.0, 1.0).toDouble();
            if ((projected - position).distance <= 13) return link;
          }
          previous = current;
        }
      }
    }
    return null;
  }

  @override
  bool? hitTest(Offset position) =>
      findStringAt(links, anchors, origin, zoom, position) != null;

  @override
  void paint(Canvas canvas, Size size) {
    for (final link in links) {
      final path = pathFor(link, anchors, origin, zoom);
      if (path == null) continue;
      final selected = link.id == selectedId;
      if (selected) {
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xFFFFF5D9)
            ..strokeWidth = 8.0
            ..strokeCap = StrokeCap.round
            ..style = PaintingStyle.stroke,
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = Color(link.colorValue)
          ..strokeWidth = selected ? 4.5 : 3.0
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CorkboardStringsPainter old) =>
      old.links != links || old.anchors != anchors ||
      old.origin != origin || old.zoom != zoom ||
      old.selectedId != selectedId;
}
