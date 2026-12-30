import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:watch_it/watch_it.dart';

import 'constants/durations.dart';
import 'generated/codegen_loader.g.dart';
import 'screens/entrance/entrance_screen.dart';
import 'services/screen_service.dart';
import 'services/theme_service.dart';
import 'theme/extensions.dart';
import 'theme/theme.dart';
import 'util/dependencies.dart';
import 'widgets/minimum_version_gate.dart';

/// Initializes app dependencies and starts the app
Future<void> main() async {
  /// Initialize Flutter related tasks
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await initializeBeforeAppStart();
    await registerServices();

    runApp(
      BokunSpizeInit(),
    );
  } catch (error, stackTrace) {
    await reportAppStartupFailure(
      error: error,
      stackTrace: stackTrace,
    );
  }
}

class BokunSpizeInit extends StatelessWidget {
  @override
  Widget build(BuildContext context) => EasyLocalization(
    useOnlyLangCode: true,
    supportedLocales: const [
      Locale('en'),
      Locale('hr'),
    ],
    fallbackLocale: const Locale('en'),
    path: 'assets/translations',
    assetLoader: const CodegenLoader(),
    child: BokunSpizeApp(),
  );
}

class BokunSpizeApp extends WatchingWidget {
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    home: StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      initialData: FirebaseAuth.instance.currentUser,
      builder: (_, authSnapshot) => authSnapshot.data == null ? EntranceScreen() : BokunSpizeScreen(),
    ),
    localizationsDelegates: [
      ...context.localizationDelegates,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: context.supportedLocales,
    locale: context.locale,
    onGenerateTitle: (_) => 'appTitle'.tr(),
    themeMode: watchIt<ThemeService>().value,
    theme: BokunSpizeTheme.light(),
    darkTheme: BokunSpizeTheme.dark(),
    themeAnimationCurve: Curves.easeIn,
    themeAnimationDuration: BokunSpizeDurations.animation,
    builder: (context, child) {
      final overlayStyle = Theme.brightnessOf(context) == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;

      final appWidget = MinimumVersionGate(
        child: child ?? const SizedBox.shrink(),
      );

      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyle.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
        ),
        child: kDebugMode
            ? Banner(
                message: '',
                color: context.colors.fat,
                location: BannerLocation.topEnd,
                layoutDirection: TextDirection.ltr,
                child: appWidget,
              )
            : appWidget,
      );
    },
  );
}

class BokunSpizeScreen extends WatchingStatefulWidget {
  @override
  State<BokunSpizeScreen> createState() => BokunSpizeScreenState();
}

class BokunSpizeScreenState extends State<BokunSpizeScreen> {
  final screen = getIt.get<ScreenService>();

  @override
  void initState() {
    super.initState();
    screen.startTrackingTabs();
  }

  @override
  void dispose() {
    screen.stopTrackingTabs();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => screen.getProperWidget(
    watchIt<ScreenService>().value,
  );
}
