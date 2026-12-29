import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../../constants/constants.dart';
import '../../../constants/durations.dart';
import '../../../models/user_metrics/user_metrics.dart';
import '../../../services/firebase_service.dart';
import '../../../services/subscriptions_service.dart';
import '../../../theme/extensions.dart';
import '../../../util/app_version.dart';
import '../../../util/date_time.dart';
import '../../../util/dependencies.dart';
import '../../../util/document.dart';
import '../../../util/height.dart';
import '../../../util/spacing.dart';
import '../../../util/typedefs.dart';
import '../../../widgets/blurred_modal_bottom_sheet.dart';
import '../../../widgets/navigation_bar_widget.dart';
import '../account_controller.dart';
import '../sheets/paywall/paywall_controller.dart';
import '../sheets/paywall/paywall_sheet.dart';
import 'account_app_bar.dart';
import 'account_list_tile.dart';

class AccountContent extends WatchingWidget {
  final Function() onLogOut;
  final ConfirmAccountDeletion onDeleteAccount;

  const AccountContent({
    required this.onLogOut,
    required this.onDeleteAccount,
  });

  @override
  Widget build(BuildContext context) {
    final firebaseService = getIt.get<FirebaseService>();
    final accountController = getIt.get<AccountController>();

    final subscriptionStatus = watchIt<SubscriptionsService>().currentStatus;

    final isPlus = subscriptionStatus == SubscriptionStatus.subscribed;
    final showSubscription = isPlus || subscriptionStatus == SubscriptionStatus.free;

    final state = watchIt<AccountController>().value;
    final theme = state.theme;

    /// Listens to any changes in `userMetrics` from [Firebase]
    final userMetrics = watchStream<FirebaseService, UserMetrics?>(
      (firebaseService) => firebaseService.listenToUserMetrics(),
    ).data;

    final email = firebaseService.userEmail;
    final name = userMetrics?.name;
    final userPhoto = firebaseService.userPhoto;

    final hasUserMetrics = userMetrics?.age != null && userMetrics?.height != null && userMetrics?.weight != null && userMetrics?.gender != null;

    final hasMacroValues = userMetrics?.dailyCalories != null && userMetrics?.dailyProtein != null && userMetrics?.dailyCarbs != null && userMetrics?.dailyFat != null;

    final showAdminTools = userMetrics?.isAdmin ?? false;

    final userMetricsAnimationStep = showSubscription ? 2 : 1;
    final messagesAnimationStep = userMetricsAnimationStep + 6;
    final logoutAnimationStep = messagesAnimationStep + (showAdminTools ? 2 : 0);

    return Scaffold(
      backgroundColor: context.colors.scaffoldBackground,
      bottomNavigationBar: NavigationBarWidget(),
      body: Animate(
        effects: const [
          FadeEffect(
            duration: BokunSpizeDurations.stateTransition,
            curve: Curves.easeOut,
          ),
          MoveEffect(
            begin: Offset(0, 18),
            end: Offset.zero,
            duration: BokunSpizeDurations.stateTransition,
            curve: Curves.easeOutCubic,
          ),
          ScaleEffect(
            begin: Offset(0.985, 0.985),
            end: Offset(1, 1),
            alignment: Alignment.topCenter,
            duration: BokunSpizeDurations.stateTransition,
            curve: Curves.easeOutCubic,
          ),
        ],
        child: SafeArea(
          bottom: false,
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const BouncingScrollPhysics(),
            slivers: [
              ///
              /// APP BAR
              ///
              AccountAppBar(
                onEditPressed: () {
                  HapticFeedback.lightImpact();
                  accountController.onEditNamePressed(
                    context,
                    initialName: name,
                  );
                },
                email: email,
                name: name,
                userPhoto: userPhoto,
              ),

              ///
              /// SPACING
              ///
              const SliverToBoxAdapter(
                child: SizedBox(height: 4),
              ),

              ///
              /// SUBSCRIPTIONS
              ///
              if (showSubscription)
                AccountListTile(
                  animationDelay: BokunSpizeDurations.stateTransitionStagger,
                  onPressed: () => showBlurredModalBottomSheet(
                    sheet: SheetName.paywall,
                    context: context,
                    builder: (_) => const PaywallSheet(source: PaywallSource.account),
                  ),
                  icon: PhosphorIconsBold.sparkle,
                  iconBackgroundColor: context.colors.protein,
                  title: '${'appName'.tr()}+',
                  subtitle: isPlus ? 'accountSubscriptionActive'.tr() : 'accountSubscriptionSubtitle'.tr(),
                ),

              ///
              /// USER METRICS
              ///
              AccountListTile(
                animationDelay: BokunSpizeDurations.stateTransitionStagger * userMetricsAnimationStep,
                onPressed: () {
                  if (userMetrics == null) {
                    return;
                  }

                  HapticFeedback.lightImpact();
                  accountController.openUserMetricsSheet(
                    context,
                    userMetrics: userMetrics,
                  );
                },
                icon: PhosphorIconsBold.personSimple,
                iconBackgroundColor: context.colors.carbs,
                title: 'accountUserMetricsTitle'.tr(),
                subtitle: 'accountUserMetricsSubtitle'.tr(),
                customSubtitle: hasUserMetrics
                    ? Text.rich(
                        ///
                        /// HEIGHT
                        ///
                        TextSpan(
                          children: [
                            TextSpan(
                              text: normalizedHeight(
                                userMetrics!.height!,
                              ).toStringAsFixed(0),
                              style: context.textStyles.accountMetricValue,
                            ),
                            TextSpan(
                              text: 'centimeter'.tr(),
                            ),
                            WidgetSpan(
                              child: PhosphorIcon(
                                PhosphorIconsBold.dotOutline,
                                size: 16,
                                color: context.colors.text.withValues(alpha: 0.7),
                              ),
                            ),

                            ///
                            /// WEIGHT
                            ///
                            TextSpan(
                              text: userMetrics.weight!.toStringAsFixed(1),
                              style: context.textStyles.accountMetricValue,
                            ),
                            TextSpan(
                              text: 'kilogram'.tr(),
                            ),
                            WidgetSpan(
                              child: PhosphorIcon(
                                PhosphorIconsBold.dotOutline,
                                size: 16,
                                color: context.colors.text.withValues(alpha: 0.7),
                              ),
                            ),

                            ///
                            /// AGE
                            ///
                            TextSpan(
                              text: userMetrics.age!.toStringAsFixed(0),
                              style: context.textStyles.accountMetricValue,
                            ),
                            TextSpan(
                              text: 'yearUnit'.tr(),
                            ),
                          ],
                        ),
                        style: context.textStyles.listTileSubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    : null,
              ),

              ///
              /// GOALS
              ///
              AccountListTile(
                animationDelay: BokunSpizeDurations.stateTransitionStagger * (userMetricsAnimationStep + 1),
                onPressed: () {
                  if (userMetrics == null) {
                    return;
                  }

                  HapticFeedback.lightImpact();

                  /// No user metrics, open [UserMetricsSheet]
                  if (!hasUserMetrics) {
                    accountController.openUserMetricsSheet(
                      context,
                      userMetrics: userMetrics,
                    );

                    return;
                  }

                  /// User metrics exist, open [MacroGoalsSheet]
                  accountController.openMacroGoalsSheet(
                    context,
                    userMetrics: userMetrics,
                  );
                },
                icon: PhosphorIconsBold.target,
                iconBackgroundColor: context.colors.fat,
                title: 'accountGoalsTitle'.tr(),
                subtitle: hasUserMetrics ? 'accountGoalsSubtitle'.tr() : 'accountGoalsMissingMetricsSubtitle'.tr(),
                customSubtitle: hasUserMetrics && hasMacroValues
                    ? Text.rich(
                        ///
                        /// CALORIES
                        ///
                        TextSpan(
                          children: [
                            TextSpan(
                              text: userMetrics!.dailyCalories!.toStringAsFixed(0),
                              style: context.textStyles.accountMetricValue,
                            ),
                            TextSpan(
                              text: 'caloriesUnit'.tr(),
                            ),
                            WidgetSpan(
                              child: PhosphorIcon(
                                PhosphorIconsBold.dotOutline,
                                size: 16,
                                color: context.colors.text.withValues(alpha: 0.7),
                              ),
                            ),

                            ///
                            /// PROTEIN
                            ///
                            TextSpan(
                              text: userMetrics.dailyProtein!.toStringAsFixed(0),
                              style: context.textStyles.accountMetricValue,
                            ),
                            TextSpan(
                              text: 'gramUnit'.tr(),
                            ),
                            WidgetSpan(
                              child: PhosphorIcon(
                                PhosphorIconsBold.dotOutline,
                                size: 16,
                                color: context.colors.text.withValues(alpha: 0.7),
                              ),
                            ),

                            ///
                            /// CARBS
                            ///
                            TextSpan(
                              text: userMetrics.dailyCarbs!.toStringAsFixed(0),
                              style: context.textStyles.accountMetricValue,
                            ),
                            TextSpan(
                              text: 'gramUnit'.tr(),
                            ),
                            WidgetSpan(
                              child: PhosphorIcon(
                                PhosphorIconsBold.dotOutline,
                                size: 16,
                                color: context.colors.text.withValues(alpha: 0.7),
                              ),
                            ),

                            ///
                            /// FAT
                            ///
                            TextSpan(
                              text: userMetrics.dailyFat!.toStringAsFixed(0),
                              style: context.textStyles.accountMetricValue,
                            ),
                            TextSpan(
                              text: 'gramUnit'.tr(),
                            ),
                          ],
                        ),
                        style: context.textStyles.listTileSubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    : null,
              ),

              ///
              /// THEME
              ///
              AccountListTile(
                animationDelay: BokunSpizeDurations.stateTransitionStagger * (userMetricsAnimationStep + 2),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  accountController.openThemeSheet(
                    context,
                    initialTheme: theme,
                  );
                },
                icon: PhosphorIconsBold.palette,
                iconBackgroundColor: context.colors.protein,
                title: 'theme'.tr(),
                subtitle: 'accountThemeSubtitle'.tr(),
              ),

              ///
              /// LANGUAGE
              ///
              AccountListTile(
                animationDelay: BokunSpizeDurations.stateTransitionStagger * (userMetricsAnimationStep + 3),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  accountController.openLanguageSheet(
                    context,
                    initialLanguage: context.locale,
                  );
                },
                icon: PhosphorIconsBold.globeStand,
                iconBackgroundColor: context.colors.carbs,
                title: 'language'.tr(),
                subtitle: 'accountLanguageSubtitle'.tr(),
              ),

              ///
              /// NOTIFICATIONS
              ///
              AccountListTile(
                animationDelay: BokunSpizeDurations.stateTransitionStagger * (userMetricsAnimationStep + 4),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  accountController.openNotificationsSheet(context);
                },
                icon: PhosphorIconsBold.notification,
                iconBackgroundColor: context.colors.fat,
                title: 'notificationsTitle'.tr(),
                subtitle: 'notificationsAccountSubtitle'.tr(),
              ),

              ///
              /// CONTACT
              ///
              AccountListTile(
                animationDelay: BokunSpizeDurations.stateTransitionStagger * (userMetricsAnimationStep + 5),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  accountController.openContactSheet(context);
                },
                icon: PhosphorIconsBold.envelopeSimple,
                iconBackgroundColor: context.colors.protein,
                title: 'accountContactMeTitle'.tr(),
                subtitle: 'accountContactMeSubtitle'.tr(),
              ),

              ///
              /// MESSAGES
              ///
              if (showAdminTools)
                AccountListTile(
                  animationDelay: BokunSpizeDurations.stateTransitionStagger * messagesAnimationStep,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    accountController.openMessagesSheet(context);
                  },
                  icon: PhosphorIconsBold.chatCircleText,
                  iconBackgroundColor: context.colors.carbs,
                  title: 'messages'.tr(),
                  subtitle: 'accountMessagesSubtitle'.tr(),
                ),

              ///
              /// ANNOUNCEMENTS
              ///
              if (showAdminTools)
                AccountListTile(
                  animationDelay: BokunSpizeDurations.stateTransitionStagger * (messagesAnimationStep + 1),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    accountController.openAnnouncementsSheet(context);
                  },
                  icon: PhosphorIconsBold.megaphone,
                  iconBackgroundColor: context.colors.fat,
                  title: 'accountAnnouncementsTitle'.tr(),
                  subtitle: 'accountAnnouncementsSubtitle'.tr(),
                ),

              ///
              /// LOGOUT
              ///
              AccountListTile(
                animationDelay: BokunSpizeDurations.stateTransitionStagger * logoutAnimationStep,
                onPressed: () {
                  HapticFeedback.lightImpact();
                  onLogOut();
                },
                icon: PhosphorIconsBold.signOut,
                iconBackgroundColor: context.colors.text.withValues(alpha: 0.5),
                title: 'accountLogoutTitle'.tr(),
                subtitle: 'accountLogoutSubtitle'.tr(),
              ),

              ///
              /// DELETE ACCOUNT
              ///
              AccountListTile(
                animationDelay: BokunSpizeDurations.stateTransitionStagger * (logoutAnimationStep + 1),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  accountController.openDeleteAccountSheet(
                    context,
                    requiresPassword: firebaseService.authProvider == AuthProvider.email,
                    onDeleteConfirmed: onDeleteAccount,
                  );
                },
                icon: PhosphorIconsBold.trash,
                iconBackgroundColor: context.colors.delete,
                title: 'accountDeleteAccountTitle'.tr(),
                subtitle: 'accountDeleteAccountSubtitle'.tr(),
              ),

