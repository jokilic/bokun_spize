import 'package:material_ui/material_ui.dart';

import '../screens/account/account_screen.dart';
import '../screens/meals/meals_screen.dart';
import '../screens/walks/walks_screen.dart';
import '../screens/weights/weights_screen.dart';
import '../util/tracking.dart';

enum MainScreenItem {
  meals,
  weights,
  walks,
  account,
}

class ScreenService extends ValueNotifier<MainScreenItem> {
  ///
  /// CONSTRUCTOR
  ///

  ScreenService() : super(MainScreenItem.meals);

  ///
  /// METHODS
  ///

  var tabsVisible = false;

  /// Record the current tab once the signed-in navigation is mounted
  void startTrackingTabs() {
    tabsVisible = true;
    recordTabView();
  }

  /// Stop counting navigation requests while the entrance screen is visible
  void stopTrackingTabs() => tabsVisible = false;

  /// Record only the selected destination, including a notification launch
  void recordTabView() {
    track(
      AnalyticsEvent.primaryTabViewed,
      parameters: {
        'tab': value.name,
      },
    );
  }

  /// Triggered when the user presses navigation bar
  void changeNavigationBarItem(
    MainScreenItem item, {
    bool trackView = true,
  }) {
    /// User pressed same item
    if (value == item) {
      return;
    }

    /// Update `state`
    value = item;

    if (trackView && tabsVisible) {
      recordTabView();
    }
  }

  /// Returns proper [Widget], depending on [MainScreenItem]
  Widget getProperWidget(MainScreenItem item) {
    final newScreen = switch (item) {
      MainScreenItem.meals => MealsScreen(),
      MainScreenItem.weights => WeightsScreen(),
      MainScreenItem.walks => WalksScreen(),
      MainScreenItem.account => AccountScreen(),
    };

    return newScreen;
  }
}
