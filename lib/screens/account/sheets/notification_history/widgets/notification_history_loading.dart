import 'package:material_ui/material_ui.dart';

// TODO: Couple of skeleton loaders, like in `MealsLoading` or `SearchLoading`

class NotificationHistoryLoading extends StatelessWidget {
  @override
  Widget build(BuildContext context) => const SliverToBoxAdapter(
    child: Center(
      child: CircularProgressIndicator(),
    ),
  );
}
