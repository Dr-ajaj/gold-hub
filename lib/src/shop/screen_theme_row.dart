import 'package:material_ui/material_ui.dart';

import '../shell/ui.dart';
import '../shop_link.dart';
import 'screen_themes.dart';

/// «ثيم شاشة الأسعار» in a shop's page (section «الثيم»): one choice per theme
/// the shop lists in its shop.json `screen_themes` (generated into
/// [shopScreenThemes]), so a new shop with a screen shows up by itself.
/// Hidden for shops without a TV screen.
class ScreenThemeRow extends StatefulWidget {
  const ScreenThemeRow({
    super.key,
    required this.shopId,
    this.link,
    this.onDone,
  });

  /// Shop id as in shop.json (`dar_dahab`).
  final String shopId;

  /// Null in previews: the choice changes on screen only.
  final ShopLink? link;
  final ValueChanged<String>? onDone;

  @override
  State<ScreenThemeRow> createState() => _ScreenThemeRowState();
}

class _ScreenThemeRowState extends State<ScreenThemeRow> {
  String? _theme;
  bool _busy = false;
  String? _err;

  List<(String, String)> get _themes =>
      shopScreenThemes[widget.shopId] ?? const [];

  @override
  void initState() {
    super.initState();
    final l = widget.link;
    if (l == null || _themes.isEmpty) return;
    l.screenTheme().then(
      (t) {
        if (mounted) setState(() => _theme = t);
      },
      onError: (_) {
        if (mounted) setState(() => _err = 'تعذّرت قراءة الثيم (يحتاج v154)');
      },
    );
  }

  Future<void> _pick(String t) async {
    if (_busy || t == (_theme ?? _themes.first.$1)) return;
    final l = widget.link;
    setState(() => _busy = true);
    try {
      if (l != null) await l.setScreenTheme(t);
      if (!mounted) return;
      setState(() {
        _theme = t;
        _busy = false;
        _err = null;
      });
      widget.onDone?.call('اختير الثيم، وتتغير الشاشة خلال دقيقة');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      widget.onDone?.call(
        '$e'.contains('admin_screen_theme') ? 'الخادم يحتاج v154' : '$e',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ts = _themes;
    if (ts.isEmpty) return const SizedBox.shrink();
    return DRow(
      key: const ValueKey('screenThemeRow'),
      title: 'ثيم شاشة الأسعار',
      sub: _err ?? 'الشاشة التي في المحل',
      end: [
        SizedBox(
          width: 78.0 * ts.length,
          child: SegBar(
            keyPrefix: 'screenTheme',
            height: 26,
            enabled: !_busy,
            options: ts,
            selected: _theme ?? ts.first.$1,
            onTap: _pick,
          ),
        ),
      ],
    );
  }
}
