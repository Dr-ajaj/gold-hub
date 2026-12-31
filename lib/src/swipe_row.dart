import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// One button behind a row.
class SwipeAction {
  const SwipeAction(this.id, this.label, this.icon, this.color, this.onTap);
  final String id, label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}

/// A row that follows the finger to either side and shows its buttons on the
/// side it left. Let go past a third (or with a flick) and it stays open;
/// a tap closes it. Only one row of a [group] is open at a time.
class SwipeRow extends StatefulWidget {
  const SwipeRow({
    super.key,
    required this.child,
    required this.actions,
    required this.group,
    this.onLongPress,
    this.radius = 14,
  });
  final Widget child;
  final List<SwipeAction> actions;

  /// The key of the open row, shared by the rows of one list.
  final ValueNotifier<Key?> group;
  final VoidCallback? onLongPress;
  final double radius;

  @override
  State<SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<SwipeRow>
    with SingleTickerProviderStateMixin {
  /// Signed: -1 open to the left, 1 open to the right.
  late final _c = AnimationController(
    vsync: this,
    lowerBound: -1,
    upperBound: 1,
    value: 0,
    duration: const Duration(milliseconds: 220),
  );

  @override
  void initState() {
    super.initState();
    widget.group.addListener(_other);
  }

  @override
  void didUpdateWidget(SwipeRow old) {
    super.didUpdateWidget(old);
    if (old.group != widget.group) {
      old.group.removeListener(_other);
      widget.group.addListener(_other);
    }
  }

  @override
  void dispose() {
    widget.group.removeListener(_other);
    _c.dispose();
    super.dispose();
  }

  void _other() {
    if (widget.group.value != widget.key && _c.value != 0) _to(0);
  }

  void _to(double v) {
    _c.animateTo(v, curve: Curves.easeOutCubic);
    if (v != 0) {
      widget.group.value = widget.key;
    } else if (widget.group.value == widget.key) {
      widget.group.value = null;
    }
  }

  void _end(double width, double speed) {
    final v = _c.value;
    if (speed.abs() > 350) {
      // A flick opens the way it goes, or closes what is open the other way.
      final side = speed.sign;
      return _to(v != 0 && v.sign != side ? 0 : side);
    }
    _to(v.abs() > .35 ? v.sign : 0);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final n = widget.actions.length;
      // Buttons keep one size from phone to tablet, up to a comfortable one.
      final each = ((box.maxWidth * .62) / n).clamp(64.0, 104.0);
      final width = each * n;
      return ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: AnimatedBuilder(
          animation: _c,
          child: widget.child,
          builder: (context, child) {
            final dx = _c.value * width;
            return Stack(
              children: [
                if (dx != 0)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: dx > 0 ? 0 : null,
                    right: dx < 0 ? 0 : null,
                    width: width,
                    child: Row(
                      children: [for (final a in widget.actions) _button(a)],
                    ),
                  ),
                Transform.translate(
                  offset: Offset(dx, 0),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onLongPress: widget.onLongPress == null
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            _to(0);
                            widget.onLongPress!();
                          },
                    onTap: () => _to(0),
                    onHorizontalDragStart: (_) =>
                        widget.group.value = widget.key,
                    onHorizontalDragUpdate: (d) => _c.value =
                        (_c.value + d.delta.dx / width).clamp(-1.0, 1.0),
                    onHorizontalDragCancel: () => _end(width, 0),
                    onHorizontalDragEnd: (d) =>
                        _end(width, d.velocity.pixelsPerSecond.dx),
                    child: child,
                  ),
                ),
              ],
            );
          },
        ),
      );
    },
  );

  Widget _button(SwipeAction a) => Expanded(
    child: Material(
      color: HubColors.card2,
      child: InkWell(
        key: ValueKey('swipe_${a.id}'),
        onTap: () {
          _to(0);
          a.onTap();
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(a.icon, size: 20, color: a.color),
            const SizedBox(height: 3),
            Text(
              a.label,
              maxLines: 1,
              style: TextStyle(fontSize: 11.5, color: a.color),
            ),
          ],
        ),
      ),
    ),
  );
}
