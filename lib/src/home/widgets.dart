import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../raised.dart';
import '../shell/ui.dart' show FlatSec;
import '../theme.dart';

/// Off in tests, so `pumpAndSettle` is not kept busy by the looping line.
bool homeMotion = true;

/// «سيرفر القاعدة»: a thin pill with dots travelling along a line while the
/// last read from the hub server worked (owner's pick, preview 3).
class ServerLine extends StatefulWidget {
  const ServerLine({super.key, required this.ok, this.onTap});
  final bool ok;
  final VoidCallback? onTap;
  @override
  State<ServerLine> createState() => _ServerLineState();
}

class _ServerLineState extends State<ServerLine>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(ServerLine old) {
    super.didUpdateWidget(old);
    _run();
  }

  void _run() {
    final on =
        homeMotion && widget.ok && !MediaQuery.disableAnimationsOf(context);
    if (!on) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.ok ? HubColors.sage : HubColors.danger;
    // Inside an opened box the line is a plain row of it.
    final inside = FlatSec.of(context) != null;
    return Padding(
      padding: EdgeInsets.only(bottom: inside ? 0 : 14),
      child: Lifted(
        child: DecoratedBox(
          decoration: inside
              ? const BoxDecoration()
              : RaisedBox(radius: 999),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: widget.onTap,
              child: SizedBox(
                height: 44,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      const Text(
                        'سيرفر القاعدة',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: SizedBox(
                          height: 14,
                          // The dots move on their own: only they are drawn again.
                          child: RepaintBoundary(
                            child: CustomPaint(painter: _Dots(_c, color)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        widget.ok ? 'متصل' : 'غير متصل',
                        style: TextStyle(fontSize: 11.5, color: color),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Dots extends CustomPainter {
  _Dots(this.t, this.color) : super(repaint: t);
  final Animation<double> t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final m = size.height / 2;
    canvas.drawLine(
      Offset(0, m),
      Offset(size.width, m),
      Paint()
        ..color = color.withValues(alpha: .28)
        ..strokeWidth = 1.4,
    );
    for (var k = 0; k < 3; k++) {
      final x = size.width * (1 - ((t.value + k / 3) % 1));
      for (var j = 0; j < 7; j++) {
        if (x + j * 4 > size.width) break;
        canvas.drawCircle(
          Offset(x + j * 4, m),
          2.6 - j * .3,
          Paint()..color = color.withValues(alpha: 1 - j / 7),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Dots old) => old.color != color;
}

/// Digital clock pill, 24 hours (owner's pick, preview 3).
class HomeClock extends StatefulWidget {
  const HomeClock({super.key});
  @override
  State<HomeClock> createState() => _HomeClockState();
}

class _HomeClockState extends State<HomeClock> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (homeMotion) {
      _timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    const style = TextStyle(fontSize: 15, fontWeight: FontWeight.w700);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: HubColors.edge),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        textDirection: TextDirection.ltr,
        children: [
          Text(two(now.hour), style: style),
          Opacity(
            opacity: now.second.isEven ? 1 : .25,
            child: const Text(' : ', style: style),
          ),
          Text(two(now.minute), style: style),
        ],
      ),
    );
  }
}

/// Calendar drawn as a tear-off page: month on a sand band, big day number.
/// A small dot under it means there is something today (no counter badge, so
/// it is not read as an unread message).
class CalendarButton extends StatelessWidget {
  const CalendarButton({super.key, required this.count, required this.onTap});
  final int count;
  final VoidCallback onTap;

  static const _months = [
    'كانون٢',
    'شباط',
    'آذار',
    'نيسان',
    'أيار',
    'حزيران',
    'تموز',
    'آب',
    'أيلول',
    'تشرين١',
    'تشرين٢',
    'كانون١',
  ];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Tooltip(
      message: 'التقويم',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          width: 36,
          height: 38,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: HubColors.card,
            border: Border.all(color: HubColors.edge),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                height: 12,
                color: HubColors.sand,
                alignment: Alignment.center,
                child: Text(
                  _months[now.month - 1],
                  style: TextStyle(
                    fontSize: 7,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                    color: HubColors.onSand,
                  ),
                ),
              ),
              Expanded(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Text(
                      '${now.day}',
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (count > 0)
                      Positioned(
                        bottom: 1.5,
                        child: Container(
                          width: 3.5,
                          height: 3.5,
                          decoration: BoxDecoration(
                            color: HubColors.sage,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// «مهامي»: the owner's own reminders, one per line, optionally on a shop.
/// Kept on this device only for now (no server table yet).
class HubTask {
  HubTask(this.text, this.day, {this.shopId, this.done = false});
  final String text;

  /// yyyy-mm-dd
  final String day;
  final String? shopId;
  bool done;

  Map<String, dynamic> toJson() => {
    'text': text,
    'day': day,
    'shop': shopId,
    'done': done,
  };

  static const _key = 'hub_tasks';

  static Future<List<HubTask>> load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return [];
      return [
        for (final m in jsonDecode(raw) as List)
          HubTask(
            '${m['text']}',
            '${m['day']}',
            shopId: m['shop'] as String?,
            done: m['done'] == true,
          ),
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<HubTask> all) async =>
      (await SharedPreferences.getInstance()).setString(
        _key,
        jsonEncode([for (final t in all) t.toJson()]),
      );
}
