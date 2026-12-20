import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../../constants/constants.dart';
import '../../../../../models/notification/announcement.dart';
import '../../../../../util/dependencies.dart';
import '../../view_notification/view_notification_sheet.dart';
import '../announcements_controller.dart';
import 'announcements_success.dart';

// TODO: Work on this

class AnnouncementsContent extends WatchingWidget {
  /// Shows the validated translations and asks the admin to confirm publication
  Future<bool?> showPreview(BuildContext context, Map<String, AnnouncementTranslation> copy) {
    FocusScope.of(context).unfocus();
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('announcementPreview'.tr()),
        scrollable: true,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final entry in announcementLanguageLabels.entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.value),
                subtitle: Text('${copy[entry.key]!.title}\n${copy[entry.key]!.body}'),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('announcementEdit'.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('announcementPublish'.tr()),
          ),
        ],
      ),
    );
  }

  /// Renders the composer and recent announcements for admins
  @override
  Widget build(BuildContext context) {
    final controller = getIt.get<AnnouncementsController>();

    final state = watchIt<AnnouncementsController>().value;

    final isAdmin = watchFuture<AnnouncementsController, bool?>(
      (controller) => controller.adminAccess,
      initialValue: null,
    );

    if (isAdmin.connectionState == ConnectionState.waiting) {
      return const SliverToBoxAdapter(
        child: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }
    if (isAdmin.data != true) {
      return SliverToBoxAdapter(
        child: Center(
          child: Text(
            'announcementAdminRequired'.tr(),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
      sliver: SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ///
                /// COMPOSER
                ///
                Text(
                  'announcementNew'.tr(),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                Form(
                  key: controller.formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final entry in announcementLanguageLabels.entries) ...[
                        Text(entry.value, style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: controller.titles[entry.key],
                          readOnly: state.submission != null,
                          decoration: InputDecoration(labelText: 'announcementTitle'.tr()),
                          maxLength: announcementTitleMaxLength,
                          validator: (value) => controller.validateCopy(value, announcementTitleMaxLength),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: controller.bodies[entry.key],
                          readOnly: state.submission != null,
                          decoration: InputDecoration(labelText: 'announcementBody'.tr()),
                          maxLength: announcementBodyMaxLength,
                          minLines: 3,
                          maxLines: 6,
                          validator: (value) => controller.validateCopy(value, announcementBodyMaxLength),
                        ),
                        const SizedBox(height: 16),
                      ],
                      FilledButton(
                        onPressed: state.isPublishing
                            ? null
                            : state.submission == null
                            ? () => controller.preview(confirm: (copy) => showPreview(context, copy))
                            : controller.publish,
                        child: Text(
                          (state.isPublishing
                                  ? 'announcementPublishing'
                                  : state.submission == null
                                  ? 'announcementPreview'
                                  : 'announcementRetry')
                              .tr(),
                        ),
                      ),
                    ],
                  ),
                ),
                if (state.publishResultKey case final result?)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(result.tr()),
                  ),
                const SizedBox(height: 24),

                ///
                /// RECENT ANNOUNCEMENTS
                ///
                Text('announcementRecent'.tr(), style: Theme.of(context).textTheme.titleLarge),
                if (state.retryResultKey case final result?) Text(result.tr()),
              ],
            ),
          ),
          FutureBuilder<List<Announcement>>(
            future: controller.announcements,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return SliverToBoxAdapter(child: Text('announcementLoadFailure'.tr()));
              }

              final announcements = snapshot.data;
              if (announcements == null) {
                return const SliverToBoxAdapter(child: Center(child: CircularProgressIndicator()));
              }
              if (announcements.isEmpty) {
                return SliverToBoxAdapter(child: Text('announcementEmpty'.tr()));
              }

              return AnnouncementsSuccess(
                announcements: announcements,
                onPressed: (announcement) => openAnnouncementSheet(context, announcement: announcement),
                onRetry: state.isRetrying ? null : controller.retryPushes,
              );
            },
          ),
        ],
      ),
    );
  }
}
