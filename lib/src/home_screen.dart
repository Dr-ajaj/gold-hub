import 'dart:async';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'finger_pager.dart';
import 'alert_store.dart';
import 'alerts.dart';
import 'app_back.dart';
import 'export/save_file.dart';
import 'github_usage.dart';
import 'handoff_checks.dart';
import 'handoff_screen.dart';
import 'handoff_server.dart';
import 'home/mesh.dart';
import 'home/records.dart';
import 'home/renew.dart';
import 'home/server_state.dart';
import 'home/widgets.dart';
import 'hub_prefs.dart';
import 'insights.dart';
import 'plans.dart';
import 'preview_data.dart';
import 'push.dart';
import 'push_open.dart';
import 'push_screen.dart';
import 'security.dart';
import 'shell/nav.dart';
import 'shell/overview.dart';
import 'shell/sections.dart';
import 'shell/ui.dart';
import 'server_care.dart';
import 'shop/shop_ui.dart' show ovalInput;
import 'shop_devices.dart' show deviceLabel;
import 'shop_link.dart';
import 'shop_lists.dart' show ShowAllRow;
import 'under_drawer.dart';
import 'shop_screen.dart';
import 'snow.dart';
import 'staff/staff_home.dart';
import 'staff/staff_screen.dart';
import 'support_pulse.dart';
import 'live_border.dart';
import 'raised.dart';
import 'theme.dart';
import 'tool_screens.dart';
import 'tool_screens_2.dart';
import 'tool_screens_3.dart';
import 'tool_screens_4.dart';
import 'tool_screens_5.dart';
import 'update/update_banner.dart';
import 'whats_new.dart';
import 'widgets.dart';
import 'look_button.dart';

part 'home/extras.dart';

/// The hub as a dense admin dashboard (approved preview «hub-simple»,
/// 2026-12-15): 4 pages (الرئيسية، المحلات، الرسائل، الإعدادات) in a compact
/// floating bar on phones, or a narrow rail on wide screens and in
/// landscape. Everything else opens from these pages or «أدوات متقدمة».
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.hub,
    required this.onSignOut,
    this.onTheme,
    this.preview = const [],
    this.initialSection,
  });
  final SupabaseClient? hub;
  final VoidCallback onSignOut;
  final VoidCallback? onTheme;
  final List<HubShop> preview;

  /// Opens on this page (0..3, preview builds); otherwise the last one.
  final int? initialSection;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// The head of «الرسائل»: «1 رسالة غير مقروءة · 1 طلب محادثة».
String messagesMeta(int messages, int requests) {
  if (messages == 0 && requests == 0) return 'لا يوجد ما ينتظر الرد';
  return [
    if (messages > 0) messages == 1 ? 'رسالة غير مقروءة' : messages == 2 ? 'رسالتان غير مقروءتين' : '$messages ${messages <= 10 ? 'رسائل غير مقروءة' : 'رسالة غير مقروءة'}',
    if (requests > 0) requests == 1 ? 'طلب محادثة' : requests == 2 ? 'طلبا محادثة' : '$requests ${requests <= 10 ? 'طلبات محادثة' : 'طلب محادثة'}',
  ].join(' · ');
}

/// Wide layout (rail, two columns, master-detail): wide windows, and any
/// landscape screen (a phone turned sideways included).
bool hubWide(BuildContext context, double width) =>
    width >= 900 || MediaQuery.orientationOf(context) == Orientation.landscape;

class _HomeScreenState extends State<HomeScreen> {
  /// Kept across the rebuild that a theme switch causes.
  static int _lastPage = pageHome;

  late Future<List<HubShop>> _shops = _load();
  List<Map<String, dynamic>> _audit = const [];

  void _toggleFold(String id) =>
      setState(() => unawaited(HubPrefs.toggleFold(id)));
  HubOverview? _overview;

  late int _page = (widget.initialSection ?? _lastPage).clamp(0, 3);

  /// Shop open on the shops page (phone) or selected beside the list.
  HubShop? _shop, _lastShop;

  /// Country shown on the shops page (null = all of them).
  String? _country;

  /// Home extras: today's changes, month payments, my tasks, shops search.
  List<Map<String, dynamic>>? _today = const [];
  List<Map<String, dynamic>>? _payments;
  Map<String, double> _rates = const {};
  List<HubTask> _tasks = [];
  Map<String, DateTime> _backups = const {};
  Map<String, Map<String, dynamic>> _pings = const {};
  List<Map<String, dynamic>> _leads = const [];
  List<Map<String, dynamic>> _expenses = const [];
  List<Map<String, dynamic>> _reminders = const [];
  bool _searching = false;
  String _query = '';
  late final Future<String> _version = PackageInfo.fromPlatform().then(
    (i) => i.version,
  );

  void _redraw() {
    if (mounted) setState(() {});
  }

  /// «الرسائل» keep themselves fresh (see [SupportPulse]).
  SupportPulse? _pulse;
  final _links = <String, ShopLink>{};

  /// The numbers read themselves again every [_autoEvery] while the app is
  /// on screen. The new read replaces the old one; nothing is stored.
  static const _autoEvery = Duration(seconds: 60);
  Timer? _auto;
  AppLifecycleListener? _life;
  bool _autoBusy = false;
  String _rowsSeen = '';

  @override
  void initState() {
    super.initState();
    hubOpen.addListener(_onOpen);
    paymentsChanged.addListener(_paymentDeleted);
    if (widget.hub != null) {
      _armAuto();
      _life = AppLifecycleListener(
        onResume: () {
          _armAuto();
          unawaited(_readPings());
          final at = _overview?.loadedAt;
          if (at != null && DateTime.now().difference(at) >= _autoEvery) unawaited(_autoRefresh());
        },
        onHide: () => _auto?.cancel(),
        onPause: () => _auto?.cancel(),
      );
    }
    if (hubOpen.value != null) WidgetsBinding.instance.addPostFrameCallback((_) => _onOpen());
  }

  @override
  void dispose() {
    hubOpen.removeListener(_onOpen);
    paymentsChanged.removeListener(_paymentDeleted);
    _auto?.cancel();
    _life?.dispose();
    _pulse?.stop();
    for (final l in _links.values) {
      l.dispose();
    }
    super.dispose();
  }

  void _armAuto() {
    _auto?.cancel();
    _auto = Timer.periodic(_autoEvery, (_) {
      unawaited(_readPings());
      unawaited(_autoRefresh());
    });
  }

  void _paymentDeleted() {
    if (widget.hub != null) unawaited(_readExtras());
  }

  /// «السيرفرات»: one small read of its own, so the times are of now as soon
  /// as the app is opened again, however slow the shops' servers are. The
  /// page is drawn again even when nothing new came: «قبل ساعة» moves on.
  Future<void> _readPings() async {
    final hub = widget.hub;
    if (hub == null) return;
    try {
      final rows = await hub.from('shop_pings').select();
      _pings = {for (final r in rows) '${r['shop_id']}': r};
    } catch (_) {
      // Offline: the rows from before stay.
    }
    _redraw();
  }

  /// Quiet: no spinner, the page stays where it is; a failed read keeps the
  /// old numbers and the next one tries again.
  Future<void> _autoRefresh() async {
    final hub = widget.hub;
    // Not while the first read (or a pull to refresh) is still running.
    if (hub == null || _autoBusy || !HubPrefs.admin || _overview == null) return;
    _autoBusy = true;
    final before = _overview;
    try {
      await HubPrefs.refresh(hub);
      final rows = await hub.from('shops').select().order('created_at');
      final shops = [for (final r in rows) HubShop.fromRow(r)];
      List<Map<String, dynamic>>? audit;
      try {
        audit = List<Map<String, dynamic>>.from(
          await hub.from('audit_log').select().order('at', ascending: false).limit(8),
        );
      } catch (_) {}
      final o = await loadOverview(hub, shops).timeout(const Duration(seconds: 45));
      // A pull to refresh ran meanwhile: its read is newer.
      if (!mounted || !identical(_overview, before)) return;
      setState(() {
        if (audit != null) _audit = audit;
        // The shop list is swapped only when a shop changed, so an open shop
        // page is left as it is.
        final seen = '$rows';
        if (seen != _rowsSeen) {
          _rowsSeen = seen;
          _shops = SynchronousFuture(shops);
          final open = _shop;
          if (open != null) _shop = shops.where((s) => s.id == open.id).firstOrNull;
          _startPulse(shops);
        }
        _overview = o;
      });
      unawaited(_readExtras());
    } catch (_) {
      // Offline or slow: the old numbers stay.
    } finally {
      _autoBusy = false;
    }
  }

