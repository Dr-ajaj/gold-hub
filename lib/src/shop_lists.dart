import 'package:material_ui/material_ui.dart';

import 'shell/ui.dart';
import 'shop/shop_ui.dart' show ovalInput;
import 'shop_link.dart';
import 'theme.dart';

/// Lists of shops that stay tidy at 20 shops and more (2026-12-31): a search
/// icon, one group per country, and a short list with the rest behind one
/// press.

const _countries = {'SA': 'السعودية', 'SY': 'سوريا'};

/// Pure: the shops whose name or city holds [q].
List<HubShop> findShops(List<HubShop> shops, String q) {
  final t = q.trim().toLowerCase();
  return t.isEmpty
      ? shops
      : [
          for (final s in shops)
            if (s.name.toLowerCase().contains(t) ||
                s.city.toLowerCase().contains(t))
              s,
        ];
}

/// Pure: (title, shops) per country: Saudi Arabia, Syria, then other codes.
List<(String, List<HubShop>)> shopGroups(List<HubShop> shops) => [
  for (final c in {..._countries.keys, for (final s in shops) s.country})
    if ([
          for (final s in shops)
            if (s.country == c) s,
        ]
        case final g when g.isNotEmpty)
      (_countries[c] ?? c, g),
];

/// The round search button, and × while searching.
class ShopSearchIcon extends StatelessWidget {
  const ShopSearchIcon({super.key, required this.open, required this.onTap});
  final bool open;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    shape: CircleBorder(side: BorderSide(color: HubColors.edge)),
    child: InkWell(
      key: const ValueKey('shopSearch'),
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Tooltip(
        message: open ? 'إغلاق البحث' : 'بحث عن محل',
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(
            open ? Icons.close : Icons.search,
            size: 18,
            color: HubColors.text,
          ),
        ),
      ),
    ),
  );
}

Widget shopSearchField(ValueChanged<String> onChanged) => TextField(
  key: const ValueKey('shopSearchField'),
  autofocus: true,
  style: const TextStyle(fontSize: 13),
  decoration: ovalInput('اسم المحل أو المدينة'),
  onChanged: onChanged,
);

/// One oval choice; the chosen one is raised with an accent edge.
class ChoicePill extends StatelessWidget {
  const ChoicePill(
    this.text, {
    super.key,
    required this.selected,
    required this.onTap,
    this.muted = false,
  });
  final String text;
  final bool selected, muted;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: selected ? HubColors.card2 : Colors.transparent,
    shape: StadiumBorder(
      side: BorderSide(color: selected ? HubColors.sand : HubColors.edge),
    ),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 34, minWidth: 64),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            color: selected
                ? HubColors.text
                : muted
                ? HubColors.sand
                : HubColors.label,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    ),
  );
}

/// Picks one shop, or one of the [lead] choices («كل المحلات»).
class ShopChips extends StatefulWidget {
  const ShopChips({
    super.key,
    required this.shops,
    required this.selected,
    required this.onPick,
    this.lead = const [],
    this.short = 8,
  });
  final List<HubShop> shops;

  /// (id, label) before the shops.
  final List<(String, String)> lead;
  final String selected;
  final ValueChanged<String> onPick;

  /// Shops shown per country before «المزيد».
  final int short;
  @override
  State<ShopChips> createState() => _ShopChipsState();
}

class _ShopChipsState extends State<ShopChips> {
  bool _search = false;
  String _q = '';
  final _open = <String>{};

  Widget _wrap(List<Widget> c) => Wrap(spacing: 7, runSpacing: 7, children: c);

