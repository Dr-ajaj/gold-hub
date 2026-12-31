/// Preview pictures of the batch of 2026-12-31. Skipped normally:
///
///   flutter test --run-skipped --tags screenshots test/screenshots
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/alert_store.dart';
import 'package:gold_hub/src/alerts_screen.dart';
import 'package:gold_hub/src/home_screen.dart';
import 'package:gold_hub/src/plans.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/push_screen.dart';
import 'package:gold_hub/src/server_care.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/shop_screen.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/tool_screens.dart' show BroadcastScreen;
import 'package:gold_hub/src/tool_screens_2.dart';
import 'package:gold_hub/src/tool_screens_4.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final out = Platform.environment['PREVIEW_DIR'] ?? '/home/claude/hubpv';
  const root = ValueKey('shot');

  setUpAll(() async {
    Directory(out).createSync(recursive: true);
    final sdk = File(Platform.resolvedExecutable)
        .parent
        .parent
        .parent
        .parent
        .parent
        .parent
        .path;
    const plex = ['Regular', 'Medium', 'Bold'];
    for (final fam in [
      'IBM Plex Sans Arabic',
      'Roboto',
      'FlutterTest',
      'Ahem',
    ]) {
      final l = FontLoader(fam);
      for (final w in plex) {
        l.addFont(
          File('assets/fonts/IBMPlexSansArabic-$w.ttf')
              .readAsBytes()
              .then(ByteData.sublistView),
        );
      }
      await l.load();
    }
    final i = FontLoader('MaterialIcons')
      ..addFont(
        File(
          '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ).readAsBytes().then(ByteData.sublistView),
      );
    await i.load();
  });

  final names = ['دار دهب', 'مجوهرات الجود', 'الياسمين', 'النور', 'الشام', 'الفرات', 'الأصيل', 'لمسة ذهب', 'الريم', 'السلطان', 'قصر الذهب', 'اللؤلؤة'];
  final shops = [
    for (var i = 0; i < 24; i++)
      HubShop('s$i', '${names[i % 12]}${i < 12 ? '' : ' ٢'}', i.isEven ? 'SY' : 'SA', '', '', city: i.isEven ? 'دمشق' : 'الرياض'),
  ];
  final dar = HubShop('dar_dahab', 'دار دهب', 'SY', '', '', city: 'دمشق');
  Finder key(String k) => find.byKey(ValueKey(k));

  for (final (name, size) in [
    ('phone', const Size(390, 844)),
    ('ipad', const Size(1180, 820)),
  ]) {
    testWidgets('batch 1231 on $name', (t) async {
      t.view.physicalSize = size * 2;
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      AlertStore.items = {};
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f.first);
        await t.pumpAndSettle();
        await t.tap(f.first);
        await t.pumpAndSettle();
      }

      Future<void> see(Finder f) async {
        await t.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first);
        await Scrollable.ensureVisible(t.element(f.first), alignment: .05);
        await t.pumpAndSettle();
      }

      Finder alerts() => find.byWidgetPredicate((w) => '${w.key}'.contains('alert_'));
      final pages = <String, (Widget, Future<void> Function()?)>{
        'home': (HomeScreen(hub: null, preview: shops, onSignOut: () {}, initialSection: 0), () => see(key('servers'))),
        'shops': (HomeScreen(hub: null, preview: shops, onSignOut: () {}, initialSection: 1), null),
        'plans': (const PlansScreen(), null),
        'messages': (BroadcastScreen(shops: shops), () => tap(key('time_120'))),
        'message-time': (BroadcastScreen(shops: shops), () => tap(key('time_custom'))),
        'push': (PushScreen(preview: previewPush(shops)), () => see(key('linkAll'))),
        'payments': (PaymentsScreen(shops: shops.take(9).toList(), preview: ([
          {'shop_id': 's0', 'next_due': '2027-01-20', 'amount': 25, 'currency': 'USD'},
        ], [
          for (var i = 0; i < 7; i++) {'id': i, 'shop_id': 's0', 'amount': 500 - i, 'currency': 'USD', 'paid_on': '2026-12-2$i', 'period_note': i == 0 ? 'تجربة' : ''},
        ])), () => tap(key('payCard_s0'))),
        'devices': (DevicesScreen(preview: previewDevices()), () async {
          await tap(find.text('باقي الأجهزة حسب الحساب'));
          await see(find.text('محل بأجهزة كثيرة'));
        }),
        'alerts-swipe': (AlertsScreen(preview: previewSnapshots), () async {
          await t.drag(alerts().at(1), const Offset(260, 0));
          await t.pumpAndSettle();
        }),
        'alerts-history': (AlertsScreen(preview: previewSnapshots), () async {
          await t.drag(alerts().first, const Offset(260, 0));
          await t.pumpAndSettle();
          await tap(key('swipe_delete'));
          await tap(key('alertHistory'));
        }),
        'shop-karats': (ShopScreen(shop: dar, hub: null), () => see(key('karatsCard'))),
        'shop-dates': (ShopScreen(shop: dar, hub: null), () async {
          await see(key('shopDate_1'));
          await Scrollable.ensureVisible(t.element(key('shopDate_1')), alignment: .8);
          await t.pumpAndSettle();
        }),
        'shop-move': (ShopScreen(shop: dar, hub: null), () async {
          await tap(key('moveCountry'));
          await tap(key('opt_SA'));
        }),
        'shop-message': (ShopScreen(shop: dar, hub: null, initialTab: 7), () async {
          await tap(find.text('رسالة لصاحب المحل'));
          await tap(find.descendant(of: key('ownerMessageRow'), matching: find.text('عدّل')));
        }),
        'clean': (ShopServerScreen(shop: previewLive().first, version: careVersion), null),
        'clean-auto': (ShopServerScreen(shop: previewLive().first, version: careVersion), () => see(key('autoClean'))),
      };
      for (final e in pages.entries) {
        await t.pumpWidget(
          RepaintBoundary(
            key: root,
            child: MaterialApp(
              key: ValueKey(e.key),
              debugShowCheckedModeBanner: false,
              theme: hubTheme(),
              locale: const Locale('ar'),
              supportedLocales: const [Locale('ar')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: Scaffold(body: e.value.$1),
            ),
          ),
        );
        await t.pumpAndSettle();
        await e.value.$2?.call();
        expect(t.takeException(), isNull, reason: e.key);
        final b = t.renderObject<RenderRepaintBoundary>(find.byKey(root));
        await t.runAsync(() async {
          final img = await b.toImage(pixelRatio: name == 'phone' ? 2 : 1.4);
          final png = await img.toByteData(format: ui.ImageByteFormat.png);
          await File('$out/$name-${e.key}.png').writeAsBytes(png!.buffer.asUint8List());
        });
      }
    });
  }
}
