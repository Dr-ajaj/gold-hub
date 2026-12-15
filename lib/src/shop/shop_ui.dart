import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Small flat building blocks for the shop page tabs (pill buttons, oval
/// segmented control, card titles). No gradients; colours from HubColors.

/// Role keys of the shop app's `Role` enum with their hub labels.
const shopRoles = [
  ('owner', 'مالك'),
  ('manager', 'مدير'),
  ('sales', 'مبيعات'),
  ('viewer', 'مشاهد'),
];

String roleLabel(Object? r) => switch (r) {
  'owner' => 'مالك',
  'manager' => 'مدير',
  'sales' => 'مبيعات',
  'viewer' => 'مشاهد',
  'employee' || 'staff' => 'موظف',
  _ => '$r',
};

Widget cardTitle(String t, {Widget? trailing}) => Padding(
  padding: EdgeInsets.only(bottom: 10),
  child: Row(
    children: [
      Expanded(
        child: Text(
          t,
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
      ),
      ?trailing,
    ],
  ),
);

Widget mutedText(String t) =>
    Text(t, style: TextStyle(color: HubColors.label, fontSize: 12));

/// Filled oval button sized to its text (safe inside a Row).
class ShopFillPill extends StatelessWidget {
  const ShopFillPill(this.text, {super.key, required this.onPressed});
  final String text;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      minimumSize: Size(0, 36),
      padding: EdgeInsets.symmetric(horizontal: 16),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    ),
  );
}

/// Oval segmented control (wraps on narrow screens). Tapping the selected
/// option does nothing.
class HubSeg extends StatelessWidget {
  const HubSeg({
    super.key,
    required this.options,
    required this.selected,
    required this.onTap,
    this.enabled = true,
    this.keyPrefix = 'seg',
  });
  final List<(String, String)> options;
  final String selected;
  final ValueChanged<String> onTap;
  final bool enabled;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (v, label) in options)
        InkWell(
          key: ValueKey('${keyPrefix}_$v'),
          borderRadius: BorderRadius.circular(999),
          onTap: enabled && v != selected ? () => onTap(v) : null,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: v == selected ? HubColors.card2 : null,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: v == selected ? HubColors.sand : HubColors.edge,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: v == selected ? HubColors.text : HubColors.label,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
    ],
  );
}

/// Oval text field like the rest of the hub.
InputDecoration ovalInput(String hint) => InputDecoration(
  hintText: hint,
  isDense: true,
  filled: true,
  fillColor: HubColors.bg,
  contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: HubColors.edge),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: HubColors.edge),
  ),
);

/// A tab's body: its own scrolling list, or (inside a page that already
/// scrolls, [embedded]) a plain column.
Widget scrollOrColumn(
  bool embedded,
  List<Widget> children, {
  EdgeInsets padding = const EdgeInsets.all(16),
}) => embedded
    ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)
    : ListView(padding: padding, children: children);
