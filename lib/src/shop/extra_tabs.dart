import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../preview_data.dart';
import '../shop_link.dart';
import '../theme.dart';
import '../tool_screens_3.dart' show shopSettingsBackup;
import '../widgets.dart';
import 'shop_ui.dart';

/// The same maintenance text the «وضع الصيانة» tool starts with.
const maintenanceDefault =
    'التطبيق بالصيانة هلق، رح يرجع بعد شوي. شكراً لصبركم.';

void _snack(BuildContext context, String t) => ScaffoldMessenger.of(context)
    .showSnackBar(SnackBar(backgroundColor: HubColors.line, content: Text(t)));

Future<void> _audit(
  SupabaseClient hub,
  String action,
  String shopId, [
  Map<String, dynamic> detail = const {},
]) async {
  try {
    await hub.from('audit_log').insert({
      'action': action,
      'shop_id': shopId,
      'detail': detail,
    });
  } catch (_) {}
}

// ================================================================ dev

/// «الصيانة والنسخة»: maintenance mode and pilot for this shop (same logic as
/// the hub-wide «وضع الصيانة» and «تجربة ميزة على محل» tools), the lowest
/// allowed build and the builds on the shop's devices.
class ShopDevTab extends StatefulWidget {
  const ShopDevTab({
    super.key,
    required this.shop,
    required this.hub,
    required this.link,
    required this.shopId,
    required this.minBuild,
    required this.latestBuild,
    required this.presence,
    required this.ownerMessage,
    required this.onChanged,
  });
  final HubShop shop;
  final SupabaseClient? hub;
  final ShopLink? link;
  final String shopId;
  final int? minBuild;
  final int latestBuild;
  final List<Map<String, dynamic>> presence;
  final String ownerMessage;
  final Future<void> Function() onChanged;

  @override
  State<ShopDevTab> createState() => _ShopDevTabState();
}

class _ShopDevTabState extends State<ShopDevTab> {
  late bool _maintenance = widget.shop.maintenance;
  late bool _pilot = widget.shop.pilot;
  late final _msg = TextEditingController(
    text: widget.shop.maintenance && widget.ownerMessage.isNotEmpty
        ? widget.ownerMessage
        : maintenanceDefault,
  );
  late final _min = TextEditingController(
    text: widget.minBuild == null ? '' : '${widget.minBuild}',
  );
  bool _working = false;

  bool get _preview => widget.hub == null || widget.link == null;

  @override
  void didUpdateWidget(covariant ShopDevTab old) {
    super.didUpdateWidget(old);
    if (old.minBuild != widget.minBuild) {
      _min.text = widget.minBuild == null ? '' : '${widget.minBuild}';
    }
  }

  @override
  void dispose() {
    _msg.dispose();
    _min.dispose();
    super.dispose();
  }

  bool _refuse() {
    if (_preview) {
      _snack(context, 'هي معاينة، ما في سيرفر');
      return true;
    }
    return blockedByReadOnly(context);
  }

  Future<void> _guarded(Future<void> Function() f) async {
    setState(() => _working = true);
    try {
      await f();
    } catch (e) {
      if (mounted) _snack(context, shopError(e));
    }
    if (mounted) setState(() => _working = false);
  }

  /// On: message to the owner + pause. Off: unpause + clear the message.
  Future<void> _setMaintenance(bool v) async {
    if (_refuse()) return;
    final s = widget.shop;
    if (!await confirmDialog(
      context,
      v ? 'صيانة لـ ${s.name}؟' : 'إنهاء الصيانة لـ ${s.name}؟',
      v
          ? 'المحل بيتوقف مؤقتاً وبتطلعله رسالة الصيانة.'
          : 'المحل بيرجع يشتغل وبتنشال الرسالة.',
    )) {
      return;
    }
    await _guarded(() async {
      final l = widget.link!;
      await l.setOwnerMessage(widget.shopId, v ? _msg.text : '');
      await l.setPaused(widget.shopId, v);
      await widget.hub!.from('shops').update({'maintenance': v}).eq('id', s.id);
      await _audit(widget.hub!, 'set_maintenance', s.id, {'on': v});
      setState(() => _maintenance = v);
      await widget.onChanged();
      if (mounted) _snack(context, v ? 'صار المحل بالصيانة' : 'خلصت الصيانة');
    });
  }

  Future<void> _setPilot(bool v) async {
    if (_refuse()) return;
    final s = widget.shop;
    await _guarded(() async {
      await widget.hub!.from('shops').update({'pilot': v}).eq('id', s.id);
      await _audit(widget.hub!, 'set_pilot', s.id, {'pilot': v});
      setState(() => _pilot = v);
      if (mounted) _snack(context, v ? 'صار محل تجربة' : 'رجع محل عادي');
    });
  }

  Future<void> _saveMin() async {
    final n = int.tryParse(_min.text.trim());
    if (n == null || n < 0) {
      _snack(context, 'اكتب رقم نسخة (build) صحيح');
      return;
    }
    if (_refuse()) return;
    if (n > 0 &&
        !await confirmDialog(
          context,
          'الحد الأدنى $n',
          'أي جهاز بهالمحل نسختو أقدم من $n بيتسكّر لحد ما يحدّث.',
        )) {
      return;
    }
    await _guarded(() async {
      await widget.link!.setMinBuild(n);
      await widget.onChanged();
      if (mounted) _snack(context, 'انحفظ الحد الأدنى: $n');
    });
  }

