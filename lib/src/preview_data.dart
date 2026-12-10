// Sample data for screenshots only (--dart-define=PREVIEW=...). Not real customers.
import 'alerts.dart';

final previewLicense = <String, dynamic>{
  'shop_id': 'dar_dahab',
  'type': 'until',
  'until': '2027-06-30',
  'active': true,
  'paused': false,
  'members_used': 3,
  'note': 'اشتراك سنوي',
  'owner_message': '',
  'lock_grace_until': null,
  'active_theme': null,
};
final previewMembers = <Map<String, dynamic>>[
  {
    'id': '1',
    'email': 'owner@example.com',
    'role': 'owner',
    'active': true,
    'blocked_by_developer': false,
    'last_login_at': '2026-12-09T17:20:00Z',
  },
  {
    'id': '2',
    'email': 'staff1@example.com',
    'role': 'employee',
    'active': true,
    'blocked_by_developer': false,
    'last_login_at': '2026-12-08T09:10:00Z',
  },
  {
    'id': '3',
    'email': 'staff2@example.com',
    'role': 'employee',
    'active': true,
    'blocked_by_developer': true,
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
      'next_due': DateTime.now().add(const Duration(days: 5)).toIso8601String(),
      'amount': 50,
      'currency': 'USD',
    },
    {
      'shop_id': 'test_shop',
      'next_due': DateTime.now()
          .subtract(const Duration(days: 3))
          .toIso8601String(),
      'amount': 300,
      'currency': 'SAR',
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
    'body': 'اتصل صاحب المحل، بدو يضيف موظف تالت الشهر الجاي.',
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
    'body': 'تذكير: اشتراكك بيخلص قريباً، تواصل معنا للتجديد.',
  },
  {
    'id': 2,
    'title': 'صيانة',
    'body': 'في صيانة الليلة من 2 لـ 3، ممكن يتأخر الحفظ شوي.',
  },
];
