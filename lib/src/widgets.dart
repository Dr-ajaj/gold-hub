import 'package:material_ui/material_ui.dart';

import 'hub_prefs.dart';
import 'security.dart';
import 'theme.dart';

/// Soft rounded panel (same as the sign-in panel).
class Panel extends StatelessWidget {
  Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: HubColors.card,
      borderRadius: BorderRadius.circular(28),
    ),
    child: child,
  );
}

/// Thin outlined pill (tags, secondary buttons).
class PillTag extends StatelessWidget {
  PillTag(this.text, {super.key, Color? color, this.filled = false})
    : color = color ?? HubColors.outline;
  final String text;
  final Color color;
  final bool filled;
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    decoration: BoxDecoration(
      color: filled ? color : null,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: color, width: 1.3),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        color: filled ? HubColors.onSand : HubColors.text,
      ),
    ),
  );
}

class OutlinePill extends StatelessWidget {
  OutlinePill(
    this.text, {
    super.key,
    required this.onPressed,
    this.danger = false,
  });
  final String text;
  final VoidCallback? onPressed;
  final bool danger;
  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor: danger ? HubColors.danger : HubColors.line,
      side: BorderSide(
        color: danger ? HubColors.danger : HubColors.outline,
        width: 1.4,
      ),
      shape: StadiumBorder(),
      minimumSize: Size(0, 46),
      padding: EdgeInsets.symmetric(horizontal: 20),
    ),
    child: Text(text, style: TextStyle(fontWeight: FontWeight.w500)),
  );
}

/// Row of pill tabs (one filled = selected).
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
            padding: EdgeInsetsDirectional.only(end: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => onTap(i),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: i == index ? HubColors.line : null,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: i == index ? HubColors.line : HubColors.outline,
                    width: 1.4,
                  ),
                ),
                child: Text(
                  labels[i],
                  style: TextStyle(
                    color: i == index ? HubColors.onSand : HubColors.text,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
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
