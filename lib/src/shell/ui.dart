import 'package:material_ui/material_ui.dart';

import '../raised.dart';
import '../theme.dart';

/// Building blocks of the dense admin look (approved preview «hub-simple»,
/// 2026-12-15): flat panels with thin edges, compact rows and tables, small
/// text actions. The boxes stand out a little (RaisedBox, 2027-01-01). Sizes
/// follow the preview.

TextStyle get mutedStyle =>
    TextStyle(color: HubColors.label, fontSize: 12, fontFeatures: tabular);

/// Page title (+ end widget) and the muted meta line under it.
class PageHead extends StatelessWidget {
  const PageHead(
    this.title, {
    super.key,
    this.meta = '',
    this.end,
    this.leading,
  });
  final String title;
  final String meta;
  final Widget? end;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 38,
          child: Row(
            children: [
              if (leading != null) ...[leading!, SizedBox(width: 10)],
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
                ),
              ),
              if (end != null) ...[SizedBox(width: 10), end!],
            ],
          ),
        ),
        if (meta.isNotEmpty)
          Text(meta, style: mutedStyle.copyWith(fontSize: 12.5)),
      ],
    ),
  );
}

/// Round back button (the preview's `.back`): arrow follows the text side.
class BackCircle extends StatelessWidget {
  const BackCircle({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    shape: CircleBorder(side: BorderSide(color: HubColors.edge)),
    child: InkWell(
      key: ValueKey('back'),
      customBorder: CircleBorder(),
      onTap: onTap,
      child: SizedBox(
        width: 36,
        height: 36,
        child: Icon(Icons.arrow_back, size: 18, color: HubColors.text),
      ),
    ),
  );
}

/// Inside a folded line that is open: the sections below are part of its one
/// box, as the old list was. [title] is the line's own, not said again.
class FlatSec extends InheritedWidget {
  const FlatSec({super.key, required this.title, required super.child});
  final String title;

  static String? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FlatSec>()?.title;

  @override
  bool updateShouldNotify(FlatSec old) => old.title != title;
}

/// A panel section (the preview's `.sec`): optional head row with a title
/// and a muted note or an action on the end, then rows separated by lines.
class Sec extends StatelessWidget {
  const Sec({
    super.key,
    this.title,
    this.note,
    this.end,
    required this.children,
    this.margin = const EdgeInsets.only(bottom: 14),
  });
  final String? title;
  final String? note;
  final Widget? end;
  final List<Widget> children;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final inside = FlatSec.of(context);
    final repeats = inside != null && title == inside;
    final body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null && !repeats)
            Container(
              constraints: BoxConstraints(minHeight: 42),
              padding: EdgeInsets.symmetric(horizontal: 13, vertical: 6),
              decoration: children.isEmpty
                  ? null
                  : BoxDecoration(
                      border: Border(bottom: BorderSide(color: HubColors.edge)),
                    ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title!,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (note != null)
                    Flexible(
                      child: Text(
                        note!,
                        style: mutedStyle,
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ?end,
                ],
              ),
            ),
          for (var i = 0; i < children.length; i++)
            i == 0
                ? children[i]
                : DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: HubColors.edge)),
                    ),
                    child: children[i],
                  ),
          // The title was not said again: its action stands under the rows.
          if (repeats && end != null)
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: HubColors.edge)),
              ),
              child: Center(child: end),
            ),
        ],
    );
    if (inside != null) return body;
    return Lifted(
      child: Container(
        margin: margin,
        clipBehavior: Clip.antiAlias,
        decoration: RaisedBox(),
        child: body,
      ),
    );
  }
}

/// Small status dot (7 px).
class Dot extends StatelessWidget {
  const Dot(this.color, {super.key});
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
    width: 7,
    height: 7,
    decoration: BoxDecoration(
      color: color ?? HubColors.label,
      shape: BoxShape.circle,
    ),
  );
}

