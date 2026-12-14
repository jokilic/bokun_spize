import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import 'package:watch_it/watch_it.dart';

import '../../../constants/constants.dart';
import '../../../models/notification/announcement.dart';
import '../../../models/user_metrics/user_metrics.dart';
import '../../../services/firebase_service.dart';
import '../../../util/dependencies.dart';
import 'announcement_detail_screen.dart';

const announcementLanguageLabels = {
  'en': 'English',
  'hr': 'Hrvatski',
};

// TODO: This should be a sheet, like ThemeSheet, LanguageSheet and all other sheets in AccountScreen

// TODO: Work on this

class AnnouncementsScreen extends WatchingStatefulWidget {
  const AnnouncementsScreen();

  @override
  State<AnnouncementsScreen> createState() => AnnouncementsScreenState();
}

class AnnouncementsScreenState extends State<AnnouncementsScreen> {
  final formKey = GlobalKey<FormState>();
  final titles = {
    for (final locale in announcementLanguageLabels.keys) locale: TextEditingController(),
  };
  final bodies = {
    for (final locale in announcementLanguageLabels.keys) locale: TextEditingController(),
  };

  String? submissionId;
  Map<String, AnnouncementTranslation>? submittedCopy;
  String? retryingId;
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

    setState(() => isPublishing = true);
    try {
      await getIt.get<FirebaseService>().publishAnnouncement(id: id, copy: submittedCopy);
    } catch (_) {
      if (mounted) {
        showResult('announcementPublishFailure');
        setState(() => isPublishing = false);
      }
      return;
    }

    if (mounted) {
      setState(() {
        isPublishing = false;
        submissionId = null;
        submittedCopy = null;
        for (final controller in [...titles.values, ...bodies.values]) {
          controller.clear();
        }
      });
      showResult('announcementPublished');
    }
  }

  /// Retries only the rejected locales of an existing announcement
  Future<void> retryPushes(String id) async {
    setState(() => retryingId = id);
    try {
      await getIt.get<FirebaseService>().publishAnnouncement(id: id);
    } catch (_) {
      if (mounted) {
        showResult('announcementRetryFailure');
      }
    } finally {
      if (mounted) {
        setState(() => retryingId = null);
      }
    }
  }

  /// Shows the result using the app's current language
  void showResult(String key) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(key.tr())));
  }

  /// Displays composer controls only while the account has admin access
  @override
  Widget build(BuildContext context) {
    final user = watchStream<FirebaseService, UserMetrics?>(
      (service) => service.listenToUserMetrics(),
    );
    final announcements = watchStream<FirebaseService, List<Announcement>>(
      (service) => service.listenToAnnouncements(),
    );

    return Scaffold(
      appBar: AppBar(title: Text('notificationsAnnouncementsTitle'.tr())),
      body: SafeArea(
        child: user.connectionState == ConnectionState.waiting && !user.hasData
            ? const Center(child: CircularProgressIndicator())
            : user.data?.isAdmin != true
            ? Center(child: Text('announcementAdminRequired'.tr()))
            : ListView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(marginHorizontal),
                children: [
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
                  const SizedBox(height: 24),
                  Text('announcementRecent'.tr(), style: Theme.of(context).textTheme.titleLarge),
                  if (announcements.hasError)
                    Text('announcementLoadFailure'.tr())
                  else if (!announcements.hasData)
                    const Center(child: CircularProgressIndicator())
                  else if (announcements.requireData.isEmpty)
                    Text('announcementEmpty'.tr())
                  else
                    for (final announcement in announcements.requireData) buildPublishedAnnouncement(context, announcement),
                ],
              ),
      ),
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
          builder: (_) => AnnouncementDetailScreen(announcement: announcement),
        ),
      ),
    );
  }
}
