/// A tap on a phone notification opens the right place (2026-12-30).
///
/// The shop servers' rings carry `open` (support / device_requests), the
/// shop and the conversation (shop v202, hub push function). Older rings say
/// only their title («رسالة دعم · دار دهب», «جهاز جديد · …»), which is enough
/// for the shop and the page. Android: Firebase's own «opened» events; web:
/// the service worker sends the tap to an open window, or opens the hub with
/// `?open=…` in its address.
library;

import 'package:flutter/foundation.dart';

class HubOpenTarget {
  const HubOpenTarget(this.open, {this.shop, this.shopName, this.shopUuid, this.member});

  /// `support` or `device_requests`.
  final String open;

  /// The hub's id of the shop, or its name when only the title knew it.
  final String? shop, shopName;

  /// The conversation (shop server ids); member null = the owner's.
  final String? shopUuid, member;

  bool get support => open == 'support';

  @override
  String toString() => 'HubOpenTarget($open, $shop, $shopName, $shopUuid, $member)';
}

/// The last tap; the home screen goes there and clears it.
final hubOpen = ValueNotifier<HubOpenTarget?>(null);

String? _s(Object? v) => v == null || '$v'.isEmpty || '$v' == 'null' ? null : '$v';

/// Reads a ring's data (FCM `data`, or the hub's address query) and, for an
/// older ring, its title. Null = nothing to open.
HubOpenTarget? hubOpenFrom(Map<String, dynamic> data, {String? title}) {
  final open =
      _s(data['open']) ??
      switch (_s(data['kind'])) {
        'support' => 'support',
        'device' => 'device_requests',
        _ => null,
      };
  if (open == 'support' || open == 'device_requests') {
    return HubOpenTarget(open!, shop: _s(data['shop']), shopUuid: _s(data['shop_uuid'] ?? data['s']), member: _s(data['member'] ?? data['m']));
  }
  // «رسالة دعم · دار دهب» / «جهاز جديد · دار دهب».
  final t = title?.trim() ?? '';
  final i = t.indexOf(' · ');
  final name = i < 0 ? null : t.substring(i + 3).trim();
  if (t.startsWith('رسالة دعم')) return HubOpenTarget('support', shopName: name);
  if (t.startsWith('جهاز جديد')) return HubOpenTarget('device_requests', shopName: name);
  return null;
}

/// Hands a tap to the screen.
void hubOpenTap(Map<String, dynamic> data, {String? title}) {
  final t = hubOpenFrom(data, title: title);
  if (t != null) hubOpen.value = t;
}
