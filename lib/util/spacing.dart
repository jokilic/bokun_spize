import 'package:material_ui/material_ui.dart';

const fabSize = 68.0;
const smallFabSize = 50.0;
const fabGap = 16.0;
const stackedFabHeight = smallFabSize + fabGap + fabSize;

/// Include the top safe area and any system insets
double getTopSpacing(BuildContext context) => MediaQuery.paddingOf(context).top + MediaQuery.viewInsetsOf(context).top + 16;

double getBottomSpacing(BuildContext context) => MediaQuery.paddingOf(context).bottom + MediaQuery.viewInsetsOf(context).bottom + 16;

/// Keep the last row above the visible FABs and their bottom margin
double getBottomSpacingWithFab(
  BuildContext context, {
  required double fabHeight,
}) {
  final fabClearance = fabHeight > 0 ? fabHeight + kFloatingActionButtonMargin : 0.0;
  return getBottomSpacing(context) + fabClearance;
}
