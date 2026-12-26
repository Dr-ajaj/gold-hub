import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: HubColors.card,
        shape: StadiumBorder(side: BorderSide(color: HubColors.edge)),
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
                      child: CustomPaint(painter: _Dots(_c, color)),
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

/// Calendar with today's number and a circle counting today's changes.
class CalendarButton extends StatelessWidget {
  const CalendarButton({super.key, required this.count, required this.onTap});
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'اليوم',
    child: InkResponse(
      onTap: onTap,
      radius: 24,
      child: SizedBox(
        width: 40,
        height: 36,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Center(
              child: Icon(
                Icons.calendar_today_outlined,
                size: 26,
                color: HubColors.label,
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 12,
              child: Text(
                '${DateTime.now().day}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (count > 0)
              Positioned(
                left: 0,
                top: -1,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 16),
                  height: 16,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: HubColors.sand,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    count > 99 ? '99+' : '$count',
                    style: TextStyle(
                      fontSize: 9.5,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      color: HubColors.onSand,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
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
