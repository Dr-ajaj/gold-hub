// Sample data for screenshots only (--dart-define=PREVIEW=...). Not real customers.
import 'alerts.dart';
import 'handoff.dart';
import 'insights.dart';
import 'shop_devices.dart';
import 'shop_link.dart';
import 'tool_screens_3.dart';
import 'tool_screens_4.dart';
import 'whats_new.dart';

final previewLicense = <String, dynamic>{
  'shop_id': 'dar_dahab',
  'type': 'until',
  'until': '2027-06-30',
  'active': true,
  'paused': false,
  'members_used': 3,
  'note': 'اشتراك سنوي',
  'owner_message': '',
  'created_at': '2026-11-02T09:00:00Z',
  'lock_grace_until': null,
  'active_theme': null,
};
final previewMembers = <Map<String, dynamic>>[
  {
    'id': '1',
    'user_id': 'u1',
    'email': 'owner@example.com',
    'role': 'owner',
    'active': true,
    'blocked_by_developer': false,
    'last_login_at': '2026-12-09T17:20:00Z',
  },
  {
    'id': '2',
    'user_id': 'u2',
    'email': 'staff1@example.com',
    'role': 'manager',
    'active': true,
    'blocked_by_developer': false,
    'last_login_at': '2026-12-08T09:10:00Z',
  },
  {
    'id': '3',
    'user_id': 'u3',
    'email': 'staff2@example.com',
    'role': 'sales',
    'active': true,
    'blocked_by_developer': true,
    'blocked_reason': 'ترك العمل',
  },
  {
    'id': '4',
    'user_id': null,
    'email': 'viewer@example.com',
    'role': 'viewer',
    'active': false,
    'blocked_by_developer': false,
  },
];

/// «ناطرين موافقتك» (admin_pending_users).
final previewPendingUsers = <Map<String, dynamic>>[
  {
    'id': 'p1',
    'email': 'new.staff@example.com',
    'created_at': '2026-12-14T10:12:00Z',
    'confirmed': true,
  },
  {
    'id': 'p2',
    'email': 'cashier2@example.com',
    'created_at': '2026-12-13T18:30:00Z',
    'confirmed': true,
  },
];

/// «ما أكدوا إيميلهن» (admin_unconfirmed_users).
final previewUnconfirmed = <Map<String, dynamic>>[
  {
    'id': 'c1',
    'email': 'name@example.com',
    'created_at': '2026-12-12T08:00:00Z',
    'member_shop_id': null,
  },
];
final previewPresence = <Map<String, dynamic>>[
  {
    'email': 'owner@example.com',
    'online': true,
    'platform': 'android',
    'build': 25,
    'last_seen': '2026-12-09T19:50:00Z',
  },
  {
    'email': 'staff1@example.com',
    'online': false,
    'platform': 'ios',
    'build': 24,
    'last_seen': '2026-12-08T21:00:00Z',
  },
];
final previewEvents = <Map<String, dynamic>>[
  {
    'email': 'owner@example.com',
    'outcome': 'success',
    'platform': 'android',
    'app_version': '1.3.11',
    'at': '2026-12-09T17:20:00Z',
  },
  {
    'email': 'someone@example.com',
    'outcome': 'denied_not_member',
    'platform': 'web',
    'app_version': '1.3.11',
    'at': '2026-12-09T12:02:00Z',
  },
];
final previewAudit = <Map<String, dynamic>>[
  {
    'action': 'set_license',
    'shop_id': 'dar_dahab',
    'at': '2026-12-09T19:40:00Z',
  },
  {'action': 'set_theme', 'shop_id': 'dar_dahab', 'at': '2026-12-09T18:05:00Z'},
  {'action': 'connect', 'shop_id': 'dar_dahab', 'at': '2026-12-08T10:00:00Z'},
];

