import 'alerts.dart';
import 'hub_prefs.dart';

/// «تقييم صحة المحل» (0–100): 100 minus the weight of its alerts and of a
/// nearly full database. Null when the shop is not connected (unknown).
int? healthScore(ShopSnapshot s, DateTime now, {num? storagePct}) {
  if (!s.connected) return null;
  var score = 100;
  for (final a in alertsFor(s, now)) {
    score -= switch (a.level) {
      AlertLevel.danger => 35,
      AlertLevel.warning => 15,
      AlertLevel.info => 5,
    };
  }
  final pct = storagePct ?? 0;
  if (pct >= 90) {
    score -= 20;
  } else if (pct >= 80) {
    score -= 10;
  }
  return score.clamp(0, 100);
}

String healthWord(int? score) => score == null
    ? 'غير معروف'
    : score >= 85
    ? 'ممتاز'
    : score >= 65
    ? 'جيد'
    : score >= 40
    ? 'يحتاج إلى انتباه'
    : 'خطر';

DateTime? _d(Object? v) => DateTime.tryParse('${v ?? ''}');

/// «إحصائيات الاستعمال»: count of rows per day for the last [days] days
/// (oldest first), by the timestamp in [field].
List<int> perDay(
  List<Map<String, dynamic>> rows,
  DateTime now, {
  int days = 7,
  String field = 'at',
}) {
  final today = DateTime(now.year, now.month, now.day);
  final out = List<int>.filled(days, 0);
  for (final r in rows) {
    final t = _d(r[field])?.toLocal();
    if (t == null) continue;
    final i =
        days - 1 - today.difference(DateTime(t.year, t.month, t.day)).inDays;
    if (i >= 0 && i < days) out[i]++;
  }
  return out;
}

/// Distinct e-mails with a successful sign-in in the last [days] days.
int activeUsers(
  List<Map<String, dynamic>> authEvents,
  DateTime now, {
  int days = 7,
}) => {
  for (final e in authEvents)
    if (e['outcome'] == 'success' &&
        now.difference(_d(e['at']) ?? DateTime(2000)).inDays < days)
      '${e['email']}',
}.length;

/// «تعدد العملات»: total in USD. [usdPerUnit] maps currency → USD for 1 unit.
/// Returns (total, currencies with no rate).
(double, Set<String>) totalUsd(
  List<Map<String, dynamic>> payments,
  Map<String, double> usdPerUnit,
) {
  var total = 0.0;
  final missing = <String>{};
  for (final p in payments) {
    final cur = '${p['currency'] ?? 'USD'}'.toUpperCase();
    final amt = double.tryParse('${p['amount']}') ?? 0;
    final rate = cur == 'USD' ? 1.0 : usdPerUnit[cur];
    if (rate == null) {
      missing.add(cur);
    } else {
      total += amt * rate;
    }
  }
  return (total, missing);
}

/// «عقود المحلات»: days left until the contract end, or null.
int? contractDaysLeft(Map<String, dynamic> c, DateTime now) {
  final end = _d(c['ends_on']);
  if (end == null) return null;
  return end.difference(DateTime(now.year, now.month, now.day)).inDays;
}

/// Pure: contracts that end within their reminder window (or ended).
List<HubAlert> contractAlerts(
  List<Map<String, dynamic>> contracts,
  Map<String, String> shopNames,
  DateTime now,
) => [
  for (final c in contracts)
    // A monthly contract that fills itself ends on the payment date: the
    // payment alert already says it.
    if (c['auto'] != true)
      if (contractDaysLeft(c, now) case final d?)
        if (d <= ((c['remind_days'] as num?)?.toInt() ?? 30))
          HubAlert(
            shopNames[c['shop_id']] ?? '${c['shop_id']}',
            d < 0 ? AlertLevel.danger : AlertLevel.warning,
            d < 0 ? 'انتهى العقد' : 'العقد يقترب من الانتهاء',
            d < 0
                ? 'انتهى منذ ${-d} يوم، جدّده.'
                : 'باقي $d يوم، جهّز التجديد.',
            mark: '${c['ends_on']}'.split('T').first,
          ),
];

/// «تقرير أسبوعي» as plain text (copy / share), for the last 7 days.
String weeklyReport({
  required DateTime now,
  required List<HubAlert> alerts,
  required List<Map<String, dynamic>> payments,
  required Map<String, double> usdPerUnit,
  required List<Map<String, dynamic>> audit,
  required Map<String, int?> scores,
}) {
  final from = now.subtract(const Duration(days: 7));
  bool inWeek(Object? v) => (_d(v)?.isAfter(from) ?? false);
  final pays = [
    for (final p in payments)
      if (inWeek(p['paid_on'])) p,
  ];
  final (usd, missing) = totalUsd(pays, usdPerUnit);
  final b = StringBuffer()
    ..writeln('تقرير «قاعدة البيانات» الأسبوعي')
    ..writeln('${_day(from)} ← ${_day(now)}')
    ..writeln()
    ..writeln(
      'الدفعات: ${pays.length} · المجموع ${inDisplayCurrency(usd, usdPerUnit)}'
      '${missing.isEmpty ? '' : ' (بلا سعر صرف: ${missing.join('، ')})'}',
    )
    ..writeln('عملياتي باللوحة: ${audit.where((a) => inWeek(a['at'])).length}')
    ..writeln(
      'التنبيهات الآن: ${alerts.length}'
      ' (خطير ${alerts.where((a) => a.level == AlertLevel.danger).length})',
    )
    ..writeln()
    ..writeln('صحة المحلات:');
  scores.forEach(
    (k, v) => b.writeln('• $k: ${v ?? '—'}/100 (${healthWord(v)})'),
  );
  if (alerts.isNotEmpty) {
    b
      ..writeln()
      ..writeln('أهم التنبيهات:');
    for (final a in alerts.take(10)) {
      b.writeln('• ${a.shopName}: ${a.title} · ${a.detail}');
    }
  }
  return b.toString().trim();
}

String _day(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
