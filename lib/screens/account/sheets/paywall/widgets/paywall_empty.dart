import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

// TODO: Look like [SearchEmpty]
class PaywallEmpty extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Text(
    'paywallNoPlans'.tr(),
    textAlign: TextAlign.center,
  );
}
