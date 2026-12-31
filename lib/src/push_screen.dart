import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'hub_prefs.dart';
import 'push.dart';
import 'push_setup.dart';
import 'shell/ui.dart';
import 'shop_link.dart';
import 'shop_lists.dart';
import 'theme.dart';
import 'tool_screens_2.dart';
import 'widgets.dart';

/// «إشعارات الموبايل» (2026-12-12): turn on notifications on this device,
/// send a test, see the last sends.
class PushScreen extends StatefulWidget {
  PushScreen({super.key, this.hub, this.preview});
  final SupabaseClient? hub;

  /// Sample (shops, linked ids, push_log rows).
  final (List<HubShop>, Set<String>, List<Map<String, dynamic>>)? preview;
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

  /// Shops the hub holds a key of (`push_shop_keys`); null = not read.
  Set<String>? _linked;

  /// «ربط الكل» while it runs: (done, all).
  (int, int)? _all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final hub = widget.hub;
    if (hub == null) {
      setState(() {
        _devices = 1;
        if (widget.preview case final p?) {
          _shops = p.$1;
          _linked = p.$2;
          _log = p.$3;
        }
      });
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
      if (!HubPrefs.admin) return;
      await _readLinked();
      // Linking is automatic: what is connected and not linked yet links now.
      var fresh = false;
      for (final s in _shops) {
        if (!mounted) return;
        if (_linked?.contains(s.id) ?? true) continue;
        final l = ShopLink(s, hub);
        if (await l.restore()) {
          fresh = await autoConnectPush(hub, l) != null || fresh;
        }
      }
      if (fresh) await _readLinked();
    } catch (_) {}
  }

  Future<void> _readLinked() async {
    final keys = await widget.hub!.from('push_shop_keys').select('shop_id');
    if (mounted) {
      setState(() => _linked = {for (final r in keys) '${r['shop_id']}'});
    }
  }

  /// «ربط الكل»: every shop, one after the other; one that cannot does not
  /// stop the rest.
  Future<void> _connectAll() async {
    if (blockedByReadOnly(context)) return;
    final hub = widget.hub;
    if (hub == null) {
      setState(() => _msg = 'هذه معاينة، لا يوجد خادم');
      return;
    }
    setState(() {
      _msg = null;
      _all = (0, _shops.length);
    });
    final bad = <PushSetupResult>[];
    var ok = 0;
    for (final (i, s) in _shops.indexed) {
      final r = await connectShopPush(hub, ShopLink(s, hub));
      r.ok ? ok++ : bad.add(r);
      if (!mounted) return;
      setState(() => _all = (i + 1, _shops.length));
    }
    try {
      await _readLinked();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _all = null;
      _msg = [
        'رُبطت إشعارات $ok من ${_shops.length}',
        for (final r in bad) r.message,
      ].join('\n');
    });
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
        if (r.ok) _linked = {...?_linked, s.id};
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
    return await HubPush.enable(hub) ?? 'فُعّلت الإشعارات على هذا الجهاز ✓';
  }

  Future<String?> _test() async {
    final hub = widget.hub;
    if (hub == null) return null;
    try {
      final (sent, failed) = await HubPush.send(
        hub,
        title: 'تجربة من قاعدة البيانات',
        text: 'إذا وصلك هذا الإشعار فكل شيء سليم ✓',
      );
      return 'أُرسل إلى $sent جهاز${failed > 0 ? '، وما وصل لـ $failed' : ''}';
    } catch (e) {
      return '$e'.contains('not configured')
          ? 'مفتاح Firebase لم يوضع على الخادم بعد'
          : 'تعذّر الإرسال';
    }
  }

  String _dir(Object? d) => switch (d) {
    'to_developer' => 'رسالة دعم ← إليك',
    'to_shop' => 'ردّك ← المحل',
    'broadcast' => 'رسالة للمحلات',
    'test' => 'تجربة',
    'crash_push' => 'تنبيه من القاعدة',
    'trial' => 'طلب تجربة',
    _ => 'خطأ',
  };

  @override
  Widget build(BuildContext context) => ToolFrame2('إشعارات الموبايل', [
    Padding(
      padding: EdgeInsets.only(bottom: 14),
      child: muted(
        'عندما يرسل صاحب محل «راسل الدعم» يصلك إشعار، وعندما ترد يصله إشعار. '
        'يعمل على تطبيق الأندرويد ونسخة الويب (الآيفون بعد إضافتها إلى الشاشة الرئيسية). ويندوز غير مدعوم.',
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
            child: Text('فعّل الإشعارات على هذا الجهاز'),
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
      if (HubPrefs.admin) ...[
        muted(
          'تُربط إشعارات كل محل تلقائياً عند اتصاله بالقاعدة. إذا لم تصل إشعارات محل، فأعد ربطه.',
        ),
        SizedBox(height: 10),
        FilledButton(
          key: ValueKey('linkAll'),
          onPressed: _busy || _linkBusy != null || _all != null
              ? null
              : _connectAll,
          child: Text(
            _all == null ? 'ربط الكل' : 'جارٍ الربط ${_all!.$1} من ${_all!.$2}…',
          ),
        ),
        SizedBox(height: 14),
      ],
      ShopGroups(
        shops: _shops,
        head: _linked == null
            ? null
            : muted(
                'مربوطة: ${_shops.where((s) => _linked!.contains(s.id)).length} من ${_shops.length}',
              ),
        builder: (s) {
          final on = _linked?.contains(s.id);
          return DRow(
            dot: on == null
                ? null
                : on
                ? HubColors.sage
                : HubColors.warn,
            title: s.name,
            sub: on == null
                ? null
                : on
                ? 'مربوطة'
                : 'غير مربوطة بعد',
            end: [
              OutlinePill(
                _linkBusy == s.id
                    ? '…'
                    : on == true
                    ? 'إعادة الربط'
                    : 'ربط الإشعارات',
                small: true,
                onPressed: _busy || _linkBusy != null || _all != null
                    ? null
                    : () => _connectShop(s),
              ),
            ],
          );
        },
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            [
                              _dir(r['direction']),
                              ?_shops
                                  .where((s) => s.id == r['shop_id'])
                                  .map((s) => s.name)
                                  .firstOrNull,
                            ].join(' · '),
                          ),
                        ),
                        Text(
                          r['direction'] == 'error'
                              ? 'تعذّر'
                              : 'وصل ${r['sent'] ?? 0}${(r['failed'] ?? 0) > 0 ? ' · فشل ${r['failed']}' : ''}',
                          style: TextStyle(
                            color: HubColors.label,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    // Why some did not arrive (push function 2026-12-31).
                    if (r['direction'] != 'error' &&
                        '${r['error'] ?? ''}'.isNotEmpty)
                      Text(
                        'سبب الفشل: ${pushReasonsAr('${r['error']}')}',
                        style: mutedStyle.copyWith(height: 1.5),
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
