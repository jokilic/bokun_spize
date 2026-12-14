import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

// TODO: Look like [SearchError]
class PaywallError extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Text(
    'paywallPlansLoadFailed'.tr(),
    textAlign: TextAlign.center,
  );
}
