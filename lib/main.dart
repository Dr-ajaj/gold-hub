import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'src/server_care.dart';
import 'src/auth.dart';
import 'src/auto_lock.dart';
import 'src/fresh_open.dart';
import 'src/hub_prefs.dart';
import 'src/security.dart';
import 'src/github_usage.dart';
import 'src/intro.dart';
import 'src/handoff_screen.dart';
import 'src/tool_screens_3.dart';
import 'src/tool_screens_4.dart';
import 'src/tool_screens_5.dart';
import 'src/config.dart';
import 'src/home_screen.dart';
import 'src/login_screen.dart';
import 'src/shop_link.dart';
import 'src/shop_screen.dart';
import 'src/plans.dart';
import 'src/preview_data.dart';
import 'src/staff/staff_screen.dart';
import 'src/theme.dart';
import 'src/push/web_token.dart' show listenPushOpens;
import 'src/push_open.dart';
import 'src/tool_screens.dart';
import 'src/tool_screens_2.dart';
import 'src/look_button.dart' show lookStepDuration;
import 'src/page_color.dart';
import 'src/snow.dart';
import 'src/velvet.dart';

/// Preview screen name (build flag, or ?p= in the «gallery» preview build).
String _pv = '';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await HubPrefs.load();
  await HubSecurity.load();
  _pv = previewScreen == 'gallery'
      ? (Uri.base.queryParameters['p'] ?? 'home')
      : previewScreen;
  // Dark is the default; «light…» previews show the light side.
  if (_pv.startsWith('dark')) HubPrefs.dark = true;
  if (_pv.startsWith('light')) HubPrefs.dark = false;
  HubColors.at(HubPrefs.shown.index.toDouble());
  showPageColor(HubColors.bg, dark: HubColors.dark);
  HubAuth? auth;
  if (previewScreen.isEmpty) {
    await Supabase.initialize(url: hubUrl, publishableKey: hubPublishableKey);
    auth = HubAuth(Supabase.instance.client);
    await auth.applyRemember();
    // A tap on a notification opens that chat or list (2026-12-30).
    unawaited(listenPushOpens((data, title) => hubOpenTap(data, title: title)));
  }
  runApp(
    HubApp(auth: auth, intro: previewScreen.isEmpty && await freshOpen()),
  );
}

class HubApp extends StatefulWidget {
  const HubApp({super.key, this.auth, this.intro = false});
  final HubAuth? auth;

  /// The opening intro: the real app, freshly opened; not previews.
  final bool intro;

  @override
  State<HubApp> createState() => _HubAppState();
}

