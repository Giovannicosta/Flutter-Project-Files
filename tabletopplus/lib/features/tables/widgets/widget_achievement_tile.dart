import 'package:flutter/material.dart';

import '../models/table_achievement.dart';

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
    final colors = Theme.of(context).colorScheme;
    final tile = ListTile(
      leading: _AchievementTrophy(completed: achievement.completed),
      title: Text(achievement.title),
      subtitle: achievement.body.isEmpty ? null : Text(achievement.body),
    );
    final onActionsChanged = widget.onActionsChanged;
    if (onActionsChanged == null) return tile;

    return ClipRect(
      child: Stack(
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
                    color: colors.surfaceContainerHighest,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: widget.onToggleCompletion,
                            child: Text(
                              achievement.completed ? 'Undo' : 'Complete',
                            ),
                          ),
                        ),
                        Expanded(
                          child: TextButton(
                            onPressed: widget.onDelete,
                            style: TextButton.styleFrom(
                              foregroundColor: colors.error,
                            ),
                            child: const Text('Delete'),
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
                } else if (_dragDistance > _swipeThreshold || velocity > 300) {
                  onActionsChanged(false);
                }
              },
              child: Material(color: colors.surface, child: tile),
            ),
          ),
        ],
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
      width: 32,
      height: 32,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) =>
          const Icon(Icons.emoji_events, size: 32, color: Color(0xFFCC9200)),
    );
    return Semantics(
      label: completed ? 'Complete' : 'Incomplete',
      child: ExcludeSemantics(
        child: completed
            ? trophy
            : ColorFiltered(
                colorFilter: const ColorFilter.matrix([
                  0.2126, 0.7152, 0.0722, 0, 0, // Red
                  0.2126, 0.7152, 0.0722, 0, 0, // Green
                  0.2126, 0.7152, 0.0722, 0, 0, // Blue
                  0, 0, 0, 0.55, 0, // Alpha
                ]),
                child: trophy,
              ),
      ),
    );
  }
}
