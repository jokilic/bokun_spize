import 'package:material_ui/material_ui.dart';

import '../../../../../models/notification/announcement.dart';
import '../../../../../widgets/bokun_spize_animated_sliver_list.dart';
import 'announcements_list_tile.dart';

class AnnouncementsSuccess extends StatelessWidget {
  final List<Announcement> announcements;
  final ValueChanged<Announcement> onPressed;
  final ValueChanged<String>? onRetry;

  const AnnouncementsSuccess({
    required this.announcements,
    required this.onPressed,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) => BokunSpizeAnimatedSliverList(
    itemCount: announcements.length,
    itemKey: (index) => ValueKey(announcements[index].id),
    findChildIndexCallback: (key) {
      final index = announcements.indexWhere(
        (announcement) => ValueKey(announcement.id) == key,
      );
      return index == -1 ? null : index;
    },
    itemBuilder: (context, index) {
      final announcement = announcements[index];

      return AnnouncementsListTile(
        announcement: announcement,
        onPressed: () => onPressed(announcement),
        onRetry: onRetry == null ? null : () => onRetry!(announcement.id),
      );
    },
  );
}
