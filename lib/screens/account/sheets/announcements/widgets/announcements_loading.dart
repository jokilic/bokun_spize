import 'package:material_ui/material_ui.dart';

import '../../../../../constants/constants.dart';

class AnnouncementsLoading extends StatelessWidget {
  @override
  Widget build(BuildContext context) => const SliverToBoxAdapter(
    child: Padding(
      padding: EdgeInsets.all(marginHorizontal),
      child: Center(
        child: CircularProgressIndicator(),
      ),
    ),
  );
}
