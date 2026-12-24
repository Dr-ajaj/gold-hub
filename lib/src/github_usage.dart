import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'theme.dart';
import 'tool_screens_2.dart';
import 'widgets.dart';

/// «دقايق البناء» (طلب د. محمد 2026-12-10): GitHub Actions minutes of the
/// Dr-ajaj account this month vs the free 2,000. The GitHub token is typed
/// in the app and kept on this device only (never on a server or in chat).

const githubOrg = 'Dr-ajaj';
const includedMinutes = 2000;

/// Free minutes count with a multiplier per runner (private repos).
int runnerMultiplier(String sku) {
  final s = sku.toLowerCase();
  if (s.contains('mac')) return 10;
  if (s.contains('windows')) return 2;
  return 1;
}

class ActionsUsage {
  const ActionsUsage(this.byOs, this.paid);

  /// Raw minutes per runner OS ("linux", "windows", "macos").
  final Map<String, double> byOs;

  /// Money GitHub will charge (USD), after the free part.
  final double paid;

  /// Minutes counted against the free 2,000 (with multipliers).
  double get counted =>
      byOs.entries.fold(0, (a, e) => a + e.value * runnerMultiplier(e.key));
  double get left =>
      (includedMinutes - counted).clamp(0, includedMinutes).toDouble();
  double get pct => counted / includedMinutes * 100;
}

/// Pure: reads the billing usage JSON (usage or usage/summary).
ActionsUsage parseActionsUsage(Map<String, dynamic> j) {
  final byOs = <String, double>{};
  var paid = 0.0;
  for (final raw in (j['usageItems'] as List? ?? const [])) {
    final it = (raw as Map).cast<String, dynamic>();
    if ('${it['product']}'.toLowerCase() != 'actions') continue;
    if (!'${it['unitType']}'.toLowerCase().startsWith('minute')) continue;
    final sku = '${it['sku']}'.toLowerCase();
    final os = sku.contains('mac')
        ? 'macos'
        : sku.contains('windows')
        ? 'windows'
        : 'linux';
    final q = (it['grossQuantity'] ?? it['quantity'] ?? 0) as num;
    byOs[os] = (byOs[os] ?? 0) + q.toDouble();
    paid += ((it['netAmount'] ?? 0) as num).toDouble();
  }
  return ActionsUsage(byOs, paid);
}

Future<ActionsUsage> fetchActionsUsage(String token, DateTime now) async {
  final h = {
    'Authorization': 'Bearer $token',
    'Accept': 'application/vnd.github+json',
  };
  final q = 'year=${now.year}&month=${now.month}';
  for (final path in [
    'organizations/$githubOrg/settings/billing/usage/summary?$q&product=actions',
    'organizations/$githubOrg/settings/billing/usage?$q',
  ]) {
    final r = await http
        .get(Uri.parse('https://api.github.com/$path'), headers: h)
        .timeout(const Duration(seconds: 20));
    if (r.statusCode == 200) {
      return parseActionsUsage(
        (jsonDecode(utf8.decode(r.bodyBytes)) as Map).cast(),
      );
    }
    if (r.statusCode == 401) throw 'الرمز خاطئ أو انتهت صلاحيته';
    if (r.statusCode == 403) {
      throw 'ليست للرمز صلاحية قراءة الفوترة (راجع الخطوات أدناه)';
    }
  }
  throw 'لم يُرجع GitHub بيانات الاستهلاك';
}

class GithubMinutesScreen extends StatefulWidget {
  const GithubMinutesScreen({super.key, this.preview});
  final ActionsUsage? preview;
  @override
  State<GithubMinutesScreen> createState() => _GithubMinutesState();
}

