import 'package:material_ui/material_ui.dart';

class NotificationHistoryLoading extends StatelessWidget {
  @override
  Widget build(BuildContext context) => const SliverToBoxAdapter(
    child: Center(
      child: CircularProgressIndicator(),
    ),
  );
}