  void _startPulse(List<HubShop> shops) {
    final hub = widget.hub;
    _pulse?.stop();
    if (hub == null || !HubPrefs.admin) return;
    _pulse = SupportPulse(
      read: () => readSupport(hub, shops, _links),
      onData: (d) {
        final o = _overview;
        if (!mounted || o == null) return;
        final next = o.withSupport(d);
        if (next.supportSignature != o.supportSignature) setState(() => _overview = next);
      },
    )..start();
  }

  /// A tap on a notification: that conversation, or «طلبات الأجهزة».
  Future<void> _onOpen() async {
    final t = hubOpen.value;
    if (t == null || !mounted) return;
    hubOpen.value = null;
    final shops = await _shops;
    if (!mounted) return;
    final shop = shops.where((s) => s.id == t.shop || (t.shop == null && s.name == t.shopName)).firstOrNull;
    if (t.support) {
      _go(pageMessages);
      _openSupport(shops, shop: shop, shopUuid: t.shopUuid, member: t.member);
    } else {
      _openDevices(shops, requests: true);
    }
  }

  /// «رسائل الدعم», straight into one conversation when [shop] is given.
  void _openSupport(List<HubShop> shops, {HubShop? shop, String? shopUuid, String? member}) => _openThen(
    SupportInboxScreen(
      hub: widget.hub,
      shops: shops,
      preview: widget.hub == null ? previewSupport() : null,
      previewPeople: previewSupportPeople,
      openShop: shop?.id,
      openUuid: shopUuid,
      openMember: member,
    ),
  );

  void _openDevices(List<HubShop> shops, {bool requests = false}) => _openThen(
    DevicesScreen(
      hub: widget.hub,
      shops: shops,
      preview: widget.hub == null ? previewDevices() : null,
      previewRequests: widget.hub == null ? (_overview?.deviceRequests ?? const []) : null,
    ),
  );

  /// Opens [w]; when it closes, the pulse looks at once (read, accepted…).
  void _openThen(Widget w) {
    final f = _nav.currentState?.push(MaterialPageRoute<void>(builder: (_) => w));
    f?.then((_) => _pulse?.beat());
  }

  /// Older 8-tab index to open the shop page on (see `shopTabFor`).
  int _shopTab = 0;

  Future<List<HubShop>> _load() async {
    final hub = widget.hub;
    if (hub == null) {
      _audit = previewAudit;
      _readOverview(widget.preview);
      _readExtras();
      return widget.preview;
    }
    await HubPrefs.refresh(hub);
    HubPush.refresh(hub); // keeps this device's token fresh, never blocks
    final rows = await hub.from('shops').select().order('created_at');
    // An employee's hub is StaffHome: nothing of the admin's is read.
    if (!HubPrefs.admin) return [for (final r in rows) HubShop.fromRow(r)];
    try {
      _audit = List<Map<String, dynamic>>.from(
        await hub
            .from('audit_log')
            .select()
            .order('at', ascending: false)
            .limit(8),
      );
    } catch (_) {}
    final shops = [for (final r in rows) HubShop.fromRow(r)];
    _rowsSeen = '$rows';
    autoBackup(hub, shops); // daily, quiet, never blocks the screen
    _readOverview(shops);
    _readExtras();
    return shops;
  }

  /// Live numbers for the pages and the bar; never blocks the screen.
  void _readOverview(List<HubShop> shops) {
    loadOverview(widget.hub, shops).then(
      (o) {
        if (mounted) setState(() => _overview = o);
        if (mounted) _startPulse(shops);
      },
      onError: (_) {
        if (mounted) setState(() => _overview = HubOverview(loaded: true));
      },
    );
  }

  void _reload() => setState(() {
    _overview = null;
    _shops = _load();
  });

  Future<void> _refresh() async {
    _reload();
    await _shops;
  }