// Alerts / versions / search previews (fake data, screenshots only).
final previewSnapshots = <ShopSnapshot>[
  ShopSnapshot(
    shopName: 'دار دهب',
    license: {
      'type': 'until',
      'until': DateTime.now().add(const Duration(days: 9)).toIso8601String(),
      'active': true,
    },
    presence: [
      {
        'email': 'owner@example.com',
        'build': 25,
        'platform': 'android',
        'online': true,
        'last_seen': DateTime.now().toIso8601String(),
      },
      {
        'email': 'staff1@example.com',
        'build': 23,
        'platform': 'ios',
        'online': false,
        'last_seen': DateTime.now()
            .subtract(const Duration(hours: 5))
            .toIso8601String(),
      },
      {
        'email': 'staff2@example.com',
        'build': 25,
        'platform': 'windows',
        'online': false,
        'last_seen': DateTime.now()
            .subtract(const Duration(days: 1))
            .toIso8601String(),
      },
    ],
    pending: [
      {'email': 'new@example.com'},
      {'email': 'new2@example.com'},
    ],
    authEvents: [
      for (var i = 0; i < 6; i++)
        {
          'outcome': 'denied_not_member',
          'at': DateTime.now().subtract(Duration(hours: i)).toIso8601String(),
        },
    ],
    latestBuild: 25,
    serverVersion: 168,
  ),
  ShopSnapshot(
    shopName: 'محل تجربة',
    license: {
      'type': 'until',
      'until': DateTime.now()
          .subtract(const Duration(days: 2))
          .toIso8601String(),
      'active': true,
    },
    presence: [
      {
        'email': 'test@example.com',
        'build': 25,
        'platform': 'web',
        'online': false,
        'last_seen': DateTime.now()
            .subtract(const Duration(days: 4))
            .toIso8601String(),
      },
    ],
    priceHealth: [
      {'alert': true},
    ],
    latestBuild: 25,
  ),
];
final previewSearch = <(String, Map<String, dynamic>)>[
  ('دار دهب', {'email': 'owner@example.com', 'role': 'owner', 'active': true}),
  ('دار دهب', {'email': 'staff1@example.com', 'role': 'sales', 'active': true}),
  (
    'دار دهب',
    {
      'email': 'staff2@example.com',
      'role': 'sales',
      'active': true,
      'blocked_by_developer': true,
    },
  ),
  (
    'محل تجربة',
    {'email': 'staff@test.example.com', 'role': 'manager', 'active': true},
  ),
];

final previewBilling = (
  <Map<String, dynamic>>[
    {
      'shop_id': 'dar_dahab',
      'kind': 'once',
      'next_due': DateTime.now().add(const Duration(days: 5)).toIso8601String(),
      'amount': 50,
      'currency': 'USD',
      'owner_phone': '0900 000 000',
    },
    {
      'shop_id': 'test_shop',
      'kind': 'monthly',
      'next_due': DateTime.now()
          .subtract(const Duration(days: 3))
          .toIso8601String(),
      'amount': 300,
      'currency': 'SAR',
      'owner_phone': '0500 000 000',
    },
  ],
  <Map<String, dynamic>>[
    {
      'shop_id': 'dar_dahab',
      'amount': 50,
      'currency': 'USD',
      'paid_on': '2026-11-10',
      'period_note': 'اشتراك تشرين الثاني',
    },
    {
      'shop_id': 'dar_dahab',
      'amount': 50,
      'currency': 'USD',
      'paid_on': '2026-10-10',
      'period_note': 'اشتراك تشرين الأول',
    },
  ],
);
final previewNotes = <Map<String, dynamic>>[
  {
    'body': 'اتصل صاحب المحل، يريد إضافة موظف ثالث الشهر القادم.',
    'created_at': '2026-12-09T14:20:00Z',
  },
  {
    'body': 'طلب تقرير المبيعات الشهري بالإيميل.',
    'created_at': '2026-12-02T10:05:00Z',
  },
];
final previewTemplates = <Map<String, dynamic>>[
  {
    'id': 1,
    'title': 'تذكير الاشتراك',
    'body': 'تذكير: ينتهي اشتراكك قريباً، تواصل معنا للتجديد.',
  },
  {
    'id': 2,
    'title': 'صيانة',
    'body': 'توجد صيانة الليلة من 2 إلى 3، وقد يتأخر الحفظ قليلاً.',
  },
];

