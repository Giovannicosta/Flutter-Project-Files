import 'package:flutter/material.dart';

import '../models/board_note.dart';

/// A note can be moved by dragging its top bar; clicking the pen edits it.
class WidgetStickyNote extends StatelessWidget {
  const WidgetStickyNote({
    super.key,
    required this.note,
    this.width,
    this.height,
    required this.onDragUpdate,
    required this.onDragStart,
    required this.onDragEnd,
    required this.onEdit,
    required this.onDelete,
    this.canEdit = true,
    this.canDelete = true,
    this.selected = false,
    this.showInlineActions = true,
  });

  final BoardNote note;
  final double? width;
  final double? height;
  final ValueChanged<DragUpdateDetails> onDragUpdate;
  final ValueChanged<DragStartDetails> onDragStart;
  final VoidCallback onDragEnd;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final bool canEdit;
  final bool canDelete;
  final bool selected;
  final bool showInlineActions;

  @override
  Widget build(BuildContext context) {
    if (note.documentUrl != null) return _buildDocumentCard();
    return Material(
      elevation: 6,
      color: Color(note.colorValue),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: selected
            ? const BorderSide(color: Color(0xFF8B4E2E), width: 3)
            : BorderSide.none,
      ),
      child: SizedBox(
        width: width ?? note.width,
        height: height ?? note.height,
        child: Column(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: canEdit ? onDragStart : null,
              onPanUpdate: canEdit ? onDragUpdate : null,
              onPanEnd: canEdit ? (_) => onDragEnd() : null,
              child: SizedBox(
                height: 40,
                child: Row(
                  children: [
                    const SizedBox(width: 10),
                    const Icon(Icons.drag_indicator, color: Colors.black54, size: 18),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        note.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold),
                      ),
                    ),
                    if (canEdit && showInlineActions)
                      IconButton(
                        tooltip: 'Edit note',
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_outlined, size: 17, color: Colors.black87),
                        visualDensity: VisualDensity.compact,
                      ),
                    if (canDelete && showInlineActions)
                      PopupMenuButton<String>(
                      tooltip: 'Note actions',
                      icon: const Icon(Icons.more_vert, color: Colors.black87, size: 18),
                      onSelected: (action) {
                        if (action == 'delete') onDelete();
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'delete', child: Text('Delete note')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 12),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Text(
                    note.body,
                    maxLines: 6,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.black87, fontSize: 14, height: 1.35),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDocumentCard() {
    const ink = Color(0xFF174EA6);
    const foldSize = 26.0;
    return Material(
      color: Colors.white,
      elevation: 6,
      clipBehavior: Clip.antiAlias,
      shape: BeveledRectangleBorder(
        borderRadius: const BorderRadius.only(topRight: Radius.circular(foldSize)),
        side: selected
            ? const BorderSide(color: ink, width: 3)
            : const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      child: SizedBox(
        width: width ?? note.width,
        height: height ?? note.height,
        child: Stack(
          children: [
            const Positioned(
              top: 0, right: 0, width: foldSize, height: foldSize,
              child: ColoredBox(color: Color(0xFFBBD4F8)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: canEdit ? onDragStart : null,
              onPanUpdate: canEdit ? onDragUpdate : null,
                      onPanEnd: canEdit ? (_) => onDragEnd() : null,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.description, size: 26, color: ink),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                note.title,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF172B47),
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const Divider(color: Color(0xFFDBE4F1)),
                  const Row(
                    children: [
                      Flexible(
                        child: Text('Open in Google Docs',
                          style: TextStyle(color: ink, fontWeight: FontWeight.w600),
                        ),
                      ),
                      SizedBox(width: 4),
                      Icon(Icons.north_east, size: 16, color: ink),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