class _HubAppState extends State<HubApp>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  /// The colours on screen: 0 = فاتح, 1 = غروب, 2 = ليلي.
  late final AnimationController _look = AnimationController(
    vsync: this,
    upperBound: 2,
    value: HubPrefs.shown.index.toDouble(),
  )..addListener(_paint);

  late bool _signedIn =
      (_pv.endsWith('home') || _pv == 'update') ||
      (widget.auth?.session != null && !widget.auth!.mfa.needsCode);
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _askCode();
    // A code turned on from another device shows with the next token.
    _authSub = widget.auth?.db.auth.onAuthStateChange.listen((e) {
      if (e.event == AuthChangeEvent.tokenRefreshed) _askCode();
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _look.dispose();
    super.dispose();
  }

  /// Sessions that still owe the second code go back to the sign-in screen.
  Future<void> _askCode() async {
    if (await widget.auth?.mfa.check() != true || !mounted) return;
    try {
      await widget.auth!.db.auth.refreshSession(); // now knows its codes
    } catch (_) {}
    if (mounted) setState(() => _signedIn = false);
  }

  /// New colours under every open page (pages, typed text and scroll stay as
  /// they are), blending while the button's sun or moon moves.
  void _retheme() {
    final to = HubPrefs.shown.index.toDouble();
    final steps = (to - _look.value).abs();
    _look.animateTo(
      to,
      duration: lookStepDuration * (steps < .6 ? .6 : steps),
      curve: Curves.easeInOutCubic,
    );
  }

  void _paint() {
    if (!mounted) return;
    HubColors.at(_look.value);
    showPageColor(HubColors.bg, dark: HubColors.dark);
    void again(Element e) {
      e.markNeedsBuild();
      e.visitChildren(again);
    }

    setState(() {});
    (context as Element).visitChildren(again);
  }

  /// «مزامنة مع نظام الجهاز»: the device went light / dark.
  @override
  void didChangePlatformBrightness() {
    if (HubPrefs.followSystem) _retheme();
  }

  @override
  Widget build(BuildContext context) {
    final p = _pv.startsWith('dark')
        ? _pv.substring(4).replaceFirst('_', '')
        : _pv.startsWith('light')
        ? _pv.substring(5).replaceFirst('_', '')
        : _pv;
    return MaterialApp(
      title: 'Database',
      debugShowCheckedModeBanner: false,
      theme: hubTheme(),
      color: HubColors.bg,
      themeAnimationDuration: Duration.zero,
      builder: (context, child) => AnnotatedRegion(
        value: hubBars(),
        child: IntroGate(
          play: widget.intro,
          child: AutoLock(
            auth: widget.auth,
            child: SnowLayer(
              allowed: () => _signedIn && HubPrefs.admin,
              child: NotificationListener<ScrollNotification>(
                onNotification: Velvet.instance.onScroll,
                child: child ?? const SizedBox(),
              ),
            ),
          ),
        ),
      ),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: p == 'crashes'
          ? CrashReportsScreen(preview: previewCrashes())
          : p == 'support'
          ? SupportInboxScreen(
              preview: previewSupport(),
              previewPeople: previewSupportPeople,
            )
          : p == 'devices'
          ? DevicesScreen(preview: previewDevices())
          : p == 'prices'
          ? GoldPricesScreen(preview: previewPrices())
          : p == 'minutes'
          ? GithubMinutesScreen(
              preview: ActionsUsage({
                'linux': 1150,
                'windows': 260,
                'macos': 14,
              }, 0),
            )
          : p == 'health'
          ? ServerHealthScreen(preview: previewLive())
          : p == 'score'
          ? HealthScoreScreen(preview: previewLive())
          : p == 'compare'
          ? CompareScreen(preview: (previewLive(), previewBilling.$2))
          : p == 'usage'
          ? UsageScreen(preview: previewLive())
          : p == 'weekly'
          ? WeeklyReportScreen(preview: previewReport())
          : p == 'newshop'
          ? NewShopScreen()
          : p == 'backup'
          ? BackupScreen(
              shops: [_previewShop, _previewShop2],
              preview: previewBackups,
            )
          : p == 'changelog'
          ? ChangelogScreen(preview: previewChangelog)
          : p == 'contracts'
          ? ContractsScreen(
              shops: [_previewShop, _previewShop2],
              preview: previewContracts(),
            )
          : p == 'map'
          ? ShopsMapScreen(shops: [for (final x in previewLive()) x.shop])
          : p == 'fx'
          ? CurrenciesScreen(preview: (previewRates, previewBilling.$2))
          : p == 'team'
          ? StaffScreen(
              shops: [_previewShop, _previewShop2],
              preview: previewStaff(),
            )
          : p == 'pilot'
          ? PilotScreen(shops: [_previewShop, _previewShop2])
          : p == 'maint'
          ? MaintenanceScreen(shops: [_previewShop, _previewShop2])
          : p == 'settings'
          ? HubSettingsScreen(onTheme: _retheme)
          : p == 'export'
          ? ExportScreen()
          : p == 'alerts'
          ? AlertsScreen(preview: previewSnapshots)
          : p == 'versions'
          ? VersionsScreen(preview: previewSnapshots)
          : p == 'search'
          ? SearchScreen(preview: previewSearch)
          : p == 'payments'
          ? PaymentsScreen(
              shops: [_previewShop, _previewShop2],
              preview: previewBilling,
            )
          : p == 'plans'
          ? PlansScreen()
          : p == 'planedit'
          ? PlanEditScreen(plan: previewPlans[1])
          : p == 'broadcast'
          ? BroadcastScreen(shops: [_previewShop, _previewShop2])
          : p == 'handoff'
          ? HandoffScreen(
              shops: previewHandoffShops,
              store: previewHandoffStore(),
            )
          : p == 'notes'
          ? NotesScreen(
              shops: [_previewShop, _previewShop2],
              preview: previewNotes,
            )
          : p == 'templates'
          ? TemplatesScreen(preview: previewTemplates)
          : p == 'audit'
          ? AuditScreen(
              shops: [_previewShop, _previewShop2],
              preview: previewAudit,
            )
          : p == 'broadcast'
          ? BroadcastScreen(shops: [_previewShop])
          : p.startsWith('shop')
          ? ShopScreen(
              shop: _previewShop,
              hub: null,
              initialTab: int.tryParse(p.substring(4)) ?? 0,
            )
          : _signedIn
          ? HomeScreen(
              hub: widget.auth?.db,
              preview: [_previewShop, _previewShop2],
              initialSection: previewScreen.isEmpty
                  ? null
                  : int.tryParse(Uri.base.queryParameters['s'] ?? ''),
              onTheme: _retheme,
              onSignOut: () async {
                await widget.auth?.signOut();
                setState(() => _signedIn = false);
              },
            )
          : LoginScreen(
              auth: widget.auth,
              onSignedIn: () => setState(() => _signedIn = true),
            ),
    );
  }
}

final _previewShop = HubShop(
  'dar_dahab',
  'دار دهب',
  'SY',
  '',
  '',
  city: 'دمشق',
);
final _previewShop2 = HubShop(
  'test_shop',
  'محل تجربة',
  'SA',
  '',
  '',
  city: 'الرياض',
  pilot: true,
);
