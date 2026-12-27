import 'package:material_ui/material_ui.dart';

import 'shell/ui.dart';
import 'shop_tools_tab.dart' show staffLimitSheet;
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

String deviceLimitText(int? n) => n == null ? 'بلا حد' : '$n';

/// Drops the developer's own devices from a shop's list: rows whose account
/// e-mail matches the developer account [me] signed in to that shop's server.
/// An empty/null [me] keeps every row. Used so the developer's own phones and
/// browsers don't clutter the shop's device list in the hub.
List<Map<String, dynamic>> withoutDeviceEmail(
  List<Map<String, dynamic>> rows,
  String? me,
) {
  final m = me?.trim().toLowerCase();
  if (m == null || m.isEmpty) return rows;
  return [
    for (final d in rows)
      if ('${d['email'] ?? ''}'.trim().toLowerCase() != m) d,
  ];
}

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

  @override
  Widget build(BuildContext context) {
    final r = rules;
    final on = r?.enabled ?? false;
    return Sec(
      title: name,
      children: [
        if (note != null) DRow(title: note!),
        if (r != null)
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
          _limit(context, 'أجهزة المحل', r.shop, (v) => r.copyWith(shop: v)),
          _limit(context, 'أجهزة المالك', r.owner, (v) => r.copyWith(owner: v)),
          _limit(context, 'أجهزة الموظف', r.staff, (v) => r.copyWith(staff: v)),
          for (final d in r.devices) _known(d),
        ] else
          for (final d in plain) _seen(d),
      ],
    );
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
      end: [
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
        OutlinePill(
          blocked ? 'فك الحظر' : 'حظر',
          small: true,
          danger: !blocked,
          onPressed: busy ? null : () => onBlock(d),
        ),
      ],
    );
  }
}