              ///
              /// SPACING
              ///
              const SliverToBoxAdapter(
                child: SizedBox(height: 6),
              ),

              ///
              /// APP NAME & VERSION
              ///
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    delay: BokunSpizeDurations.stateTransitionStagger * (logoutAnimationStep + 2),
                    effects: const [
                      FadeEffect(
                        duration: BokunSpizeDurations.stateTransition,
                        curve: Curves.easeOut,
                      ),
                      MoveEffect(
                        begin: Offset(0, 18),
                        end: Offset.zero,
                        duration: BokunSpizeDurations.stateTransition,
                        curve: Curves.easeOutCubic,
                      ),
                      ScaleEffect(
                        begin: Offset(0.98, 0.98),
                        end: Offset(1, 1),
                        alignment: Alignment.topCenter,
                        duration: BokunSpizeDurations.stateTransition,
                        curve: Curves.easeOutCubic,
                      ),
                    ],
                    child: FutureBuilder(
                      future: getAppPackageInfo(),
                      builder: (_, snapshot) {
                        final packageInfo = snapshot.data;

                        if (packageInfo != null) {
                          /// App version
                          final version = packageInfo.version;

                          /// Install time
                          String? installDate;
                          String? installTime;

                          if (packageInfo.updateTime != null) {
                            installDate = getDateString(
                              date: packageInfo.updateTime!,
                              dateFormat: 'dd MMM',
                              languageCode: context.locale.languageCode,
                              includeYearIfNotCurrentYear: true,
                            );

                            installTime = getDateString(
                              date: packageInfo.updateTime!,
                              dateFormat: 'HH:mm',
                              useTodayYesterdayTomorrow: false,
                              languageCode: context.locale.languageCode,
                            );
                          }

                          return Column(
                            children: [
                              ///
                              /// APP NAME & VERSION
                              ///
                              Text.rich(
                                TextSpan(
                                  text: 'appName'.tr(),
                                  children: [
                                    WidgetSpan(
                                      child: PhosphorIcon(
                                        PhosphorIconsBold.dotOutline,
                                        size: 16,
                                        color: context.colors.text.withValues(alpha: 0.7),
                                      ),
                                    ),
                                    TextSpan(
                                      text: 'v$version',
                                    ),
                                  ],
                                ),
                                style: context.textStyles.appVersion.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                                textAlign: TextAlign.center,
                              ),

                              ///
                              /// INSTALL TIME
                              ///
                              if (installDate != null && installTime != null) ...[
                                const SizedBox(height: 2),
                                Text.rich(
                                  TextSpan(
                                    text: installTime,
                                    children: [
                                      WidgetSpan(
                                        child: PhosphorIcon(
                                          PhosphorIconsBold.dotOutline,
                                          size: 16,
                                          color: context.colors.text.withValues(alpha: 0.7),
                                        ),
                                      ),
                                      TextSpan(
                                        text: installDate,
                                      ),
                                    ],
                                  ),
                                  style: context.textStyles.appVersion,
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ],
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  ),
                ),
              ),

              ///
              /// TERMS AND CONDITIONS & PRIVACY POLICY
              ///
              SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * (logoutAnimationStep + 3),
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
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      children: [
                        ///
                        /// TERMS & CONDITIONS
                        ///
                        TextButton(
                          style: TextButton.styleFrom(
                            alignment: Alignment.centerRight,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            textStyle: context.textStyles.inlineAction,
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            backgroundColor: Colors.transparent,
                            foregroundColor: context.colors.text,
                            disabledBackgroundColor: Colors.transparent,
                            disabledForegroundColor: context.colors.text.withValues(alpha: 0.5),
                          ),
                          onPressed: () => openDocument(
                            context,
                            file: 'terms_and_conditions.md',
                            croatianAnchor: 'uvjeti-korištenja',
                          ),
                          child: Text(
                            'termsAndConditions'.tr(),
                            textAlign: TextAlign.center,
                          ),
                        ),

                        ///
                        /// PRIVACY POLICY
                        ///
                        TextButton(
                          style: TextButton.styleFrom(
                            alignment: Alignment.centerRight,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            textStyle: context.textStyles.inlineAction,
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            backgroundColor: Colors.transparent,
                            foregroundColor: context.colors.text,
                            disabledBackgroundColor: Colors.transparent,
                            disabledForegroundColor: context.colors.text.withValues(alpha: 0.5),
                          ),
                          onPressed: () => openDocument(
                            context,
                            file: 'privacy_policy.md',
                            croatianAnchor: 'pravila-privatnosti',
                          ),
                          child: Text(
                            'privacyPolicy'.tr(),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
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
      ),
    );
  }
}