/// The roomy form of the rows, for a big screen (tablet, desk): larger
/// rows with their icon in a ring, and actions as wide ovals of one size.
class Roomy extends InheritedWidget {
  const Roomy({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Roomy>() != null;

  /// One size for every oval and for the room the switches stand in.
  static const actWidth = 108.0, actHeight = 36.0;

  @override
  bool updateShouldNotify(Roomy old) => false;
}

/// One compact row (the preview's `.r`): dot, title + muted sub line, and
/// things on the end. Tapping the row runs [onTap].
class DRow extends StatelessWidget {
  const DRow({
    super.key,
    required this.title,
    this.sub,
    this.subColor,
    this.dot,
    this.end = const [],
    this.onTap,
    this.titleStyle,
    this.ltrTitle = false,
    this.icon,
  });
  final String title;
  final String? sub;
  final Color? subColor;

  /// Shown in the roomy form only.
  final IconData? icon;

  /// Colour of the dot; null = no dot.
  final Color? dot;
  final List<Widget> end;
  final VoidCallback? onTap;
  final TextStyle? titleStyle;

  /// E-mails and codes read left to right.
  final bool ltrTitle;

  @override
  Widget build(BuildContext context) {
    final roomy = Roomy.of(context);
    final body = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: roomy ? 16 : 13,
        vertical: roomy ? 11 : 9,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: roomy ? 40 : 26),
        child: Row(
          children: [
            if (dot != null) ...[Dot(dot), SizedBox(width: 10)],
            if (roomy && icon != null) ...[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: HubColors.edge),
                ),
                child: Icon(icon, size: 19, color: HubColors.sand),
              ),
              SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    textDirection: ltrTitle ? TextDirection.ltr : null,
                    style:
                        titleStyle ??
                        TextStyle(fontSize: roomy ? 15 : 13.5, height: 1.35),
                  ),
                  if (sub != null && sub!.isNotEmpty)
                    Text(
                      sub!,
                      style: mutedStyle.copyWith(
                        color: subColor ?? HubColors.label,
                        height: 1.35,
                        fontSize: roomy ? 12.5 : null,
                      ),
                    ),
                ],
              ),
            ),
            for (final e in end) ...[SizedBox(width: 8), e],
          ],
        ),
      ),
    );
    return onTap == null ? body : InkWell(onTap: onTap, child: body);
  }
}

/// Small text action in the accent colour (the preview's `.act`).
class ActText extends StatelessWidget {
  const ActText(this.text, {super.key, required this.onTap, this.color});
  final String text;
  final VoidCallback? onTap;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final roomy = Roomy.of(context);
    final words = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: roomy ? 13 : 12.5,
        fontWeight: FontWeight.w500,
        color: onTap == null ? HubColors.label : (color ?? HubColors.sand),
      ),
    );
    if (roomy) {
      return Material(
        color: Colors.transparent,
        shape: StadiumBorder(side: BorderSide(color: HubColors.edge)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: SizedBox(
            width: Roomy.actWidth,
            height: Roomy.actHeight,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: words,
              ),
            ),
          ),
        ),
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: words,
      ),
    );
  }
}

/// Muted text on the end of a row (times, counts).
class EndNote extends StatelessWidget {
  const EndNote(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) =>
      Text(text, style: mutedStyle.copyWith(color: color ?? HubColors.label));
}

/// 2×2 (or 4×1) grid of figures inside one panel (the preview's `.kpi`).
class KpiGrid extends StatelessWidget {
  const KpiGrid(this.items, {super.key, this.cols = 2, this.onTap});

  /// (label, value, note, note colour).
  final List<(String, String, String, Color?)> items;
  final int cols;

  /// Tapping tile i opens its details (null = tiles are not tappable).
  final void Function(int i)? onTap;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var r = 0; r < items.length; r += cols) {
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = r; i < r + cols; i++)
                Expanded(
                  child: InkWell(
                    key: ValueKey('kpi_$i'),
                    onTap: onTap == null || i >= items.length
                        ? null
                        : () => onTap!(i),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        border: BorderDirectional(
                          top: r == 0
                              ? BorderSide.none
                              : BorderSide(color: HubColors.edge),
                          end: i == r + cols - 1
                              ? BorderSide.none
                              : BorderSide(color: HubColors.edge),
                        ),
                      ),
                      child: i < items.length ? _cell(items[i]) : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return Lifted(
      child: Container(
        margin: EdgeInsets.only(bottom: 14),
        clipBehavior: Clip.antiAlias,
        decoration: RaisedBox(),
        child: Material(
          type: MaterialType.transparency,
          child: Column(children: rows),
        ),
      ),
    );
  }

  Widget _cell((String, String, String, Color?) k) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        k.$1,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: mutedStyle,
      ),
      SizedBox(height: 2),
      Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            k.$2,
            style: TextStyle(
              fontSize: 20,
              height: 1.2,
              fontWeight: FontWeight.w600,
              fontFeatures: tabular,
            ),
          ),
          SizedBox(width: 6),
          Flexible(
            child: Text(
              k.$3,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: mutedStyle.copyWith(color: k.$4 ?? HubColors.label),
            ),
          ),
        ],
      ),
    ],
  );
}

