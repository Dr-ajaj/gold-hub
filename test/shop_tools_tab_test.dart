import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/shell/ui.dart';
import 'package:gold_hub/src/shop_tools_tab.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:material_ui/material_ui.dart';

/// The plan, tools and update panels of one shop (decision 2026-12-14).
void main() {
  Widget app(Widget child) => MaterialApp(
    theme: hubTheme(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: RepaintBoundary(key: const ValueKey('shot'), child: child),
      ),
    ),
  );

  testWidgets('every tool with its state, the plan and the update type', (
    t,
  ) async {
    t.view.physicalSize = const Size(430, 1500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final calls = <String>[];
    final out = Platform.environment['PREVIEW_DIR'];
    if (out != null) await t.runAsync(_fonts);
    await t.pumpWidget(
      app(
        ShopToolsTab(
          features: previewFeatures,
          featuresError: null,
          minBuild: 30,
          latestBuild: 31,
          busy: false,
          onSetFeature: (k, s) => calls.add('$k=$s'),
          onSetPlan: (p) => calls.add('plan=$p'),
          onSetUpdate: (big) => calls.add('big=$big'),
          staffLimit: const StaffLimit.value(previewStaffLimit),
          onSetStaffLimit: (n) => calls.add('staff=$n'),
        ),
      ),
    );
    for (final n in [
      'الكسر',
      'الورشة',
      'طلبات التفصيل',
      'التصليح',
      'تنبيه حركة السعر',
      'تحديث الأسعار التلقائي',
      'أدوات الإعدادات',
    ]) {
      expect(find.text(n), findsOneWidget);
    }
    expect(find.textContaining('قيد الإنشاء'), findsNWidgets(4));
    // Switched on, but the shop's server doesn't open it: said plainly.
    expect(find.text('لم تُفتح في التطبيق بعد'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('switch_scrap')));
    await t.tap(
      find.descendant(
        of: find.byKey(const ValueKey('planPanel')),
        matching: find.text('كاملة'),
      ),
    );
    await t.ensureVisible(find.byKey(const ValueKey('updatePanel')));
    await t.pump();
    await t.tap(
      find.descendant(
        of: find.byKey(const ValueKey('updatePanel')),
        matching: find.text('كبير'),
      ),
    );
    // Tapping the selected option does nothing.
    await t.tap(
      find.descendant(
        of: find.byKey(const ValueKey('updatePanel')),
        matching: find.text('صغير'),
      ),
    );
    expect(calls, ['scrap=on', 'plan=full', 'big=true']);

    if (out != null) {
      await t.pumpAndSettle();
      final b = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')),
      );
      await t.runAsync(() async {
        final ui.Image im = await b.toImage();
        final png = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$out/hub_tools.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
  });

  Widget tab({
    Map<String, dynamic>? features,
    StaffLimit? staff,
    List<String>? calls,
    String plan = 'basic',
  }) => app(
    ShopToolsTab(
      features: features ?? {...previewFeatures, 'plan': plan},
      featuresError: null,
      minBuild: 30,
      latestBuild: 31,
      busy: false,
      onSetFeature: (k, s) => calls?.add('$k=$s'),
      onSetPlan: (_) {},
      onSetUpdate: (_) {},
      staffLimit: staff,
      onSetStaffLimit: (n) => calls?.add('staff=$n'),
    ),
  );

  testWidgets('a tool on «حسب الخطة» shows what the shop server really opens', (t) async {
    await t.pumpWidget(
      tab(
        features: {
          'plan': 'basic',
          'full': false,
          'features': [
            {'key': 'cashbox', 'title_ar': 'الصندوق', 'released': true, 'state': 'auto', 'open': true},
            {'key': 'scrap', 'title_ar': 'الكسر', 'released': true, 'state': 'auto', 'open': false},
          ],
        },
      ),
    );
    bool on(String k) => t.widget<MiniSwitch>(find.byKey(ValueKey('switch_$k'))).value;
    expect((on('cashbox'), on('scrap')), (true, false));
  });

  testWidgets('two groups: tools (unknown keys too), prices and settings', (
    t,
  ) async {
    t.view.physicalSize = const Size(430, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final f = {
      ...previewFeatures,
      'features': [
        ...(previewFeatures['features'] as List),
        {'key': 'future_tool', 'title_ar': 'أداة جاية', 'state': 'auto'},
      ],
    };
    await t.pumpWidget(tab(features: f, staff: const StaffLimit.value(null)));
    expect(find.text('البيع والشراء مفعّلان دائماً'), findsOneWidget);
    double y(String k) => t.getTopLeft(find.byKey(ValueKey(k))).dy;
    final tools = y('group_tools'), settings = y('group_settings');
    expect(tools, lessThan(settings));
    for (final k in [
      'scrap',
      'workshop',
      'custom_orders',
      'repairs',
      'price_alerts',
      'future_tool',
    ]) {
      expect(y('tool_$k'), inExclusiveRange(tools, settings), reason: k);
    }
    expect(y('tool_auto_prices'), greaterThan(settings));
    expect(y('tool_pma_prices'), greaterThan(y('tool_auto_prices')));
    expect(y('tool_settings_tools'), greaterThan(y('tool_pma_prices')));
    expect(y('staffLimit'), greaterThan(y('tool_settings_tools')));
    // One switch per feature, none for selling and buying.
    expect(find.byType(MiniSwitch), findsNWidgets(9));
  });

  testWidgets('plan line says what each plan gives', (t) async {
    for (final (plan, line) in [
      ('basic', 'بيع وشراء، أسعار يدوية، موظف واحد، الأدوات مقفلة'),
      ('full', 'كل شيء مفتوح، أسعار تلقائية، موظفين بلا حد'),
      ('trial', 'كل شيء مفتوح للمدة التي تختارها، وبعدها يُقفل الحفظ حتى يدفع'),
    ]) {
      await t.pumpWidget(tab(plan: plan));
      expect(find.text(line), findsOneWidget, reason: plan);
    }
  });

  testWidgets('«مخصّص» on overridden rows and «إعادة كل شيء إلى الخطة»', (t) async {
    t.view.physicalSize = const Size(430, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final calls = <String>[];
    await t.pumpWidget(tab(calls: calls));
    // workshop on, price_alerts off, settings_tools on.
    expect(find.text('مخصّص'), findsNWidgets(3));
    expect(find.textContaining('يدوياً'), findsNothing);
    await t.tap(find.byKey(const ValueKey('reset_workshop')));
    expect(calls, ['workshop=auto']);
    calls.clear();
    await t.tap(find.byKey(const ValueKey('resetAll')));
    expect(calls, [
      'workshop=auto',
      'price_alerts=auto',
      'settings_tools=auto',
    ]);

    // Nothing overridden: no tag, no «إعادة كل شيء إلى الخطة».
    final plain = {
      ...previewFeatures,
      'features': [
        for (final f in previewFeatures['features'] as List)
          {...(f as Map), 'state': 'auto'},
      ],
    };
    await t.pumpWidget(tab(features: plain));
    expect(find.text('مخصّص'), findsNothing);
    expect(find.text('إعادة كل شيء إلى الخطة'), findsNothing);
  });

  testWidgets('staff limit: value, sheet with stepper and «بلا حد»', (t) async {
    t.view.physicalSize = const Size(430, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final calls = <String>[];
    await t.pumpWidget(tab(calls: calls, staff: const StaffLimit.value(1)));
    final row = find.byKey(const ValueKey('staffLimit'));
    expect(
      find.descendant(of: row, matching: find.text('1 موظف')),
      findsOneWidget,
    );
    await t.tap(row);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('staffLimitSheet')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('staffPlus')));
    await t.tap(find.byKey(const ValueKey('staffPlus')));
    await t.pump();
    expect(find.text('3'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('staffSave')));
    await t.pumpAndSettle();
    expect(calls, ['staff=3']);

    await t.tap(row);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('staffNoLimit')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('staffSave')));
    await t.pumpAndSettle();
    expect(calls, ['staff=3', 'staff=null']);

    await t.pumpWidget(tab(staff: const StaffLimit.value(null)));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('staffLimit')),
        matching: find.text('بلا حد'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('staff limit on an older shop server: muted, no action', (
    t,
  ) async {
    t.view.physicalSize = const Size(430, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final calls = <String>[];
    await t.pumpWidget(tab(calls: calls, staff: const StaffLimit.missing()));
    expect(find.text('تحتاج إلى تحديث خادم المحل'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('staffLimit')), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('staffLimitSheet')), findsNothing);
    expect(calls, isEmpty);
    // The feature switches still show.
    expect(find.byKey(const ValueKey('switch_scrap')), findsOneWidget);
  });

  testWidgets('older shop server without the switches says so', (t) async {
    await t.pumpWidget(
      app(
        ShopToolsTab(
          features: null,
          featuresError: 'مفاتيح الأدوات غير مركّبة على خادم هذا المحل بعد.',
          minBuild: null,
          latestBuild: 31,
          busy: false,
          onSetFeature: (_, _) {},
          onSetPlan: (_) {},
          onSetUpdate: (_) {},
        ),
      ),
    );
    expect(
      find.text('مفاتيح الأدوات غير مركّبة على خادم هذا المحل بعد.'),
      findsOneWidget,
    );
    expect(find.text('تعذّرت قراءة إعداد التحديث من الخادم.'), findsOneWidget);
  });
}

Future<void> _fonts() async {
  final fonts = Directory('assets/fonts').existsSync()
      ? Directory('assets/fonts')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.ttf'))
            .toList()
      : <File>[];
  for (final family in ['Roboto', 'FlutterTest', 'IBM Plex Sans Arabic']) {
    final l = FontLoader(family);
    for (final f in fonts) {
      l.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await l.load();
  }
}
