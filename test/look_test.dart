import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the button goes فاتح, غروب, ليلي and back the same way', () async {
    SharedPreferences.setMockInitialValues({'dark': false});
    await HubPrefs.load();
    expect(HubPrefs.look, AppLook.light);
    final seen = <AppLook>[];
    for (var i = 0; i < 4; i++) {
      await HubPrefs.stepLook();
      seen.add(HubPrefs.look);
    }
    expect(seen, [AppLook.dusk, AppLook.night, AppLook.dusk, AppLook.light]);
  });

  test('a phone that had «ليلي» keeps it; the choice stays', () async {
    SharedPreferences.setMockInitialValues({'dark': true});
    await HubPrefs.load();
    expect(HubPrefs.look, AppLook.night);
    await HubPrefs.setLook(AppLook.dusk);
    await HubPrefs.load();
    expect(HubPrefs.look, AppLook.dusk);
    expect(HubPrefs.dark, isTrue);
    await HubPrefs.setFollowSystem(true);
    await HubPrefs.load();
    expect(HubPrefs.followSystem, isTrue);
  });
}
