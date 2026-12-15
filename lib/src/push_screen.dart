import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'push.dart';
import 'push_setup.dart';
import 'shop_link.dart';
import 'theme.dart';
import 'tool_screens_2.dart';
import 'widgets.dart';

/// «إشعارات الموبايل» (2026-12-12): turn on notifications on this device,
/// send a test, see the last sends.
class PushScreen extends StatefulWidget {
  PushScreen({super.key, this.hub});
  final SupabaseClient? hub;
  @override
  State<PushScreen> createState() => _PushState();
}

class _PushState extends State<PushScreen> {
  int? _devices;
  List<Map<String, dynamic>> _log = const [];
  String? _msg;
  bool _busy = false;
  List<HubShop> _shops = const [];
  String? _linkBusy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final hub = widget.hub;
    if (hub == null) {
      setState(() => _devices = 1);
      return;
    }
    try {
      final n = await HubPush.myDevices(hub);
      final log = await hub
          .from('push_log')
          .select()
          .order('at', ascending: false)
          .limit(10);
      if (mounted) {
        setState(() {
          _devices = n;
          _log = List<Map<String, dynamic>>.from(log);
        });
      }
    } catch (_) {}
    try {
      final rows = await hub.from('shops').select().order('name');
      if (mounted) {
        setState(() => _shops = [for (final r in rows) HubShop.fromRow(r)]);
      }
    } catch (_) {}
  }

  /// «ربط الإشعارات» for one shop (also fixes an existing shop).
  Future<void> _connectShop(HubShop s) async {
    final hub = widget.hub;
    if (hub == null) return;
    setState(() {
      _linkBusy = s.id;
      _msg = null;
    });
    final r = await connectShopPush(hub, ShopLink(s, hub));
    if (mounted) {
      setState(() {
        _linkBusy = null;
        _msg = r.message;
      });
    }
  }

  Future<void> _run(Future<String?> Function() f) async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    final m = await f();
    if (mounted) {
      setState(() {
        _busy = false;
        _msg = m;
      });
    }
    await _load();
  }

  Future<String?> _enable() async {
    final hub = widget.hub;
    if (hub == null) return null;
    return await HubPush.enable(hub) ?? 'تفعّلت الإشعارات على هالجهاز ✓';
  }

  Future<String?> _test() async {
    final hub = widget.hub;
    if (hub == null) return null;
    try {
      final (sent, failed) = await HubPush.send(
        hub,
        title: 'تجربة من قاعدة البيانات',
        text: 'إذا وصلك هالإشعار، كلشي تمام ✓',
      );
      return 'انبعت لـ $sent جهاز${failed > 0 ? '، وما وصل لـ $failed' : ''}';
    } catch (e) {
      return '$e'.contains('not configured')
          ? 'لسا مفتاح Firebase مو محطوط بالسيرفر'
          : 'ما زبط الإرسال';
    }
  }

  String _dir(Object? d) => switch (d) {
    'to_developer' => 'رسالة دعم ← إلك',
    'to_shop' => 'ردّك ← المحل',
    'broadcast' => 'رسالة للمحلات',
    'test' => 'تجربة',
    _ => 'خطأ',
  };

  @override
  Widget build(BuildContext context) => ToolFrame2('إشعارات الموبايل', [
    Padding(
      padding: EdgeInsets.only(bottom: 14),
      child: muted(
        'لما صاحب محل يبعت «راسل الدعم» بيوصلك إشعار، ولما ترد بيوصلو إشعار. '
        'بيشتغل على تطبيق الأندرويد نفسه، ونسخة الويب (آيفون بعد ما تضيفها عالشاشة الرئيسية). ويندوز ما بيدعم.',
      ),
    ),
    Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _devices == null ? '…' : 'أجهزتك المفعّلة: $_devices',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          SizedBox(height: 14),
          FilledButton(
            onPressed: _busy ? null : () => _run(_enable),
            child: Text('فعّل الإشعارات على هالجهاز'),
          ),
          SizedBox(height: 10),
          OutlinePill(
            'ابعت إشعار تجربة',
            onPressed: _busy ? null : () => _run(_test),
          ),
          if (_msg != null) ...[
            SizedBox(height: 12),
            Text(_msg!, textAlign: TextAlign.center),
          ],
        ],
      ),
    ),
    if (_shops.isNotEmpty) ...[
      SizedBox(height: 16),
      Panel(
        padding: EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: muted(
                'إذا إشعارات محل ما عم توصل، اكبس «ربط الإشعارات» جنبو.',
              ),
            ),
            for (final s in _shops)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(child: Text(s.name)),
                    OutlinePill(
                      _linkBusy == s.id ? '…' : 'ربط الإشعارات',
                      small: true,
                      onPressed: _busy || _linkBusy != null
                          ? null
                          : () => _connectShop(s),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ],
    if (_log.isNotEmpty) ...[
      SizedBox(height: 16),
      Panel(
        padding: EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Column(
          children: [
            for (final r in _log)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(child: Text(_dir(r['direction']))),
                    Text(
                      r['error'] != null
                          ? 'ما زبط'
                          : 'وصل ${r['sent']}${(r['failed'] ?? 0) > 0 ? ' · فشل ${r['failed']}' : ''}',
                      style: TextStyle(color: HubColors.label, fontSize: 13),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ],
  ]);
}