// ---- batch 3 previews ----
List<LiveShop> previewLive() {
  final now = DateTime.now();
  List<Map<String, dynamic>> ev(int perDay, int days) => [
    for (var d = 0; d < days; d++)
      for (var i = 0; i < perDay + (d * 3) % 4; i++)
        {
          'email': 'u$i@example.com',
          'outcome': 'success',
          'at': now.subtract(Duration(days: d, hours: i)).toIso8601String(),
        },
  ];
  final a = previewSnapshots.first;
  return [
    LiveShop(
      HubShop('dar_dahab', 'دار دهب', 'SY', '', '', city: 'دمشق'),
      ShopSnapshot(
        shopName: a.shopName,
        license: a.license,
        presence: a.presence,
        authEvents: ev(3, 7),
        priceHealth: const [
          {'alert': false},
        ],
        latestBuild: a.latestBuild,
      ),
      storage: {
        'pct': 6.1,
        'used_bytes': 31981568,
        'limit_bytes': 524288000,
        'logs_bytes': 1887436,
        'data_bytes': 1677721,
      },
      activity: ev(9, 7),
    ),
    LiveShop(
      HubShop('test_shop', 'محل تجربة', 'SA', '', '', city: 'الرياض'),
      ShopSnapshot(
        shopName: 'محل تجربة',
        license: {
          'type': 'until',
          'until': now.add(const Duration(days: 120)).toIso8601String(),
          'active': true,
        },
        presence: [
          {
            'email': 'o@example.com',
            'build': 26,
            'online': true,
            'last_seen': now.toIso8601String(),
          },
        ],
        authEvents: ev(1, 5),
        priceHealth: const [
          {'alert': true},
        ],
        latestBuild: 26,
      ),
      storage: {
        'pct': 83.4,
        'used_bytes': 437256192,
        'limit_bytes': 524288000,
        'logs_bytes': 301989888,
        'data_bytes': 52428800,
      },
      activity: ev(4, 6),
    ),
  ];
}

String previewReport() => weeklyReport(
  now: DateTime.now(),
  alerts: [for (final x in previewLive()) ...alertsFor(x.snap, DateTime.now())],
  payments: previewBilling.$2,
  usdPerUnit: const {'SAR': 0.2667},
  audit: previewAudit,
  scores: {for (final x in previewLive()) x.shop.name: x.score(DateTime.now())},
);

final previewBackups = <Map<String, dynamic>>[
  {
    'id': 3,
    'shop_id': 'dar_dahab',
    'taken_at': DateTime.now().toIso8601String(),
    'kind': 'auto',
  },
  {
    'id': 2,
    'shop_id': 'test_shop',
    'taken_at': DateTime.now().toIso8601String(),
    'kind': 'auto',
  },
  {
    'id': 5,
    'shop_id': 'dar_dahab',
    'taken_at': DateTime.now()
        .subtract(const Duration(days: 1, hours: 3))
        .toIso8601String(),
    'kind': 'manual',
  },
  {
    'id': 1,
    'shop_id': 'dar_dahab',
    'taken_at': DateTime.now()
        .subtract(const Duration(days: 2))
        .toIso8601String(),
    'kind': 'before_restore',
  },
  {
    'id': 0,
    'shop_id': 'dar_dahab',
    'taken_at': DateTime.now()
        .subtract(const Duration(days: 9))
        .toIso8601String(),
  },
];

/// The preview shop as a snapshot (see `shop/restore.dart`).
Map<String, dynamic> previewSnapshotNow() => {
  'license': previewLicense,
  'plan': previewFeatures['plan'],
  'staff_limit': previewStaffLimit,
  'members': previewMembers,
  'features': [
    for (final f in previewFeatures['features'] as List)
      {
        'key': f['key'],
        'title_ar': f['title_ar'],
        'state': f['state'],
        'note': f['note'],
      },
  ],
  'app_config': {'min_build': 30},
};

/// `shop_backups.data` of the preview backups, by id.
Map<String, dynamic> previewBackupData(Object? id) {
  final now = previewSnapshotNow();
  final members = [
    for (final m in previewMembers)
      {...m, if (m['id'] == '3') 'blocked_by_developer': false},
  ];
  return switch (id) {
    5 => {
      ...now,
      'kind': 'manual',
      'plan': 'full',
      'staff_limit': null,
      'members': members,
      'features': [
        for (final f in now['features'] as List)
          {...f, if (f['key'] == 'workshop') 'state': 'auto'},
      ],
    },
    1 => {
      ...now,
      'kind': 'before_restore',
      'members': [
        for (final m in previewMembers)
          if (m['id'] != '4') m,
      ],
    },
    // An older backup: license, members and app config only.
    0 => {
      'license': {...previewLicense, 'note': ''},
      'members': members,
      'app_config': {'min_build': 28},
    },
    _ => {...now, 'kind': 'auto'},
  };
}

