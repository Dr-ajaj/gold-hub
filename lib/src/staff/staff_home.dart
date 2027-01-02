import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_back.dart';
import '../home/records.dart';
import '../home_screen.dart' show hubWide;
import '../hub_prefs.dart';
import '../preview_data.dart';
import '../push.dart';
import '../server_care.dart';
import '../shell/nav.dart';
import '../shell/sections.dart';
import '../shell/ui.dart';
import '../shop_link.dart';
import '../shop_screen.dart';
import '../support_inbox.dart';
import '../theme.dart';
import '../tool_screens_2.dart';
import '../tool_screens_3.dart';
import '../tool_screens_4.dart' show DevicesScreen;
import '../tool_screens_5.dart';
import 'perms.dart';

/// Buttons that open something inside a shop's page.
const _shopKeys = [
  'shop.status',
  'shop.notes',
  'shop.info',
  'shop.message',
  'shop.theme',
  'members.requests',
  'members.edit',
  'members.block',
  'tools.switches',
  'tools.package',
  'tools.news',
  'license.extend',
  'money.view',
  'care.backup',
  'care.push',
];

/// The hub as an employee sees it (approved preview, 2026-12-26): only the
/// pages their buttons open. The servers refuse everything else anyway.
class StaffHome extends StatefulWidget {
  const StaffHome({
    super.key,
    required this.hub,
    required this.shops,
    required this.onSignOut,
    this.onTheme,
    this.onRefresh,
    this.initialPage = 0,
  });

  /// Null = preview data.
  final SupabaseClient? hub;
  final List<HubShop> shops;
  final VoidCallback onSignOut;
  final VoidCallback? onTheme;

  /// Asks the hub again who this is and what is open.
  final Future<void> Function()? onRefresh;
  final int initialPage;
  @override
  State<StaffHome> createState() => _StaffHomeState();
}

class _StaffHomeState extends State<StaffHome> {
  late int _page = widget.initialPage;
  final _nav = GlobalKey<NavigatorState>();
  HubShop? _shop;