  @override
  Widget build(BuildContext context) {
    final found = findShops(widget.shops, _q);
    final searching = _q.trim().isNotEmpty;
    final groups = shopGroups(found);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _search
                  ? shopSearchField((v) => setState(() => _q = v))
                  : _wrap([
                      for (final (id, label) in widget.lead)
                        ChoicePill(
                          label,
                          key: ValueKey('pick_$id'),
                          selected: widget.selected == id,
                          onTap: () => widget.onPick(id),
                        ),
                      if (widget.lead.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: Text('اختر المحل', style: mutedStyle),
                        ),
                    ]),
            ),
            const SizedBox(width: 8),
            ShopSearchIcon(
              open: _search,
              onTap: () => setState(() {
                _search = !_search;
                _q = '';
              }),
            ),
          ],
        ),
        if (searching && found.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('لا يوجد محل بهذا الاسم', style: mutedStyle),
          ),
        for (final (title, g) in groups) ...[
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 7),
            child: Text(
              '$title · ${g.length}',
              style: mutedStyle.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          () {
            final all =
                searching ||
                _open.contains(title) ||
                g.length <= widget.short + 1;
            final some = all ? g : g.take(widget.short).toList();
            final chosen = all
                ? null
                : g
                      .skip(widget.short)
                      .where((s) => s.id == widget.selected)
                      .firstOrNull;
            return _wrap([
              for (final s in [...some, ?chosen])
                ChoicePill(
                  s.name,
                  key: ValueKey('pick_${s.id}'),
                  selected: widget.selected == s.id,
                  onTap: () => widget.onPick(s.id),
                ),
              if (!searching && g.length > widget.short + 1)
                ChoicePill(
                  all ? 'طيّ' : 'المزيد (${g.length - widget.short})',
                  key: ValueKey('more_$title'),
                  selected: false,
                  muted: true,
                  onTap: () => setState(
                    () => all ? _open.remove(title) : _open.add(title),
                  ),
                ),
            ]);
          }(),
        ],
      ],
    );
  }
}

/// Every shop as its own row or card, by country: a search on top, and
/// «عرض الكل» under a long group.
class ShopGroups extends StatefulWidget {
  const ShopGroups({
    super.key,
    required this.shops,
    required this.builder,
    this.short = 8,
    this.head,
    this.cards = false,
  });
  final List<HubShop> shops;
  final Widget Function(HubShop s) builder;
  final int short;

  /// Beside the search icon.
  final Widget? head;

  /// True: each child is a card of its own, not a row in one panel.
  final bool cards;
  @override
  State<ShopGroups> createState() => _ShopGroupsState();
}

class _ShopGroupsState extends State<ShopGroups> {
  bool _search = false;
  String _q = '';
  final _open = <String>{};

  @override
  Widget build(BuildContext context) {
    final found = findShops(widget.shops, _q);
    final searching = _q.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              Expanded(
                child: _search
                    ? shopSearchField((v) => setState(() => _q = v))
                    : widget.head ?? const SizedBox.shrink(),
              ),
              const SizedBox(width: 8),
              ShopSearchIcon(
                open: _search,
                onTap: () => setState(() {
                  _search = !_search;
                  _q = '';
                }),
              ),
            ],
          ),
        ),
        if (found.isEmpty)
          Sec(
            children: [
              DRow(
                title: widget.shops.isEmpty
                    ? 'لا توجد محلات بعد'
                    : 'لا يوجد محل بهذا الاسم',
                titleStyle: mutedStyle,
              ),
            ],
          ),
        for (final (title, g) in shopGroups(found))
          () {
            final long = !searching && g.length > widget.short + 1;
            final all = !long || _open.contains(title);
            final rows = [
              for (final s in all ? g : g.take(widget.short))
                KeyedSubtree(
                  key: ValueKey('row_${s.id}'),
                  child: widget.builder(s),
                ),
            ];
            final more = long
                ? ShowAllRow(
                    key: ValueKey('all_$title'),
                    open: all,
                    count: g.length,
                    onTap: () => setState(
                      () => all ? _open.remove(title) : _open.add(title),
                    ),
                  )
                : null;
            final name = '$title · ${g.length}';
            if (!widget.cards) {
              return Sec(title: name, children: [...rows, ?more]);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                  child: Text(
                    name,
                    style: mutedStyle.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                ...rows,
                if (more != null) Sec(children: [more]),
              ],
            );
          }(),
      ],
    );
  }
}

/// «عرض الكل (20)» / «طيّ القائمة» at the end of a long list.
class ShowAllRow extends StatelessWidget {
  const ShowAllRow({
    super.key,
    required this.open,
    required this.count,
    required this.onTap,
  });
  final bool open;
  final int count;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            open ? 'طيّ القائمة' : 'عرض الكل ($count)',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: HubColors.sand,
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            open ? Icons.expand_less : Icons.expand_more,
            size: 18,
            color: HubColors.sand,
          ),
        ],
      ),
    ),
  );
}
