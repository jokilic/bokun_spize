import 'package:material_ui/material_ui.dart';

import '../../../widgets/bokun_spize_animated_sliver_list.dart';
import 'walks_list_tile_loading.dart';

class WalksLoading extends StatelessWidget {
  @override
  Widget build(BuildContext context) => BokunSpizeAnimatedSliverList(
    staggerOffset: 2,
    itemCount: 8,
    effects: BokunSpizeAnimatedSliverList.loadingEffects,
    itemBuilder: (context, index) => WalksListTileLoading(),
  );
}