  @override
  Widget build(BuildContext context) {
    final maint = Panel(
      key: ValueKey('maintenanceCard'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'وضع الصيانة',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    mutedText('بيوقّف المحل مؤقتاً مع رسالة الصيانة لصاحبه'),
                  ],
                ),
              ),
              Switch(
                value: _maintenance,
                activeTrackColor: HubColors.danger,
                onChanged: _working ? null : _setMaintenance,
              ),
            ],
          ),
          SizedBox(height: 12),
          TextField(
            controller: _msg,
            maxLines: 3,
            minLines: 2,
            decoration: ovalInput('رسالة الصيانة').copyWith(
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide(color: HubColors.outline, width: 1.4),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide(color: HubColors.outline, width: 1.4),
              ),
            ),
          ),
          SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'محل تجربة',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    mutedText('بتوصلو التغييرات أول، قبل باقي المحلات'),
                  ],
                ),
              ),
              Switch(
                value: _pilot,
                activeTrackColor: HubColors.sage,
                onChanged: _working ? null : _setPilot,
              ),
            ],
          ),
        ],
      ),
    );

    final groups = <String, List<int>>{};
    for (final p in widget.presence) {
      final b = (p['build'] as num?)?.toInt();
      final k = '${p['platform'] ?? '—'}';
      groups.putIfAbsent(k, () => []);
      if (b != null) groups[k]!.add(b);
    }
    final minB = widget.minBuild ?? 0;
    final version = Panel(
      key: ValueKey('versionCard'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cardTitle('الحد الأدنى للنسخة'),
          mutedText(
            widget.minBuild == null
                ? 'سيرفر هالمحل ما عم يرجّع الحد الأدنى.'
                : 'أي جهاز أقدم بينطلب منه يحدّث قبل ما يكمّل. صفر = بلا حد.'
                      '${widget.latestBuild > 0 ? ' آخر نسخة منشورة: ${widget.latestBuild}' : ''}',
          ),
          SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _min,
                  enabled: widget.minBuild != null,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  decoration: ovalInput('رقم النسخة (build)'),
                ),
              ),
              SizedBox(width: 10),
              ShopFillPill(
                'احفظ',
                onPressed: _working || widget.minBuild == null
                    ? null
                    : _saveMin,
              ),
            ],
          ),
          SizedBox(height: 18),
          cardTitle('النسخ على أجهزة المحل'),
          if (groups.isEmpty) mutedText('ما في أجهزة مسجّلة'),
          for (final e in groups.entries)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_platformAr(e.key)} · ${_devices(e.value.length)}',
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final b in (e.value.toSet().toList()..sort()))
                        PillTag(
                          '$b',
                          filled: minB > 0 && b < minB,
                          color: minB > 0 && b < minB ? HubColors.danger : null,
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, c) => ListView(
        padding: EdgeInsets.all(20),
        children: [
          if (_working) ...[
            LinearProgressIndicator(minHeight: 2),
            SizedBox(height: 10),
          ],
          if (c.maxWidth >= 760)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: maint),
                SizedBox(width: 14),
                Expanded(child: version),
              ],
            )
          else ...[
            maint,
            SizedBox(height: 14),
            version,
          ],
        ],
      ),
    );
  }
}

String _platformAr(String p) => switch (p.toLowerCase()) {
  'android' => 'أندرويد',
  'ios' => 'آيفون',
  'windows' => 'ويندوز',
  'macos' => 'ماك',
  'linux' => 'لينكس',
  'web' => 'متصفح',
  _ => p,
};

String _devices(int n) => switch (n) {
  1 => 'جهاز واحد',
  2 => 'جهازين',
  _ => '$n أجهزة',
};

// ================================================================ backups

/// «النسخ الاحتياطي» of this shop: the hub's `shop_backups` rows for it
/// (license, members, app config), a backup now, and copy as JSON.
class ShopBackupsTab extends StatefulWidget {
  const ShopBackupsTab({
    super.key,
    required this.shop,
    required this.hub,
    required this.link,
  });
  final HubShop shop;
  final SupabaseClient? hub;
  final ShopLink? link;
  @override
  State<ShopBackupsTab> createState() => _ShopBackupsTabState();
}