class _GithubMinutesState extends State<GithubMinutesScreen> {
  static const _k = 'github_billing_token';
  String? _token, _err;
  ActionsUsage? _u;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.preview != null) {
      _u = widget.preview;
      _token = 'preview';
      return;
    }
    SharedPreferences.getInstance().then((p) {
      setState(() => _token = p.getString(_k));
      if (_token != null) _load();
    });
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final u = await fetchActionsUsage(_token!, DateTime.now());
      if (mounted) setState(() => _u = u);
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _setToken() async {
    final v = await askForm(context, 'توكن GitHub', ['الصق الرمز هنا']);
    if (v == null || v[0].isEmpty) return;
    await (await SharedPreferences.getInstance()).setString(_k, v[0]);
    setState(() => _token = v[0]);
    _load();
  }

  Future<void> _forget() async {
    await (await SharedPreferences.getInstance()).remove(_k);
    setState(() {
      _token = null;
      _u = null;
      _err = null;
    });
  }

  Widget _steps() => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'طريقة الوصل (مرة واحدة)',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        SizedBox(height: 8),
        Text(
          '1. افتح GitHub ← صورتك ← Settings ← Developer settings ← Personal access tokens ← Fine-grained tokens ← Generate new token.\n'
          '2. Resource owner: اختر Dr-ajaj. المدة: سنة.\n'
          '3. Organization permissions ← Administration: Read-only. (لا يلزم أي صلاحية أخرى.)\n'
          '4. Generate، انسخ الرمز، ثم عُد إلى هنا واضغط «ضع الرمز».\n\n'
          'يُحفظ الرمز على هذا الجهاز فقط ولا يُرسل إلى الخادم. لا ترسله في المحادثة.',
          style: TextStyle(height: 1.7),
        ),
        SizedBox(height: 12),
        SizedBox(
          height: 48,
          child: OutlinePill(
            'افتح صفحة التوكنات',
            onPressed: () => launchUrl(
              Uri.parse(
                'https://github.com/settings/personal-access-tokens/new',
              ),
              mode: LaunchMode.externalApplication,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final u = _u;
    String n(double v) => v.toStringAsFixed(0);
    return ToolFrame2('دقايق البناء', [
      muted(
        'دقائق GitHub Actions لحساب Dr-ajaj هذا الشهر، من أصل 2000 مجانية. يُحتسب الماك ×10 والويندوز ×2. تتجدد أول كل شهر.',
      ),
      SizedBox(height: 14),
      if (u != null) ...[
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'باقي ${n(u.left)} دقيقة',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  PillTag(
                    '${u.pct.toStringAsFixed(0)}%',
                    color: u.pct >= 90
                        ? HubColors.danger
                        : u.pct >= 75
                        ? HubColors.line
                        : HubColors.sage,
                  ),
                ],
              ),
              SizedBox(height: 4),
              muted('مستعمل ${n(u.counted)} من $includedMinutes'),
              SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: (u.pct / 100).clamp(0, 1),
                  minHeight: 10,
                  color: u.pct >= 90 ? HubColors.danger : HubColors.line,
                  backgroundColor: HubColors.bg,
                ),
              ),
              SizedBox(height: 14),
              for (final (os, ar) in [
                ('linux', 'لينكس (أندرويد، ويب)'),
                ('windows', 'ويندوز ×2'),
                ('macos', 'ماك ×10'),
              ])
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(child: muted(ar)),
                      Text(
                        '${n(u.byOs[os] ?? 0)} د · محسوبة ${n((u.byOs[os] ?? 0) * runnerMultiplier(os))}',
                      ),
                    ],
                  ),
                ),
              if (u.paid > 0) ...[
                SizedBox(height: 8),
                Text(
                  'عليك دفع: \$${u.paid.toStringAsFixed(2)}',
                  style: TextStyle(
                    color: HubColors.danger,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: 14),
      ],
      if (_err != null) ...[
        Text(_err!, style: TextStyle(color: HubColors.danger)),
        SizedBox(height: 12),
      ],
      if (_busy) Center(child: CircularProgressIndicator()),
      if (_token == null || _err != null) ...[_steps(), SizedBox(height: 14)],
      Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: _busy ? null : (_token == null ? _setToken : _load),
                child: Text(_token == null ? 'ضع الرمز' : 'حدّث'),
              ),
            ),
          ),
          if (_token != null) ...[
            SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 52,
                child: OutlinePill('غيّر التوكن', onPressed: _forget),
              ),
            ),
          ],
        ],
      ),
    ]);
  }
}
