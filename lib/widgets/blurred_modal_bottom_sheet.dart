import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../constants/constants.dart';
import '../theme/extensions.dart';
import '../util/tracking.dart';

/// Stable names survive obfuscation and never include route arguments
enum SheetName {
  accountDelete,
  accountName,
  addFood,
  aiAddMeal,
  announcementAdd,
  announcements,
  calendar,
  contact,
  language,
  macroGoals,
  manualAddMeal,
  messages,
  notificationHistory,
  notifications,
  paywall,
  search,
  theme,
  time,
  userMetrics,
  viewAnnouncement,
  viewMeal,
  viewMessage,
  viewNotification,
  weightsAddWeight,
}

/// Opens sheet from passed `builder` with blur
Future<T?> showBlurredModalBottomSheet<T>({
  required BuildContext context,
  required SheetName sheet,
  required Widget Function(BuildContext context) builder,
  double? sheetHeight,
  double elevation = 0,
  double blurSigma = modalBackdropBlurSigma,
  bool isScrollControlled = true,
  Color? backgroundColor,
  Color modalBarrierColor = Colors.transparent,
  ShapeBorder shape = const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(
      top: Radius.circular(listTileRadius),
    ),
  ),
}) async {
  final navigator = Navigator.of(context);
  final localizations = MaterialLocalizations.of(context);

  track(
    AnalyticsEvent.sheetOpened,
    parameters: {
      'sheet': sheet.name,
    },
  );
  final result = await navigator.push(
    BlurredModalBottomSheetRoute<T>(
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      barrierLabel: localizations.scrimLabel,
      barrierOnTapHint: localizations.scrimOnTapHint(
        localizations.bottomSheetLabel,
      ),
      elevation: 0,
      blurSigma: blurSigma,
      isScrollControlled: isScrollControlled,
      backgroundColor: backgroundColor ?? context.colors.scaffoldBackground,
      modalBarrierColor: modalBarrierColor,
      shape: shape,
      builder: (context) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: sheetHeight ?? MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: builder(context),
      ),
    ),
  );

  return result;
}

class BlurredModalBottomSheetRoute<T> extends ModalBottomSheetRoute<T> {
  final double blurSigma;

  BlurredModalBottomSheetRoute({
    required super.capturedThemes,
    required super.barrierOnTapHint,
    required super.barrierLabel,
    required super.elevation,
    required super.isScrollControlled,
    required super.backgroundColor,
    required super.modalBarrierColor,
    required super.shape,
    required super.builder,
    required this.blurSigma,
  });

  @override
  Widget buildModalBarrier() => AnimatedBuilder(
    animation: animation!,
    child: super.buildModalBarrier(),
    builder: (context, child) {
      final animatedBlurSigma = blurSigma * barrierCurve.transform(animation!.value);

      return BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: animatedBlurSigma,
          sigmaY: animatedBlurSigma,
        ),
        child: child,
      );
    },
  );
}