class _ShopBackupsTabState extends State<ShopBackupsTab> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  bool _taking = false;

  bool get _preview => widget.hub == null || widget.link == null;

  Future<List<Map<String, dynamic>>> _load() async {
    if (widget.hub == null) {
      return [
        for (final b in previewBackups)
          if (b['shop_id'] == widget.shop.id) b,
      ];
    }
    return List<Map<String, dynamic>>.from(
      await widget.hub!
          .from('shop_backups')
          .select('id, shop_id, taken_at')
          .eq('shop_id', widget.shop.id)
          .order('taken_at', ascending: false)
          .limit(30),
    );
  }

  Future<void> _take() async {
    if (_preview) return _snack(context, 'هي معاينة، ما في سيرفر');
    if (blockedByReadOnly(context)) return;
    setState(() => _taking = true);
    try {
      final data = await shopSettingsBackup(widget.link!);
      if (data == null) {
        if (mounted) _snack(context, 'المحل مو متصل، ما انعملت نسخة');
      } else {
        await widget.hub!.from('shop_backups').insert({
          'shop_id': widget.shop.id,
          'data': data,
        });
        await _audit(widget.hub!, 'backup', widget.shop.id);
        if (mounted) _snack(context, 'انحفظت نسخة');
      }
    } catch (e) {
      if (mounted) _snack(context, shopError(e));
    }
    if (mounted) {
      setState(() {
        _taking = false;
        _f = _load();
      });
    }
  }

  Future<void> _copy(Map<String, dynamic> b) async {
    if (widget.hub == null) {
      return _snack(context, 'هي معاينة، ما في نسخة حقيقية');
    }
    try {
      final r = await widget.hub!
          .from('shop_backups')
          .select('data')
          .eq('id', b['id'])
          .single();
      await Clipboard.setData(
        ClipboardData(
          text: const JsonEncoder.withIndent('  ').convert(r['data']),
        ),
      );
      if (mounted) _snack(context, 'انتسخت النسخة (JSON)');
    } catch (e) {
      if (mounted) _snack(context, 'ما زبط النسخ: $e');
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: EdgeInsets.all(20),
    children: [
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            cardTitle(
              'نسخ إعدادات ${widget.shop.name}',
              trailing: ShopFillPill(
                _taking ? 'عم ياخد…' : 'خدلي نسخة هلق',
                onPressed: _taking ? null : _take,
              ),
            ),
            mutedText(
              'الترخيص والأعضاء وحد النسخة. بتنعمل لحالها مرة باليوم لما تفتح القاعدة. '
              'الترجيع لسا ما إلو زر: انسخ النسخة (JSON) ورجّع منها يدوي.',
            ),
            SizedBox(height: 12),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _f,
              builder: (context, snap) {
                if (snap.hasError) {
                  return mutedText('ما قدرت جيب النسخ من القاعدة');
                }
                if (!snap.hasData) {
                  return Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snap.data!.isEmpty) return mutedText('لسا ما في نسخ');
                return Column(
                  children: [
                    for (final b in snap.data!)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Icon(Icons.backup_outlined, color: HubColors.line),
                            SizedBox(width: 10),
                            Expanded(child: Text(fmtDate(b['taken_at']))),
                            OutlinePill('انسخ', onPressed: () => _copy(b)),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ],
  );
}

// ================================================================ notes

/// «ملاحظات الدعم»: the hub's `shop_notes` for this shop (same table as the
/// «ملاحظات وتواصل» tool), newest first, and a new note.
class ShopNotesTab extends StatefulWidget {
  const ShopNotesTab({super.key, required this.shop, required this.hub});
  final HubShop shop;
  final SupabaseClient? hub;
  @override
  State<ShopNotesTab> createState() => _ShopNotesTabState();
}

class _ShopNotesTabState extends State<ShopNotesTab> {
  final _c = TextEditingController();
  late Future<List<Map<String, dynamic>>> _f = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    if (widget.hub == null) return previewNotes;
    return List<Map<String, dynamic>>.from(
      await widget.hub!
          .from('shop_notes')
          .select()
          .eq('shop_id', widget.shop.id)
          .order('created_at', ascending: false),
    );
  }

  Future<void> _add() async {
    if (widget.hub == null) return _snack(context, 'هي معاينة، ما في سيرفر');
    if (blockedByReadOnly(context)) return;
    final t = _c.text.trim();
    if (t.isEmpty) return;
    try {
      await widget.hub!.from('shop_notes').insert({
        'shop_id': widget.shop.id,
        'body': t,
      });
      _c.clear();
      if (mounted) _snack(context, 'انضافت الملاحظة');
    } catch (e) {
      if (mounted) _snack(context, 'ما انحفظت: $e');
    }
    if (mounted) setState(() => _f = _load());
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: EdgeInsets.all(20),
    children: [
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            cardTitle('ملاحظات الدعم'),
            mutedText('بتشوفها إنت بس، ما بتوصل للمحل'),
            SizedBox(height: 8),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _f,
              builder: (context, snap) {
                if (snap.hasError) {
                  return mutedText('ما قدرت جيب الملاحظات من القاعدة');
                }
                if (!snap.hasData) {
                  return Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snap.data!.isEmpty) return mutedText('لسا ما في ملاحظات');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final n in snap.data!)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${n['body']}',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            mutedText(fmtDate(n['created_at'])),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
            SizedBox(height: 12),
            TextField(
              controller: _c,
              minLines: 2,
              maxLines: 4,
              decoration: ovalInput('ضيف ملاحظة').copyWith(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide(color: HubColors.outline, width: 1.4),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide(color: HubColors.outline, width: 1.4),
                ),
              ),
            ),
            SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ShopFillPill('ضيف', onPressed: _add),
            ),
          ],
        ),
      ),
    ],
  );
}
