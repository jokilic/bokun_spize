import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

// TODO: Something like in `MealsError` or `SearchError`

class NotificationHistoryError extends StatelessWidget {
  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Center(
      child: Text('notificationHistoryLoadFailure'.tr()),
    ),
  );
}
