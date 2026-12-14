import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../constants/constants.dart';
import '../../../../models/notification/announcement.dart';
import '../../../../services/firebase_service.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/dependencies.dart';
import '../view_notification/view_notification_sheet.dart';
import 'announcements_controller.dart';

// TODO: Work on this

class AnnouncementsSheet extends WatchingStatefulWidget {
  /// Creates the state that manages the sheet controller lifecycle
  @override
  State<AnnouncementsSheet> createState() => AnnouncementsSheetState();
}

class AnnouncementsSheetState extends State<AnnouncementsSheet> {
  /// Registers a controller for the sheet
  @override
  void initState() {
    super.initState();
    registerIfNotInitialized<AnnouncementsController>(
      () => AnnouncementsController(firebase: getIt.get<FirebaseService>()),
    );
  }

  /// Unregisters the controller when the sheet closes
  @override
  void dispose() {
    unRegisterIfNotDisposed<AnnouncementsController>();
    super.dispose();
  }

  /// Shows the validated translations and asks the admin to confirm publication
  Future<bool?> showPreview(Map<String, AnnouncementTranslation> copy) {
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

  /// Builds the Account sheet with a scrollable composer and room for the keyboard
  @override
  Widget build(BuildContext context) {
    final controller = getIt.get<AnnouncementsController>();
    final state = watchIt<AnnouncementsController>().value;
    final admin = watchStream<AnnouncementsController, bool>(
      (controller) => controller.adminStream,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(listTileRadius),
      child: ColoredBox(
        color: context.colors.scaffoldBackground,
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: ListView(
            shrinkWrap: true,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              marginHorizontal,
              24,
              marginHorizontal,
              MediaQuery.paddingOf(context).bottom + 16,
            ),
            children: [
              Row(
                children: [
                  const SizedBox(width: 42),
                  Expanded(
                    child: Text(
                      'notificationsAnnouncementsTitle'.tr(),
                      style: context.textStyles.sheetTitle,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton(
                    tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      Navigator.of(context).pop();
                    },
                    icon: const PhosphorIcon(PhosphorIconsBold.x, size: 22),
                    style: IconButton.styleFrom(
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.all(10),
                      shape: const CircleBorder(),
                      backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                      foregroundColor: context.colors.text,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (admin.connectionState == ConnectionState.waiting)
                const Center(child: CircularProgressIndicator())
              else if (admin.data != true)
                Center(child: Text('announcementAdminRequired'.tr()))
              else ...[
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
                            ? () => controller.preview(confirm: showPreview)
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
        ),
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
