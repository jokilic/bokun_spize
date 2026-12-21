import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../../constants/constants.dart';
import '../../../../constants/durations.dart';
import '../../../../models/notification/announcement.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/announcements.dart';
import '../../../../util/spacing.dart';
import '../../../../widgets/text_field_widget.dart';
import '../announcements/announcements_controller.dart';

class AnnouncementAddSheet extends StatelessWidget {
  final AnnouncementsController controller;

  const AnnouncementAddSheet({
    required this.controller,
  });

  Future<bool?> confirm(BuildContext context, Map<String, AnnouncementTranslation> copy) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text('announcementPreview'.tr()),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final language in announcementLanguageLabels.entries) ...[
            Text(language.value, style: context.textStyles.textFieldLabel),
            const SizedBox(height: 8),
            Text(copy[language.key]!.title, style: context.textStyles.mainButton),
            Text(copy[language.key]!.body),
            const SizedBox(height: 16),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text('announcementEdit'.tr()),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text('announcementPublish'.tr()),
        ),
      ],
    ),
  );

  /// Previews new copy or retries the previously confirmed submission
  Future<void> submit(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final published = controller.value.submission == null ? await controller.preview(confirm: (copy) => confirm(context, copy)) : await controller.publish();
    if (published && context.mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }

  /// Matches the staggered entrance used by the contact form
  Widget animateSection(int step, Widget child) => Animate(
    delay: BokunSpizeDurations.stateTransitionStagger * step,
    effects: const [
      FadeEffect(duration: BokunSpizeDurations.animation, curve: Curves.easeOut),
      MoveEffect(
        begin: Offset(0, 10),
        end: Offset.zero,
        duration: BokunSpizeDurations.animation,
        curve: Curves.easeOutCubic,
      ),
    ],
    child: child,
  );

  /// Displays the trimmed character count and flags overlong copy
  Widget buildField(BuildContext context, String locale, {required bool message}) {
    final field = message ? controller.bodies[locale]! : controller.titles[locale]!;
    final limit = message ? announcementBodyMaxLength : announcementTitleMaxLength;
    final length = field.text.trim().length;
    final label = message ? 'announcementBody'.tr() : 'announcementTitle'.tr();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          TextFieldWidget(
            controller: field,
            title: '${announcementLanguageLabels[locale]} · $label',
            rightText: '$length/$limit',
            textColor: context.colors.text,
            autofocus: !message && locale == announcementLanguageLabels.keys.first && controller.value.submission == null,
            readOnly: controller.value.submission != null,
            minLines: message ? 3 : 1,
            maxLines: message ? 3 : 1,
            keyboardType: message ? TextInputType.multiline : TextInputType.text,
            textInputAction: message ? TextInputAction.newline : TextInputAction.next,
          ),
          if (length > limit)
            Text(
              'announcementInvalidText'.tr(args: [limit.toString()]),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    );
  }

  /// Keeps the action and character counts in sync with both translations
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([controller, ...controller.titles.values, ...controller.bodies.values]),
    builder: (context, child) {
      final state = controller.value;
      final action = state.isPublishing
          ? 'announcementPublishing'
          : state.submission != null
          ? 'announcementRetry'
          : 'announcementPreview';

      return ClipRRect(
        borderRadius: BorderRadius.circular(listTileRadius),
        child: ColoredBox(
          color: context.colors.scaffoldBackground,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(marginHorizontal, 24, marginHorizontal, getBottomSpacing(context)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                animateSection(
                  1,
                  Row(
                    children: [
                      const SizedBox(width: 42),
                      Expanded(
                        child: Text(
                          'announcementNew'.tr(),
                          style: context.textStyles.sheetTitle,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton(
                        onPressed: Navigator.of(context).pop,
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
                ),
                animateSection(
                  2,
                  Text(
                    'announcementAdminSubtitle'.tr(),
                    style: context.textStyles.sheetSubtitle,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 10),
                for (final locale in announcementLanguageLabels.keys)
                  animateSection(
                    3,
                    Column(
                      children: [
                        buildField(context, locale, message: false),
                        buildField(context, locale, message: true),
                      ],
                    ),
                  ),
                const SizedBox(height: 32),
                if (state.submission != null && state.publishResultKey != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(state.publishResultKey!.tr(), textAlign: TextAlign.center),
                  ),
                animateSection(
                  4,
                  ElevatedButton(
                    onPressed: state.isPublishing || !controller.canPreview ? null : () => submit(context),
                    style: ElevatedButton.styleFrom(
                      elevation: 0,
                      shape: const StadiumBorder(),
                      textStyle: context.textStyles.mainButton,
                      padding: const EdgeInsets.all(20),
                      backgroundColor: context.colors.fat,
                      foregroundColor: context.colors.buttonText,
                    ),
                    child: Text(action.tr()),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
