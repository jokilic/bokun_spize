import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../constants/constants.dart';
import '../constants/durations.dart';
import '../theme/extensions.dart';
import '../util/notification_history.dart';
import 'bokun_spize_animated_sliver_list.dart';

/// Shared sheet layout for notification history and published announcements
class NotificationListWidget extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<NotificationHistoryEntry> entries;
  final Widget? leading;
  final Widget? emptyState;

  const NotificationListWidget({
    required this.title,
    required this.subtitle,
    required this.entries,
    this.leading,
    this.emptyState,
  });

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(listTileRadius),
    child: ColoredBox(
      color: context.colors.scaffoldBackground,
      child: CustomScrollView(
        shrinkWrap: true,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const BouncingScrollPhysics(),
        slivers: [
          const SliverToBoxAdapter(
            child: SizedBox(height: 24),
          ),

          ///
          /// TITLE & CLOSE BUTTON
          ///
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
            sliver: SliverToBoxAdapter(
              child: Animate(
                delay: BokunSpizeDurations.stateTransitionStagger,
                effects: const [
                  FadeEffect(
                    duration: BokunSpizeDurations.animation,
                    curve: Curves.easeOut,
                  ),
                  MoveEffect(
                    begin: Offset(0, 10),
                    end: Offset.zero,
                    duration: BokunSpizeDurations.animation,
                    curve: Curves.easeOutCubic,
                  ),
                ],
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ///
                    /// LEADING ACTION
                    ///
                    leading ?? const SizedBox(width: 42),

                    ///
                    /// TITLE
                    ///
                    Expanded(
                      child: Text(
                        title,
                        style: context.textStyles.sheetTitle,
                        textAlign: TextAlign.center,
                      ),
                    ),

                    ///
                    /// CLOSE BUTTON
                    ///
                    IconButton(
                      tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                      onPressed: Navigator.of(context).pop,
                      icon: const PhosphorIcon(
                        PhosphorIconsBold.x,
                        size: 22,
                      ),
                      style: IconButton.styleFrom(
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.all(10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(100),
                        ),
                        backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                        foregroundColor: context.colors.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          ///
          /// SUBTITLE
          ///
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
            sliver: SliverToBoxAdapter(
              child: Animate(
                delay: BokunSpizeDurations.stateTransitionStagger * 2,
                effects: const [
                  FadeEffect(
                    duration: BokunSpizeDurations.animation,
                    curve: Curves.easeOut,
                  ),
                  MoveEffect(
                    begin: Offset(0, 8),
                    end: Offset.zero,
                    duration: BokunSpizeDurations.animation,
                    curve: Curves.easeOutCubic,
                  ),
                ],
                child: Text(
                  subtitle,
                  style: context.textStyles.sheetSubtitle,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
          const SliverToBoxAdapter(
            child: SizedBox(height: 10),
          ),

          ///
          /// NOTIFICATIONS
          ///
          if (entries.isNotEmpty)
            BokunSpizeAnimatedSliverList(
              itemCount: entries.length,
              itemKey: (index) => entries[index].key,
              staggerOffset: 3,
              findChildIndexCallback: (key) {
                final index = entries.indexWhere(
                  (entry) => entry.key == key,
                );
                return index == -1 ? null : index;
              },
              itemBuilder: (context, index) {
                final entry = entries[index];

                final date = getDateString(
                  date: entry.date,
                  dateFormat: 'dd MMM',
                  languageCode: context.locale.languageCode,
                  includeYearIfNotCurrentYear: true,
                );

                final time = getDateString(
                  date: entry.sentAt,
                  dateFormat: 'HH:mm',
                  useTodayYesterdayTomorrow: false,
                  languageCode: context.locale.languageCode,
                  lowercaseTodayYesterdayTomorrow: true,
                );

                return NotificationHistoryListTile(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    entry.onPressed();
                  },
                  color: entry.color,
                  icon: entry.icon,
                  title: entry.title,
                  body: entry.body,
                  bodyMaxLines: entry.bodyMaxLines,
                  date: date,
                  time: time,
                );
              },
            ),

          ///
          /// EMPTY
          ///
          if (entries.isEmpty)
            emptyState ??
                NotificationHistoryEmpty(
                  animationDelay: BokunSpizeDurations.stateTransitionStagger * 3,
                ),

          ///
          /// BOTTOM SPACING
          ///
          SliverToBoxAdapter(
            child: SizedBox(
              height: getBottomSpacing(context),
            ),
          ),
        ],
      ),
    ),
  );
}
