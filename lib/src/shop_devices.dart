import 'package:material_ui/material_ui.dart';

import 'shell/ui.dart';
import 'shop_tools_tab.dart' show staffLimitSheet;
import 'hub_prefs.dart';
import 'theme.dart';
import 'widgets.dart';

/// «حماية الأجهزة» of one shop (shop migration v157, admin_shop_devices).
class DeviceRules {
  const DeviceRules({
    this.enabled = false,
    this.shop,
    this.owner,
    this.staff,
    this.withoutDevice = 0,
    this.devices = const [],
  });

  factory DeviceRules.fromJson(Map<String, dynamic> j) => DeviceRules(
    enabled: j['enabled'] == true,
    shop: (j['shop_limit'] as num?)?.toInt(),
    owner: (j['owner_limit'] as num?)?.toInt(),
    staff: (j['staff_limit'] as num?)?.toInt(),
    withoutDevice: (j['without_device'] as num?)?.toInt() ?? 0,
    devices: [
      for (final d in (j['devices'] as List? ?? const []))
        (d as Map).cast<String, dynamic>(),
    ],
  );

  final bool enabled;

  /// Approved devices allowed: in the shop, per owner, per employee
  /// (null = no limit).
  final int? shop, owner, staff;

  /// Members whose app sends no device id: turning it on shuts them out.
  final int withoutDevice;
  final List<Map<String, dynamic>> devices;

  DeviceRules copyWith({
    bool? enabled,
    (int?,)? shop,
    (int?,)? owner,
    (int?,)? staff,
  }) => DeviceRules(
    enabled: enabled ?? this.enabled,
    shop: shop != null ? shop.$1 : this.shop,
    owner: owner != null ? owner.$1 : this.owner,
    staff: staff != null ? staff.$1 : this.staff,
    withoutDevice: withoutDevice,
    devices: devices,
  );
}

String deviceLabel(Map<String, dynamic> d) {
  final l = '${d['label'] ?? ''}'.trim();
  if (l.isNotEmpty) return l;
  return switch ('${d['platform']}') {
    'android' => 'موبايل أندرويد',
    'ios' => 'آيفون',
    'windows' => 'كمبيوتر ويندوز',
    'macos' => 'ماك',
    'web' => 'متصفح (ويب)',
    _ => 'جهاز',
  };
}

/// Pure: the devices to show at once (every waiting one, then the
/// [newest] last seen) and the others by account, the longest list first. A
/// list only a little longer than that is shown whole.
({
  List<Map<String, dynamic>> shown,
  Map<String, List<Map<String, dynamic>>> rest,
})
foldDevices(List<Map<String, dynamic>> all, {int newest = 3}) {
  final waiting = [for (final d in all) if (d['status'] == 'pending') d];
  final others = [for (final d in all) if (d['status'] != 'pending') d];
  if (others.length <= newest + 2) return (shown: all, rest: const {});
  final idx = {for (final (i, d) in others.indexed) d: i};
  others.sort((a, b) {
    final c = '${b['last_seen'] ?? ''}'.compareTo('${a['last_seen'] ?? ''}');
    return c != 0 ? c : idx[a]!.compareTo(idx[b]!);
  });
  final by = <String, List<Map<String, dynamic>>>{};
  for (final d in others.skip(newest)) {
    final e = '${d['email'] ?? ''}'.trim();
    by.putIfAbsent(e.isEmpty ? 'بلا حساب' : e, () => []).add(d);
  }
  return (
    shown: [...waiting, ...others.take(newest)],
    rest: Map.fromEntries(
      by.entries.toList()
        ..sort((a, b) => b.value.length.compareTo(a.value.length)),
    ),
  );
}

String deviceLimitText(int? n) => n == null ? 'بلا حد' : '$n';

/// One shop's block: the switch, the limits and its devices.
class ShopDevicesCard extends StatelessWidget {
  const ShopDevicesCard({
    super.key,
    required this.name,
    this.note,
    this.rules,
    this.plain = const [],
    this.busy = false,
    required this.onRules,
    required this.onDecide,
    required this.onBlock,
    this.onDelete,
  });
  final String name;