/// «سجل التغييرات» of the preview shop (`audit_log` rows, newest first).
List<Map<String, dynamic>> previewHistory() {
  final now = previewSnapshotNow();
  final at = DateTime.now();
  String ago(int m) => at.subtract(Duration(minutes: m)).toIso8601String();
  return [
    {
      'at': ago(4),
      'action': 'set_plan',
      'detail': {
        'plan': 'basic',
        'undo': {
          'sections': ['license'],
          'before': {
            'license': previewLicense,
            'plan': 'full',
            'staff_limit': previewStaffLimit,
          },
          'after': {
            'license': previewLicense,
            'plan': 'basic',
            'staff_limit': previewStaffLimit,
          },
        },
      },
    },
    {
      'at': ago(9),
      'action': 'set_feature',
      'detail': {
        'key': 'workshop',
        'state': 'on',
        'undo': {
          'sections': ['tools'],
          'before': {
            'features': [
              for (final f in now['features'] as List)
                {...f, if (f['key'] == 'workshop') 'state': 'auto'},
            ],
          },
          'after': {'features': now['features']},
        },
      },
    },
    {
      'at': ago(60 * 16),
      'action': 'set_password',
      'detail': {'email': 'staff1@example.com'},
    },
    {
      'at': ago(60 * 17),
      'action': 'support_reply',
      'detail': {'chars': 40},
    },
  ];
}

final previewChangelog = <Map<String, dynamic>>[
  {
    'app': 'hub',
    'version': '0.0.5',
    'released_on': '2026-12-10',
    'notes': 'باقي الأدوات: صحة السيرفرات، التقييم، المقارنة، العقود…',
  },
  {
    'app': 'dar_dahab',
    'version': '1.3.12',
    'released_on': '2026-12-09',
    'notes':
        'قفل القراءة فقط عند إزالة المطوّر + مهلة 10 أيام دون اتصال + المساحة.',
  },
];

List<Map<String, dynamic>> previewContracts() => [
  {
    'shop_id': 'dar_dahab',
    'starts_on': '2026-01-01',
    'ends_on': DateTime.now()
        .add(const Duration(days: 20))
        .toIso8601String()
        .split('T')
        .first,
    'remind_days': 30,
    'terms': 'اشتراك سنوي، 50\$ بالشهر، دعم فني.',
  },
  {
    'shop_id': 'test_shop',
    'auto': true,
    'permanent': true,
    'starts_on': '2026-12-26',
    'package': 'الشاملة · دفعة واحدة · 15120 ر.س',
  },
];

final previewRates = <Map<String, dynamic>>[
  {'currency': 'SAR', 'usd_per_unit': 0.2667, 'updated_at': '2026-12-10'},
  {'currency': 'USD', 'usd_per_unit': 1, 'updated_at': '2026-12-10'},
];

/// «الموظفون»: the answer of staff_list() with made-up people.
Map<String, dynamic> previewStaff() {
  final now = DateTime.now();
  String ago(int minutes) =>
      now.subtract(Duration(minutes: minutes)).toIso8601String();
  return {
    'people': [
      {
        'email': 'admin@example.com',
        'name': 'د. محمد',
        'role': 'admin',
        'ready': true,
      },
      {
        'email': 'support@example.com',
        'name': 'موظف الدعم',
        'role': 'support',
        'kind': 'support',
        'perms': ['chat.read', 'chat.reply', 'shop.status', 'shop.notes'],
        'shops': null,
        'paused': false,
        'ready': true,
        'last_in': ago(12),
      },
      {
        'email': 'accounts@example.com',
        'name': 'المحاسب',
        'role': 'support',
        'kind': 'accounts',
        'perms': ['money.view', 'money.pay', 'money.edit', 'license.extend'],
        'shops': ['dar_dahab'],
        'paused': false,
        'ready': false,
      },
    ],
    'linked': ['dar_dahab'],
    'recent': [
      {
        'at': ago(18),
        'action': 'support_reply',
        'shop_id': 'dar_dahab',
        'name': 'موظف الدعم',
      },
      {
        'at': ago(1500),
        'action': 'payment',
        'shop_id': 'dar_dahab',
        'name': 'المحاسب',
      },
    ],
  };
}

