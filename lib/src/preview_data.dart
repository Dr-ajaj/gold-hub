// Sample data for screenshots only (--dart-define=PREVIEW=...). Not real customers.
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