  /// Why there is nothing to show (not connected, old server…).
  final String? note;

  /// Null = the shop's server is older than v157.
  final DeviceRules? rules;

  /// Every device seen (admin_devices), shown while the protection is off.
  final List<Map<String, dynamic>> plain;
  final bool busy;
  final ValueChanged<DeviceRules> onRules;
  final void Function(Map<String, dynamic> d, bool approve) onDecide;

  /// Block or unblock a device from [plain].
  final ValueChanged<Map<String, dynamic>> onBlock;

  /// «حذف» a device from the list (shop server v202, the developer's alone);
  /// null = no button.
  final ValueChanged<Map<String, dynamic>>? onDelete;

  /// The delete pill, for the developer only and never for this very device.
  List<Widget> _del(Map<String, dynamic> d) =>
      onDelete == null || !HubPrefs.admin || d['current'] == true
      ? const []
      : [
          SizedBox(width: 6),
          OutlinePill(
            'حذف',
            key: ValueKey('delete_${d['id'] ?? d['device_id']}'),
            small: true,
            onPressed: busy ? null : () => onDelete!(d),
          ),
        ];

  @override
  Widget build(BuildContext context) {
    final r = rules;
    final on = r?.enabled ?? false;
    return Sec(
      title: name,
      children: [
        if (note != null) DRow(title: note!),
        if (r != null && HubPrefs.can('devices.rules'))
          DRow(
            title: 'الحماية',
            end: [
              MiniSwitch(
                key: ValueKey('protect_$name'),
                label: 'الحماية',
                value: on,
                onChanged: busy ? null : (v) => onRules(r.copyWith(enabled: v)),
              ),
            ],
          ),
        if (r != null && on) ...[
          if (HubPrefs.can('devices.rules')) ...[
          _limit(context, 'أجهزة المحل', r.shop, (v) => r.copyWith(shop: v)),
          _limit(context, 'أجهزة المالك', r.owner, (v) => r.copyWith(owner: v)),
          _limit(context, 'أجهزة الموظف', r.staff, (v) => r.copyWith(staff: v)),
          ],
          ..._folded(r.devices, _known),
        ] else
          ..._folded(plain, _seen),
      ],
    );
  }

  /// A long list folds (2026-12-31): what waits on a decision and the newest
  /// devices stay in view, the rest open by account with their number.
  List<Widget> _folded(
    List<Map<String, dynamic>> all,
    Widget Function(Map<String, dynamic> d) row,
  ) {
    final (:shown, :rest) = foldDevices(all);
    if (rest.isEmpty) return [for (final d in shown) row(d)];
    final count = rest.values.fold(0, (n, l) => n + l.length);
    return [
      for (final d in shown) row(d),
      Fold(
        key: ValueKey('moreDevices_$name'),
        title: 'باقي الأجهزة حسب الحساب',
        note: '$count',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, MapEntry(key: email, value: list))
                in rest.entries.indexed)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: HubColors.bg,
                  border: i == 0
                      ? null
                      : Border(top: BorderSide(color: HubColors.edge)),
                ),
                child: Fold(
                  key: ValueKey('account_${name}_$email'),
                  title: email,
                  note: '${list.length}',
                  child: ColoredBox(
                    color: HubColors.card,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [for (final d in list) row(d)],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ];
  }

  Widget _limit(
    BuildContext context,
    String title,
    int? now,
    DeviceRules Function((int?,)) next,
  ) => DRow(
    key: ValueKey('limit_$title'),
    title: title,
    end: [EndNote(deviceLimitText(now))],
    onTap: busy
        ? null
        : () async {
            final v = await staffLimitSheet(context, now, title: title);
            if (v != null && v.$1 != now) onRules(next(v));
          },
  );

  String _sub(Map<String, dynamic> d) =>
      ['${d['email'] ?? '—'}', fmtDate(d['last_seen'])].join(' · ');