/// Compact table (the preview's `.tbl`): a muted head row, then rows with
/// thin lines; [flex] sets the column widths. Tapping a row runs its tap.
class HubTable extends StatelessWidget {
  const HubTable({
    super.key,
    required this.head,
    required this.rows,
    this.flex,
    this.selected,
  });
  final List<String> head;

  /// (key, cells, onTap).
  final List<(Key?, List<Widget>, VoidCallback?)> rows;
  final List<int>? flex;

  /// Index of a highlighted row (master-detail).
  final int? selected;

  Widget _line(List<Widget> cells, {bool headRow = false}) => Row(
    children: [
      for (var i = 0; i < cells.length; i++)
        Expanded(
          flex: flex == null ? 1 : flex![i],
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: cells[i],
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: HubColors.edge)),
        ),
        child: _line([
          for (final h in head)
            Text(
              h,
              style: mutedStyle.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
        ], headRow: true),
      ),
      for (var i = 0; i < rows.length; i++)
        Material(
          key: rows[i].$1,
          color: selected == i ? HubColors.card2 : Colors.transparent,
          child: InkWell(
            onTap: rows[i].$3,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              decoration: BoxDecoration(
                border: i == 0
                    ? null
                    : Border(top: BorderSide(color: HubColors.edge)),
              ),
              child: DefaultTextStyle.merge(
                style: TextStyle(fontSize: 12.5, fontFeatures: tabular),
                child: _line(rows[i].$2),
              ),
            ),
          ),
        ),
    ],
  );
}

/// Three (or two) equal oval segments (the preview's `.seg`): the selected
/// one is raised with an accent edge. Tapping it again does nothing.
class SegBar extends StatelessWidget {
  const SegBar({
    super.key,
    required this.options,
    required this.selected,
    required this.onTap,
    this.enabled = true,
    this.keyPrefix = 'seg',
    this.height = 32,
  });
  final List<(String, String)> options;
  final String selected;
  final ValueChanged<String> onTap;
  final bool enabled;
  final String keyPrefix;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(3),
    decoration: BoxDecoration(
      border: Border.all(color: HubColors.edge),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) SizedBox(width: 3),
          Expanded(
            child: Material(
              color: options[i].$1 == selected
                  ? HubColors.card2
                  : Colors.transparent,
              shape: StadiumBorder(
                side: options[i].$1 == selected
                    ? BorderSide(color: HubColors.sand)
                    : BorderSide.none,
              ),
              child: InkWell(
                key: ValueKey('${keyPrefix}_${options[i].$1}'),
                customBorder: StadiumBorder(),
                onTap: enabled && options[i].$1 != selected
                    ? () => onTap(options[i].$1)
                    : null,
                child: SizedBox(
                  height: height,
                  child: Center(
                    child: Text(
                      options[i].$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: options[i].$1 == selected
                            ? HubColors.text
                            : HubColors.label,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// Underline tabs (the preview's `.tabs`).
class LineTabs extends StatelessWidget {
  const LineTabs({
    super.key,
    required this.labels,
    required this.index,
    required this.onTap,
    this.trailing,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onTap;

  /// Sits at the far end of the tabs row (the left in Arabic).
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Container(
    margin: EdgeInsets.only(bottom: 14),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: HubColors.edge)),
    ),
    child: Row(
      children: [
        // The tabs scroll rather than overflow beside a trailing button.
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < labels.length; i++)
                  Padding(
                    padding: EdgeInsetsDirectional.only(end: 18),
                    child: InkWell(
                      key: ValueKey('tab_$i'),
                      onTap: () => onTap(i),
                      child: Container(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              width: 2,
                              color: i == index
                                  ? HubColors.sand
                                  : Colors.transparent,
                            ),
                          ),
                        ),
                        child: Text(
                          labels[i],
                          style: TextStyle(
                            fontSize: 13,
                            color: i == index
                                ? HubColors.text
                                : HubColors.label,
                            fontWeight: i == index
                                ? FontWeight.w500
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Small switch (38×22, the preview's `.sw`).
class MiniSwitch extends StatelessWidget {
  const MiniSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = '',
  });
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;
  @override
  Widget build(BuildContext context) {
    if (!Roomy.of(context)) return _switch();
    // The same switch, a size up, in the middle of the column of ovals.
    return SizedBox(
      width: Roomy.actWidth,
      child: Center(
        child: SizedBox(
          width: 50,
          height: 44,
          child: FittedBox(child: _switch()),
        ),
      ),
    );
  }

  Widget _switch() => Semantics(
    toggled: value,
    label: label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 6),
        child: AnimatedContainer(
          duration: Duration(milliseconds: 150),
          width: 38,
          height: 22,
          padding: EdgeInsets.all(3),
          alignment: value
              ? AlignmentDirectional.centerEnd
              : AlignmentDirectional.centerStart,
          decoration: BoxDecoration(
            color: value
                ? (onChanged == null
                      ? HubColors.sand.withValues(alpha: 0.5)
                      : HubColors.sand)
                : HubColors.edge,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: value ? HubColors.onSand : HubColors.label,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    ),
  );
}

/// A collapsible row inside a section (the preview's `details`).
class Fold extends StatefulWidget {
  const Fold({
    super.key,
    required this.title,
    required this.child,
    this.initiallyOpen = false,
    this.note,
  });
  final String title;
  final String? note;
  final Widget child;
  final bool initiallyOpen;
  @override
  State<Fold> createState() => _FoldState();
}

class _FoldState extends State<Fold> {
  late bool _open = widget.initiallyOpen;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      InkWell(
        onTap: () => setState(() => _open = !_open),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          child: Row(
            children: [
              Expanded(
                child: Text(widget.title, style: TextStyle(fontSize: 13)),
              ),
              if (widget.note != null) ...[
                EndNote(widget.note!),
                SizedBox(width: 8),
              ],
              AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: Duration(milliseconds: 150),
                child: Icon(
                  Icons.expand_more,
                  size: 18,
                  color: HubColors.label,
                ),
              ),
            ],
          ),
        ),
      ),
      if (_open)
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: HubColors.edge)),
          ),
          child: widget.child,
        ),
    ],
  );
}

/// Bottom sheet of choices (the preview's `.sheet`): title, a muted line,
/// options as rows with a muted hint, and «إلغاء». Returns the picked key.
Future<String?> pickSheet(
  BuildContext context, {
  required String title,
  String sub = '',
  required List<(String, String, String)> options,
}) => showModalBottomSheet<String>(
  context: context,
  backgroundColor: HubColors.card,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    side: BorderSide(color: HubColors.edge),
  ),
  builder: (c) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 520),
        child: Column(
          key: ValueKey('pickSheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            if (sub.isNotEmpty) Text(sub, style: mutedStyle),
            SizedBox(height: 10),
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                border: Border.all(color: HubColors.edge),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < options.length; i++)
                    InkWell(
                      key: ValueKey('opt_${options[i].$1}'),
                      onTap: () => Navigator.pop(c, options[i].$1),
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          border: i == 0
                              ? null
                              : Border(top: BorderSide(color: HubColors.edge)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                options[i].$2,
                                style: TextStyle(fontSize: 13.5),
                              ),
                            ),
                            Text(options[i].$3, style: mutedStyle),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => Navigator.pop(c),
              child: Text('إلغاء'),
            ),
          ],
        ),
      ),
    ),
  ),
);

