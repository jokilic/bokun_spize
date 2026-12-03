import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../constants/constants.dart';
import '../../../theme/extensions.dart';
import '../../../util/typedefs.dart';

class ViewMealSummaryCard extends StatelessWidget {
  final MealSummary summary;
  final IconData icon;
  final Color color;
  final String title;

  const ViewMealSummaryCard({
    required this.summary,
    required this.icon,
    required this.color,
    required this.title,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: 20,
      vertical: 14,
    ),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(listTileRadius),
      color: context.colors.listTileBackground.withValues(alpha: 0.5),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ///
        /// ICON
        ///
        PhosphorIcon(
          icon,
          color: color,
          size: listTileIconRadius / 2.5,
        ),
        const SizedBox(width: 12),

        ///
        /// TEXT
        ///
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(
                title,
                style: context.textStyles.infoCardTitle.copyWith(
                  color: color,
                ),
              ),
              for (final sentence in (context.locale.languageCode == 'hr' ? summary.hr : summary.en).split(RegExp(r'(?<=\.) ')))
                Text(
                  sentence,
                  style: context.textStyles.infoCardDescription,
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
