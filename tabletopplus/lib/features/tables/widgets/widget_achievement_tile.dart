import 'package:flutter/material.dart';

import '../models/table_achievement.dart';

/// Shared campaign milestone. A swipe left reveals the original
/// Complete/Undo and Delete actions; the menu button offers the same actions
/// to users who do not discover the swipe gesture.
class AchievementTile extends StatefulWidget {
  const AchievementTile({
    super.key,
    required this.achievement,
    this.actionsOpen = false,
    this.onActionsChanged,
    this.onToggleCompletion,
    this.onDelete,
  });

  final TableAchievement achievement;
  final bool actionsOpen;
  final ValueChanged<bool>? onActionsChanged;
  final VoidCallback? onToggleCompletion;
  final VoidCallback? onDelete;

  @override
  State<AchievementTile> createState() => _AchievementTileState();
}

class _AchievementTileState extends State<AchievementTile> {
  static const double _actionsWidth = 168;
  static const double _swipeThreshold = 28;
  double _dragDistance = 0;

  @override
  Widget build(BuildContext context) {
    final achievement = widget.achievement;
    final completed = achievement.completed;
    final canManage = widget.onActionsChanged != null;
    const navy = Color(0xFF172C49);
    const brown = Color(0xFF78543B);
    final accent = completed
        ? const Color(0xFF347453)
        : const Color(0xFF9E7742);
    final cardColor = completed
        ? const Color(0xFFFFFDF4)
        : Colors.white;

    final tile = AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: completed
              ? const Color(0xFFE1CCA0)
              : const Color(0xFFE8DCC8),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 66,
              height: 75,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: completed
                    ? const Color(0xFFFFE9AB)
                    : const Color(0xFFF3EDE1),
                borderRadius: BorderRadius.circular(13),
              ),
              child: _AchievementTrophy(completed: completed),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          achievement.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            height: 1.24,
                            fontWeight: FontWeight.w800,
                            color: navy,
                          ),
                        ),
                      ),
                      if (canManage)
                        IconButton(
                          tooltip: 'Achievement options: complete or delete',
                          onPressed: () =>
                              widget.onActionsChanged?.call(!widget.actionsOpen),
                          icon: Icon(
                            widget.actionsOpen
                                ? Icons.close
                                : Icons.more_horiz_rounded,
                            color: brown,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  if (achievement.body.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      achievement.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: Color(0xFF736651),
                      ),
                    ),
                  ],
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      Icon(
                        completed
                            ? Icons.verified_rounded
                            : Icons.lock_clock_outlined,
                        size: 15,
                        color: accent,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        completed ? 'UNLOCKED' : 'TO UNLOCK',
                        style: TextStyle(
                          fontSize: 10,
                          letterSpacing: 0.65,
                          fontWeight: FontWeight.w900,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final onActionsChanged = widget.onActionsChanged;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: onActionsChanged == null
            ? tile
            : Stack(
                children: [
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    width: _actionsWidth,
                    child: ExcludeFocus(
                      excluding: !widget.actionsOpen,
                      child: ExcludeSemantics(
                        excluding: !widget.actionsOpen,
                        child: IgnorePointer(
                          ignoring: !widget.actionsOpen,
                          child: ColoredBox(
                            color: const Color(0xFFF2E4CD),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: TextButton(
                                    onPressed: widget.onToggleCompletion,
                                    child: Text(
                                      completed ? 'Undo' : 'Complete',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: navy,
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: TextButton(
                                    onPressed: widget.onDelete,
                                    style: TextButton.styleFrom(
                                      foregroundColor: const Color(0xFFA43D35),
                                    ),
                                    child: const Text(
                                      'Delete',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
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
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    transform: Matrix4.translationValues(
                      widget.actionsOpen ? -_actionsWidth : 0,
                      0,
                      0,
                    ),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragStart: (_) => _dragDistance = 0,
                      onHorizontalDragUpdate: (details) =>
                          _dragDistance += details.delta.dx,
                      onHorizontalDragEnd: (details) {
                        final velocity = details.primaryVelocity ?? 0;
                        if (_dragDistance < -_swipeThreshold || velocity < -300) {
                          onActionsChanged(true);
                        } else if (_dragDistance > _swipeThreshold ||
                            velocity > 300) {
                          onActionsChanged(false);
                        }
                      },
                      child: tile,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _AchievementTrophy extends StatelessWidget {
  const _AchievementTrophy({required this.completed});

  final bool completed;

  @override
  Widget build(BuildContext context) {
    final trophy = Image.asset(
      'images/trophy.png',
      width: 43,
      height: 43,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => const Icon(
        Icons.emoji_events,
        size: 43,
        color: Color(0xFFCC9200),
      ),
    );
    return Semantics(
      label: completed ? 'Achievement unlocked' : 'Achievement not unlocked',
      child: ExcludeSemantics(
        child: completed
            ? trophy
            : ColorFiltered(
                colorFilter: const ColorFilter.matrix([
                  0.2126, 0.7152, 0.0722, 0, 0,
                  0.2126, 0.7152, 0.0722, 0, 0,
                  0.2126, 0.7152, 0.0722, 0, 0,
                  0, 0, 0, 0.55, 0,
                ]),
                child: trophy,
              ),
      ),
    );
  }
}
