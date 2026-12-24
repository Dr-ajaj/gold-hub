import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/auth.dart';
import 'package:gold_hub/src/auto_lock.dart';
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/login_screen.dart';
import 'package:gold_hub/src/mfa.dart';
import 'package:gold_hub/src/mfa_screens.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A sign-in server with second codes. Phone `f1` answers 111111, `f2` 222222…
class _Server {
  _Server({int phones = 0}) {
    for (var i = 1; i <= phones; i++) {
      factors.add(_factor(i, 'verified'));
    }
  }
  final factors = <Map<String, Object?>>[];
  int _n = 0;

  static final _exp =
      DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch ~/
      1000;
  static String _b64(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');

  Map<String, Object?> _factor(int i, String status) {
    _n = i;
    return {
      'id': 'f$i',
      'factor_type': 'totp',
      'status': status,
      'created_at': '2026-12-2${i}T00:00:00Z',
      'updated_at': '2026-12-2${i}T00:00:00Z',
    };
  }

  Map<String, Object?> get _user => {
    'id': '00000000-0000-0000-0000-0000000000d1',
    'aud': 'authenticated',
    'email': 'd@x.com',
    'app_metadata': <String, Object?>{},
    'user_metadata': <String, Object?>{},
    'created_at': '2026-12-01T00:00:00Z',
    'factors': factors,
  };

  Map<String, Object?> _session(String aal) => {
    'access_token':
        '${_b64({'alg': 'HS256'})}.${_b64({'sub': 'd1', 'exp': _exp, 'session_id': 's', 'aal': aal})}.x',
    'refresh_token': 'r-$aal',
    'token_type': 'bearer',
    'expires_in': 86400,
    'expires_at': _exp,
    'user': _user,
  };

  bool _up(http.Request q) {
    final token = (q.headers['Authorization'] ?? '').split('.');
    return token.length == 3 &&
        utf8
            .decode(base64Url.decode(base64Url.normalize(token[1])))
            .contains('aal2');
  }

  bool get _on => factors.any((f) => f['status'] == 'verified');

  Future<http.Response> call(http.Request q) async {
    final path = q.url.path;
    Object? body = <String, Object?>{};
    var status = 200;
    if (path.endsWith('/token')) {
      final r = (jsonDecode(q.body) as Map)['refresh_token'];
      body = _session(r == 'r-aal2' && _on ? 'aal2' : 'aal1');
    } else if (path.endsWith('/user')) {
      body = _user;
    } else if (path.endsWith('hub_whoami')) {
      body = {'developer': _up(q) || !_on};
    } else if (path.endsWith('/factors')) {
      final f = _factor(_n + 1, 'unverified');
      factors.add(f);
      body = {
        'id': f['id'],
        'type': 'totp',
        'totp': {
          'qr_code': '',
          'secret': 'JBSWY3DPEHPK3PXP',
          'uri':
              'otpauth://totp/Hub:d@x.com?secret=JBSWY3DPEHPK3PXP&issuer=Hub',
        },
      };
    } else if (path.endsWith('/challenge')) {
      body = {'id': 'c', 'type': 'totp', 'expires_at': _exp};
    } else if (path.endsWith('/verify')) {
      final id = path.split('/').reversed.elementAt(1);
      if ((jsonDecode(q.body) as Map)['code'] == id.substring(1) * 6) {
        factors.firstWhere((f) => f['id'] == id)['status'] = 'verified';
        body = _session('aal2');
      } else {
        status = 422;
        body = {
          'code': 'mfa_verification_failed',
          'error_code': 'mfa_verification_failed',
          'msg': 'Invalid TOTP code entered',
        };
      }
    } else if (q.method == 'DELETE' && path.contains('/factors/')) {
      final id = path.split('/').last;
      factors.removeWhere((f) => f['id'] == id);
      body = {'id': id};
    }
    return http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
      request: q,
    );
  }

  HubAuth auth() => HubAuth(
    SupabaseClient(
      'http://localhost',
      'k',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient(call),
    ),
  );
}

