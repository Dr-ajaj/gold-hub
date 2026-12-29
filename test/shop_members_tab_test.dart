import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/hub_prefs.dart';
import 'package:gold_hub/src/shop/reset_dialogs.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:gold_hub/src/shop_screen.dart';
import 'package:gold_hub/src/theme.dart';
import 'package:gold_hub/src/shell/ui.dart';
import 'package:material_ui/material_ui.dart';

/// «الأعضاء» of one shop in preview mode (approved panel 2026-12-15).
void main() {
  Widget app(Widget child) => MaterialApp(
    theme: hubTheme(),
    home: Directionality(textDirection: TextDirection.rtl, child: child),
  );
  final shop = HubShop('dar_dahab', 'دار دهب', 'SY', '', '');

  Future<void> open(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(app(ShopScreen(shop: shop, hub: null, initialTab: 2)));
    await t.pumpAndSettle();
  }

  testWidgets('header, the 3 tabs and the members cards', (t) async {
    await open(t, const Size(1200, 1600));
    for (final l in shopTabLabels) {
      expect(
        find.descendant(of: find.byType(LineTabs), matching: find.text(l)),
        findsOneWidget,
      );
    }
    expect(find.text('دار دهب'), findsWidgets);
    expect(find.text('طلبات دخول'), findsOneWidget);
    expect(find.text('ما أكدوا إيميلهن'), findsOneWidget);
    expect(find.text('+ إضافة موظف'), findsOneWidget);
    expect(find.text('new.staff@example.com'), findsOneWidget);
    expect(find.byKey(const ValueKey('member_2')), findsOneWidget);
  });

  test('old tab numbers land on the new tabs', () {
    expect(shopTabFor(0), (0, null));
    expect(shopTabFor(1), (0, null));
    expect(shopTabFor(2), (1, null));
    expect(shopTabFor(5), (2, 2));
  });

  testWidgets('the member sheet has the role control and the password field', (
    t,
  ) async {
    await open(t, const Size(430, 1400));
    await t.ensureVisible(find.byKey(const ValueKey('member_2')));
    await t.tap(find.byKey(const ValueKey('member_2')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('memberSheet')), findsOneWidget);
    for (final k in ['owner', 'manager', 'sales', 'viewer']) {
      expect(find.byKey(ValueKey('memberRole_$k')), findsOneWidget);
    }
    final pw = find.byKey(const ValueKey('newPassword'));
    expect(pw, findsOneWidget);
    expect(t.widget<TextField>(pw).obscureText, isTrue);
    // The real e-mail state (not in «ما أكدوا إيميلهن» = confirmed), and a
    // confirmed one cannot be switched off.
    expect(find.byKey(const ValueKey('mailState')), findsOneWidget);
    expect(find.text('مؤكَّد'), findsOneWidget);
    expect(
      t.widget<Switch>(find.byKey(const ValueKey('confirmMail'))).onChanged,
      isNull,
    );
    expect(find.text('شيلو من المحل'), findsOneWidget);

    // A short password is refused in the sheet before anything is sent.
    await t.enterText(pw, '123');
    await t.ensureVisible(find.text('غيّر كلمة السر'));
    await t.tap(find.text('غيّر كلمة السر'));
    await t.pump();
    expect(find.textContaining('6 أحرف'), findsWidgets);

    // Preview refuses writes.
    await t.tap(find.byKey(const ValueKey('memberRole_viewer')));
    await t.pump();
    await t.tap(find.text('احفظ الدور'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('memberSheet')), findsNothing);
    expect(find.text('هذه معاينة، لا يوجد خادم'), findsOneWidget);
  });

  testWidgets('owner: «مدة الدخول» with a note, saved on its own', (t) async {
    await open(t, const Size(430, 1600));
    await t.ensureVisible(find.byKey(const ValueKey('member_1')));
    await t.tap(find.byKey(const ValueKey('member_1')));
    await t.pumpAndSettle();
    expect(find.text('مدة الدخول'), findsOneWidget);
    expect(find.byKey(const ValueKey('saveAccess')), findsNothing);

    // «حتى تاريخ» asks the day; then «احفظ المدة» shows.
    await t.ensureVisible(find.byKey(const ValueKey('accessKind_until')));
    await t.tap(find.byKey(const ValueKey('accessKind_until')));
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(find.textContaining('آخر يوم:'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('accessNote')), 'تجربة');
    await t.pump();
    final save = find.byKey(const ValueKey('saveAccess'));
    await t.ensureVisible(save);
    await t.tap(save);
    await t.pumpAndSettle();
    // Preview: the sheet closes and the write is refused.
    expect(find.byKey(const ValueKey('memberSheet')), findsNothing);
    expect(find.text('هذه معاينة، لا يوجد خادم'), findsOneWidget);
  });

  testWidgets('the last owner cannot be removed', (t) async {
    await open(t, const Size(430, 1400));
    await t.ensureVisible(find.byKey(const ValueKey('member_1')));
    await t.tap(find.byKey(const ValueKey('member_1')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('شيلو من المحل'));
    await t.tap(find.text('شيلو من المحل'));
    await t.pump();
    expect(find.textContaining('آخر مالك'), findsOneWidget);
    expect(find.byKey(const ValueKey('memberSheet')), findsOneWidget);
  });

  testWidgets('«حذف الحساب»: the admin\'s alone, two questions, last owner refused', (t) async {
    await open(t, const Size(430, 1600));
    await t.ensureVisible(find.byKey(const ValueKey('member_2')));
    await t.tap(find.byKey(const ValueKey('member_2')));
    await t.pumpAndSettle();
    final del = find.byKey(const ValueKey('deleteAccount'));
    expect(del, findsOneWidget);
    expect(find.text('حذف الحساب'), findsOneWidget);
    // Preview: no questions, the write is refused.
    await t.ensureVisible(del);
    await t.tap(del);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('memberSheet')), findsNothing);
    expect(find.text('هذه معاينة، لا يوجد خادم'), findsOneWidget);

    // The shop's only owner: refused in the sheet.
    await t.ensureVisible(find.byKey(const ValueKey('member_1')));
    await t.tap(find.byKey(const ValueKey('member_1')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('deleteAccount')));
    await t.tap(find.byKey(const ValueKey('deleteAccount')));
    await t.pump();
    expect(find.textContaining('آخر مالك'), findsOneWidget);
    expect(find.byKey(const ValueKey('memberSheet')), findsOneWidget);
  });

  testWidgets('«أنشئ الحساب بكلمة السر» for a member who never signed up', (
    t,
  ) async {
    await open(t, const Size(430, 1600));
    await t.ensureVisible(find.byKey(const ValueKey('member_4')));
    await t.tap(find.byKey(const ValueKey('member_4')));
    await t.pumpAndSettle();
    expect(find.textContaining('لم ينشئ حساباً في التطبيق بعد'), findsOneWidget);
    expect(find.textContaining('فلا توجد كلمة سر لتغييرها'), findsNothing);
    expect(find.byKey(const ValueKey('newPassword')), findsNothing);
    expect(find.text('غيّر كلمة السر'), findsNothing);
    final pw = find.byKey(const ValueKey('createPassword'));
    expect(pw, findsOneWidget);
    expect(t.widget<TextField>(pw).obscureText, isTrue);
    final go = find.byKey(const ValueKey('createAccount'));
    expect(find.text('أنشئ الحساب بكلمة السر'), findsOneWidget);

    // A short password is refused in the sheet before anything is sent.
    await t.enterText(pw, '12345');
    await t.ensureVisible(go);
    await t.tap(go);
    await t.pump();
    expect(find.textContaining('6 أحرف'), findsWidgets);
    expect(find.byKey(const ValueKey('memberSheet')), findsOneWidget);

    // Preview: no question, the write is refused.
    await t.enterText(pw, 'Joud-2026');
    await t.tap(go);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('memberSheet')), findsNothing);
    expect(find.text('هذه معاينة، لا يوجد خادم'), findsOneWidget);
  });

  testWidgets('a member with an account keeps «غيّر كلمة السر», no create', (
    t,
  ) async {
    await open(t, const Size(430, 1600));
    await t.ensureVisible(find.byKey(const ValueKey('member_2')));
    await t.tap(find.byKey(const ValueKey('member_2')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('createAccount')), findsNothing);
    expect(find.byKey(const ValueKey('createPassword')), findsNothing);
    expect(find.byKey(const ValueKey('newPassword')), findsOneWidget);
  });

  testWidgets('hub staff never see «أنشئ الحساب بكلمة السر»', (t) async {
    HubPrefs.admin = false;
    HubPrefs.perms = {'members.edit', 'members.block'};
    addTearDown(() {
      HubPrefs.admin = true;
      HubPrefs.perms = const <String>{};
    });
    await open(t, const Size(430, 1600));
    await t.ensureVisible(find.byKey(const ValueKey('member_4')));
    await t.tap(find.byKey(const ValueKey('member_4')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('createAccount')), findsNothing);
    expect(find.byKey(const ValueKey('createPassword')), findsNothing);
  });

  test('«أنشئ الحساب بكلمة السر» refusals in Arabic', () {
    PostgrestException ex(String code, String msg, [String? hint]) =>
        PostgrestException(message: msg, code: code, hint: hint);
    String ar(Object e) => shopError(createAccountError(e));
    expect(
      ar(ex('PGRST202', 'Could not find the function public.admin_create_member_account(p_member, p_password)')),
      'يحتاج تحديث خادم المحل v202 أولاً',
    );
    expect(ar(ex('42883', 'function public.admin_create_member_account(uuid, text) does not exist')),
        'يحتاج تحديث خادم المحل v202 أولاً');
    expect(ar(ex('22023', 'member already has an account', 'linked')), contains('غيّر كلمة السر'));
    expect(ar(ex('22023', 'account exists', 'account_exists')), contains('حساب على الخادم من قبل'));
    expect(ar(ex('42501', 'own account', 'own_account')), contains('بريدك أنت'));
    expect(ar(ex('42501', 'developer account', 'developer_account')), contains('خاص بالمطوّر'));
    expect(ar(ex('22023', 'weak_password')), contains('6 أحرف'));
    expect(ar(ex('P0002', 'member not found')), contains('لم أجده'));
    // Not a refusal of its own: unchanged.
    final other = ex('XX000', 'boom');
    expect(identical(createAccountError(other), other), isTrue);
    expect(shopError(const ShopRefusal('نص')), 'نص');
  });

  testWidgets('hub staff never see «حذف الحساب»', (t) async {
    HubPrefs.admin = false;
    HubPrefs.perms = {'members.edit', 'members.block'};
    addTearDown(() {
      HubPrefs.admin = true;
      HubPrefs.perms = const <String>{};
    });
    await open(t, const Size(430, 1600));
    await t.ensureVisible(find.byKey(const ValueKey('member_2')));
    await t.tap(find.byKey(const ValueKey('member_2')));
    await t.pumpAndSettle();
    expect(find.text('شيلو من المحل'), findsOneWidget);
    expect(find.byKey(const ValueKey('deleteAccount')), findsNothing);
  });

  testWidgets('«تصفير كامل لبيانات المحل» sits in «إجراءات حساسة»', (t) async {
    t.view.physicalSize = const Size(430, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(app(ShopScreen(shop: shop, hub: null, initialTab: 5)));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('shopReset')), findsOneWidget);
    expect(find.text('تصفير كامل لبيانات المحل'), findsOneWidget);
  });

  testWidgets('reset questions: what goes, what stays; «تصفير» typed', (t) async {
    await t.pumpWidget(app(const Scaffold(body: ShopResetIntro(shopName: 'مجوهرات الجود'))));
    expect(find.text('تصفير كامل لبيانات «مجوهرات الجود»؟'), findsOneWidget);
    expect(find.textContaining('المبيعات والمشتريات والزبائن والمستحقات والمصاريف والمخزون'), findsOneWidget);
    expect(find.textContaining('الموظفون والإعدادات'), findsOneWidget);
    expect(find.byKey(const ValueKey('resetBackupFirst')), findsOneWidget);

    await t.pumpWidget(app(const Scaffold(body: ShopResetTyped(shopName: 'مجوهرات الجود'))));
    FilledButton go() => t.widget<FilledButton>(find.byKey(const ValueKey('resetGo')));
    expect(go().onPressed, isNull);
    await t.enterText(find.byKey(const ValueKey('resetWord')), 'تصفي');
    await t.pump();
    expect(go().onPressed, isNull);
    await t.enterText(find.byKey(const ValueKey('resetWord')), ' تصفير ');
    await t.pump();
    expect(go().onPressed, isNotNull);
  });

  test('«حذف الحساب» refusals in Arabic', () {
    PostgrestException ex(String code, String msg, [String? hint]) =>
        PostgrestException(message: msg, code: code, hint: hint);
    expect(shopError(ex('22023', 'last owner', 'last_owner')), contains('آخر مالك'));
    expect(shopError(ex('42501', 'own account', 'own_account')), contains('حسابك أنت'));
    expect(shopError(ex('42501', 'developer account', 'developer_account')), contains('خاص بالمطوّر'));
    expect(
      shopError(ex('PGRST202', 'Could not find the function public.admin_delete_member_account(p_member)')),
      'حذف الحساب يحتاج تحديث خادم المحل v202 أولاً',
    );
  });

  for (final size in const [Size(600, 1400), Size(1200, 1600)]) {
    testWidgets('every old tab number renders in preview at ${size.width}', (
      t,
    ) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      for (var i = 0; i < 8; i++) {
        await t.pumpWidget(
          app(
            ShopScreen(key: ValueKey(i), shop: shop, hub: null, initialTab: i),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'tab $i');
      }
    });
  }
}
