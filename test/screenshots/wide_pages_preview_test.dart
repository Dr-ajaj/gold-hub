/// «الإعدادات» and «الرسائل» on a big screen. Skipped normally.
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/home_screen.dart';
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/velvet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final out = Platform.environment['PREVIEW_DIR']!;
  const root = ValueKey('shot');

  setUpAll(() async {
    Directory(out).createSync(recursive: true);
    SharedPreferences.setMockInitialValues({});
    final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
    Future<ByteData> read(String p) => File(p).readAsBytes().then(ByteData.sublistView);
    for (final fam in ['IBM Plex Sans Arabic', 'Roboto', 'FlutterTest']) {
      final l = FontLoader(fam);
      for (final w in ['Regular', 'Medium', 'Bold']) {
        l.addFont(read('assets/fonts/IBMPlexSansArabic-$w.ttf'));
      }
      await l.load();
    }
    await (FontLoader('MaterialIcons')..addFont(read('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'))).load();
  });

  testWidgets('wide pages', (t) async {
    await t.runAsync(Velvet.instance.load);
    t.view.physicalSize = const Size(1180, 820) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    HubPrefs.look = AppLook.dusk;
    HubColors.at(1);
    for (final (name, section) in const [('chats', 2), ('settings', 3)]) {
      await t.pumpWidget(RepaintBoundary(
        key: root,
        child: MaterialApp(
          key: ValueKey(name),
          debugShowCheckedModeBanner: false,
          theme: hubTheme(),
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: HomeScreen(
            hub: null,
            preview: [HubShop('s0', 'دار دهب', 'SY', '', ''), HubShop('s1', 'مجوهرات الجود', 'SA', '', '')],
            initialSection: section,
            onSignOut: () async {},
          ),
        ),
      ));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final b = t.renderObject<RenderRepaintBoundary>(find.byKey(root));
      await t.runAsync(() async {
        final img = await b.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        await File('$out/tablet-$name.png').writeAsBytes(png!.buffer.asUint8List());
      });
    }
  });
}