  /// Screens open above a section, on their own navigator so the section
  /// bar stays visible and can take the user back.
  final _nav = GlobalKey<NavigatorState>();
  late final _depth = _Depth(() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final deep = _nav.currentState?.canPop() ?? false;
      if (mounted && deep != _deep) setState(() => _deep = deep);
    });
  });
  bool _deep = false;

  void _open(Widget w) =>
      _nav.currentState?.push(MaterialPageRoute(builder: (_) => w));

  void _go(int page) {
    final nav = _nav.currentState;
    if (nav?.canPop() ?? false) {
      // The open section tapped again: one step back.
      if (page == _page) {
        nav!.maybePop();
        return;
      }
      nav!.popUntil((r) => r.isFirst);
    }
    setState(() {
      if (page == pageShops && _page == pageShops) _shop = null;
      _page = page;
      _lastPage = page;
    });
  }

  /// Opens a shop's page inside the shops page (tab: older 8-tab index).
  void _openShop(HubShop s, [int tab = 0]) => setState(() {
    _page = pageShops;
    _lastPage = pageShops;
    _shop = s;
    _shopTab = tab;
  });

  void _pickCurrency() => showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final c in hubCurrencies)
            ListTile(
              leading: Icon(
                c.$1 == HubPrefs.currency
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
              ),
              title: Text(c.$2),
              trailing: Text(c.$3),
              onTap: () async {
                Navigator.pop(ctx);
                await HubPrefs.setCurrency(c.$1);
                if (mounted) setState(() {});
              },
            ),
        ],
      ),
    ),
  );

  Future<void> _stepLook() async {
    await HubPrefs.stepLook();
    widget.onTheme?.call();
    if (mounted) setState(() {});
  }

  Future<void> _setDepth(bool v) async {
    await HubPrefs.setDepth(v);
    widget.onTheme?.call();
    if (mounted) setState(() {});
  }

  Future<void> _syncLook() async {
    final follow = await showLookSyncSheet(context);
    if (follow == null) return;
    await HubPrefs.setFollowSystem(follow);
    widget.onTheme?.call();
    if (mounted) setState(() {});
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  /// «وضع القراءة فقط» from الإعدادات or the home banner (admin only; a
  /// preview without a hub switches it locally).
  Future<void> _setReadOnly(bool v) async {
    final hub = widget.hub;
    try {
      if (hub == null) {
        HubPrefs.readOnly = v;
      } else {
        await HubPrefs.setReadOnly(hub, v);
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) _toast('تعذّر: $e');
    }
  }

  /// Slim line at the top of الرئيسية while read-only mode is on.
  Widget _readOnlyBanner() => Container(
    key: ValueKey('readOnlyBanner'),
    margin: EdgeInsets.only(bottom: 14),
    padding: EdgeInsetsDirectional.only(start: 13, end: 9),
    decoration: RaisedBox(radius: 999),
    child: Row(
      children: [
        Dot(HubColors.warn),
        SizedBox(width: 10),
        Expanded(
          child: Text(
            'وضع القراءة فقط مفعّل، لا يمكن التعديل',
            style: TextStyle(fontSize: 12.5),
          ),
        ),
        ActText(
          'طفّيه',
          key: ValueKey('readOnlyOff'),
          onTap: () => _setReadOnly(false),
        ),
      ],
    ),
  );

  String _actionAr(Object? a) => switch (a) {
    'connect' => 'اتصال بالسيرفر',
    'set_license' => 'تعديل الترخيص',
    'set_pause' => 'إيقاف/تشغيل',
    'set_owner_message' => 'رسالة للمالك',
    'set_lock_grace' => 'مهلة',
    'set_theme' => 'ثيم',
    'set_package' => 'باقة المحل',
    'edit_plan' => 'تعديل باقة',
    'add_plan' => 'باقة جديدة',
    'delete_plan' => 'حذف باقة',
    'payment' => 'دفعة',
    'payment_delete' => 'حذف دفعة',
    'set_karats' => 'عيارات المحل',
    'set_auto_clean' => 'التنظيف التلقائي',
    'move_country' => 'نقل إلى قسم آخر',
    'activity_delete' => 'حذف سطر من سجل المحل',
    'activity_clear' => 'حذف من سجل المحل',
    'set_block' => 'حظر موظف',
    'add_shop' => 'محل جديد',
    'backup' => 'نسخة احتياطية',
    'set_contract' => 'عقد',
    'set_feature_limits' => 'حدود أداة',
    'set_pilot' => 'محل تجربة',
    'set_maintenance' => 'صيانة',
    'set_read_only' => 'وضع القراءة فقط',
    'add_support' => 'موظف دعم',
    'remove_support' => 'إزالة موظف دعم',
    'export_hub' => 'تصدير القاعدة',
    _ => '$a',
  };

  // ------------------------------------------------------------ tool screens

  /// The existing screen of a hub tool (preview data when there's no hub).
  Widget? _toolScreen(
    String label,
    List<HubShop> shops, {
    bool inPlace = false,
  }) {
    final hub = widget.hub;
    final prev = hub == null;
    return switch (label) {
      'التنبيهات' => AlertsScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewSnapshots : null,
      ),
      'نسخ التطبيق' => VersionsScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewSnapshots : null,
      ),
      'بحث عام' => SearchScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewSearch : null,
      ),
      'رسائل وثيمات وإقفال' => BroadcastScreen(hub: hub, shops: shops),
      'الدفعات والتذكير' => PaymentsScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewBilling : null,
      ),
      'ملاحظات وتواصل' => NotesScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewNotes : null,
      ),
      'قوالب الرسائل' => TemplatesScreen(
        hub: hub,
        preview: prev ? previewTemplates : null,
      ),
      'السجل والتصدير' => AuditScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewAudit : null,
      ),
      'صحة السيرفرات' => ServerHealthScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewLive() : null,
      ),
      'تقييم صحة المحل' => HealthScoreScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewLive() : null,
      ),
      'مقارنة المحلات' => CompareScreen(
        hub: hub,
        shops: shops,
        preview: prev ? (previewLive(), previewBilling.$2) : null,
      ),
      'إحصائيات الاستعمال' => UsageScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewLive() : null,
      ),
      'تقرير أسبوعي' => WeeklyReportScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewReport() : null,
      ),
      'محل جديد بضغطة' => NewShopScreen(hub: hub, onDone: _reload),
      'ملف تسليم محل' => HandoffScreen(
        hub: hub,
        shops: prev ? previewHandoffShops : shops,
        store: prev ? previewHandoffStore() : SupabaseHandoffStore(hub),
        checker: prev ? null : HubHandoffChecker(hub),
      ),
      'نسخ احتياطي' => BackupScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewBackups : null,
      ),
      'سجل تغييرات النسخ' => ChangelogScreen(
        hub: hub,
        preview: prev ? previewChangelog : null,
      ),
      'عقود المحلات' => ContractsScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewContracts() : null,
      ),
      'خريطة المحلات' => ShopsMapScreen(hub: hub, shops: shops),
      'تعدد العملات' => CurrenciesScreen(
        hub: hub,
        preview: prev ? (previewRates, previewBilling.$2) : null,
      ),
      'موظفي الدعم' => StaffScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewStaff() : null,
      ),
      'تجربة ميزة على محل' => PilotScreen(hub: hub, shops: shops),
      'وضع الصيانة' => MaintenanceScreen(hub: hub, shops: shops),
      'تصدير القاعدة' => ExportScreen(hub: hub),
      'تقارير الأعطال' => CrashReportsScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewCrashes() : null,
      ),
      'رسائل الدعم' => SupportInboxScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewSupport() : null,
        previewPeople: previewSupportPeople,
      ),
      'حظر الأجهزة' => DevicesScreen(
        hub: hub,
        shops: shops,
        preview: prev ? previewDevices() : null,
      ),
      'إشعارات الموبايل' => PushScreen(
        hub: hub,
        preview: prev ? previewPush(shops) : null,
      ),
      'أسعار الدهب' => GoldPricesScreen(
        hub: hub,
        preview: prev ? previewPrices() : null,
      ),
      'دقايق البناء' => GithubMinutesScreen(
        preview: prev
            ? ActionsUsage({'linux': 1150, 'windows': 260, 'macos': 14}, 0)
            : null,
      ),
      'وضع ليلي' ||
      'قفل تلقائي' ||
      'وضع القراءة فقط' ||
      'تأكيد بالبصمة' ||
      'بصمة و PIN' => HubSettingsScreen(
        hub: hub,
        onTheme: () {
          if (!inPlace) _nav.currentState?.popUntil((r) => r.isFirst);
          widget.onTheme?.call();
        },
      ),
      _ => null,
    };
  }

  /// الإعدادات → «شو الجديد» (preview data without a hub).
  void _openWhatsNew(List<HubShop> shops) => _open(
    WhatsNewScreen(
      hub: widget.hub,
      shops: shops,
      preview: widget.hub == null ? previewWhatsNewServers() : null,
    ),
  );

  /// Opens a hub tool's own screen.
  void _openTool(String label, List<HubShop> shops) {
    if (label == 'رسائل الدعم') return _openSupport(shops);
    if (label == 'حظر الأجهزة') return _openDevices(shops);
    final s = _toolScreen(label, shops);
    if (s != null) _open(s);
  }

  // ------------------------------------------------------------ small parts

  Color _stateColor(ShopState s) => switch (s) {
    ShopState.active => HubColors.sage,
    ShopState.ending => HubColors.warn,
    ShopState.stopped => HubColors.danger,
    ShopState.loading || ShopState.offline => HubColors.outline,
  };

  Color _alertColor(AlertLevel l) => switch (l) {
    AlertLevel.danger => HubColors.danger,
    AlertLevel.warning => HubColors.warn,
    AlertLevel.info => HubColors.sand,
  };

  String _devicesAr(int n) => switch (n) {
    1 => 'من جهاز واحد',
    2 => 'من جهازين',
    _ => 'من $n أجهزة',
  };

  /// «اليوم 15:40»، «مبارح 19:40»، «13-12-2026».
  String _when(Object? v) {
    final d = DateTime.tryParse('${v ?? ''}')?.toLocal();
    if (d == null) return '—';
    final now = DateTime.now();
    final days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(d.year, d.month, d.day)).inDays;
    if (days == 0) return 'اليوم ${hm(d)}';
    if (days == 1) return 'مبارح ${hm(d)}';
    return dmy(d.toIso8601String());
  }

  /// Days left on a dated license, as the table shows it.
  (String, Color?) _ends(ShopSnapshot? snap, DateTime now) {
    final lic = snap?.license;
    if (snap == null || !snap.connected || lic == null) return ('—', null);
    final d = licenseDaysLeft(lic, now);
    if (d == null) return ('دائم', null);
    if (d < 0) return ('تم', HubColors.danger);
    return ('$d يوم', d <= 30 ? HubColors.warn : null);
  }

  String _plan(HubShop s) => _overview?.planLabel(s) ?? '—';

  String _online(ShopSnapshot? snap) => snap == null || !snap.connected
      ? '—'
      : '${onlineCount(snap)}/${snap.presence.length}';

  Widget _nameCell(HubShop s, DateTime now) {
    final st = _overview == null
        ? ShopState.loading
        : shopState(_overview!.snap(s), now);
    return Row(
      children: [
        Dot(_stateColor(st)),
        SizedBox(width: 7),
        Flexible(
          child: Text(
            s.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5),
          ),
        ),
      ],
    );
  }

  /// The shops table (المحل، الخطة، ينتهي، متصل); [compact] drops «ينتهي».
  /// A long country shows its first shops; the rest open with one press.
  static const _tableShort = 10;
  final _wholeTables = <String>{};

  /// A list of shops on the home page: at most [_homeShort] rows, those that
  /// need a look ([keep]) always among them.
  static const _homeShort = 6;
  List<Widget> _homeRows(
    String code,
    List<HubShop> shops,
    Widget Function(HubShop s) row, {
    required bool Function(HubShop s) keep,
  }) {
    final long = shops.length > _homeShort + 1;
    final whole = !long || _wholeTables.contains(code);
    return [
      for (final (i, s) in shops.indexed)
        if (whole || i < _homeShort || keep(s)) row(s),
      if (long)
        ShowAllRow(
          key: ValueKey('all_$code'),
          open: whole,
          count: shops.length,
          onTap: () => setState(
            () => whole ? _wholeTables.remove(code) : _wholeTables.add(code),
          ),
        ),
    ];
  }

  List<Widget> _shopRows(
    List<HubShop> shops, {
    bool compact = false,
    HubShop? selected,
    String? name,
  }) {
    if (shops.isEmpty) return [_shopTable(shops)];
    final code = name ?? shops.first.country;
    final long = shops.length > _tableShort + 1;
    final whole = !long || _wholeTables.contains(code);
    final some = [
      for (final (i, s) in shops.indexed)
        if (whole || i < _tableShort || s == selected) s,
    ];
    return [
      _shopTable(some, compact: compact, selected: selected),
      if (long)
        ShowAllRow(
          key: ValueKey('allShops_$code'),
          open: whole,
          count: shops.length,
          onTap: () => setState(
            () => whole ? _wholeTables.remove(code) : _wholeTables.add(code),
          ),
        ),
    ];
  }

  Widget _shopTable(
    List<HubShop> shops, {
    bool compact = false,
    HubShop? selected,
  }) {
    final now = DateTime.now();
    if (shops.isEmpty) {
      return DRow(
        title: 'لا توجد محلات بعد',
        titleStyle: mutedStyle.copyWith(fontSize: 13),
      );
    }
    return HubTable(
      head: compact
          ? ['المحل', 'الخطة', 'متصل']
          : ['المحل', 'الخطة', 'ينتهي', 'متصل'],
      flex: compact ? [5, 3, 2] : [4, 2, 2, 2],
      selected: selected == null ? null : shops.indexOf(selected),
      rows: [
        for (final s in shops)
          () {
            final snap = _overview?.snap(s);
            final (ends, endsColor) = _ends(snap, now);
            return (
              ValueKey('shop_${s.id}') as Key,
              <Widget>[
                _nameCell(s, now),
                Text(_plan(s)),
                if (!compact)
                  Text(
                    ends,
                    style: TextStyle(color: endsColor ?? HubColors.text),
                  ),
                Text(_online(snap)),
              ],
              () => _openShop(s),
            );
          }(),
      ],
    );
  }

  EdgeInsets _pad(bool wide) => wide
      ? EdgeInsets.fromLTRB(24, 22, 24, 40)
      : EdgeInsets.fromLTRB(16, 18, 16, 104);

  /// A page body: scrolls, centred, never wider than [max].
  Widget _pageList(
    bool wide,
    List<Widget> children, {
    double max = 760,
    Key? key,
    Future<void> Function()? onRefresh,
  }) {
    final list = ListView(
      key: key,
      padding: _pad(wide),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: max),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    );
    return onRefresh == null
        ? list
        : RefreshIndicator(onRefresh: onRefresh, child: list);
  }

  // ------------------------------------------------------------ home

  List<(String, String, String, Color?)> _kpis(List<HubShop> shops) {
    final o = _overview;
    final now = DateTime.now();
    if (o == null) {
      return [
        ('محلات تعمل', '…', '', null),
        ('متصلون الآن', '…', '', null),
        ('مستحق هذا الشهر', '…', '', null),
        ('رسائل دعم ناطرة', '…', '', null),
      ];
    }
    final any = o.connected.isNotEmpty;
    final working = shops.where((s) {
      final st = shopState(o.snap(s), now);
      return st == ShopState.active || st == ShopState.ending;
    }).length;
    final online = o.connected.fold<int>(0, (a, s) => a + onlineCount(s));
    final devices = o.connected.fold<int>(0, (a, s) => a + s.presence.length);
    final (due, late) = o.dueThisMonth(now);
    final unread = o.supportUnread;
    final since = o.oldestUnread;
    return [
      ('محلات تعمل', any ? '$working' : '—', 'من ${shops.length}', null),
      (
        'متصلون الآن',
        any ? '$online' : '—',
        any ? _devicesAr(devices) : 'لا يوجد محل متصل',
        null,
      ),
      (
        'مستحق هذا الشهر',
        '$due',
        late > 0 ? '$late متأخر' : 'لا يوجد متأخر',
        late > 0 ? HubColors.danger : null,
      ),
      (
        'رسائل دعم ناطرة',
        unread == null ? '—' : '$unread',
        unread != null && unread > 0 && since != null
            ? agoAr(since, now).replaceFirst('قبل', 'من')
            : '',
        null,
      ),
    ];
  }

  /// Tapping a home tile: 0 shops working, 1 who is online, 2 payments due
  /// this month, 3 support waiting.
  void _kpiDetails(int i, List<HubShop> shops) {
    final o = _overview;
    if (o == null) return _toast('جارٍ قراءة المحلات');
    final now = DateTime.now();
    void open(HubShop s, [int tab = 0]) {
      Navigator.pop(context);
      _openShop(s, tab);
    }

    switch (i) {
      case 0:
        detailSheet(
          context,
          title: 'المحلات',
          sub: shopsCountAr(shops.length),
          rows: [
            if (shops.isEmpty) DRow(title: 'لا توجد محلات بعد'),
            for (final s in shops)
              () {
                final snap = o.snap(s);
                final (ends, _) = _ends(snap, now);
                return DRow(
                  key: ValueKey('kd_shop_${s.id}'),
                  dot: _stateColor(shopState(snap, now)),
                  title: s.name,
                  sub: [
                    shopStateLabel(snap, now),
                    'خطة ${_plan(s)}',
                    if (ends != '—')
                      ends == 'دائم' ? 'دائم' : 'ينتهي بعد $ends',
                  ].join(' · '),
                  onTap: () => open(s),
                  end: [ActText('افتح', onTap: () => open(s))],
                );
              }(),
          ],
        );
      case 1:
        final rows = <Widget>[];
        for (final s in shops) {
          final snap = o.snap(s);
          if (snap == null || !snap.connected) {
            rows.add(
              DRow(
                key: ValueKey('kd_online_${s.id}'),
                title: s.name,
                sub: 'غير متصل بالقاعدة',
                titleStyle: TextStyle(fontWeight: FontWeight.w600),
              ),
            );
            continue;
          }
          final devices = [...snap.presence]
            ..sort((a, b) {
              final x = a['online'] == true ? 0 : 1;
              final y = b['online'] == true ? 0 : 1;
              if (x != y) return x.compareTo(y);
              return '${b['last_seen']}'.compareTo('${a['last_seen']}');
            });
          rows.add(
            DRow(
              key: ValueKey('kd_online_${s.id}'),
              title: s.name,
              sub:
                  '${onlineCount(snap)} متصل الآن ${_devicesAr(devices.length)}',
              titleStyle: TextStyle(fontWeight: FontWeight.w600),
              onTap: () => open(s, 3),
              end: [ActText('النشاط', onTap: () => open(s, 3))],
            ),
          );
          for (final p in devices) {
            final on = p['online'] == true;
            rows.add(
              DRow(
                dot: on ? HubColors.sage : HubColors.outline,
                title: '${p['email'] ?? '—'}',
                ltrTitle: true,
                sub: [
                  '${p['platform'] ?? '—'}',
                  'نسخة ${p['build'] ?? '—'}',
                  on ? 'متصل الآن' : 'آخر ظهور ${seenAt(p['last_seen'], now)}',
                ].join(' · '),
              ),
            );
          }
        }
        detailSheet(
          context,
          title: 'من المتصل الآن',
          sub: 'كل محل والأجهزة التي فيه، المتصلون أولاً',
          rows: rows.isEmpty ? [DRow(title: 'لا توجد محلات بعد')] : rows,
        );
      case 2:
        final today = DateTime(now.year, now.month, now.day);
        final end = DateTime(now.year, now.month + 1);
        final due = [
          for (final b in o.bills)
            if (DateTime.tryParse('${b['next_due'] ?? ''}') case final d?
                when d.isBefore(end))
              (b, d),
        ]..sort((a, b) => a.$2.compareTo(b.$2));
        detailSheet(
          context,
          title: 'مستحق هذا الشهر',
          sub: 'الدفعات المستحقة قبل آخر الشهر، ومعها المتأخرة',
          rows: [
            if (due.isEmpty) DRow(title: 'لا توجد دفعات مستحقة هذا الشهر'),
            for (final (b, d) in due)
              () {
                final s = shops.where((x) => x.id == b['shop_id']).firstOrNull;
                final left = d.difference(today).inDays;
                return DRow(
                  key: ValueKey('kd_due_${b['shop_id']}'),
                  dot: left < 0 ? HubColors.danger : HubColors.warn,
                  title: s?.name ?? '${b['shop_id']}',
                  sub: left < 0
                      ? '${dmy(b['next_due'])} · متأخرة ${-left} يوم'
                      : left == 0
                      ? '${dmy(b['next_due'])} · اليوم'
                      : '${dmy(b['next_due'])} · باقي $left يوم',
                  subColor: left < 0 ? HubColors.danger : null,
                  end: [
                    ActText(
                      'سجّل دفعة',
                      onTap: () {
                        Navigator.pop(context);
                        _payFor(s);
                      },
                    ),
                  ],
                );
              }(),
          ],
        );
      case 3:
        final rows = <Widget>[];
        for (final srv in o.support) {
          final byShop = <String, List<Map<String, dynamic>>>{};
          for (final m in srv.rows) {
            byShop.putIfAbsent('${m['shop_id']}', () => []).add(m);
          }
          for (final msgs in byShop.values) {
            final unread = [
              for (final m in msgs)
                if (m['from_developer'] != true && m['read_at'] == null) m,
            ];
            if (unread.isEmpty) continue;
            final last = unread.last;
            rows.add(
              DRow(
                dot: HubColors.warn,
                title:
                    '${msgs.first['shop_name'] ?? srv.shop.name} · ${unread.length} ناطرة',
                sub: '«${last['body']}» · ${seenAt(last['created_at'], now)}',
                onTap: () {
                  Navigator.pop(context);
                  _go(pageMessages);
                },
                end: [
                  ActText(
                    'ردّ',
                    onTap: () {
                      Navigator.pop(context);
                      _go(pageMessages);
                    },
                  ),
                ],
              ),
            );
          }
        }
        detailSheet(
          context,
          title: 'رسائل دعم ناطرة',
          sub: 'الرسائل التي لم تُقرأ بعد',
          rows: rows.isEmpty ? [DRow(title: 'لا توجد رسائل بانتظارك')] : rows,
        );
    }
  }

  /// One «بدها إجراء» line: (level, title, sub, action, onAction).
  List<(AlertLevel, String, String, String, VoidCallback)> _actions(
    List<HubShop> shops,
  ) {
    final o = _overview;
    if (o == null) return const [];
    final now = DateTime.now();
    HubShop? byName(String n) => shops.where((s) => s.name == n).firstOrNull;
    String clean(String t) =>
        t.endsWith('.') ? t.substring(0, t.length - 1) : t;
    final out = <(AlertLevel, String, String, String, VoidCallback)>[];
    for (final a in o.alerts) {
      // Deleted or put off in «التنبيهات»: not here either.
      if (!alertShown(AlertStore.items[a.id], now)) continue;
      final s = byName(a.shopName);
      final (label, VoidCallback act) = switch (a.title) {
        final t when t.startsWith('دفعة') => ('سجّل دفعة', () => _payFor(s)),
        final t when t.startsWith('العقد') => (
          'افتح',
          () => _openTool('عقود المحلات', shops),
        ),
        final t when t.startsWith('الترخيص') => (
          'تمديد',
          () => s == null ? null : _openShop(s),
        ),
        'تسجيلات جديدة' => ('راجع', () => s == null ? null : _openShop(s, 2)),
        'نسخة قديمة' => ('افتح', () => s == null ? null : _openShop(s, 5)),
        final t when t.startsWith('غير متصل') => (
          'صِل',
          () => s == null ? null : _openShop(s),
        ),
        _ => ('افتح', () => s == null ? null : _openShop(s)),
      };
      out.add((
        a.level,
        '${a.title} · ${a.shopName}',
        clean(a.detail),
        label,
        act,
      ));
    }
    // A chat request and a device asking for approval show on the home
    // page too (2026-12-30), with the usual ring on the phone; they wait on
    // the developer now, so first within their level.
    final asks = <(AlertLevel, String, String, String, VoidCallback)>[];
    for (final r in o.requests) {
      final subject = '${r.x['subject'] ?? ''}'.trim();
      asks.add((
        AlertLevel.warning,
        'طلب محادثة · ${r.x['shop_name'] ?? r.shop.name}',
        [subject.isEmpty ? 'بدون موضوع' : '«$subject»', agoAr(DateTime.tryParse('${r.x['requested_at']}'), now)].join(' · '),
        'قبول',
        () => _openSupport(shops),
      ));
    }
    for (final d in o.deviceRequests) {
      asks.add((
        AlertLevel.warning,
        'طلب موافقة جهاز · ${d.x['shop_name'] ?? d.shop.name}',
        [
          '${d.x['email'] ?? ''}',
          deviceLabel(d.x),
          if ('${d.x['note'] ?? ''}'.trim().isNotEmpty) '«${d.x['note']}»',
          agoAr(DateTime.tryParse('${d.x['created_at']}'), now),
        ].where((x) => x.isNotEmpty).join(' · '),
        'راجِع',
        () => _openDevices(shops, requests: true),
      ));
    }
    out.insertAll(0, asks);
    for (final srv in o.support) {
      final byShop = <String, List<Map<String, dynamic>>>{};
      for (final m in srv.rows) {
        byShop.putIfAbsent('${m['shop_id']}', () => []).add(m);
      }
      for (final msgs in byShop.values) {
        final unread = [
          for (final m in msgs)
            if (m['from_developer'] != true && m['read_at'] == null) m,
        ];
        if (unread.isEmpty) continue;
        final last = unread.last;
        out.add((
          AlertLevel.warning,
          'رسالة دعم · ${msgs.first['shop_name'] ?? srv.shop.name}',
          '«${last['body']}» · ${agoAr(DateTime.tryParse('${last['created_at']}'), now)}',
          'ردّ',
          () => _go(pageMessages),
        ));
      }
    }
    // Most serious first, keeping the order within a level.
    final idx = {for (var i = 0; i < out.length; i++) out[i]: i};
    out.sort((x, y) {
      final c = x.$1.index.compareTo(y.$1.index);
      return c != 0 ? c : idx[x]!.compareTo(idx[y]!);
    });
    return out;
  }

  Future<void> _payFor(HubShop? s) async {
    if (s == null) return;
    if (widget.hub == null) return _toast('هذه معاينة، لا يوجد خادم');
    if (await recordPayment(context, widget.hub, s, _overview?.bill(s)) &&
        mounted) {
      _toast('سُجّلت الدفعة');
    }
  }

  /// [top]: the phone shows the most urgent few, with «عرض الكل» under them.
  Widget _attention(List<HubShop> shops, {int? top}) {
    final list = _actions(shops);
    final shown = list.take(top ?? 6).toList();
    return Sec(
      key: ValueKey('attention'),
      title: 'تحتاج إلى إجراء',
      note: _overview == null
          ? null
          : top != null && list.length > top
          ? 'أهم $top من ${list.length}'
          : '${list.length}',
      end: top != null
          ? null
          : Padding(
              padding: EdgeInsetsDirectional.only(start: 10),
              child: ActText(
                'الكل',
                onTap: () => _openTool('التنبيهات', shops),
              ),
            ),
      children: [
        if (_overview == null)
          DRow(title: 'جارٍ قراءة المحلات…', titleStyle: mutedStyle)
        else if (list.isEmpty)
          DRow(
            title: 'كل شيء سليم، لا يوجد ما يحتاج إلى إجراء',
            titleStyle: mutedStyle.copyWith(fontSize: 13),
          ),
        for (final a in shown)
          DRow(
            dot: _alertColor(a.$1),
            title: a.$2,
            sub: a.$3,
            end: [
              if (a.$4 == 'سجّل دفعة')
                if (_reminder(shops, a.$2) case final link?) ...[
                  ActText(
                    'واتساب',
                    onTap: () =>
                        launchUrl(link, mode: LaunchMode.externalApplication),
                  ),
                  SizedBox(width: 12),
                ],
              ActText(a.$4, onTap: a.$5),
            ],
          ),
        if (top != null)
          InkWell(
            key: ValueKey('attentionAll'),
            onTap: () => _openTool('التنبيهات', shops),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text(
                'عرض الكل',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: HubColors.sand,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _shopsSec(List<HubShop> shops) => Sec(
    key: ValueKey('homeShops'),
    title: 'المحلات',
    end: ActText('الكل', onTap: () => _go(pageShops)),
    children: _shopRows(shops, name: 'home'),
  );

  Widget _recent(List<HubShop> shops) => Sec(
    title: 'آخر الحركات',
    children: [
      if (_audit.isEmpty)
        DRow(
          title: 'لا توجد حركات بعد',
          titleStyle: mutedStyle.copyWith(fontSize: 13),
        ),
      for (final a in _audit.take(6))
        DRow(
          title: [
            _actionAr(a['action']),
            ?shops
                .where((s) => s.id == a['shop_id'])
                .map((s) => s.name)
                .firstOrNull,
          ].join(' · '),
          end: [EndNote(_when(a['at']))],
        ),
    ],
  );

  Widget _home(List<HubShop> shops, bool wide) {
    final now = DateTime.now();
    final at = _overview?.loadedAt;
    final head = PageHead(
      'نظرة عامة',
      meta: [
        dayAr(now),
        at == null ? 'جارٍ قراءة المحلات…' : 'آخر تحديث ${hm(at)}',
      ].join(' · '),
      end: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CalendarButton(
            key: ValueKey('calendar'),
            count:
                (_today?.length ?? 0) +
                _tasks
                    .where((t) => !t.done && t.day.compareTo(_isoDay(now)) <= 0)
                    .length,
            onTap: () => _calendar(shops),
          ),
          SizedBox(width: 10),
          HomeClock(),
        ],
      ),
    );
    final server = ServerLine(
      key: ValueKey('serverLine'),
      ok: _overview == null || _today != null,
    );
    final stop = HubPrefs.admin
        ? Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                // Only shops that pay by time; a permanent one has nothing
                // to renew (2026-12-26).
                if (_renewable(shops) case final r when r.isNotEmpty) ...[
                  OutlinePill(
                    'تجديد اشتراك',
                    key: ValueKey('renew'),
                    small: true,
                    onPressed: () => _renewSheet(r),
                  ),
                  SizedBox(width: 8),
                ],
                OutlinePill(
                  'إيقاف طارئ',
                  key: ValueKey('emergency'),
                  small: true,
                  onPressed: () => _emergency(shops),
                ),
              ],
            ),
          )
        : SizedBox.shrink();
    final kpis = KpiGrid(_kpis(shops), onTap: (i) => _kpiDetails(i, shops));
    // What matters now, then the rest.
    final first = [
      _serversLine(shops, [
        server,
        _servers(shops),
        _mesh(shops),
        _health(shops),
      ]),
      kpis,
      _attention(shops, top: 3),
    ];
    final rest = [
      if (HubPrefs.admin) _moneyFold(),
      if (HubPrefs.admin) _workFold(),
      _shopsFold(shops),
      _recentFold(shops),
      stop,
    ];
    return _pageList(
      wide,
      key: ValueKey('page_home'),
      max: wide ? 1180 : 760,
      onRefresh: _refresh,
      [
        UpdateBanner(),
        if (HubPrefs.readOnly && HubPrefs.admin) _readOnlyBanner(),
        head,
        // The same folded home everywhere: one column on a phone, two when
        // there is room (a phone on its side, a tablet).
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: first,
                ),
              ),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: rest,
                ),
              ),
            ],
          )
        else ...[
          ...first,
          ...rest,
        ],
      ],
    );
  }

  // ------------------------------------------------------------ shops

  String _shopsMeta(List<HubShop> shops) {
    final o = _overview;
    if (o == null) return shopsCountAr(shops.length);
    final now = DateTime.now();
    final working = shops.where((s) {
      final st = shopState(o.snap(s), now);
      return st == ShopState.active || st == ShopState.ending;
    }).length;
    return [
      shopsCountAr(shops.length),
      if (shops.isNotEmpty)
        working == shops.length ? 'كلها تعمل' : '$working تعمل',
    ].join(' · ');
  }

  Widget _newShopButton() => FillPill(
    'محل جديد',
    key: ValueKey('newShop'),
    small: true,
    onPressed: () => _open(
      NewShopScreen(
        hub: widget.hub,
        onDone: _reload,
        country: _country ?? 'SA',
      ),
    ),
  );

  /// «ملف التسليم» beside «محل جديد» (owner's pick, 2026-12-15).
  Widget _shopsHeadEnd(List<HubShop> shops) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        key: ValueKey('search'),
        tooltip: 'بحث',
        visualDensity: VisualDensity.compact,
        icon: Icon(_searching ? Icons.close : Icons.search, size: 21),
        onPressed: () => setState(() {
          _searching = !_searching;
          _query = '';
        }),
      ),
      OutlinePill(
        'ملف التسليم',
        key: ValueKey('handoff'),
        small: true,
        onPressed: () => _open(_toolScreen('ملف تسليم محل', shops)!),
      ),
      SizedBox(width: 8),
      _newShopButton(),
    ],
  );

  Widget _searchField() => Padding(
    padding: EdgeInsets.only(bottom: 10),
    child: TextField(
      key: ValueKey('searchField'),
      autofocus: true,
      style: TextStyle(fontSize: 13),
      decoration: ovalInput('اسم المحل'),
      onChanged: (v) => setState(() => _query = v),
    ),
  );

  /// «الكل، السعودية، سوريا» with the number of shops in each.
  Widget _countryBar(List<HubShop> shops) {
    int n(String c) => shops.where((s) => s.country == c).length;
    return Padding(
      padding: EdgeInsets.only(bottom: 14),
      child: SegBar(
        keyPrefix: 'country',
        options: [
          ('', 'الكل ${shops.length}'),
          ('SA', 'السعودية ${n('SA')}'),
          ('SY', 'سوريا ${n('SY')}'),
        ],
        selected: _country ?? '',
        onTap: (c) => setState(() => _country = c.isEmpty ? null : c),
      ),
    );
  }

  /// The shops of each country, moved with the finger.
  Widget _countryPager(List<HubShop> all) {
    const codes = [null, 'SA', 'SY'];
    return FingerPager(
      key: ValueKey('countryPager'),
      tall: true,
      gap: 32,
      index: codes.indexOf(_country).clamp(0, 2),
      count: codes.length,
      onChanged: (i) => setState(() => _country = codes[i]),
      builder: (_, i) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _shopsByCountry([
          for (final s in all)
            if (codes[i] == null || s.country == codes[i]) s,
        ]),
      ),
    );
  }

  ShopScreen _shopPage(HubShop s, {required bool wide}) => ShopScreen(
    key: ValueKey('shop_${s.id}_$_shopTab'),
    shop: s,
    hub: widget.hub,
    initialTab: _shopTab,
    showBack: !wide,
    onBack: () => setState(() => _shop = null),
    bottomPadding: wide ? 40 : 104,
    onDeleted: () => setState(() {
      _shop = null;
      _shops = _load();
    }),
    onChanged: () => setState(() => _shops = _load()),
  );

  Widget _shopsPage(List<HubShop> all, bool wide) {
    final shops = [
      for (final s in all)
        if (_country == null || s.country == _country) s,
    ];
    if (!wide) {
      final s = _lastShop = _shop ?? _lastShop;
      // The open shop goes back to the list under the finger.
      return FingerPager(
        key: ValueKey('shopPager'),
        fill: true,
        index: _shop == null ? 0 : 1,
        count: s == null ? 1 : 2,
        canGo: (i) => i == 0,
        onChanged: (_) => setState(() => _shop = null),
        builder: (_, i) => i == 1
            ? _shopPage(s!, wide: false)
            : _pageList(
                wide,
                key: ValueKey('page_shops'),
                onRefresh: _refresh,
                [
                  PageHead(
                    'المحلات',
                    meta: _shopsMeta(shops),
                    end: _shopsHeadEnd(all),
                  ),
                  if (_searching) ...[_searchField(), ..._searchResults(all)],
                  _countryBar(all),
                  _countryPager(all),
                ],
              ),
      );
    }
    // Wide: the list beside the selected shop's page.
    final sel = shops.contains(_shop) ? _shop : shops.firstOrNull;
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 1240),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 340,
              child: ListView(
                key: ValueKey('page_shops'),
                padding: EdgeInsetsDirectional.fromSTEB(20, 22, 4, 40),
                children: [
                  PageHead(
                    'المحلات',
                    meta: _shopsMeta(shops),
                    end: _shopsHeadEnd(all),
                  ),
                  if (_searching) ...[_searchField(), ..._searchResults(all)],
                  _countryBar(all),
                  ..._shopsByCountry(shops, compact: true, selected: sel),
                ],
              ),
            ),
            Expanded(
              child: sel == null
                  ? Center(
                      child: Text(
                        'أضف أول محل',
                        style: mutedStyle.copyWith(fontSize: 13),
                      ),
                    )
                  : _shopPage(sel, wide: true),
            ),
          ],
        ),
      ),
    );
  }

  /// The shops page, one section per country (owner's pick, 2026-12-25):
  /// Saudi Arabia, Syria, then any other code as it is stored.
  List<Widget> _shopsByCountry(
    List<HubShop> shops, {
    bool compact = false,
    HubShop? selected,
  }) {
    if (shops.isEmpty) {
      return [
        Sec(children: [_shopTable(shops)]),
      ];
    }
    const names = {'SA': 'السعودية', 'SY': 'سوريا'};
    final codes = {...names.keys, ...shops.map((s) => s.country)};
    return [
      for (final c in codes)
        if (shops.where((s) => s.country == c).toList() case final group
            when group.isNotEmpty)
          Sec(
            key: ValueKey('section_$c'),
            title: '${names[c] ?? c} · ${group.length}',
            children: _shopRows(
              group,
              compact: compact,
              selected: group.contains(selected) ? selected : null,
            ),
          ),
    ];
  }

  // ------------------------------------------------------------ messages

  Widget _messagesPage(List<HubShop> shops, bool wide) {
    final o = _overview;
    final unread = o?.supportUnread;
    final rows = <Widget>[];
    final now = DateTime.now();
    // The head counts what is listed: unread messages and chat requests
    // apart (2026-12-30: «2 ناطرة رد» over one conversation was a request
    // from another shop that had no conversation yet).
    final asks = [
      for (final r in o?.requests ?? const <ShopRow>[])
        DRow(
          key: ValueKey('msgRequest_${r.x['id']}'),
          dot: HubColors.warn,
          title: ['${r.x['shop_name'] ?? r.shop.name}', if (r.x['member_id'] != null) '${r.x['member_name'] ?? ''}'].where((x) => x.isNotEmpty).join(' · '),
          sub: [
            '${r.x['subject'] ?? ''}'.trim().isEmpty ? 'طلب محادثة بدون موضوع' : 'طلب محادثة: «${'${r.x['subject']}'.trim()}»',
            agoAr(DateTime.tryParse('${r.x['requested_at']}'), now),
          ].join(' · '),
          onTap: () => _openSupport(shops),
          end: [ActText('قبول', onTap: () => _openSupport(shops))],
        ),
    ];
    final devices = [
      for (final d in o?.deviceRequests ?? const <ShopRow>[])
        DRow(
          key: ValueKey('msgDevice_${d.x['id']}'),
          dot: HubColors.warn,
          title: '${d.x['shop_name'] ?? d.shop.name} · ${deviceLabel(d.x)}',
          sub: [
            '${d.x['email'] ?? ''}',
            if ('${d.x['note'] ?? ''}'.trim().isNotEmpty) '«${d.x['note']}»',
            agoAr(DateTime.tryParse('${d.x['created_at']}'), now),
          ].where((x) => x.isNotEmpty).join(' · '),
          onTap: () => _openDevices(shops, requests: true),
          end: [ActText('راجِع', onTap: () => _openDevices(shops, requests: true))],
        ),
    ];
    if (o != null) {
      for (final srv in o.support) {
        final byShop = <String, List<Map<String, dynamic>>>{};
        for (final m in srv.rows) {
          byShop.putIfAbsent('${m['shop_id']}|${m['member_id'] ?? ''}', () => []).add(m);
        }
        for (final msgs in byShop.values) {
          final n = supportUnread(msgs);
          final last = msgs.last;
          rows.add(
            DRow(
              dot: n > 0 ? HubColors.warn : HubColors.outline,
              title: [
                '${msgs.first['shop_name'] ?? srv.shop.name}',
                if (msgs.first['member_name'] != null) '${msgs.first['member_name']}',
              ].join(' · '),
              sub:
                  '${last['from_developer'] == true ? 'أنا: ' : ''}${last['body']}',
              onTap: () => _openTool('رسائل الدعم', shops),
              end: [EndNote(_when(last['created_at']))],
            ),
          );
        }
      }
      if (widget.hub == null) {
        // Preview: servers that cannot be read show why.
        for (final srv in previewSupport()) {
          if (srv.note != null) {
            rows.add(
              DRow(title: srv.shop.name, sub: srv.note, end: [EndNote('—')]),
            );
          }
        }
      }
    }
    final desk = _desk(wide);
    final page = <Widget>[
        PageHead(
          'الرسائل',
          meta: o == null
              ? 'جارٍ قراءة الرسائل…'
              : unread == null
              ? ''
              : messagesMeta(o.unreadMessages, o.requests.length),
          end: desk
              ? null
              : FillPill(
                  'رسالة للمحلات',
                  key: ValueKey('broadcast'),
                  small: true,
                  onPressed: () => _openTool('رسائل وثيمات وإقفال', shops),
                ),
        ),
        if (asks.isNotEmpty) Sec(key: ValueKey('msgRequests'), title: 'طلبات المحادثة', note: '${asks.length}', children: asks),
        if (devices.isNotEmpty) Sec(key: ValueKey('msgDevices'), title: 'طلبات الأجهزة', note: '${devices.length}', children: devices),
        Sec(
          key: ValueKey('conversations'),
          children: [
            if (o == null)
              DRow(title: 'جارٍ قراءة الرسائل…', titleStyle: mutedStyle),
            if (o != null && rows.isEmpty)
              DRow(
                title: 'لا توجد رسائل',
                titleStyle: mutedStyle.copyWith(fontSize: 13),
              ),
            ...rows,
          ],
        ),
        Sec(
          children: [
            DRow(
              title: 'إشعارات الموبايل', icon: Icons.notifications_outlined,
              sub: 'إشعار لموبايلات أصحاب المحلات',
              onTap: () => _openTool('إشعارات الموبايل', shops),
              end: [
                ActText(
                  'افتح',
                  onTap: () => _openTool('إشعارات الموبايل', shops),
                ),
              ],
            ),
            DRow(
              title: 'التنبيهات', icon: Icons.warning_amber_outlined,
              sub: 'كل تنبيهات المحلات بمكان واحد',
              onTap: () => _openTool('التنبيهات', shops),
              end: [
                ActText('افتح', onTap: () => _openTool('التنبيهات', shops)),
              ],
            ),
          ],
        ),
    ];
    if (!desk) {
      return _pageList(
        wide,
        key: ValueKey('page_messages'),
        onRefresh: _refresh,
        page,
      );
    }
    // Big screen: what came in on the start side, what goes out beside it.
    Widget tile(IconData icon, String title, String sub, String act, Key? key, VoidCallback onTap) => Sec(
      children: [
        DRow(key: key, icon: icon, title: title, sub: sub, onTap: onTap, end: [ActText(act, onTap: onTap)]),
      ],
    );
    final tools = page.removeLast() as Sec;
    final head = page.removeAt(0);
    if (o != null && rows.isEmpty) {
      page.removeLast();
      page.add(
        Sec(
          key: ValueKey('conversations'),
          children: [
            SizedBox(
              height: 244,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.forum_outlined, size: 40, color: HubColors.label),
                  const SizedBox(height: 12),
                  Text('لا توجد رسائل', style: mutedStyle.copyWith(fontSize: 14)),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return _pageList(
      wide,
      key: ValueKey('page_messages'),
      onRefresh: _refresh,
      max: 1160,
      [
        Roomy(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              head,
              _columns(page, [
                tile(
                  Icons.campaign_outlined,
                  'رسالة للمحلات',
                  'رسائل وثيمات وإقفال',
                  'اكتب',
                  ValueKey('broadcast'),
                  () => _openTool('رسائل وثيمات وإقفال', shops),
                ),
                tools,
              ], flex: const (3, 2)),
            ],
          ),
        ),
      ],
    );
  }

  /// A screen with room for two columns (tablet turned sideways, desk).
  bool _desk(bool wide) => wide && MediaQuery.sizeOf(context).width >= 1000;

  Widget _columns(List<Widget> first, List<Widget> second, {(int, int) flex = (1, 1)}) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (i, side) in [first, second].indexed) ...[
        if (i > 0) const SizedBox(width: 16),
        Expanded(
          flex: i == 0 ? flex.$1 : flex.$2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: side,
          ),
        ),
      ],
    ],
  );

  // ------------------------------------------------------------ settings

  String get _roleLine => [
    HubPrefs.admin ? 'مطوّر · كل الصلاحيات' : 'دعم · قراءة فقط',
    if (HubPrefs.admin && HubPrefs.readOnly) 'وضع القراءة فقط مفعّل',
  ].join(' · ');

  Widget _settingsPage(List<HubShop> shops, bool wide) {
    final o = _overview;
    var latest = 0;
    for (final s in o?.snaps.values ?? const <ShopSnapshot>[]) {
      if (s.latestBuild > latest) latest = s.latestBuild;
    }
    final crashes = o?.crashes24h;
    String crashLine() => crashes == null
        ? 'جدول الأعطال غير جاهز بعد'
        : crashes == 0
        ? 'لا توجد أعطال في آخر 24 ساعة'
        : crashes == 1
        ? 'عطل واحد آخر 24 ساعة'
        : '$crashes أعطال آخر 24 ساعة';
    void settings() => _open(
      HubSettingsScreen(
        hub: widget.hub,
        onTheme: () {
          _nav.currentState?.popUntil((r) => r.isFirst);
          widget.onTheme?.call();
        },
      ),
    );
    final desk = _desk(wide);
    final head = PageHead('الإعدادات', meta: _roleLine);
    final boxes = <Widget>[
      Sec(
        children: [
          DRow(
            title: 'القفل بالبصمة أو PIN', icon: Icons.fingerprint,
            sub: [
              HubSecurity.hasPin ? 'PIN مفعّل' : 'لا يوجد PIN',
              if (HubSecurity.bioOn) 'البصمة مفعّلة',
              if (HubSecurity.secureConfirm) 'تأكيد الأشياء الخطيرة',
            ].join(' · '),
            onTap: settings,
            end: [ActText('افتح', onTap: settings)],
          ),
          DRow(
            title: 'قفل تلقائي', icon: Icons.lock_clock_outlined,
            sub: 'بعد ${HubPrefs.lockMinutes} دقايق بلا استعمال',
            end: [
              MiniSwitch(
                key: ValueKey('autoLock'),
                label: 'قفل تلقائي',
                value: HubPrefs.autoLock,
                onChanged: (v) async {
                  await HubPrefs.setAutoLock(v);
                  if (mounted) setState(() {});
                },
              ),
            ],
          ),
          if (HubPrefs.admin)
            DRow(
              key: ValueKey('readOnlyRow'),
              title: 'وضع القراءة فقط', icon: Icons.visibility_outlined,
              sub: 'لا تعديل على أي محل ما دام مفعّلاً',
              end: [
                MiniSwitch(
                  key: ValueKey('readOnly'),
                  label: 'وضع القراءة فقط',
                  value: HubPrefs.readOnly,
                  onChanged: _setReadOnly,
                ),
              ],
            ),
          DRow(
            key: ValueKey('currencyRow'),
            title: 'العملة', icon: Icons.payments_outlined,
            sub: 'لعرض مجاميع الدفعات (حسب أسعار الصرف)',
            onTap: _pickCurrency,
            end: [
              ActText(hubCurrencyName(HubPrefs.currency), onTap: _pickCurrency),
            ],
          ),
          DRow(
            key: ValueKey('lookRow'),
            title: 'الشكل', icon: Icons.palette_outlined,
            sub: 'اضغط هنا للمزامنة مع نظام الجهاز',
            onTap: _syncLook,
            end: [
              desk
                  ? SizedBox(
                      width: Roomy.actWidth,
                      child: Center(
                        child: LookButton(look: HubPrefs.shown, onTap: _stepLook),
                      ),
                    )
                  : LookButton(look: HubPrefs.shown, onTap: _stepLook),
            ],
          ),
          const SnowRow(),
          DRow(
            key: ValueKey('depthRow'),
            title: 'العمق (3D)', icon: Icons.layers_outlined,
            sub: 'صناديق بارزة تميل مع اللمس',
            end: [
              MiniSwitch(
                key: ValueKey('depth'),
                label: 'العمق (3D)',
                value: HubPrefs.depth,
                onChanged: _setDepth,
              ),
            ],
          ),
        ],
      ),
      Sec(
        children: [
          DRow(
            key: ValueKey('plansRow'),
            title: 'الباقات', icon: Icons.workspace_premium_outlined,
            onTap: () => _open(PlansScreen(hub: widget.hub)),
            end: [
              ActText('افتح', onTap: () => _open(PlansScreen(hub: widget.hub))),
            ],
          ),
        ],
      ),
      Sec(
        title: 'الإصدارات',
        children: [
          DRow(
            title: 'قاعدة البيانات', icon: Icons.dns_outlined,
            end: [
              FutureBuilder<String>(
                future: _version,
                builder: (c, v) => EndNote(v.data ?? '—'),
              ),
            ],
          ),
          DRow(
            title: 'تطبيق المحلات', icon: Icons.phone_iphone,
            sub: [
              latest > 0 ? 'آخر نسخة $latest' : 'آخر نسخة لم تُقرأ',
              crashLine(),
            ].join(' · '),
            end: [
              ActText('التفاصيل', onTap: () => _openTool('نسخ التطبيق', shops)),
            ],
          ),
          DRow(
            key: ValueKey('whatsNewRow'),
            title: 'ما الجديد', icon: Icons.auto_awesome_outlined,
            sub: 'تحديثات تظهر لأصحاب المحلات في التطبيق',
            onTap: () => _openWhatsNew(shops),
            end: [ActText('افتح', onTap: () => _openWhatsNew(shops))],
          ),
          DRow(
            title: 'الأعطال', icon: Icons.bug_report_outlined,
            sub: 'أخطاء تطبيقات المحلات وأسبابها',
            end: [
              ActText('افتح', onTap: () => _openTool('تقارير الأعطال', shops)),
            ],
          ),
        ],
      ),
      Sec(
        children: [
          Fold(
            key: ValueKey('advanced'),
            title: 'أدوات متقدمة',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < advancedTools.length; i++)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: i == 0
                          ? null
                          : Border(top: BorderSide(color: HubColors.edge)),
                    ),
                    child: DRow(
                      key: ValueKey('adv_$i'),
                      title: advancedTools[i].$1,
                      onTap: () => _openTool(advancedTools[i].$2, shops),
                      end: [
                        ActText(
                          'افتح',
                          onTap: () => _openTool(advancedTools[i].$2, shops),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      // Big screen: a slim oval as wide as its column, with no box around it
      // (owner, 2027-01-02). Phone: the line as it was.
      if (desk)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Material(
            color: HubColors.card,
            shape: StadiumBorder(side: BorderSide(color: HubColors.edge)),
            child: InkWell(
              key: ValueKey('signOut'),
              customBorder: const StadiumBorder(),
              onTap: widget.onSignOut,
              child: SizedBox(
                height: 36,
                child: Center(
                  child: Text(
                    'خروج',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: HubColors.danger,
                    ),
                  ),
                ),
              ),
            ),
          ),
        )
      else
        Sec(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: ActText(
                  'خروج',
                  key: ValueKey('signOut'),
                  color: HubColors.danger,
                  onTap: widget.onSignOut,
                ),
              ),
            ),
          ],
        ),
    ];
    if (!desk) {
      return _pageList(wide, key: ValueKey('page_settings'), [head, ...boxes]);
    }
    // Big screen: the same lines, named groups in two columns.
    final first = (boxes[0] as Sec).children;
    final looks = first.indexWhere((w) => w.key == const ValueKey('currencyRow'));
    return _pageList(wide, key: ValueKey('page_settings'), max: 1160, [
      Roomy(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            head,
            _columns(
              [
                Sec(title: 'الأمان', children: first.sublist(0, looks)),
                Sec(title: 'العرض', children: first.sublist(looks)),
              ],
              boxes.sublist(1),
            ),
          ],
        ),
      ),
    ]);
  }

  // ------------------------------------------------------------ frame

  Map<int, int> get _badges {
    final n = _overview?.supportUnread ?? 0;
    return n > 0 ? {pageMessages: n} : const {};
  }

  Widget _pageFor(int page, List<HubShop> shops, bool wide) => switch (page) {
    pageShops => _shopsPage(shops, wide),
    pageMessages => _messagesPage(shops, wide),
    pageSettings => _settingsPage(shops, wide),
    _ => _home(shops, wide),
  };

  /// The section pages, with opened screens stacked above them.
  Widget _navigator(Widget root) => Navigator(
    key: _nav,
    observers: [_depth],
    pages: [
      MaterialPage(
        key: ValueKey('hubRoot'),
        child: Material(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: root,
        ),
      ),
    ],
    onDidRemovePage: (_) {},
  );

  /// The sections side by side: they move with the finger.
  Widget _sections(List<HubShop> shops, bool wide) => FingerPager(
    key: ValueKey('hubSwipe'),
    fill: true,
    index: _page,
    count: hubPages.length,
    onChanged: _go,
    builder: (_, i) => _pageFor(i, shops, wide),
  );

  Widget _loaded(List<HubShop> shops) => LayoutBuilder(
    builder: (context, c) {
      final wide = hubWide(context, c.maxWidth);
      if (wide) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SideRail(index: _page, onTap: _go, badges: _badges),
            Expanded(
              child: _navigator(SafeArea(child: _sections(shops, true))),
            ),
          ],
        );
      }
      final bottom = MediaQuery.paddingOf(context).bottom;
      return Stack(
        children: [
          Positioned.fill(
            // Opened screens stop above the bar.
            bottom: _deep ? 19 + 54 + 8 + bottom : 0,
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: _deep,
              child: _navigator(
                SafeArea(bottom: false, child: _sections(shops, false)),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 19 + bottom,
            child: Center(
              child: FloatingNav(index: _page, onTap: _go, badges: _badges),
            ),
          ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    // Back: out of what is open, then to the home page, and only from there
    // out of the app. (StaffHome answers for an employee's pages.)
    final atHome = _page == pageHome && !onAndroid;
    return PopScope(
      canPop:
          !_deep &&
          (_shop == null || _page != pageShops) &&
          (!HubPrefs.admin || atHome),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final nav = _nav.currentState;
        if (nav?.canPop() ?? false) {
          nav!.maybePop();
        } else if (_page == pageShops && _shop != null) {
          setState(() => _shop = null);
        } else if (!HubPrefs.admin) {
          return;
        } else if (_page != pageHome) {
          _go(pageHome);
        } else {
          leaveApp();
        }
      },
      child: Scaffold(
        body: FutureBuilder<List<HubShop>>(
          future: _shops,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinePill(
                      'تعذّر التحميل، حاول مرة أخرى',
                      onPressed: _reload,
                    ),
                    SizedBox(height: 10),
                    OutlinePill(
                      'خروج',
                      small: true,
                      onPressed: widget.onSignOut,
                    ),
                  ],
                ),
              );
            }
            if (!snap.hasData) {
              return Center(child: CircularProgressIndicator());
            }
            if (!HubPrefs.admin) {
              return StaffHome(
                hub: widget.hub,
                shops: snap.data!,
                onSignOut: widget.onSignOut,
                onTheme: widget.onTheme,
                onRefresh: _refresh,
              );
            }
            return _loaded(snap.data!);
          },
        ),
      ),
    );
  }
}

class _Depth extends NavigatorObserver {
  _Depth(this.changed);
  final VoidCallback changed;
  @override
  void didPush(Route route, Route? previousRoute) => changed();
  @override
  void didPop(Route route, Route? previousRoute) => changed();
  @override
  void didRemove(Route route, Route? previousRoute) => changed();
}
