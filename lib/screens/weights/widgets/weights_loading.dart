import 'package:material_ui/material_ui.dart';

import '../../../widgets/bokun_spize_animated_sliver_list.dart';
import 'weights_list_tile_loading.dart';

class WeightsLoading extends StatelessWidget {
  final int itemCount;

  const WeightsLoading({
    this.itemCount = 8,
  });

  @override
  Widget build(BuildContext context) => BokunSpizeAnimatedSliverList(
    staggerOffset: 2,
    itemCount: itemCount,
    effects: BokunSpizeAnimatedSliverList.loadingEffects,
    itemBuilder: (context, index) => WeightsListTileLoading(),
  );
}
