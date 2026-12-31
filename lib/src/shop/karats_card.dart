import 'package:material_ui/material_ui.dart';

import '../hub_prefs.dart';
import '../shell/ui.dart';
import '../shop_link.dart';
import '../shop_lists.dart' show ChoicePill;
import '../tool_screens_2.dart' show askForm;
import '../widgets.dart';

const standardKarats = [24, 22, 21, 18, 14];

/// «العيارات» of one shop (shop server v204): by the package, or chosen here.
class KaratRules {
  const KaratRules({
    required this.manual,
    required this.enabled,
    this.planCount,
    this.all = standardKarats,
  });
  factory KaratRules.fromJson(Map<String, dynamic> j) {
    List<int> l(Object? v) => [
      for (final x in v as List? ?? const [])
        if (x is num) x.toInt(),
    ];
    final on = l(j['enabled']);
    return KaratRules(
      manual: j['mode'] == 'manual',
      enabled: on.toSet(),
      planCount: (j['plan_count'] as num?)?.toInt(),
      all: ({...standardKarats, ...l(j['all']), ...on}.toList()
        ..sort((a, b) => b - a)),
    );
  }
  final bool manual;
  final Set<int> enabled;

  /// Karats the package gives; null = all of them.
  final int? planCount;
  final List<int> all;

  /// Pure: the list to save after [k] is switched; null = it is the last one.
  List<int>? toggled(int k) {
    final next = enabled.contains(k)
        ? ({...enabled}..remove(k))
        : {...enabled, k};
    return next.isEmpty ? null : (next.toList()..sort((a, b) => b - a));
  }
}

class KaratsCard extends StatefulWidget {
  const KaratsCard({
    super.key,
    required this.link,
    required this.shopId,
    this.preview,
  });
  final ShopLink? link;
  final String shopId;

  /// Sample rules: changes stay on the screen.
  final KaratRules? preview;
  @override
  State<KaratsCard> createState() => _KaratsCardState();
}

class _KaratsCardState extends State<KaratsCard> {
  KaratRules? _r;
  bool _busy = false, _old = false, _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.link == null) {
      _r = widget.preview;
      return;
    }
    try {
      final j = await widget.link!.karats(widget.shopId);
      if (!mounted) return;
      setState(() {
        _old = j == null;
        _failed = false;
        _r = j == null ? null : KaratRules.fromJson(j);
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _say(String t) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
    }
  }

  /// [k] null = by the package.
  Future<void> _set(List<int>? k, String done) async {
    if (_busy || blockedByReadOnly(context, 'tools.package')) return;
    if (widget.link == null) {
      final was = _r!;
      setState(
        () => _r = KaratRules(
          manual: k != null,
          enabled:
              k?.toSet() ??
              const [21, 18, 24, 22, 14].take(was.planCount ?? 5).toSet(),
          planCount: was.planCount,
          all: {...standardKarats, ...?k}.toList()..sort((a, b) => b - a),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final j = await widget.link!.setKarats(widget.shopId, k);
      if (mounted) setState(() => _r = KaratRules.fromJson(j));
      _say(done);
    } catch (e) {
      _say(shopError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _tap(int k) async {
    final r = _r!;
    final next = r.toggled(k);
    if (next == null) return _say('يجب أن يبقى عيار واحد على الأقل');
    final on = !r.enabled.contains(k);
    if (!on && !standardKarats.contains(k)) {
      if (!await confirmDialog(
        context,
        'حذف العيار $k؟',
        'يختفي هذا العيار من القوائم في تطبيق المحل. ما سُجّل به سابقاً لا يتغيّر.',
      )) {
        return;
      }
    }
    await _set(next, on ? 'فُتح العيار $k' : 'أُغلق العيار $k');
  }

  Future<void> _add() async {
    final v = await askForm(context, 'عيار آخر', ['رقم العيار (من 1 إلى 24)']);
    if (v == null || !mounted) return;
    final k = int.tryParse(v[0]);
    if (k == null || k < 1 || k > 24) return _say('اكتب عياراً من 1 إلى 24');
    if (_r!.enabled.contains(k)) return _say('العيار $k موجود');
    await _set(_r!.toggled(k), 'أُضيف العيار $k');
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final edit = HubPrefs.can('tools.package') && !_busy;
    return Sec(
      key: const ValueKey('karatsCard'),
      title: 'العيارات',
      note: r == null ? null : '${r.enabled.length} مفتوحة',
      children: [
        if (_old)
          const DRow(
            title: 'تحتاج إلى تحديث خادم المحل',
            sub: 'بعد التحديث (v204) تختار عيارات هذا المحل من هنا',
          )
        else if (_failed)
          DRow(
            title: 'تعذّرت القراءة',
            end: [ActText('إعادة المحاولة', onTap: _load)],
          )
        else if (r == null)
          const DRow(title: 'جارٍ القراءة…')
        else
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegBar(
                  keyPrefix: 'karats',
                  enabled: edit,
                  options: const [
                    ('auto', 'تلقائي حسب الباقة'),
                    ('manual', 'يدوي'),
                  ],
                  selected: r.manual ? 'manual' : 'auto',
                  onTap: (m) => m == 'auto'
                      ? _set(null, 'أصبحت العيارات حسب الباقة')
                      : _set(
                          r.enabled.toList()..sort((a, b) => b - a),
                          'اختر عيارات هذا المحل',
                        ),
                ),
                const SizedBox(height: 10),
                Text(
                  r.manual
                      ? 'اضغط على العيار لفتحه أو إغلاقه في تطبيق هذا المحل.'
                      : r.planCount == null
                      ? 'الباقة تفتح جميع العيارات. اختر «يدوي» لتعديلها.'
                      : 'عدد العيارات في الباقة: ${r.planCount}. اختر «يدوي» لتعديلها.',
                  style: mutedStyle.copyWith(height: 1.5),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final k in r.all)
                      if (r.manual || r.enabled.contains(k))
                        ChoicePill(
                          standardKarats.contains(k) ? 'عيار $k' : 'عيار $k  ×',
                          key: ValueKey('karat_$k'),
                          selected: r.enabled.contains(k),
                          onTap: r.manual && edit ? () => _tap(k) : null,
                        ),
                    if (r.manual)
                      ChoicePill(
                        '+ عيار آخر',
                        key: const ValueKey('addKarat'),
                        selected: false,
                        muted: true,
                        onTap: edit ? _add : null,
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
