import 'package:material_ui/material_ui.dart';

import '../../../widgets/bokun_spize_animated_sliver_list.dart';
import 'meals_list_tile_loading.dart';

class MealsLoading extends StatelessWidget {
  @override
  Widget build(BuildContext context) => BokunSpizeAnimatedSliverList(
    staggerOffset: 1,
    itemCount: 8,
    effects: BokunSpizeAnimatedSliverList.loadingEffects,
    itemBuilder: (context, index) => MealsListTileLoading(),
  );
}
