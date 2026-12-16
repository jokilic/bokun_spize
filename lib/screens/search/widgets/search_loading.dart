import 'package:material_ui/material_ui.dart';

import '../../../widgets/bokun_spize_animated_sliver_list.dart';
import 'search_list_tile_loading.dart';

class SearchLoading extends StatelessWidget {
  @override
  Widget build(BuildContext context) => BokunSpizeAnimatedSliverList(
    itemCount: 2,
    effects: BokunSpizeAnimatedSliverList.loadingEffects,
    itemBuilder: (context, index) => SearchListTileLoading(),
  );
}
