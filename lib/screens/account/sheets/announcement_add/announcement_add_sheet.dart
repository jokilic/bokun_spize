import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../constants/constants.dart';
import '../../../../constants/durations.dart';
import '../../../../services/firebase_service.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/announcements.dart';
import '../../../../util/dependencies.dart';
import '../../../../util/spacing.dart';
import '../../../../util/typedefs.dart';
import '../../../../widgets/text_field_widget.dart';
import 'announcement_add_controller.dart';

class AnnouncementAddSheet extends WatchingStatefulWidget {
  @override
  State<AnnouncementAddSheet> createState() => AnnouncementAddSheetState();
}

class AnnouncementAddSheetState extends State<AnnouncementAddSheet> {
  @override
  void initState() {
    super.initState();

    registerIfNotInitialized<AnnouncementAddController>(
      () => AnnouncementAddController(
        firebase: getIt.get<FirebaseService>(),
      ),
    );
  }

  @override
  void dispose() {
    unRegisterIfNotDisposed<AnnouncementAddController>();
    super.dispose();
  }

  /// Shows both translations before publishing the announcement
  Future<bool?> confirm(
    BuildContext context,
    Map<String, AnnouncementTranslation> copy,
  ) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text('announcementPreview'.tr()),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ///
          /// ENGLISH
          ///
          Text(
            'English',
            style: context.textStyles.textFieldLabel,
          ),
          const SizedBox(height: 8),
          Text(
            copy['en']!.title,
            style: context.textStyles.mainButton,
          ),
          Text(copy['en']!.body),
          const SizedBox(height: 16),

