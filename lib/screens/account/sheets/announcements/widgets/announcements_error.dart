import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../constants/constants.dart';

class AnnouncementsError extends StatelessWidget {
  final bool adminRequired;

  const AnnouncementsError({
    this.adminRequired = false,
  });

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.all(marginHorizontal),
      child: Center(
        child: Text(adminRequired ? 'announcementAdminRequired'.tr() : 'announcementLoadFailure'.tr()),
      ),
    ),
  );
}
