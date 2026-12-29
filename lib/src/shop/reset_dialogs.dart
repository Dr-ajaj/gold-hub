/// «تصفير كامل لبيانات المحل» (shop server v202, the developer's alone):
/// the two questions before the shop server's `storage_reset`. The first
/// names the shop, says what goes and what stays, and offers a full copy
/// first; the second wants «تصفير» typed.
library;

import 'package:material_ui/material_ui.dart';

import '../shop_link.dart' show shopResetTyped;
import '../theme.dart';

/// What the first question's answer was.
enum ShopResetStep { backupFirst, noBackup }

/// What goes in a full reset, as the shop app says it.
const shopResetGoes =
    'المبيعات والمشتريات والزبائن والمستحقات والمصاريف والمخزون، ومعها الورشة والطلبات وسجل نشاط المحل';

/// What stays.
const shopResetStays = 'المحل نفسه والموظفون والإعدادات والترخيص';

TextStyle get _body =>
    TextStyle(fontSize: 13.5, height: 1.6, color: HubColors.text);

Widget _line(String head, String text, Color color) => Padding(
  padding: const EdgeInsets.only(top: 10),
  child: Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '$head ',
          style: TextStyle(color: color, fontWeight: FontWeight.w700),
        ),
        TextSpan(text: text),
      ],
    ),
    style: _body,
  ),
);

/// Step 1: what goes, what stays, and a copy first.
class ShopResetIntro extends StatelessWidget {
  const ShopResetIntro({super.key, required this.shopName});
  final String shopName;

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('resetIntro'),
    backgroundColor: HubColors.bg,
    title: Text(
      'تصفير كامل لبيانات «$shopName»؟',
      style: const TextStyle(fontSize: 16),
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _line('يُمسح نهائياً:', shopResetGoes, HubColors.danger),
        _line('يبقى:', shopResetStays, HubColors.sage),
        _line(
          'قبلها:',
          'ننصح بحفظ نسخة كاملة من بيانات المحل على جهازك. لا تُستعاد البيانات إلا منها.',
          HubColors.warn,
        ),
      ],
    ),
    actionsOverflowDirection: VerticalDirection.up,
    actionsOverflowButtonSpacing: 4,
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      TextButton(
        key: const ValueKey('resetNoBackup'),
        onPressed: () => Navigator.pop(context, ShopResetStep.noBackup),
        style: TextButton.styleFrom(foregroundColor: HubColors.danger),
        child: const Text('تابع دون نسخة'),
      ),
      FilledButton(
        key: const ValueKey('resetBackupFirst'),
        onPressed: () => Navigator.pop(context, ShopResetStep.backupFirst),
        child: const Text('احفظ نسخة ثم تابع'),
      ),
    ],
  );
}

/// Step 2: «تصفير» typed before the button wakes up.
class ShopResetTyped extends StatefulWidget {
  const ShopResetTyped({super.key, required this.shopName, this.initial = ''});
  final String shopName;

  /// Previews only: the text already typed.
  final String initial;

  @override
  State<ShopResetTyped> createState() => _ShopResetTypedState();
}

class _ShopResetTypedState extends State<ShopResetTyped> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  bool get _ok => _c.text.trim() == shopResetTyped;

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('resetTyped'),
    backgroundColor: HubColors.bg,
    title: const Text('تأكيد أخير', style: TextStyle(fontSize: 16)),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'تُمسح بيانات «${widget.shopName}» الآن ولا رجوع. اكتب «$shopResetTyped» للتأكيد.',
          style: _body,
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('resetWord'),
          controller: _c,
          autofocus: true,
          textAlign: TextAlign.center,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: shopResetTyped,
            border: const OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(999)),
            ),
            isDense: true,
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        key: const ValueKey('resetGo'),
        onPressed: _ok ? () => Navigator.pop(context, true) : null,
        style: FilledButton.styleFrom(
          backgroundColor: HubColors.danger,
          foregroundColor: HubColors.onSand,
        ),
        child: const Text('صفّر نهائياً'),
      ),
    ],
  );
}