          ///
          /// CROATIAN
          ///
          Text(
            'Hrvatski',
            style: context.textStyles.textFieldLabel,
          ),
          const SizedBox(height: 8),
          Text(
            copy['hr']!.title,
            style: context.textStyles.mainButton,
          ),
          Text(copy['hr']!.body),
          const SizedBox(height: 16),
        ],
      ),
      actions: [
        ///
        /// EDIT BUTTON
        ///
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text('announcementEdit'.tr()),
        ),

        ///
        /// PUBLISH BUTTON
        ///
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text('announcementPublish'.tr()),
        ),
      ],
    ),
  );

  /// Rebuilds the form as the text or publishing state changes
  @override
  Widget build(BuildContext context) {
    final controller = watchIt<AnnouncementAddController>();
    final state = controller.value;
    final readOnly = controller.readOnly;

    final englishTitleLength = controller.englishTitleLength;
    final englishBodyLength = controller.englishBodyLength;
    final croatianTitleLength = controller.croatianTitleLength;
    final croatianBodyLength = controller.croatianBodyLength;

    return ClipRRect(
      borderRadius: BorderRadius.circular(listTileRadius),
      child: ColoredBox(
        color: context.colors.scaffoldBackground,
        child: CustomScrollView(
          shrinkWrap: true,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const BouncingScrollPhysics(),
          slivers: [
            const SliverToBoxAdapter(
              child: SizedBox(height: 24),
            ),

            ///
            /// TITLE & CLOSE BUTTON
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger,
                  effects: const [
                    FadeEffect(
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOut,
                    ),
                    MoveEffect(
                      begin: Offset(0, 10),
                      end: Offset.zero,
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ],
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const SizedBox(width: 42),

                      ///
                      /// TITLE
                      ///
                      Expanded(
                        child: Text(
                          'announcementNew'.tr(),
                          style: context.textStyles.sheetTitle,
                          textAlign: TextAlign.center,
                        ),
                      ),

                      ///
                      /// CLOSE BUTTON
                      ///
                      IconButton(
                        onPressed: Navigator.of(context).pop,
                        icon: const PhosphorIcon(
                          PhosphorIconsBold.x,
                          size: 22,
                        ),
                        style: IconButton.styleFrom(
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.all(10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(100),
                          ),
                          backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                          foregroundColor: context.colors.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            ///
            /// SUBTITLE
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * 2,
                  effects: const [
                    FadeEffect(
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOut,
                    ),
                    MoveEffect(
                      begin: Offset(0, 8),
                      end: Offset.zero,
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ],
                  child: Text(
                    'announcementAdminSubtitle'.tr(),
                    style: context.textStyles.sheetSubtitle,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: 10),
            ),

            ///
            /// ENGLISH
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * 3,
                  effects: const [
                    FadeEffect(
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOut,
                    ),
                    MoveEffect(
                      begin: Offset(0, 10),
                      end: Offset.zero,
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ],

                  child: Column(
                    children: [
                      ///
                      /// TITLE
                      ///
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          children: [
                            TextFieldWidget(
                              controller: controller.englishTitle,
                              title: 'English · ${'announcementTitle'.tr()}',
                              rightText: '$englishTitleLength/$announcementTitleMaxLength',
                              textColor: context.colors.text,
                              autofocus: !readOnly,
                              readOnly: readOnly,
                            ),
                            if (englishTitleLength > announcementTitleMaxLength)
                              Text(
                                'announcementInvalidText'.tr(args: [announcementTitleMaxLength.toString()]),
                                style: TextStyle(color: Theme.of(context).colorScheme.error),
                              ),
                          ],
                        ),
                      ),

                      ///
                      /// BODY
                      ///
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          children: [
                            TextFieldWidget(
                              controller: controller.englishBody,
                              title: 'English · ${'announcementBody'.tr()}',
                              rightText: '$englishBodyLength/$announcementBodyMaxLength',
                              textColor: context.colors.text,
                              readOnly: readOnly,
                              minLines: 3,
                              maxLines: 3,
                              keyboardType: TextInputType.multiline,
                              textInputAction: TextInputAction.newline,
                            ),
                            if (englishBodyLength > announcementBodyMaxLength)
                              Text(
                                'announcementInvalidText'.tr(args: [announcementBodyMaxLength.toString()]),
                                style: TextStyle(color: Theme.of(context).colorScheme.error),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            ///
            /// CROATIAN
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * 3,
                  effects: const [
                    FadeEffect(
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOut,
                    ),
                    MoveEffect(
                      begin: Offset(0, 10),
                      end: Offset.zero,
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ],

                  child: Column(
                    children: [
                      ///
                      /// TITLE
                      ///
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          children: [
                            TextFieldWidget(
                              controller: controller.croatianTitle,
                              title: 'Hrvatski · ${'announcementTitle'.tr()}',
                              rightText: '$croatianTitleLength/$announcementTitleMaxLength',
                              textColor: context.colors.text,
                              readOnly: readOnly,
                            ),
                            if (croatianTitleLength > announcementTitleMaxLength)
                              Text(
                                'announcementInvalidText'.tr(args: [announcementTitleMaxLength.toString()]),
                                style: TextStyle(color: Theme.of(context).colorScheme.error),
                              ),
                          ],
                        ),
                      ),

                      ///
                      /// BODY
                      ///
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          children: [
                            TextFieldWidget(
                              controller: controller.croatianBody,
                              title: 'Hrvatski · ${'announcementBody'.tr()}',
                              rightText: '$croatianBodyLength/$announcementBodyMaxLength',
                              textColor: context.colors.text,
                              readOnly: readOnly,
                              minLines: 3,
                              maxLines: 3,
                              keyboardType: TextInputType.multiline,
                              textInputAction: TextInputAction.newline,
                            ),
                            if (croatianBodyLength > announcementBodyMaxLength)
                              Text(
                                'announcementInvalidText'.tr(args: [announcementBodyMaxLength.toString()]),
                                style: TextStyle(color: Theme.of(context).colorScheme.error),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SliverToBoxAdapter(
              child: SizedBox(height: 32),
            ),

            ///
            /// PUBLISH RESULT
            ///
            if (readOnly && state.publishResultKey != null)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(marginHorizontal, 0, marginHorizontal, 12),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    state.publishResultKey!.tr(),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),

            ///
            /// PREVIEW & RETRY BUTTON
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * 4,
                  effects: const [
                    FadeEffect(
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOut,
                    ),
                    MoveEffect(
                      begin: Offset(0, 10),
                      end: Offset.zero,
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ],

                  child: ElevatedButton(
                    onPressed: controller.canSubmit
                        ? () => controller.submit(
                            context,
                            confirm: (copy) => confirm(context, copy),
                          )
                        : null,
                    style: ElevatedButton.styleFrom(
                      elevation: 0,
                      shape: const StadiumBorder(),
                      textStyle: context.textStyles.mainButton,
                      padding: const EdgeInsets.all(20),
                      backgroundColor: context.colors.fat,
                      foregroundColor: context.colors.buttonText,
                    ),
                    child: Text(controller.actionKey.tr()),
                  ),
                ),
              ),
            ),

            ///
            /// BOTTOM SPACING
            ///
            SliverToBoxAdapter(
              child: SizedBox(
                height: getBottomSpacing(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