Map<String, dynamic> previewPrices() {
  final now = DateTime.now();
  return {
    'gold': {
      'taken_at': now.toIso8601String(),
      'gold': {
        '14': {'usd_buy': 69, 'usd_sell': 71},
        '18': {'usd_buy': 90, 'usd_sell': 92},
        '21': {'usd_buy': 105.5, 'usd_sell': 107.5},
        '22': {'usd_buy': 109, 'usd_sell': 111},
        '24': {'usd_buy': 121.5, 'usd_sell': 123.5},
      },
    },
    'fx': {'usd_buy': 154.5, 'usd_sell': 155},
    'history': [
      for (var i = 0; i < 48; i++)
        {'g21': 106 + (i % 7) * 0.3 + (i > 30 ? 1 : 0)},
    ],
    'last_run': {'gold_status': 'ok'},
  };
}

// ---------- «رسائل الدعم» + «حظر الأجهزة» ----------
final _pvDar = HubShop('dar_dahab', 'دار دهب', 'SY', '', '', city: 'دمشق');
final _pvTest = HubShop('test_shop', 'محل تجربة', 'SA', '', '', city: 'الرياض');

String _ago(Duration d) => DateTime.now().subtract(d).toUtc().toIso8601String();

/// Who support may write to in the sample shop (admin_support_people).
const previewSupportPeople = [
  {'shop_id': 'u1', 'shop_name': 'دار دهب', 'member_id': null, 'name': null, 'role': 'owner'},
  {'shop_id': 'u1', 'shop_name': 'دار دهب', 'member_id': 'm1', 'name': 'salem', 'role': 'manager'},
  {'shop_id': 'u1', 'shop_name': 'دار دهب', 'member_id': 'm2', 'name': 'maria', 'role': 'sales'},
  {'shop_id': 'u1', 'shop_name': 'دار دهب', 'member_id': 'm3', 'name': 'raju', 'role': 'sales'},
];

List<ServerRows> previewSupport() => [
  ServerRows(_pvDar, [
    {
      'shop_id': 'u1',
      'shop_name': 'دار دهب',
      'email': 'owner@example.com',
      'body': 'مرحباً، سعر الأونصة لا يتحدّث منذ الصباح',
      'from_developer': false,
      'created_at': _ago(Duration(hours: 5)),
      'read_at': _ago(Duration(hours: 4)),
    },
    {
      'shop_id': 'u1',
      'shop_name': 'دار دهب',
      'body': 'أهلاً، أصلحته. جرّب التحديث الآن',
      'from_developer': true,
      'created_at': _ago(Duration(hours: 4)),
    },
    {
      'shop_id': 'u1',
      'shop_name': 'دار دهب',
      'email': 'owner@example.com',
      'body': 'تم الأمر، شكراً. وأريد السؤال عن إضافة موظف جديد',
      'from_developer': false,
      'created_at': _ago(Duration(minutes: 20)),
    },
    {
      'shop_id': 'u1',
      'shop_name': 'دار دهب',
      'email': 'owner@example.com',
      'body': '',
      'media_kind': 'voice',
      'seconds': 42,
      'from_developer': false,
      'created_at': _ago(Duration(minutes: 18)),
    },
  ]),
  ServerRows(
    _pvTest,
    const [],
    note: 'خادم هذا المحل لم يُطبَّق عليه التحديث بعد (v142)',
  ),
];

/// A chat request waiting for «قبول» (shop v201), for the previews of
/// «الرسائل» and the home page.
List<({HubShop shop, Map<String, dynamic> x})> previewChatRequests() => [
  (
    shop: _pvTest,
    x: {
      'id': 'pr1',
      'status': 'pending',
      'shop_id': 'u2',
      'shop_name': 'محل تجربة',
      'member_id': null,
      'subject': 'لا أستطيع إضافة فرع جديد',
      'requested_at': _ago(Duration(minutes: 6)),
    },
  ),
];

