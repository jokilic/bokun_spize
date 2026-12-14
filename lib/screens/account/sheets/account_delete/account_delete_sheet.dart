import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../../constants/constants.dart';
import '../../../../constants/durations.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/spacing.dart';
import '../../../../util/typedefs.dart';
import '../../../../widgets/text_field_widget.dart';

class AccountDeleteSheet extends StatefulWidget {
  final String deleteWord;
  final ConfirmAccountDeletion onDeleteConfirmed;
  final bool requiresPassword;

  const AccountDeleteSheet({
    required this.deleteWord,
    required this.onDeleteConfirmed,
    required this.requiresPassword,
  });

  @override
  State<AccountDeleteSheet> createState() => _AccountDeleteSheetState();
}

class _AccountDeleteSheetState extends State<AccountDeleteSheet> {
  late final TextEditingController confirmController;
  late final TextEditingController passwordController;
  late final FocusNode confirmFocusNode;
  bool isReauthenticating = false;
  bool didReauthenticationFail = false;

  @override
  void initState() {
    super.initState();

    confirmController = TextEditingController();
    passwordController = TextEditingController();
    confirmFocusNode = FocusNode();
  }

  @override
  void dispose() {
    confirmController.dispose();
    passwordController.dispose();
    confirmFocusNode.dispose();

    super.dispose();
  }

  /// Keeps the sheet open while the user reauthenticates
  Future<void> deleteAccount() async {
    if (isReauthenticating || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(HapticFeedback.lightImpact());

    final password = widget.requiresPassword ? passwordController.text.trim() : null;
    setState(() {
      isReauthenticating = true;
      didReauthenticationFail = false;
    });

    final isDeletionRequested = await widget.onDeleteConfirmed(
      password,
      closeSheet,
    );

    if (mounted) {
      setState(() {
        isReauthenticating = false;
        didReauthenticationFail = !isDeletionRequested;
      });
    }
  }

  /// Closes the confirmation sheet once reauthentication succeeds
  Future<bool> closeSheet() async {
    if (!mounted) {
      return false;
    }

    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) {
      return false;
    }

    Navigator.of(context).pop();
    await route.completed;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final confirmation = confirmController.text.trim();

    final canSubmit =
        !isReauthenticating &&
        confirmation.isNotEmpty &&
        confirmation.toLowerCase() == widget.deleteWord.toLowerCase() &&
        (!widget.requiresPassword || passwordController.text.trim().length >= 8);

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
                      ///
                      /// PLACEHOLDER BUTTON
                      ///
                      Opacity(
                        opacity: 0,
                        child: IgnorePointer(
                          child: IconButton(
                            onPressed: null,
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
                        ),
                      ),

                      ///
                      /// TITLE
                      ///
                      Expanded(
                        child: Text(
                          'accountDeleteSheetTitle'.tr(),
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
                    'accountDeleteSheetSubtitle'.tr(),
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
            /// EXPLANATION
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: marginHorizontal,
                vertical: 8,
              ),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * 3,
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
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(listTileRadius),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(listTileRadius),
                      highlightColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                      splashColor: Colors.transparent,
                      hoverColor: Colors.transparent,
                      focusColor: Colors.transparent,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(listTileRadius),
                          color: context.colors.listTileBackground.withValues(alpha: 0.5),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ///
                            /// ICON
                            ///
                            ClipRRect(
                              borderRadius: BorderRadius.circular(100),
                              child: PhosphorIcon(
                                PhosphorIconsBold.warningOctagon,
                                color: context.colors.delete,
                                size: listTileIconRadius / 2.5,
                              ),
                            ),
                            const SizedBox(width: 12),

                            ///
                            /// TEXT
                            ///
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'deleteAccountExplanationTitle'.tr(),
                                    style: context.textStyles.infoCardTitle.copyWith(
                                      color: context.colors.delete,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'deleteAccountExplanationSubtitle'.tr(),
                                    style: context.textStyles.infoCardDescription,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: 12),
            ),

            ///
            /// PASSWORD TEXT FIELD
            ///
            if (widget.requiresPassword) ...[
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
                        begin: Offset(0, 18),
                        end: Offset.zero,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                      ScaleEffect(
                        begin: Offset(0.98, 0.98),
                        end: Offset(1, 1),
                        alignment: Alignment.topCenter,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                    ],
                    child: TextFieldWidget(
                      autofocus: widget.requiresPassword,
                      obscureText: true,
                      controller: passwordController,
                      title: 'password'.tr(),
                      hintText: '•' * 8,
                      onSubmitted: (_) => confirmFocusNode.requestFocus(),
                      textColor: context.colors.text,
                      autofillHints: const [AutofillHints.password],
                      keyboardType: TextInputType.visiblePassword,
                      textCapitalization: TextCapitalization.none,
                      textInputAction: TextInputAction.go,
                      onChanged: (_) => setState(() {}),
                      textFieldFontSize: 18,
                    ),
                  ),
                ),
              ),
              const SliverToBoxAdapter(
                child: SizedBox(height: 20),
              ),
            ],

            ///
            /// DELETE TEXT FIELD
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * (widget.requiresPassword ? 5 : 4),
                  effects: const [
                    FadeEffect(
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOut,
                    ),
                    MoveEffect(
                      begin: Offset(0, 18),
                      end: Offset.zero,
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOutCubic,
                    ),
                    ScaleEffect(
                      begin: Offset(0.98, 0.98),
                      end: Offset(1, 1),
                      alignment: Alignment.topCenter,
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ],
                  child: TextFieldWidget(
                    autofocus: !widget.requiresPassword,
                    controller: confirmController,
                    focusNode: confirmFocusNode,
                    title: 'accountDeleteSheetTextFieldTitle'.tr(
                      args: [widget.deleteWord],
                    ),
                    hintText: widget.deleteWord,
                    onSubmitted: (_) {
                      if (!canSubmit) {
                        return;
                      }

                      deleteAccount();
                    },
                    textColor: context.colors.text,
                    textCapitalization: TextCapitalization.none,
                    textInputAction: widget.requiresPassword ? TextInputAction.next : TextInputAction.done,
                    onChanged: (_) => setState(() {}),
                    textFieldFontSize: 18,
                  ),
                ),
              ),
            ),

            ///
            /// DELETE BUTTON
            ///
            const SliverToBoxAdapter(
              child: SizedBox(height: 32),
            ),
            if (didReauthenticationFail)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(marginHorizontal, 0, marginHorizontal, 12),
                sliver: SliverToBoxAdapter(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      'accountDeleteFailure'.tr(),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.colors.delete),
                    ),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * (widget.requiresPassword ? 6 : 5),
                  effects: const [
                    FadeEffect(
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOut,
                    ),
                    MoveEffect(
                      begin: Offset(0, 14),
                      end: Offset.zero,
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ],
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: canSubmit ? deleteAccount : null,
                      style: ElevatedButton.styleFrom(
                        elevation: 0,
                        shape: const StadiumBorder(),
                        textStyle: context.textStyles.mainButton,
                        padding: const EdgeInsets.all(20),
                        backgroundColor: context.colors.delete,
                        foregroundColor: context.colors.buttonText,
                      ),
                      child: Text(
                        'accountDeleteButton'.tr(),
                        textAlign: TextAlign.center,
                      ),
                    ),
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