  /// A device under protection: waiting, approved or blocked.
  Widget _known(Map<String, dynamic> d) {
    final s = '${d['status']}';
    VoidCallback? act(bool approve) => busy ? null : () => onDecide(d, approve);
    return DRow(
      key: ValueKey('device_${d['id']}'),
      title: deviceLabel(d),
      sub: s == 'pending' ? '${d['email'] ?? '—'}' : _sub(d),
      dot: switch (s) {
        'approved' => HubColors.sage,
        'blocked' => HubColors.danger,
        _ => HubColors.label,
      },
      end: !HubPrefs.can('devices.decide') ? const [] : [
        if (s == 'pending') ...[
          FillPill('موافقة', small: true, onPressed: act(true)),
          SizedBox(width: 6),
        ],
        if (s == 'blocked')
          OutlinePill('فك الحظر', small: true, onPressed: act(true))
        else
          OutlinePill(
            s == 'pending' ? 'رفض' : 'حظر',
            small: true,
            danger: true,
            onPressed: act(false),
          ),
        ..._del(d),
      ],
    );
  }

  /// A device while the protection is off: only the developer's block.
  Widget _seen(Map<String, dynamic> d) {
    final blocked = d['blocked'] == true;
    final reason = '${d['blocked_reason'] ?? ''}';
    return DRow(
      title: deviceLabel(d),
      sub: blocked && reason.isNotEmpty ? '${_sub(d)} · $reason' : _sub(d),
      dot: blocked ? HubColors.danger : HubColors.sage,
      end: [
        if (HubPrefs.can('devices.decide'))
        OutlinePill(
          blocked ? 'فك الحظر' : 'حظر',
          small: true,
          danger: !blocked,
          onPressed: busy ? null : () => onBlock(d),
        ),
        ..._del(d),
      ],
    );
  }
}

/// «طلبات الأجهزة» of one shop (shop server v202): a device waiting for
/// approval pressed «اطلب الموافقة من الدعم». «موافقة» / «رفض» are the same
/// decision as the protection's list (admin_decide_device on `approval_id`).
class DeviceRequestsCard extends StatelessWidget {
  const DeviceRequestsCard({super.key, required this.name, required this.requests, required this.onDecide, this.busy = false});
  final String name;
  final List<Map<String, dynamic>> requests;
  final bool busy;
  final void Function(Map<String, dynamic> r, bool approve) onDecide;

  static String roleAr(Object? r) => switch ('$r') {
    'owner' => 'المالك',
    'manager' => 'مدير',
    'sales' => 'مبيعات',
    'viewer' => 'مشاهدة فقط',
    _ => '',
  };

  @override
  Widget build(BuildContext context) => Sec(
    key: ValueKey('deviceRequests_$name'),
    title: 'طلبات الأجهزة · $name',
    note: '${requests.length}',
    children: [
      for (final r in requests)
        DRow(
          key: ValueKey('deviceRequest_${r['id']}'),
          dot: HubColors.warn,
          title: [deviceLabel(r), roleAr(r['role'])].where((x) => x.isNotEmpty).join(' · '),
          sub: [
            '${r['email'] ?? '—'}',
            if ('${r['note'] ?? ''}'.trim().isNotEmpty) '«${'${r['note']}'.trim()}»',
            fmtDate(r['created_at']),
            if (((r['times'] as num?) ?? 1) > 1) '${r['times']} مرات اليوم',
          ].join(' · '),
          end: !HubPrefs.can('devices.decide')
              ? const []
              : [
                  FillPill('موافقة', key: ValueKey('approveRequest_${r['id']}'), small: true, onPressed: busy ? null : () => onDecide(r, true)),
                  SizedBox(width: 6),
                  OutlinePill('رفض', key: ValueKey('refuseRequest_${r['id']}'), small: true, danger: true, onPressed: busy ? null : () => onDecide(r, false)),
                ],
        ),
    ],
  );
}
