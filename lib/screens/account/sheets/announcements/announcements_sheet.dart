import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:uuid/uuid.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../constants/constants.dart';
import '../../../../models/notification/announcement.dart';
import '../../../../models/user_metrics/user_metrics.dart';
import '../../../../services/firebase_service.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/dependencies.dart';
import '../../announcements/announcement_detail_screen.dart';

const announcementLanguageLabels = {
  'en': 'English',
  'hr': 'Hrvatski',
};

// TODO: Work on this

class AnnouncementsSheet extends WatchingStatefulWidget {
  @override
  State<AnnouncementsSheet> createState() => AnnouncementsSheetState();
}

class AnnouncementsSheetState extends State<AnnouncementsSheet> {
  final formKey = GlobalKey<FormState>();
  late final announcementsStream = getIt.get<FirebaseService>().listenToAnnouncements();
  final titles = {
    for (final locale in announcementLanguageLabels.keys) locale: TextEditingController(),
  };
  final bodies = {
    for (final locale in announcementLanguageLabels.keys) locale: TextEditingController(),
  };

  String? submissionId;
  Map<String, AnnouncementTranslation>? submittedCopy;
  String? retryingId;
  String? publishResultKey;
  String? retryResultKey;
  bool isPublishing = false;

  /// Releases the controllers for both languages
  @override
  void dispose() {
    for (final controller in [...titles.values, ...bodies.values]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Validates trimmed text against the callable's length limits
  String? validateCopy(String? value, int maxLength) {
    final text = value?.trim() ?? '';
    if (text.isEmpty || text.length > maxLength) {
      return 'announcementInvalidText'.tr(args: [maxLength.toString()]);
    }
    return null;
  }

  /// Previews both translations before reserving a new publication
  Future<void> preview() async {
    if (formKey.currentState?.validate() != true) {
      return;
    }

    FocusScope.of(context).unfocus();
    final copy = {
      for (final locale in announcementLanguageLabels.keys)
        locale: (
          title: titles[locale]!.text.trim(),
          body: bodies[locale]!.text.trim(),
        ),
    };
    final confirmed = await showDialog<bool>(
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

    if (confirmed == true && mounted) {
      submissionId = const Uuid().v4();
      submittedCopy = copy;
      await publish();
    }
  }

  /// Reuses the same ID when the outcome of the previous request is unknown
  Future<void> publish() async {
    final id = submissionId;
    if (id == null || isPublishing) {
      return;
    }

    setState(() {
      isPublishing = true;
      publishResultKey = null;
    });
    try {
      await getIt.get<FirebaseService>().publishAnnouncement(id: id, copy: submittedCopy);
    } catch (_) {
      if (mounted) {
        setState(() {
          isPublishing = false;
          publishResultKey = 'announcementPublishFailure';
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        isPublishing = false;
        submissionId = null;
        submittedCopy = null;
        publishResultKey = 'announcementPublished';
        for (final controller in [...titles.values, ...bodies.values]) {
          controller.clear();
        }
      });
    }
  }

  /// Retries only the rejected locales of an existing announcement
  Future<void> retryPushes(String id) async {
    setState(() {
      retryingId = id;
      retryResultKey = null;
    });
    try {
      await getIt.get<FirebaseService>().publishAnnouncement(id: id);
    } catch (_) {
      if (mounted) {
        setState(() => retryResultKey = 'announcementRetryFailure');
      }
    } finally {
      if (mounted) {
        setState(() => retryingId = null);
      }
    }
  }

  /// Builds the Account sheet with a scrollable composer and room for the keyboard
  @override
  Widget build(BuildContext context) {
    final user = watchStream<FirebaseService, UserMetrics?>(
      (service) => service.listenToUserMetrics(),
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
              if (user.connectionState == ConnectionState.waiting)
                const Center(child: CircularProgressIndicator())
              else if (user.data?.isAdmin != true)
                Center(child: Text('announcementAdminRequired'.tr()))
              else ...[
                Text('announcementNew'.tr(), style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 16),
                Form(
                  key: formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final entry in announcementLanguageLabels.entries) ...[
                        Text(entry.value, style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: titles[entry.key],
                          readOnly: submissionId != null,
                          decoration: InputDecoration(labelText: 'announcementTitle'.tr()),
                          maxLength: 80,
                          validator: (value) => validateCopy(value, 80),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: bodies[entry.key],
                          readOnly: submissionId != null,
                          decoration: InputDecoration(labelText: 'announcementBody'.tr()),
                          maxLength: 300,
                          minLines: 3,
                          maxLines: 6,
                          validator: (value) => validateCopy(value, 300),
                        ),
                        const SizedBox(height: 16),
                      ],
                      FilledButton(
                        onPressed: isPublishing ? null : (submissionId == null ? preview : publish),
                        child: Text(
                          (isPublishing
                                  ? 'announcementPublishing'
                                  : submissionId == null
                                  ? 'announcementPreview'
                                  : 'announcementRetry')
                              .tr(),
                        ),
                      ),
                    ],
                  ),
                ),
                if (publishResultKey case final result?)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(result.tr()),
                  ),
                const SizedBox(height: 24),
                Text('announcementRecent'.tr(), style: Theme.of(context).textTheme.titleLarge),
                if (retryResultKey case final result?) Text(result.tr()),
                StreamBuilder<List<Announcement>>(
                  stream: announcementsStream,
                  builder: buildRecentAnnouncements,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Renders the list after Firestore returns its first snapshot
  Widget buildRecentAnnouncements(BuildContext context, AsyncSnapshot<List<Announcement>> snapshot) {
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
        for (final announcement in announcements) buildPublishedAnnouncement(context, announcement),
      ],
    );
  }

  /// Shows the per-language provider status and offers a retry for rejected pushes
  Widget buildPublishedAnnouncement(BuildContext context, Announcement announcement) {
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
              onPressed: retryingId == null ? () => retryPushes(announcement.id) : null,
              child: Text('announcementRetry'.tr()),
            )
          : null,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AnnouncementDetailScreen(
            announcement: announcement,
          ),
        ),
      ),
    );
  }
}
