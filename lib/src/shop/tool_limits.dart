import '../discard_guard.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../shell/ui.dart';
import '../theme.dart';

/// How much of a tool a shop gets: its version (the ready numbers) and one
/// number per field, null = no limit.
class ToolLimits {
  const ToolLimits(this.version, this.values);

  /// A key of [limitVersions], or null when the numbers are the shop's own.
  final String? version;
  final Map<String, int?> values;

  /// From a row of `admin_features`; null when the tool has no limits here
  /// (or the shop server is older than v162). No numbers saved = no limit.
  static ToolLimits? of(Map<String, dynamic> f) {
    final fields = limitFields[f['key']];
    final keys = f['limit_keys'];
    if (fields == null || keys is! List || keys.isEmpty) return null;
    final saved = f['limits'] as Map?;
    final values = saved?['values'] as Map? ?? const {};
    return ToolLimits(saved?['version'] as String?, {
      for (final (key, _, _) in fields) key: (values[key] as num?)?.toInt(),
    });
  }

  /// «الأساسية · 5 تصنيفات · 1000 قطعة».
  String line(String tool) => values.values.every((v) => v == null)
      ? 'بلا حد'
      : [
          limitVersions[tool]?[version]?.$1 ?? 'مخصّصة',
          for (final (key, _, unit) in limitFields[tool] ?? const [])
            values[key] == null ? '$unit بلا حد' : '${values[key]} $unit',
        ].join(' · ');
}

/// Fields of each tool that has limits: (key, title, unit in the line).
const limitFields = <String, List<(String, String, String)>>{
  'display_pieces': [
    ('categories', 'التصنيفات', 'تصنيفات'),
    ('pieces', 'القطع', 'قطعة'),
    ('designs', 'الأشكال', 'شكل'),
  ],
};

/// Ready versions of each tool. The owner names them; the numbers here are
/// his example (2026-12-24) until he sets the final list.
const limitVersions = <String, Map<String, (String, Map<String, int?>)>>{
  'display_pieces': {
    'basic': ('الأساسية', {'categories': 5, 'pieces': 1000, 'designs': 1000}),
  },
};

/// The sheet of a tool's limits; null when closed without saving.
Future<ToolLimits?> toolLimitsSheet(
  BuildContext context,
  String tool,
  String title,
  ToolLimits current,
) => showModalBottomSheet<ToolLimits>(
  // A drag would skip the «تجاهل التغييرات؟» question.
  enableDrag: false,
  context: context,
  isScrollControlled: true,
  backgroundColor: HubColors.card,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    side: BorderSide(color: HubColors.edge),
  ),
  builder: (_) => DiscardGuard(child: _LimitsSheet(tool, title, current)),
);

class _LimitsSheet extends StatefulWidget {
  const _LimitsSheet(this.tool, this.title, this.current);
  final String tool, title;
  final ToolLimits current;
  @override
  State<_LimitsSheet> createState() => _LimitsSheetState();
}

class _LimitsSheetState extends State<_LimitsSheet> {
  static const _custom = 'custom';
  late final _fields = limitFields[widget.tool]!;
  late final _versions = limitVersions[widget.tool]!;
  late String _version = widget.current.version ?? _custom;
  late final _c = {
    for (final (key, _, _) in _fields)
      key: TextEditingController(text: '${widget.current.values[key] ?? ''}'),
  };

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _pick(String v) => setState(() {
    _version = v;
    final ready = _versions[v]?.$2;
    if (ready == null) return;
    for (final e in _c.entries) {
      e.value.text = '${ready[e.key] ?? ''}';
    }
  });

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        key: ValueKey('limitsSheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 12),
          SegBar(
            keyPrefix: 'version',
            options: [
              for (final e in _versions.entries) (e.key, e.value.$1),
              (_custom, 'مخصّصة'),
            ],
            selected: _version,
            onTap: _pick,
          ),
          SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: HubColors.edge),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                for (final (i, (key, title, _)) in _fields.indexed)
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                    decoration: i == 0
                        ? null
                        : BoxDecoration(
                            border: Border(
                              top: BorderSide(color: HubColors.edge),
                            ),
                          ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(title, style: TextStyle(fontSize: 13.5)),
                        ),
                        SizedBox(
                          width: 104,
                          child: TextField(
                            key: ValueKey('limit_$key'),
                            controller: _c[key],
                            textAlign: TextAlign.center,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(6),
                              // 0 is not a limit: the switch closes a tool.
                              FilteringTextInputFormatter.deny(RegExp('^0')),
                            ],
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              fontFeatures: tabular,
                            ),
                            decoration: InputDecoration(
                              hintText: 'بلا حد',
                              hintStyle: mutedStyle,
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(vertical: 9),
                              border: _edge(HubColors.edge),
                              enabledBorder: _edge(HubColors.edge),
                              focusedBorder: _edge(HubColors.sand),
                            ),
                            // A number typed by hand is the shop's own.
                            onChanged: (_) =>
                                setState(() => _version = _custom),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(height: 8),
          Text('الخانة الفارغة تعني بلا حد', style: mutedStyle),
          SizedBox(height: 12),
          FilledButton(
            key: ValueKey('limitsSave'),
            onPressed: () => Navigator.pop(
              context,
              ToolLimits(_version == _custom ? null : _version, {
                for (final e in _c.entries) e.key: int.tryParse(e.value.text),
              }),
            ),
            child: Text('حفظ'),
          ),
        ],
      ),
    ),
  );

  OutlineInputBorder _edge(Color c) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(999),
    borderSide: BorderSide(color: c),
  );
}
