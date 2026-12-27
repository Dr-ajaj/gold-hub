import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'sections.dart';

/// Count badge (red) on a navigation item.
class _Badge extends StatelessWidget {
  const _Badge(this.n);
  final int n;
  @override
  Widget build(BuildContext context) => Container(
    height: 15,
    constraints: BoxConstraints(minWidth: 15),
    padding: EdgeInsets.symmetric(horizontal: 4),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: HubColors.danger,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      n > 99 ? '99+' : '$n',
      style: TextStyle(
        fontSize: 10,
        height: 1.1,
        color: HubColors.dark ? Colors.white : HubColors.bg,
        fontFeatures: tabular,
      ),
    ),
  );
}

Widget _item(
  int i,
  HubPage page, {
  required bool on,
  required int? badge,
  required VoidCallback onTap,
  required double width,
  required double height,
  required Color activeBg,
  double iconSize = 19,
}) {
  final fg = on ? HubColors.text : HubColors.label;
  return Material(
    color: on ? activeBg : Colors.transparent,
    borderRadius: BorderRadius.circular(999),
    child: InkWell(
      key: ValueKey('nav_$i'),
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(page.icon, size: iconSize, color: fg),
                  SizedBox(height: 1),
                  Text(
                    page.title,
                    maxLines: 1,
                    style: TextStyle(fontSize: 11, height: 1.15, color: fg),
                  ),
                ],
              ),
            ),
            if (badge != null && badge > 0)
              Positioned(top: 3, left: width / 2 - 20, child: _Badge(badge)),
          ],
        ),
      ),
    ),
  );
}

/// Phone: compact floating oval bar of the 4 pages, centred above the
/// bottom edge (the preview's `.nav`: 4×62 px buttons, 4 px padding).
class FloatingNav extends StatelessWidget {
  const FloatingNav({
    super.key,
    required this.index,
    required this.onTap,
    this.badges = const {},
    this.pages = hubPages,
  });
  final int index;
  final ValueChanged<int> onTap;
  final Map<int, int> badges;
  final List<HubPage> pages;

  @override
  Widget build(BuildContext context) => Container(
    key: ValueKey('floatingNav'),
    padding: EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: HubColors.card2,
      border: Border.all(color: HubColors.edge),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < pages.length; i++) ...[
          if (i > 0) SizedBox(width: 2),
          _item(
            i,
            pages[i],
            on: i == index,
            badge: badges[i],
            onTap: () => onTap(i),
            width: 62,
            height: 44,
            activeBg: HubColors.bg,
          ),
        ],
      ],
    ),
  );
}

/// Wide screens and landscape: a narrow rail on the start side (right in
/// Arabic) with the same 4 pages.
class SideRail extends StatelessWidget {
  const SideRail({
    super.key,
    required this.index,
    required this.onTap,
    this.badges = const {},
    this.pages = hubPages,
  });
  final int index;
  final ValueChanged<int> onTap;
  final Map<int, int> badges;
  final List<HubPage> pages;

  @override
  Widget build(BuildContext context) => Container(
    key: ValueKey('sideRail'),
    width: 78,
    decoration: BoxDecoration(
      color: HubColors.card,
      border: BorderDirectional(end: BorderSide(color: HubColors.edge)),
    ),
    child: SafeArea(
      right: false,
      left: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Column(
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: HubColors.sand,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                'ق',
                style: TextStyle(
                  color: HubColors.onSand,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
            SizedBox(height: 18),
            for (var i = 0; i < pages.length; i++)
              Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: _item(
                  i,
                  pages[i],
                  on: i == index,
                  badge: badges[i],
                  onTap: () => onTap(i),
                  width: 62,
                  height: 52,
                  activeBg: HubColors.card2,
                  iconSize: 20,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
