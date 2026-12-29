/// Preview pictures of «تصفير كامل لبيانات المحل», «حذف الحساب» and
/// «أنشئ الحساب بكلمة السر», «حذف» in «الأجهزة» (shop server v202). Skipped normally:
///
///   PREVIEW_DIR=… flutter test --run-skipped --tags screenshots test/screenshots/delete_reset_preview_test.dart
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/shop/reset_dialogs.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/shop_screen.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/tool_screens_4.dart';
import 'package:gold_hub/src/widgets.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final out = Platform.environment['PREVIEW_DIR'] ?? '/home/claude/hubpv';
  const root = ValueKey('shot');
  final shop = HubShop('al_joud', 'مجوهرات الجود', 'SY', '', '');

  setUpAll(() async {
    Directory(out).createSync(recursive: true);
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

  Widget app(Widget home) => RepaintBoundary(
    key: root,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: hubTheme(),
      locale: const Locale('ar'),
      builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
      home: home,
    ),
  );

  Future<void> save(WidgetTester t, String name) async {
    await t.pumpAndSettle();
    final b = t.renderObject<RenderRepaintBoundary>(find.byKey(root));
    await t.runAsync(() async {
      final ui.Image img = await b.toImage(pixelRatio: 2);
      File('$out/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      img.dispose();
    });
  }

  void phone(WidgetTester t, [double h = 900]) {
    t.view.physicalSize = Size(390 * 2, h * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
  }

  testWidgets('hub: «إجراءات حساسة» with «تصفير كامل لبيانات المحل»', (t) async {
    phone(t, 1800);
    await t.pumpWidget(app(ShopScreen(shop: shop, hub: null, initialTab: 5)));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('shopReset')));
    await t.pumpAndSettle();
    expect(find.text('تصفير كامل لبيانات المحل'), findsOneWidget);
    await save(t, 'hub_1_sensitive_reset_row');
  });

  testWidgets('hub: the reset questions', (t) async {
    phone(t);
    await t.pumpWidget(app(Scaffold(backgroundColor: HubColors.bg, body: ShopResetIntro(shopName: shop.name))));
    await save(t, 'hub_2_reset_step1');
    await t.pumpWidget(app(Scaffold(backgroundColor: HubColors.bg, body: ShopResetTyped(shopName: shop.name))));
    await save(t, 'hub_3_reset_step2_empty');
    await t.pumpWidget(app(Scaffold(backgroundColor: HubColors.bg, body: ShopResetTyped(key: const ValueKey('typed'), shopName: shop.name, initial: 'تصفير'))));
    await save(t, 'hub_4_reset_step2_typed');
  });

  testWidgets('hub: member sheet with «حذف الحساب» and its two questions', (t) async {
    phone(t, 1500);
    await t.pumpWidget(app(ShopScreen(shop: shop, hub: null, initialTab: 2)));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('member_2')));
    await t.tap(find.byKey(const ValueKey('member_2')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('deleteAccount')));
    await save(t, 'hub_5_member_sheet_delete');

  });

  testWidgets('hub: member sheet with «أنشئ الحساب بكلمة السر»', (t) async {
    phone(t, 1500);
    await t.pumpWidget(app(ShopScreen(shop: shop, hub: null, initialTab: 2)));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('member_4')));
    await t.tap(find.byKey(const ValueKey('member_4')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('createPassword')), 'Joud2026');
    await t.ensureVisible(find.byKey(const ValueKey('createAccount')));
    await save(t, 'hub_8_create_password');
  });

  // The two questions, as the sheet asks them on a live shop.
  const email = 'seller@aljoud.example';
  for (final (name, title, body) in [
    ('hub_6_delete_q1', 'تحذف حساب $email؟', 'يُحذف الحساب نهائياً ولا يستطيع الدخول، ولا رجوع.'),
    ('hub_7_delete_q2', 'تأكيد أخير', 'سيُحذف حساب $email وكل ما يخصه في هذا المحل الآن. لا يمكن التراجع.'),
  ]) {
    testWidgets('hub: $name', (t) async {
      phone(t);
      await t.pumpWidget(app(Builder(
        builder: (c) => Scaffold(
          backgroundColor: HubColors.bg,
          body: Center(child: TextButton(key: const ValueKey('ask'), onPressed: () => confirmDialog(c, title, body), child: const Text('…'))),
        ),
      )));
      await t.tap(find.byKey(const ValueKey('ask')));
      await save(t, name);
    });
  }

  testWidgets('hub: «الأجهزة» with «حذف» beside «حظر», and its question', (t) async {
    phone(t, 1150);
    await t.pumpWidget(app(DevicesScreen(preview: previewDevices())));
    await t.pumpAndSettle();
    expect(find.text('حذف'), findsWidgets);
    expect(t.takeException(), isNull);
    await save(t, 'hub_9_device_delete');
    phone(t);
    await t.pumpWidget(app(DevicesScreen(preview: [previewDevices().last])));
    await t.pumpAndSettle();
    await t.tap(find.text('حذف').first);
    await save(t, 'hub_9b_device_delete_question');
  });
}
