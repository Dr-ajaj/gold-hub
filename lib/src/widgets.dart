import 'package:material_ui/material_ui.dart';

import 'hub_prefs.dart';
import 'security.dart';
import 'theme.dart';

/// Flat rounded card of the new panel (radius 20, no border, no shadow).
class Panel extends StatelessWidget {
  Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
  });
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: HubColors.card,
      borderRadius: BorderRadius.circular(20),
    ),
    child: child,
  );
}

/// Soft tinted tag (the preview's `.tag`): the colour picks the tint.
/// danger = red tag, sage = green, warn = amber, sand/line = sand,
/// anything else = plain. [filled] is kept for old callers: same look.
class PillTag extends StatelessWidget {
  PillTag(
    this.text, {
    super.key,
    Color? color,
    this.filled = false,
    this.dot = false,
  }) : color = color ?? HubColors.outline;
  final String text;
  final Color color;
  final bool filled;

  /// Small round dot before the text (status tags).
  final bool dot;

  (Color, Color) get _tint {
    if (color == HubColors.danger) return (HubColors.tagB, HubColors.danger);
    if (color == HubColors.sage) return (HubColors.tagOk, HubColors.tagOkText);
    if (color == HubColors.warn) return (HubColors.tagW, HubColors.warn);
    if (color == HubColors.sand || color == HubColors.line) {
      return (HubColors.tagS, HubColors.sand);
    }
    return (HubColors.card2, HubColors.label);
  }

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _tint;
    return Container(
      height: 26,
      padding: EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            if (text.isNotEmpty) SizedBox(width: 6),
          ],
          if (text.isNotEmpty)
            Text(text, style: TextStyle(fontSize: 13, color: fg, height: 1.2)),
        ],
      ),
    );
  }
}

/// Outlined oval button (the preview's `.pill`, height 44).
class OutlinePill extends StatelessWidget {
  OutlinePill(
    this.text, {
    super.key,
    required this.onPressed,
    this.danger = false,
    this.small = false,
  });
  final String text;
  final VoidCallback? onPressed;
  final bool danger;

  /// The preview's `.pill.sm` (height 36).
  final bool small;
  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor: danger ? HubColors.danger : HubColors.text,
      side: BorderSide(color: danger ? HubColors.danger : HubColors.outline),
      shape: StadiumBorder(),
      minimumSize: Size(0, small ? 36 : 44),
      padding: EdgeInsets.symmetric(horizontal: small ? 14 : 22),
      textStyle: TextStyle(
        fontFamily: 'IBM Plex Sans Arabic',
        fontSize: small ? 14 : 15,
      ),
    ),
    child: Text(text, style: TextStyle(fontWeight: FontWeight.w500)),
  );
}

/// Filled oval button sized to its text (the preview's `.pill.fill`).
class FillPill extends StatelessWidget {
  FillPill(this.text, {super.key, required this.onPressed, this.small = false});
  final String text;
  final VoidCallback? onPressed;
  final bool small;
  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      minimumSize: Size(0, small ? 36 : 44),
      padding: EdgeInsets.symmetric(horizontal: small ? 14 : 22),
      textStyle: TextStyle(
        fontFamily: 'IBM Plex Sans Arabic',
        fontSize: small ? 14 : 15,
        fontWeight: FontWeight.w700,
      ),
    ),
    child: Text(text),
  );
}

/// Row of pill tabs (the preview's `.tabs`: selected one is sand).
class PillTabs extends StatelessWidget {
  PillTabs({
    super.key,
    required this.labels,
    required this.index,
    required this.onTap,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onTap;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Padding(
            padding: EdgeInsetsDirectional.only(end: 6),
            child: Material(
              color: i == index ? HubColors.sand : HubColors.card,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => onTap(i),
                child: Container(
                  height: 42,
                  alignment: Alignment.center,
                  padding: EdgeInsets.symmetric(horizontal: 18),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 15,
                      color: i == index ? HubColors.onSand : HubColors.label,
                      fontWeight: i == index
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Marks a tool screen shown inside a section of the panel (not pushed as
/// its own page): the tool frames then leave out their own app bar.
class EmbeddedTool extends InheritedWidget {
  const EmbeddedTool({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EmbeddedTool>() != null;

  @override
  bool updateShouldNotify(EmbeddedTool oldWidget) => false;
}

String fmtDate(Object? v) {
  if (v == null) return '—';
  final d = DateTime.tryParse(v.toString())?.toLocal();
  if (d == null) return v.toString();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

/// Confirm a dangerous step. With «تأكيد بالبصمة» on, also asks for the
/// fingerprint or the PIN (when one is set).
Future<bool> confirmDialog(
  BuildContext context,
  String title,
  String body,
) async {
  final ok = await _confirm(context, title, body);
  if (!ok || !HubSecurity.secureConfirm || !context.mounted) return ok;
  final v = await HubSecurity.verify(context, 'أكّد: $title');
  if (!v && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: HubColors.danger,
        content: Text('ما تأكّد، ما انعمل شي'),
      ),
    );
  }
  return v;
}

Future<bool> _confirm(BuildContext context, String title, String body) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: HubColors.bg,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text('تأكيد'),
          ),
        ],
      ),
    ) ??
    false;

/// True (and tells the user) when read-only mode blocks a change.
bool blockedByReadOnly(BuildContext context) {
  if (!HubPrefs.readOnly) return false;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      backgroundColor: HubColors.line,
      content: Text(
        HubPrefs.admin
            ? 'وضع قراءة بس شغّال: طفّيه من «وضع قراءة بس» لتعدّل'
            : 'حساب دعم: قراءة بس',
      ),
    ),
  );
  return true;
}
