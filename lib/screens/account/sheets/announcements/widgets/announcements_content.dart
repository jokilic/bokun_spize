import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../../constants/constants.dart';
import '../../../../../models/notification/announcement.dart';
import '../../../../../util/dependencies.dart';
import '../../view_notification/view_notification_sheet.dart';
import '../announcements_controller.dart';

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

    final isAdmin = watchStream<AnnouncementsController, bool>(
      (controller) => controller.adminStream,
    );

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
      sliver: SliverList.list(
        children: [
          if (isAdmin.connectionState == ConnectionState.waiting)
            const Center(child: CircularProgressIndicator())
          else if (isAdmin.data != true)
            Center(child: Text('announcementAdminRequired'.tr()))
          else ...[
            ///
            /// COMPOSER
            ///
            Text('announcementNew'.tr(), style: Theme.of(context).textTheme.titleLarge),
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
            StreamBuilder<List<Announcement>>(
              stream: controller.announcementsStream,
              builder: (context, snapshot) => buildRecentAnnouncements(
                context,
                snapshot,
                onRetry: state.isRetrying ? null : controller.retryPushes,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Renders the list after Firestore returns its first snapshot
  Widget buildRecentAnnouncements(
    BuildContext context,
    AsyncSnapshot<List<Announcement>> snapshot, {
    required Future<void> Function(String id)? onRetry,
  }) {
    if (snapshot.hasError) {
      return Text('announcementLoadFailure'.tr());
    }

    final announcements = snapshot.data;
    if (announcements == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (announcements.isEmpty) {
      return Text('announcementEmpty'.tr());
    }

    return Column(
      children: [
        for (final announcement in announcements)
          buildPublishedAnnouncement(
            context,
            announcement,
            onRetry: onRetry,
          ),
      ],
    );
  }

  /// Shows the per-language provider status and offers a retry for rejected pushes
  Widget buildPublishedAnnouncement(
    BuildContext context,
    Announcement announcement, {
    required Future<void> Function(String id)? onRetry,
  }) {
    final title = announcement.forLanguage(context.locale.languageCode).title;
    final canRetry = announcement.pushStatus.containsValue(AnnouncementPushStatus.failed);

    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in announcementLanguageLabels.entries)
            Text(
              'announcementLanguageStatus'.tr(
                args: [
                  entry.value,
                  'announcementPush_${announcement.pushStatus[entry.key]!.name}'.tr(),
                ],
              ),
            ),
        ],
      ),
      trailing: canRetry
          ? TextButton(
              onPressed: onRetry == null ? null : () => onRetry(announcement.id),
              child: Text('announcementRetry'.tr()),
            )
          : null,
      onTap: () => openAnnouncementSheet(
        context,
        announcement: announcement,
      ),
    );
  }
}
