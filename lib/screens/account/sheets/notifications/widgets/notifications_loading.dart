import 'package:material_ui/material_ui.dart';

import '../../../../../constants/constants.dart';
import '../../../../../theme/extensions.dart';
import '../../../../../widgets/bokun_spize_animated_sliver_list.dart';
import 'notifications_sheet_list_tile_loading.dart';

class NotificationsLoading extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = [
      context.colors.carbs,
      context.colors.protein,
      context.colors.fat,
    ];

    return BokunSpizeAnimatedSliverList(
      itemCount: colors.length,
      staggerOffset: 3,
      effects: BokunSpizeAnimatedSliverList.loadingEffects,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: marginHorizontal,
          vertical: 8,
        ),
        child: NotificationsSheetListTileLoading(
          color: colors[index],
        ),
      ),
    );
  }
}
