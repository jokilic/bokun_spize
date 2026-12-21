import 'package:material_ui/material_ui.dart';

import '../../../../../widgets/bokun_spize_animated_sliver_list.dart';
import 'announcements_list_tile_loading.dart';

class AnnouncementsLoading extends StatelessWidget {
  @override
  Widget build(BuildContext context) => BokunSpizeAnimatedSliverList(
    itemCount: 2,
    staggerOffset: 3,
    effects: BokunSpizeAnimatedSliverList.loadingEffects,
    itemBuilder: (context, index) => AnnouncementsListTileLoading(),
  );
}