/// «اطلب الموافقة من الدعم» (shop v202): a device still waiting.
List<({HubShop shop, Map<String, dynamic> x})> previewDeviceRequests() => [
  (
    shop: _pvTest,
    x: {
      'id': 'dr1',
      'approval_id': 'a1',
      'shop_id': 'u2',
      'shop_name': 'محل تجربة',
      'email': 'staff3@example.com',
      'label': 'Chrome · Windows',
      'platform': 'web',
      'note': 'موظف جديد، جهاز الكاشير',
      'role': 'sales',
      'created_at': _ago(Duration(minutes: 3)),
      'times': 2,
    },
  ),
];

Map<String, dynamic> _pvDevice(
  String id,
  String email,
  String platform,
  String label,
  String status,
  Duration seen,
) => {
  'id': id,
  'email': email,
  'platform': platform,
  'label': label,
  'status': status,
  'last_seen': _ago(seen),
};

List<ShopDevicesData> previewDevices() => [
  ShopDevicesData(
    _pvTest,
    shopId: 'u2',
    rules: DeviceRules(
      enabled: true,
      shop: 5,
      owner: 3,
      staff: 1,
      devices: [
        _pvDevice(
          '1',
          'staff2@example.com',
          'web',
          '',
          'pending',
          Duration(minutes: 4),
        ),
        _pvDevice(
          '2',
          'owner@example.com',
          'android',
          'SM-S918B',
          'approved',
          Duration(minutes: 12),
        ),
        _pvDevice(
          '3',
          'staff1@example.com',
          'windows',
          'DESKTOP-SHOP',
          'approved',
          Duration(hours: 3),
        ),
        _pvDevice(
          '4',
          'old.staff@example.com',
          'ios',
          '',
          'blocked',
          Duration(days: 9),
        ),
      ],
    ),
  ),
  ShopDevicesData(
    HubShop('sample_long', 'محل بأجهزة كثيرة', 'SA', '', ''),
    shopId: 'u3',
    rules: const DeviceRules(),
    plain: [
      for (var i = 0; i < 14; i++)
        {
          'device_id': 'b$i',
          'label': '',
          'platform': const ['web', 'ios', 'android', 'windows'][i % 4],
          'email': const [
            'owner@example.com',
            'staff1@example.com',
            'staff2@example.com',
          ][i % 3],
          'last_seen': _ago(Duration(days: 1 + i)),
          'blocked': false,
        },
    ],
  ),
  ShopDevicesData(
    _pvDar,
    shopId: 'u1',
    rules: const DeviceRules(),
    plain: [
      {
        'device_id': 'a1',
        'label': '',
        'platform': 'android',
        'email': 'owner@example.com',
        'last_seen': _ago(Duration(minutes: 12)),
        'blocked': false,
      },
      {
        'device_id': 'a2',
        'label': 'DESKTOP-SHOP',
        'platform': 'windows',
        'email': 'staff1@example.com',
        'last_seen': _ago(Duration(hours: 3)),
        'blocked': false,
      },
    ],
  ),
];

// ---------- «تقارير الأعطال» ----------
List<Map<String, dynamic>> previewCrashes() => [
  {
    'id': 'c1',
    'shop_id': 'dar_dahab',
    'kind': 'RangeError',
    'message':
        'RangeError (index): Invalid value: Not in inclusive range #..#: #',
    'stack': '#0 List.[] (dart:core-patch/growable_array.dart:264:36)\n#1 SalesView.build (package:gold_shop_app/features/sales/widgets/sales_view.dart:212:18)\n#2 StatelessElement.build (package:flutter/src/widgets/framework.dart:5799:49)',
    'platform': 'android',
    'app_version': '1.3.15',
    'count': 7,
    'first_at': _ago(Duration(hours: 3)),
    'last_at': _ago(Duration(minutes: 25)),
  },
  {
    'id': 'c2',
    'shop_id': 'dar_dahab',
    'kind': 'TimeoutException',
    'message': 'TimeoutException after #:#:#.######: Future not completed',
    'stack': '#0 LivePrices.refresh (package:gold_shop_app/data/prices/live_prices.dart:88:7)',
    'platform': 'windows',
    'app_version': '1.3.13',
    'count': 31,
    'first_at': _ago(Duration(days: 4)),
    'last_at': _ago(Duration(hours: 2)),
  },
  {
    'id': 'c3',
    'shop_id': 'test_shop',
    'kind': 'FormatException',
    'message': 'FormatException: Invalid number (at character #)',
    'stack': '#0 double.parse (dart:core-patch/double_patch.dart:112:28)\n#1 SaleForm._weight (package:gold_shop_app/features/sales/sale_form.dart:140:20)',
    'platform': 'web',
    'app_version': '1.3.15',
    'count': 1,
    'first_at': _ago(Duration(days: 2)),
    'last_at': _ago(Duration(days: 2)),
    'resolved_at': _ago(Duration(days: 1)),
  },
];

