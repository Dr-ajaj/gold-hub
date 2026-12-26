import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'shell/ui.dart';
import 'shop_link.dart';
import 'widgets.dart';

/// A published web build (`version.json`).
typedef WebBuild = ({String version, int build});

/// The build in [folder] of the site; null when there is none.
Future<WebBuild?> readWebBuild(String folder) async {
  final res = await http.get(
    Uri.parse(
      '${folder}version.json?t=${DateTime.now().millisecondsSinceEpoch}',
    ),
  );
  if (res.statusCode != 200) return null;
  final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map;
  final build = int.tryParse('${j['build_number'] ?? ''}');
  return build == null ? null : (version: '${j['version']}', build: build);
}

/// Where `tool/publish_web.py` keeps the build before the published one.
String previousFolder(String appUrl) =>
    appUrl.replaceFirst(RegExp(r'/app/$'), '/app-prev/');

/// «نسخة الويب»: sends one shop's web app back to the build before the last
/// publish, and forward again. Android and Windows cannot go back this way.
class WebRollbackPanel extends StatefulWidget {
  const WebRollbackPanel({
    super.key,
    required this.appUrl,
    required this.link,
    required this.minBuild,
    required this.onChanged,
    this.read = readWebBuild,
    this.preview,
  });

  final String appUrl;

  /// The shop's server; null in previews and tests.
  final ShopLink? link;

  /// The server's lowest allowed build (null = unknown).
  final int? minBuild;
  final VoidCallback onChanged;
  final Future<WebBuild?> Function(String folder) read;

  /// Sample state instead of reading the site and the server.
  final ({WebBuild current, WebBuild? previous, int? skip})? preview;

  @override
  State<WebRollbackPanel> createState() => _WebRollbackPanelState();
}

class _WebRollbackPanelState extends State<WebRollbackPanel> {
  WebBuild? _current, _previous;
  int? _skip;
  bool _loading = true, _failed = false, _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(WebRollbackPanel old) {
    super.didUpdateWidget(old);
    if (old.link != widget.link || old.appUrl != widget.appUrl) _load();
  }

  Future<void> _load() async {
    final sample = widget.preview;
    if (sample != null) {
      _current = sample.current;
      _previous = sample.previous;
      _skip = sample.skip;
      _loading = false;
      return;
    }
    try {
      final current = await widget.read(widget.appUrl);
      final previous = await widget.read(previousFolder(widget.appUrl));
      final skip = await widget.link?.webSkip();
      if (!mounted) return;
      setState(() {
        _current = current;
        _previous = previous;
        _skip = skip;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _set(bool back) async {
    final cur = _current!, prev = _previous!;
    final name = back ? prev.version : cur.version;
    final lowers = back && (widget.minBuild ?? 0) > prev.build;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          back ? 'الرجوع إلى النسخة $name؟' : 'العودة إلى النسخة $name؟',
          style: const TextStyle(fontSize: 16),
        ),
        content: Text(
          [
            back
                ? 'تعود أجهزة المحل على الويب إلى النسخة السابقة عند فتح التطبيق.'
                : 'تعود أجهزة المحل على الويب إلى النسخة المنشورة عند فتح التطبيق.',
            'البيانات تبقى كما هي.',
            if (lowers) 'وسيصبح التحديث «صغيرًا» حتى لا تُقفل النسخة السابقة.',
          ].join('\n'),
          style: const TextStyle(height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FillPill(
            back ? 'رجوع' : 'عودة',
            small: true,
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final link = widget.link;
    if (link == null) {
      setState(() => _skip = back ? cur.build : 0);
      return;
    }
    setState(() => _busy = true);
    try {
      // The server refuses saving from builds below its lowest allowed one.
      if (lowers) await link.setMinBuild(prev.build);
      await link.setWebSkip(back ? cur.build : 0);
      if (!mounted) return;
      setState(() => _skip = back ? cur.build : 0);
      widget.onChanged();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذّر: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cur = _current, prev = _previous;
    final back = cur != null && _skip == cur.build;
    final style = mutedStyle.copyWith(height: 1.5);
    final String? note = _loading
        ? 'جارٍ القراءة…'
        : _failed
        ? 'تعذّرت قراءة النسخ المنشورة.'
        : cur == null || prev == null
        ? 'لا توجد نسخة سابقة محفوظة بعد. تُحفظ تلقائيًا مع النشر القادم.'
        : _skip == null
        ? 'يلزم تحديث خادم المحل أولًا.'
        : null;
    return Sec(
      title: 'نسخة الويب',
      note: cur == null ? null : 'المنشورة ${cur.version}',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(13, 10, 13, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (note != null)
                Text(note, style: style)
              else ...[
                Text(
                  back
                      ? 'أجهزة المحل على الويب تفتح الآن النسخة السابقة ${prev!.version}.'
                      : 'إذا سببت النسخة الأخيرة مشكلة، تعود أجهزة هذا المحل على الويب إلى النسخة السابقة ${prev!.version}.',
                  style: style,
                ),
                const SizedBox(height: 10),
                FillPill(
                  back
                      ? 'العودة إلى النسخة ${cur.version}'
                      : 'الرجوع إلى النسخة ${prev.version}',
                  onPressed: _busy ? null : () => _set(!back),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                'أندرويد وويندوز لا يرجعان بزر: يلزمهما إصدار جديد بالشيفرة السابقة.',
                style: style,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
