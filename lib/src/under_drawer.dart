import 'package:material_ui/material_ui.dart';

import 'home/widgets.dart' show homeMotion;
import 'theme.dart';

/// What a box holds: it slides out from under the box above it and back. It
/// lies lower than the box: narrower, darker, flat, with the box's shadow on
/// its top.
class UnderDrawer extends StatefulWidget {
  const UnderDrawer({super.key, required this.open, required this.child});
  final bool open;
  final Widget child;

  @override
  State<UnderDrawer> createState() => _UnderDrawerState();
}

class _UnderDrawerState extends State<UnderDrawer>
    with SingleTickerProviderStateMixin {
  late final _out = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: widget.open ? 1 : 0,
  )..addStatusListener((_) => setState(() {}));

  @override
  void didUpdateWidget(UnderDrawer old) {
    super.didUpdateWidget(old);
    if (old.open == widget.open) return;
    if (!homeMotion || MediaQuery.disableAnimationsOf(context)) {
      _out.value = widget.open ? 1 : 0;
    } else if (widget.open) {
      _out.forward();
    } else {
      _out.reverse();
    }
  }

  @override
  void dispose() {
    _out.dispose();
    super.dispose();
  }

  static const _round = Radius.circular(12);
  static const _bottom = BorderRadius.vertical(bottom: _round);

  Widget _layer() {
    // A little darker than the boxes, whatever the look.
    final face = Color.alphaBlend(
      Colors.black.withValues(alpha: HubColors.dark ? .30 : .045),
      HubColors.card,
    );
    final shade = Colors.black.withValues(alpha: HubColors.dark ? .55 : .16);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11),
      // The thin edge at the sides and below; none at the top, under the box.
      child: Container(
        padding: const EdgeInsets.fromLTRB(1, 0, 1, 1),
        decoration: BoxDecoration(color: HubColors.edge, borderRadius: _bottom),
        child: ClipRRect(
          borderRadius: _bottom,
          child: ColoredBox(
            color: face,
            child: Stack(
              children: [
                Material(
                  type: MaterialType.transparency,
                  child: widget.child,
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 13,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [shade, shade.withValues(alpha: 0)],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Closed, nothing of it is built (the call network is read on opening).
    if (!widget.open && _out.isDismissed) return const SizedBox.shrink();
    final child = SizedBox(width: double.infinity, child: _layer());
    return AnimatedBuilder(
      animation: _out,
      child: child,
      builder: (context, child) => ClipRect(
        child: Align(
          // Its lower end first: it comes out from behind the edge above.
          alignment: Alignment.bottomCenter,
          heightFactor: Curves.easeOutCubic.transform(_out.value),
          child: child,
        ),
      ),
    );
  }
}