/// «الأدوات» of the preview shop (v145 admin_features shape).
final previewFeatures = <String, dynamic>{
  'plan': 'basic',
  'full': false,
  'features': [
    {
      'key': 'scrap',
      'title_ar': 'الكسر',
      'released': false,
      'full_plan': true,
      'state': 'auto',
      'open': false,
    },
    {
      'key': 'workshop',
      'title_ar': 'الورشة',
      'released': false,
      'full_plan': true,
      'state': 'on',
      'open': false,
    },
    {
      'key': 'custom_orders',
      'title_ar': 'طلبات التفصيل',
      'released': false,
      'full_plan': true,
      'state': 'auto',
      'open': false,
    },
    {
      'key': 'repairs',
      'title_ar': 'التصليح',
      'released': false,
      'full_plan': true,
      'state': 'auto',
      'open': false,
    },
    {
      'key': 'price_alerts',
      'title_ar': 'تنبيه حركة السعر',
      'released': false,
      'full_plan': true,
      'state': 'off',
      'open': false,
    },
    {
      'key': 'auto_prices',
      'title_ar': 'تحديث الأسعار التلقائي',
      'released': true,
      'full_plan': true,
      'state': 'auto',
      'open': false,
    },
    {
      'key': 'pma_prices',
      'title_ar': 'أسعار الليرة من الهيئة',
      'released': true,
      'full_plan': true,
      'state': 'auto',
      'open': false,
    },
    {
      'key': 'settings_tools',
      'title_ar': 'أدوات الإعدادات',
      'released': true,
      'full_plan': true,
      'state': 'on',
      'open': true,
    },
    {
      'key': 'display_pieces',
      'title_ar': 'المعروضات',
      'released': true,
      'full_plan': true,
      'state': 'auto',
      'open': false,
      'limit_keys': ['categories', 'pieces', 'designs'],
      'limits': {
        'version': 'basic',
        'values': {'categories': 5, 'pieces': 1000, 'designs': 1000},
      },
    },
    {
      'key': 'sale_drafts',
      'title_ar': 'المسودات',
      'released': true,
      'full_plan': true,
      'state': 'auto',
      'open': false,
    },
  ],
};

/// «عدد الموظفين» of the preview shop (admin_staff_limit; null = no limit).
const previewStaffLimit = 1;

/// «شو الجديد» of the preview shop (v147 admin_whats_new items).
final previewWhatsNew = <Map<String, dynamic>>[
  {
    'version': '1.3.19',
    'build': 33,
    'title_ar': 'أدوات جديدة: الكسر والورشة والتفصيل والتصليح وتنبيه السعر',
    'video_url': null,
    'show': false,
    'audience': 'admins',
    'state': 'on',
    'effective': true,
  },
  {
    'version': '1.3.18',
    'build': 32,
    'title_ar': 'شاشة البيع صارت أسرع',
    'video_url': null,
    'show': true,
    'audience': 'all',
    'state': 'auto',
    'effective': true,
  },
  {
    'version': '1.3.17',
    'build': 31,
    'title_ar': 'تقرير آخر الشهر',
    'video_url': null,
    'show': true,
    'audience': 'admins',
    'state': 'off',
    'effective': false,
  },
];

