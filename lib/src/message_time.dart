import 'package:material_ui/material_ui.dart';

import 'shell/ui.dart';
import 'theme.dart';
import 'widgets.dart' show FillPill, OutlinePill;

/// How long a message to a shop's owner stays (2026-12-31).

/// «ساعة»، «3 أيام»، «36 ساعة».
String minutesAr(int m) {
  if (m % 1440 == 0) {
    final d = m ~/ 1440;
    return d == 1
        ? 'يوم'
        : d == 2
        ? 'يومان'
        : d <= 10
        ? '$d أيام'
        : '$d يوماً';
  }
  final h = m ~/ 60;
  return h == 1
      ? 'ساعة'
      : h == 2
      ? 'ساعتان'
      : h <= 10
      ? '$h ساعات'
      : '$h ساعة';
}

/// «اليوم 14:05»، «غداً 09:00»، «17-01-2027 13:41».
String untilAr(DateTime at, DateTime now) {
  final l = at.toLocal();
  final days = DateTime(
    l.year,
    l.month,
    l.day,
  ).difference(DateTime(now.year, now.month, now.day)).inDays;
  return switch (days) {
    0 => 'اليوم ${hm(l)}',
    1 => 'غداً ${hm(l)}',
    _ => '${dmy(l.toIso8601String())} ${hm(l)}',
  };
}

const _quick = {'0': 0, '60': 60, '120': 120, '1440': 1440};

/// «مدة الرسالة»: none, an hour, two, a day, or a chosen number of hours or
/// days. [minutes] null = no end.
class MessageTimePicker extends StatelessWidget {
  const MessageTimePicker({
    super.key,
    required this.minutes,
    required this.onChanged,
    this.enabled = true,
  });
  final int? minutes;
  final ValueChanged<int?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final m = minutes ?? 0;
    final custom = !_quick.containsValue(m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'مدة ظهور الرسالة',
          style: mutedStyle.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        SegBar(
          keyPrefix: 'time',
          enabled: enabled,
          height: 34,
          selected: custom ? 'custom' : '$m',
          options: [
            const ('0', 'بلا نهاية'),
            const ('60', 'ساعة'),
            const ('120', 'ساعتان'),
            const ('1440', 'يوم'),
            ('custom', custom ? minutesAr(m) : 'أخرى'),
          ],
          onTap: (k) async {
            if (k != 'custom') return onChanged(k == '0' ? null : _quick[k]);
            final v = await messageTimeSheet(context, custom ? m : 180);
            if (v != null) onChanged(v);
          },
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                m == 0
                    ? 'تبقى الرسالة ظاهرة حتى تمسحها.'
                    : 'إذا أُرسلت الآن تظهر حتى ${untilAr(DateTime.now().add(Duration(minutes: m)), DateTime.now())}، ثم تختفي وحدها.',
                style: mutedStyle,
              ),
            ),
            if (custom)
              ActText(
                'تغيير',
                key: const ValueKey('timeChange'),
                onTap: !enabled
                    ? null
                    : () async {
                        final v = await messageTimeSheet(context, m);
                        if (v != null) onChanged(v);
                      },
              ),
          ],
        ),
      ],
    );
  }
}

/// The number and its unit. Null = cancelled.
Future<int?> messageTimeSheet(BuildContext context, int minutes) {
  var days = minutes % 1440 == 0;
  var n = days ? minutes ~/ 1440 : minutes ~/ 60;
  if (n < 1) n = 1;
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: HubColors.card,
    shape: RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      side: BorderSide(color: HubColors.edge),
    ),
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        final max = days ? 365 : 72;
        Widget step(String key, IconData icon, int by) => Material(
          color: Colors.transparent,
          shape: CircleBorder(side: BorderSide(color: HubColors.edge)),
          child: InkWell(
            key: ValueKey(key),
            customBorder: const CircleBorder(),
            onTap: n + by < 1 || n + by > max ? null : () => set(() => n += by),
            child: SizedBox(
              width: 46,
              height: 46,
              child: Icon(icon, size: 20, color: HubColors.text),
            ),
          ),
        );
        final total = n * (days ? 1440 : 60);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              key: const ValueKey('timeSheet'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'مدة الرسالة',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 14),
                SegBar(
                  keyPrefix: 'unit',
                  height: 34,
                  options: const [('h', 'ساعات'), ('d', 'أيام')],
                  selected: days ? 'd' : 'h',
                  onTap: (u) => set(() {
                    days = u == 'd';
                    n = n.clamp(1, days ? 365 : 72);
                  }),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    step('timeLess', Icons.remove, -1),
                    SizedBox(
                      width: 130,
                      child: Text(
                        minutesAr(total),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    step('timeMore', Icons.add, 1),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinePill(
                        'إلغاء',
                        onPressed: () => Navigator.pop(c),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FillPill(
                        'اختيار',
                        key: const ValueKey('timeDone'),
                        onPressed: () => Navigator.pop(c, total),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// «رسالة لصاحب المحل»: the words and how long they stay. Null = cancelled;
/// empty words clear the message.
Future<({String text, int? minutes})?> ownerMessageDialog(
  BuildContext context,
  String now,
) async {
  final c = TextEditingController(text: now);
  int? minutes;
  final r = await showDialog<({String text, int? minutes})>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        backgroundColor: HubColors.bg,
        title: const Text('رسالة لصاحب المحل', style: TextStyle(fontSize: 16)),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const ValueKey('ownerMessageText'),
                  controller: c,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText: 'نص الرسالة (اتركه فارغاً لمسحها)',
                  ),
                ),
                const SizedBox(height: 14),
                MessageTimePicker(
                  minutes: minutes,
                  onChanged: (v) => set(() => minutes = v),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FillPill(
            'حفظ',
            small: true,
            onPressed: () => Navigator.pop(ctx, (
              text: c.text,
              minutes: c.text.trim().isEmpty ? null : minutes,
            )),
          ),
        ],
      ),
    ),
  );
  c.dispose();
  return r;
}
