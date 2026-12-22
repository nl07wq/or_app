import 'package:flutter/material.dart';

import 'package:or_app/core/widgets/global_touch_ripple.dart';
import 'package:or_app/core/services/touch_ripple_audio.dart';

import '../../../core/theme/app_spacing.dart';
import 'training_plan_chalkboard.dart';

class TrainingCollapsibleCard extends StatelessWidget {
  const TrainingCollapsibleCard({
    super.key,
    required this.icon,
    required this.title,
    required this.summary,
    required this.isExpanded,
    required this.onToggle,
    required this.headerKey,
    required this.contentKey,
    required this.semanticsLabel,
    required this.child,
    this.cardKey,
    this.boardTitle,
  });

  final IconData icon;
  final String title;
  final String? summary;
  final bool isExpanded;
  final VoidCallback onToggle;
  final Key headerKey;
  final Key contentKey;
  final String semanticsLabel;
  final Widget child;
  final Key? cardKey;
  final String? boardTitle;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    void handleToggle() {
      FocusManager.instance.primaryFocus?.unfocus();
      GlobalTouchRipple.previewFeedback(TouchFeedbackSound.cursor);
      onToggle();
    }

    final board = TrainingEntryBoardScope.active(context);
    return TrainingEntryBoard(
      title: boardTitle ?? title,
      cardKey: cardKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            excludeSemantics: true,
            button: true,
            expanded: isExpanded,
            label: semanticsLabel,
            onTap: handleToggle,
            child: InkWell(
              key: headerKey,
              borderRadius: BorderRadius.circular(AppSpacing.sm),
              excludeFromSemantics: true,
              onTap: handleToggle,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(icon, color: colorScheme.primary, size: 18),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: board
                                  ? TrainingPlanChalkboard.chalk
                                  : Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.2,
                            ),
                          ),
                          if (summary != null)
                            Padding(
                              padding: const EdgeInsets.only(
                                top: AppSpacing.xs,
                              ),
                              child: Text(
                                summary!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Icon(
                      isExpanded
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ).actionableFeedback(role: ActionableFeedbackRole.silent),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: isExpanded
                ? Padding(
                    key: contentKey,
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: child,
                  )
                : SizedBox.shrink(key: contentKey),
          ),
        ],
      ),
    );
  }
}