/// «شو الجديد» in الإعدادات: two working servers (one differs on 1.3.18)
/// and one that still needs the update.
List<WnServer> previewWhatsNewServers() => [
  WnServer([_pvDar], items: previewWhatsNew),
  WnServer(
    [_pvTest],
    items: [
      for (final w in previewWhatsNew)
        {...w, if (w['version'] == '1.3.18') 'show': false},
    ],
  ),
  WnServer([
    HubShop('nour', 'مجوهرات النور', 'SA', '', '', city: 'جدة'),
  ], missing: true),
];
// «ملف تسليم محل جديد» demo: Dar Dahab has every wire; a made-up new shop
// is half way.
final previewHandoffShops = [
  HubShop('gold_riyadh', 'المحل الأول', 'SA', '', ''),
  HubShop('dar_dahab', 'دار دهب', 'SY', '', ''),
];

MemoryHandoffStore previewHandoffStore() {
  final at = DateTime(2026, 12, 13, 10);
  var dd = HandoffFile('dar_dahab');
  for (final w in handoffWires) {
    dd = dd.toggle(w.id, at);
  }
  var demo = HandoffFile('gold_riyadh');
  for (final id in [
    'folder', 'server', 'server_version', 'dev_email', 'owner', 'plan',
    'features', 'site',
  ]) {
    demo = demo.toggle(id, at);
  }
  demo = demo
      .setNote('server_version', 'النسخة ١٧٢', at)
      .setNote('second_code', 'موبايل واحد من ٢', at);
  return MemoryHandoffStore({'dar_dahab': dd, 'gold_riyadh': demo});
}

/// Sample rows of a shop's «سجل النشاط» for the preview.
List<Map<String, dynamic>> previewActivity() => [
  {
    'id': '1',
    'email': 'owner@example.com',
    'action': 'add',
    'entity': 'sale_payments',
    'at': '2026-11-05T12:01:00',
    'details': {
      'new': {'amount': 500, 'currency': 'USD'},
    },
  },
  {
    'id': '2',
    'email': 'owner@example.com',
    'action': 'delete',
    'entity': 'sale_payments',
    'at': '2026-11-05T12:02:00',
    'details': {
      'old': {'amount': 500, 'currency': 'USD'},
    },
  },
  {
    'id': '3',
    'email': 'owner@example.com',
    'action': 'edit',
    'entity': 'shop_settings',
    'at': '2026-11-05T12:04:00',
    'details': {},
  },
];

/// Sample «بيانات المحل».
const previewShopData = <String, dynamic>{
  'created_at': '2026-12-09T17:33:23Z',
  'email': 'shop@example.com',
  'cr_number': '1010000000',
  'vat_number': '300000000000003',
  'hours': '10 ص – 11 م',
  'address': 'حي العليا، شارع العليا العام',
  'description': 'مجوهرات ذهب عيار 18 و21، تصاميم عرائس وهدايا',
  'map_url': 'https://maps.app.goo.gl/example',
};

/// «شبكة النداء» of the three servers (mesh_status rows): one asleep, one
/// not answering, the rest fine.
Map<String, List<Map<String, dynamic>>> previewMesh(DateTime now) {
  String ago(Duration d) => now.subtract(d).toUtc().toIso8601String();
  Map<String, dynamic> row(String peer, int? status, Duration? ok) => {
    'peer': peer,
    'status': status,
    'last_ok': ok == null ? null : ago(ok),
    'last_call': ago(const Duration(minutes: 40)),
    'paused': status == 540,
  };
  return {
    'hub': [
      row('dar-dahab', 200, const Duration(minutes: 40)),
      row('gold-saudi', 540, const Duration(days: 8)),
    ],
    'saudi_base': [
      row('dar-dahab', 0, const Duration(hours: 7)),
      row('hub', 200, const Duration(hours: 2)),
    ],
    'dar_dahab': [
      row('gold-saudi', 540, const Duration(days: 8)),
      row('hub', 200, const Duration(hours: 1)),
    ],
  };
}

/// «إشعارات الموبايل»: (shops, the linked ones, last sends).
(List<HubShop>, Set<String>, List<Map<String, dynamic>>) previewPush(
  List<HubShop> shops,
) => (
  shops,
  {for (final s in shops.skip(1)) s.id},
  [
    {
      'direction': 'to_shop',
      'shop_id': shops.firstOrNull?.id,
      'sent': 3,
      'failed': 19,
      'error': 'UNREGISTERED×17, SENDER_ID_MISMATCH×2',
    },
    {'direction': 'to_developer', 'shop_id': shops.lastOrNull?.id, 'sent': 2, 'failed': 0},
  ],
);