/// «2026-06-30» → «30-06-2026» (the preview's dates).
String dmy(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  if (d == null) return '—';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}-${two(d.month)}-${d.year}';
}

/// «15:58».
String hm(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final l = d.toLocal();
  return '${two(l.hour)}:${two(l.minute)}';
}

/// «اليوم 14:05»، «مبارح 22:10»، «17-12-2026 13:41» (24 ساعة، دايماً مع
/// الساعة والدقيقة). «—» إذا ما في وقت.
String seenAt(Object? v, [DateTime? now]) {
  final d = DateTime.tryParse('${v ?? ''}')?.toLocal();
  if (d == null) return '—';
  final n = now ?? DateTime.now();
  final days = DateTime(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (days == 0) return 'اليوم ${hm(d)}';
  if (days == 1) return 'مبارح ${hm(d)}';
  return '${dmy(d.toIso8601String())} ${hm(d)}';
}

/// Bottom sheet that shows details (a tapped home tile): title, a muted
/// line, then [rows] inside one bordered card; scrolls when long.
Future<void> detailSheet(
  BuildContext context, {
  required String title,
  String sub = '',
  required List<Widget> rows,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: HubColors.card,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    side: BorderSide(color: HubColors.edge),
  ),
  builder: (c) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(c).size.height * 0.8,
      ),
      child: ListView(
        key: ValueKey('detailSheet'),
        shrinkWrap: true,
        padding: EdgeInsets.fromLTRB(16, 16, 16, 20),
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          if (sub.isNotEmpty) Text(sub, style: mutedStyle),
          SizedBox(height: 10),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              border: Border.all(color: HubColors.edge),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rows.length; i++)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: i == 0
                          ? null
                          : Border(top: BorderSide(color: HubColors.edge)),
                    ),
                    child: rows[i],
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  ),
);
