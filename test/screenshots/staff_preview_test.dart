/// Preview pictures of the staff pages, made-up people. Skipped normally:
///
///   PREVIEW_DIR=… flutter test --run-skipped --tags screenshots test/screenshots/staff_preview_test.dart
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/login_screen.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/staff/perms.dart';
import 'package:gold_hub/src/staff/staff_home.dart';
import 'package:gold_hub/src/staff/staff_screen.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final out = Platform.environment['PREVIEW_DIR'] ?? '/home/claude/hubpv';
  const root = ValueKey('shot');
  final a = HubShop('dar_dahab', 'محل تجريبي', 'SA', '', '', city: 'الرياض'), b = HubShop('shop_b', 'محل تجريبي 2', 'SA', '', '', city: 'جدة');

  setUpAll(() async {
    Directory(out).createSync(recursive: true);
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(appName: 'x', packageName: 'x', version: '0.0.34', buildNumber: '34', buildSignature: '');
    HubColors.apply(true);
    final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
    for (final fam in ['IBM Plex Sans Arabic', 'Roboto', 'FlutterTest', 'Ahem']) {
      final l = FontLoader(fam);
      for (final w in ['Regular', 'Medium', 'Bold']) {
        l.addFont(File('assets/fonts/IBMPlexSansArabic-$w.ttf').readAsBytes().then(ByteData.sublistView));
      }
      await l.load();
    }
    await (FontLoader('MaterialIcons')..addFont(File('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytes().then(ByteData.sublistView))).load();
  });

  Future<void> show(WidgetTester t, Widget w, Size size) async {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      RepaintBoundary(
        key: root,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: hubTheme(),
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(body: w),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> shot(WidgetTester t, String name) async {
    await t.pumpAndSettle();
    await t.runAsync(() async {
      final i = await (t.renderObject(find.byKey(root)) as RenderRepaintBoundary).toImage(pixelRatio: 2);
      File('$out/$name.png').writeAsBytesSync((await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    });
  }

  const phone = Size(400, 860), tablet = Size(1180, 820);
  Widget staff({String? open}) => StaffScreen(shops: [a, b], preview: previewStaff(), open: open);
  void as(Set<String> p) {
    HubPrefs.admin = false;
    HubPrefs.name = 'موظف الدعم';
    HubPrefs.perms = p;
  }

  tearDown(() => HubPrefs.admin = true);

  testWidgets('phone', (t) async {
    await show(t, staff(), phone);
    await shot(t, '1-list');
    await t.tap(find.byKey(const ValueKey('addStaff')));
    await shot(t, '2-add');
    await t.enterText(find.byKey(const ValueKey('staffField_الاسم')), 'سالم');
    await t.enterText(find.byKey(const ValueKey('staffField_البريد')), 'salem@example.com');
    await t.tap(find.byKey(const ValueKey('saveStaff')));
    await shot(t, '3-code');
  });
  testWidgets('phone editor', (t) async {
    await show(t, staff(), const Size(400, 1290));
    await t.tap(find.byKey(const ValueKey('person_support@example.com')));
    await shot(t, '4-buttons');
  });
  testWidgets('employee', (t) async {
    as(staffKinds.first.$3);
    await show(t, StaffHome(hub: null, shops: [a, b], onSignOut: () {}), phone);
    await shot(t, '5-his-chats');
    await t.tap(find.byKey(const ValueKey('nav_1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('staffShop_dar_dahab')));
    await shot(t, '6-his-shop');
    await t.tap(find.byKey(const ValueKey('nav_2')));
    await shot(t, '7-his-account');
  });
  testWidgets('first sign-in', (t) async {
    await show(t, LoginScreen(auth: null, onSignedIn: () {}), phone);
    await t.tap(find.byKey(const ValueKey('firstSignIn')));
    await shot(t, '8-first');
  });
  testWidgets('tablet', (t) async {
    await show(t, staff(open: 'support@example.com'), tablet);
    await shot(t, '9-tablet-admin');
  });
  testWidgets('tablet employee', (t) async {
    as(staffKinds[1].$3);
    await show(t, StaffHome(hub: null, shops: [a, b], onSignOut: () {}, initialPage: 1), tablet);
    await shot(t, '10-tablet-employee');
  });
}