Future<void> _fonts() async {
  Future<void> load(String family, List<File> files) async {
    final l = FontLoader(family);
    for (final f in files.where((f) => f.existsSync())) {
      l.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await l.load();
  }

  for (final family in ['Roboto', 'FlutterTest', 'IBM Plex Sans Arabic']) {
    await load(family, [
      for (final w in ['Regular', 'Medium', 'Bold'])
        File('assets/fonts/IBMPlexSansArabic-$w.ttf'),
    ]);
  }
  await load('MaterialIcons', [
    File(
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ),
  ]);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('no code turned on: the password alone signs in, as before', () async {
    final a = _Server().auth();
    expect(await a.signIn('d@x.com', 'p', remember: true), isNull);
    expect(a.mfa.needsCode, isFalse);
  });

  test('password alone owes the code; either phone opens', () async {
    final a = _Server(phones: 2).auth();
    expect(await a.signIn('d@x.com', 'p', remember: true), isNull);
    expect(a.mfa.needsCode, isTrue);
    expect(await a.isDeveloper(), isFalse);
    expect(await a.enterCode('999999'), Mfa.wrongCode);
    expect(a.mfa.needsCode, isTrue);
    expect(await a.enterCode('222222'), isNull);
    expect(a.mfa.needsCode, isFalse);
    expect(await a.isDeveloper(), isTrue);
  });

  test(
    'a session older than the code is caught by asking the server',
    () async {
      final s = _Server();
      final a = s.auth();
      await a.signIn('d@x.com', 'p', remember: true);
      s.factors.add(s._factor(1, 'verified'));
      expect(a.mfa.needsCode, isFalse);
      expect(await a.mfa.check(), isTrue);
      await a.db.auth.refreshSession();
      expect(a.mfa.needsCode, isTrue);
    },
  );

  test('an unfinished phone neither counts nor piles up', () async {
    final s = _Server();
    final a = s.auth();
    await a.signIn('d@x.com', 'p', remember: true);
    await a.mfa.start('Hub');
    expect(await a.mfa.phones(), isEmpty);
    final second = await a.mfa.start('Hub');
    expect(s.factors.length, 1);
    expect(await a.mfa.confirm(second.id, '000000'), Mfa.wrongCode);
    expect(await a.mfa.confirm(second.id, '222222'), isNull);
    expect((await a.mfa.phones()).length, 1);
  });

  group('screens', () {
    final key = GlobalKey();
    Future<void> show(WidgetTester t, Widget home) async {
      t.view.physicalSize = const Size(780, 1500);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.runAsync(_fonts);
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: hubTheme(),
            builder: (c, w) =>
                Directionality(textDirection: TextDirection.rtl, child: w!),
            home: home,
          ),
        ),
      );
    }

    /// Lets the scripted server answer, then redraws.
    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 5; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 300));
      }
    }

    /// MFA_SHOT=dir also writes the pictures.
    Future<void> shot(WidgetTester t, String name) async {
      final dir = Platform.environment['MFA_SHOT'];
      if (dir == null) return;
      await t.runAsync(() async {
        final img =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    testWidgets('sign-in asks for the code before opening', (t) async {
      final a = _Server(phones: 1).auth();
      var opened = false;
      await show(t, LoginScreen(auth: a, onSignedIn: () => opened = true));
      await t.enterText(find.byType(TextField).first, 'd@x.com');
      await t.enterText(find.byType(TextField).last, 'p');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await settle(t);
      expect(find.text('رمز التحقق'), findsOneWidget);
      expect(opened, isFalse);
      await shot(t, '1-code');
      await t.enterText(find.byKey(const ValueKey('mfaCode')), '999999');
      await t.tap(find.text('تأكيد'));
      await settle(t);
      expect(find.text(Mfa.wrongCode), findsOneWidget);
      expect(opened, isFalse);
      await t.enterText(find.byKey(const ValueKey('mfaCode')), '111111');
      await t.tap(find.text('تأكيد'));
      await settle(t);
      expect(opened, isTrue);
    });

    testWidgets('auto-lock: the password asks for the code again', (t) async {
      HubPrefs.autoLock = true;
      final a = _Server(phones: 1).auth();
      await t.runAsync(() async {
        await a.signIn('d@x.com', 'p', remember: true);
        await a.enterCode('111111');
      });
      await t.pumpWidget(
        MaterialApp(
          theme: hubTheme(),
          builder: (c, w) => AutoLock(auth: a, child: w!),
          home: const Text('home'),
        ),
      );
      await t.pump(Duration(minutes: HubPrefs.lockMinutes, seconds: 1));
      expect(find.text('القاعدة مقفلة'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'p');
      await t.tap(find.text('افتح'));
      await settle(t);
      expect(find.text('رمز التحقق'), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('mfaCode')), '111111');
      await t.tap(find.text('تأكيد'));
      await settle(t);
      expect(find.text('رمز التحقق'), findsNothing);
      expect(find.text('القاعدة مقفلة'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('turn on, add a second phone, remove one', (t) async {
      final s = _Server();
      final a = s.auth();
      await t.runAsync(() => a.signIn('d@x.com', 'p', remember: true));
      var saved = 0;
      await show(
        t,
        MfaScreen(
          server: 'قاعدة البيانات',
          mfa: a.mfa,
          onChanged: () async => saved++,
        ),
      );
      await settle(t);
      for (final (i, start) in ['تفعيل', 'إضافة جهاز'].indexed) {
        await t.tap(find.text(start));
        await settle(t);
        if (i == 0) await shot(t, '2-enroll');
        await t.enterText(
          find.byKey(const ValueKey('mfaCode')),
          '${i + 1}' * 6,
        );
        await t.ensureVisible(find.text('تفعيل'));
        await t.tap(find.text('تفعيل'));
        await settle(t);
        expect(find.text(phoneName(i)), findsOneWidget);
      }
      await shot(t, '3-phones');
      expect(saved, 2);
      await t.tap(find.text('إزالة').last);
      await settle(t);
      await t.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(FilledButton),
        ),
      );
      await settle(t);
      expect(s.factors.length, 1);
      expect(find.text(phoneName(1)), findsNothing);
    });
  });
}
