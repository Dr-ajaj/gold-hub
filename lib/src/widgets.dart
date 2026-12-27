import 'package:material_ui/material_ui.dart';

import 'hub_prefs.dart';
import 'security.dart';
import 'theme.dart';

/// Flat panel of the dense admin look: panel colour, thin edge, radius 14.
/// Inside a [FlatPanels] scope (an old tab shown inside a section of the
/// new shop page) it draws no box, only its padding.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
  });
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => FlatPanels.of(context)
      ? Padding(padding: padding, child: child)
      : Container(
          padding: padding,
          decoration: BoxDecoration(
            color: HubColors.card,
            border: Border.all(color: HubColors.edge),
            borderRadius: BorderRadius.circular(14),
          ),
          child: child,
        );
}

/// Makes every [Panel] under it draw flat (no box): used where an existing
/// tab is shown inside a section that already has its own box.
class FlatPanels extends InheritedWidget {
  const FlatPanels({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FlatPanels>() != null;

  @override
  bool updateShouldNotify(FlatPanels oldWidget) => false;
}

/// Small outlined status pill (the preview's `.st`): the colour picks the
/// tint. danger = red, sage = green, warn = amber, sand/line = sand,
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
    return (HubColors.edge, HubColors.label);
  }

  @override
  Widget build(BuildContext context) {
    final (edge, fg) = _tint;
    if (text.isEmpty && dot) {
      return Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
      );
    }
    return Container(
      height: 22,
      padding: EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        border: Border.all(color: edge),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            SizedBox(width: 5),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              color: fg,
              height: 1.2,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
  }
}

/// Outlined oval button (the preview's `.btn`, height 38; small 34).
class OutlinePill extends StatelessWidget {
  const OutlinePill(
    this.text, {
    super.key,
    required this.onPressed,
    this.danger = false,
    this.small = false,
  });
  final String text;
  final VoidCallback? onPressed;
  final bool danger;

  /// The preview's compact `.btn` (height 34).
  final bool small;
  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor: danger ? HubColors.danger : HubColors.text,
      side: BorderSide(color: danger ? HubColors.tagB : HubColors.edge),
      shape: StadiumBorder(),
      minimumSize: Size(0, small ? 34 : 38),
      padding: EdgeInsets.symmetric(horizontal: small ? 14 : 16),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: TextStyle(
        fontFamily: 'IBM Plex Sans Arabic',
        fontSize: small ? 12.5 : 13.5,
      ),
    ),
    child: Text(text, style: TextStyle(fontWeight: FontWeight.w500)),
  );
}

/// Filled oval button sized to its text (the preview's `.btn.f`).
class FillPill extends StatelessWidget {
  const FillPill(
    this.text, {
    super.key,
    required this.onPressed,
    this.small = false,
  });
  final String text;
  final VoidCallback? onPressed;
  final bool small;
  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      minimumSize: Size(0, small ? 34 : 38),
      padding: EdgeInsets.symmetric(horizontal: small ? 14 : 16),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: TextStyle(
        fontFamily: 'IBM Plex Sans Arabic',
        fontSize: small ? 12.5 : 13.5,
        fontWeight: FontWeight.w600,
      ),
    ),
    child: Text(text),
  );
}

/// Row of compact tabs used by some tool screens: the selected one is a
/// raised segment with an accent edge (same look as the plan control).
class PillTabs extends StatelessWidget {
  const PillTabs({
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
              color: i == index ? HubColors.card2 : Colors.transparent,
              shape: StadiumBorder(
                side: BorderSide(
                  color: i == index ? HubColors.sand : HubColors.edge,
                ),
              ),
              child: InkWell(
                customBorder: StadiumBorder(),
                onTap: () => onTap(i),
                child: Container(
                  height: 34,
                  alignment: Alignment.center,
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 12.5,
                      color: i == index ? HubColors.text : HubColors.label,
                      fontWeight: FontWeight.w500,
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
        content: Text('لم يتم التأكيد، ولم يُنفَّذ شيء'),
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
/// Also when an employee does not have the step's button [key]; a step with
/// no key is the admin's alone.
bool blockedByReadOnly(BuildContext context, [String? key]) {
  if (!HubPrefs.admin && (key == null || !HubPrefs.can(key))) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: HubColors.line,
        content: Text('هذه الخطوة ليست ضمن صلاحياتك'),
      ),
    );
    return true;
  }
  if (!HubPrefs.readOnly) return false;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      backgroundColor: HubColors.line,
      content: Text(
        HubPrefs.admin
            ? 'وضع القراءة فقط مفعّل: أوقفه من «وضع القراءة فقط» لتتمكن من التعديل'
            : 'القاعدة في وضع القراءة فقط الآن',
      ),
    ),
  );
  return true;
}