  /// A page is open above the sections: the bar makes room for it.
  bool _deep = false;
  late final _depth = _Depth(() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final deep = _nav.currentState?.canPop() ?? false;
      if (mounted && deep != _deep) setState(() => _deep = deep);
    });
  });
  late final _version = PackageInfo.fromPlatform().then((i) => i.version);
  bool get _demo => widget.hub == null;

  void _open(Widget w) =>
      _nav.currentState?.push(MaterialPageRoute<void>(builder: (_) => w));

  /// «الأعمال»: the tools that are not inside one shop.
  List<(String, String, Widget Function())> get _work {
    final hub = widget.hub, shops = widget.shops;
    final can = HubPrefs.can;
    return [
      if (HubPrefs.canAny(const ['devices.decide', 'devices.rules']))
        (
          'الأجهزة',
          'الموافقة والحظر',
          () => DevicesScreen(
            hub: hub,
            shops: shops,
            preview: _demo ? previewDevices() : null,
          ),
        ),
      if (can('money.view'))
        (
          'الدفعات ومواعيدها',
          '',
          () => PaymentsScreen(
            hub: hub,
            shops: shops,
            preview: _demo ? previewBilling : null,
          ),
        ),
      if (can('money.view'))
        (
          'عقود المحلات',
          '',
          () => ContractsScreen(
            hub: hub,
            shops: shops,
            preview: _demo ? previewContracts() : null,
          ),
        ),
      if (can('care.crashes'))
        (
          'الأعطال',
          'أخطاء تطبيقات المحلات',
          () => CrashReportsScreen(
            hub: hub,
            shops: shops,
            preview: _demo ? previewCrashes() : null,
          ),
        ),
      if (can('care.servers'))
        (
          'صحة السيرفرات',
          '',
          () => ServerHealthScreen(
            hub: hub,
            shops: shops,
            preview: _demo ? previewLive() : null,
          ),
        ),
      if (can('office.leads'))
        ('زبائن محتملون', '', () => RecordsScreen(hub: hub, kind: leadsKind)),
      if (can('office.leads'))
        (
          'التذكيرات',
          '',
          () => RecordsScreen(hub: hub, kind: remindersKind),
        ),
      if (can('office.templates'))
        (
          'قوالب الرسائل',
          '',
          () => TemplatesScreen(
            hub: hub,
            preview: _demo ? previewTemplates : null,
          ),
        ),
      if (can('office.templates'))
        (
          'سجل تغييرات النسخ',
          '',
          () => ChangelogScreen(
            hub: hub,
            preview: _demo ? previewChangelog : null,
          ),
        ),
    ];
  }

  late final List<(HubPage, Widget Function(bool wide))> _pages = [
    if (HubPrefs.can('chat.read'))
      (const HubPage('الرسائل', Icons.chat_bubble_outline), _messages),
    if (HubPrefs.canAny(_shopKeys))
      (const HubPage('المحلات', Icons.storefront_outlined), _shopsPage),
    if (_work.isNotEmpty)
      (const HubPage('الأعمال', Icons.work_outline), _workPage),
    (const HubPage('حسابي', Icons.person_outline), _account),
  ];

  // ------------------------------------------------------------ pages

  Widget _list(bool wide, List<Widget> children) => RefreshIndicator(
    onRefresh: widget.onRefresh ?? () async {},
    child: Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 18, 16, wide ? 40 : 104),
          children: children,
        ),
      ),
    ),
  );

  Widget _messages(bool wide) => Padding(
    padding: EdgeInsets.only(bottom: wide ? 0 : 74),
    child: SupportInboxScreen(
      hub: widget.hub,
      shops: widget.shops,
      preview: _demo ? previewSupport() : null,
      // Without «مراسلة موظفي المحل» the server sends the owners only.
      previewPeople: HubPrefs.can('chat.staff')
          ? previewSupportPeople
          : [previewSupportPeople.first],
    ),
  );

  Widget _shopsList(bool wide, {HubShop? selected}) => _list(wide, [
    PageHead('المحلات', meta: HubPrefs.name),
    Sec(
      children: [
        if (widget.shops.isEmpty) const DRow(title: 'لا يوجد محل لك بعد'),
        for (final s in widget.shops)
          ColoredBox(
            color: s == selected ? HubColors.card2 : Colors.transparent,
            child: DRow(
              key: ValueKey('staffShop_${s.id}'),
              title: s.name,
              sub: s.city,
              onTap: () => setState(() => _shop = s),
              end: [Icon(Icons.chevron_right, size: 18, color: HubColors.label)],
            ),
          ),
      ],
    ),
  ]);

  Widget _shopPage(HubShop s, bool wide) => ShopScreen(
    key: ValueKey('shop_${s.id}'),
    shop: s,
    hub: widget.hub,
    showBack: !wide,
    onBack: () => setState(() => _shop = null),
    bottomPadding: wide ? 40 : 104,
  );

  Widget _shopsPage(bool wide) {
    if (!wide) return _shop == null ? _shopsList(false) : _shopPage(_shop!, false);
    final s = _shop ?? widget.shops.firstOrNull;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: 300, child: _shopsList(true, selected: s)),
        VerticalDivider(width: 1, thickness: .5, color: HubColors.edge),
        Expanded(child: s == null ? const SizedBox() : _shopPage(s, true)),
      ],
    );
  }

  Widget _workPage(bool wide) => _list(wide, [
    PageHead('الأعمال', meta: HubPrefs.name),
    Sec(
      children: [
        for (final (title, sub, page) in _work)
          DRow(
            key: ValueKey('work_$title'),
            title: title,
            sub: sub,
            onTap: () => _open(page()),
            end: [Icon(Icons.chevron_right, size: 18, color: HubColors.label)],
          ),
      ],
    ),
  ]);

  Widget _account(bool wide) => _list(wide, [
    PageHead(
      'حسابي',
      meta: [
        if (HubPrefs.name.isNotEmpty) HubPrefs.name,
        ?widget.hub?.auth.currentUser?.email,
      ].join(' · '),
    ),
    if (!HubPrefs.known && !_demo)
      Sec(
        children: [
          DRow(
            title: 'تعذّر الاتصال بالقاعدة',
            end: [ActText('حاول مرة أخرى', onTap: widget.onRefresh)],
          ),
        ],
      ),
    if (HubPrefs.readOnly)
      Sec(children: const [DRow(title: 'القاعدة للقراءة فقط الآن')]),
    Sec(
      title: 'صلاحياتي',
      children: [
        if (HubPrefs.perms.isEmpty)
          const DRow(title: 'لم تُفتح لك صلاحيات بعد، راجع المدير'),
        for (final (title, list) in staffGroups)
          if (list.any((p) => HubPrefs.can(p.key)))
            DRow(
              title: title,
              sub: [
                for (final p in list)
                  if (HubPrefs.can(p.key)) p.title,
              ].join('، '),
            ),
      ],
    ),
    Sec(
      children: [
        DRow(
          title: 'إشعارات هذا الجهاز',
          sub: 'رسائل المحلات والأجهزة الجديدة بحسب صلاحياتك',
          end: [
            if (HubPrefs.can('care.push'))
              ActText(
                'تجربة',
                key: const ValueKey('staffPushTest'),
                onTap: _demo ? null : _tryPush,
              ),
            ActText(
              'تفعيل',
              key: const ValueKey('staffPush'),
              onTap: _demo
                  ? null
                  : () async {
                      final say = ScaffoldMessenger.of(context).showSnackBar;
                      final e = await HubPush.enable(widget.hub!);
                      say(
                        SnackBar(
                          content: Text(e ?? 'فُعّلت الإشعارات على هذا الجهاز'),
                        ),
                      );
                    },
            ),
          ],
        ),
        DRow(
          title: 'الوضع الداكن',
          end: [
            MiniSwitch(
              label: 'الوضع الداكن',
              value: HubPrefs.dark,
              onChanged: (v) async {
                await HubPrefs.setDark(v);
                widget.onTheme?.call();
              },
            ),
          ],
        ),
        FutureBuilder(
          future: _version,
          builder: (_, v) =>
              DRow(title: 'النسخة', end: [EndNote(v.data ?? '…')]),
        ),
        DRow(
          title: 'الخروج من الحساب',
          end: [
            ActText(
              'خروج',
              key: const ValueKey('signOut'),
              color: HubColors.danger,
              onTap: () {
                ShopLink.forgetTickets();
                widget.onSignOut();
              },
            ),
          ],
        ),
      ],
    ),
  ]);

  /// «تجربة إشعارات الموبايل»: to this person's own phones.
  Future<void> _tryPush() async {
    final say = ScaffoldMessenger.of(context).showSnackBar;
    try {
      final (sent, _) = await HubPush.send(
        widget.hub!,
        title: 'تجربة من قاعدة البيانات',
        text: 'إذا وصلك هذا الإشعار فكل شيء سليم',
      );
      say(SnackBar(content: Text('أُرسل إلى $sent جهاز')));
    } catch (_) {
      say(const SnackBar(content: Text('لم يُرسل، حاول بعد قليل')));
    }
  }

  // ------------------------------------------------------------ frame

  void _go(int i) {
    _nav.currentState?.popUntil((r) => r.isFirst);
    setState(() {
      if (i == _page) _shop = null;
      _page = i;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [for (final (p, _) in _pages) p];
    final at = _page.clamp(0, pages.length - 1);
    return PopScope(
      canPop: !_deep && _shop == null && _page == 0 && !onAndroid,
      onPopInvokedWithResult: (did, _) async {
        if (did) return;
        if (await _nav.currentState?.maybePop() ?? false) return;
        if (!mounted) return;
        if (_shop != null) return setState(() => _shop = null);
        if (_page != 0) return setState(() => _page = 0);
        await leaveApp();
      },
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = hubWide(context, box.maxWidth);
          final body = Navigator(
            key: _nav,
            observers: [_depth],
            pages: [
              MaterialPage<void>(
                key: const ValueKey('staffRoot'),
                child: Material(
                  color: Colors.transparent,
                  child: SafeArea(
                    bottom: false,
                    child: _pages[at].$2(wide),
                  ),
                ),
              ),
            ],
            onDidRemovePage: (_) {},
          );
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SideRail(index: at, onTap: _go, pages: pages),
                Expanded(child: body),
              ],
            );
          }
          final bottom = MediaQuery.paddingOf(context).bottom;
          return Stack(
            children: [
              Positioned.fill(child: body),
              if (!_deep)
              Positioned(
                left: 0,
                right: 0,
                bottom: 19 + bottom,
                child: Center(
                  child: FloatingNav(index: at, onTap: _go, pages: pages),
                ),
              ),
            ],
          );
        },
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
