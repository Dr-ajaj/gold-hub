import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/preview_data.dart';
import 'package:gold_hub/src/shop/extra_tabs.dart';
import 'package:gold_hub/src/shop/restore.dart';
import 'package:gold_hub/src/shop_link.dart';
import 'package:gold_hub/src/theme.dart';

void main() {
  setUp(UndoStack.resetAll);

  group('diff', () {
    test('same snapshot: nothing differs', () {
      final now = previewSnapshotNow();
      expect(diffSnapshots(now, now), isEmpty);
    });

    test('plan, block, tool and staff limit differences', () {
      final lines = diffSnapshots(previewSnapshotNow(), previewBackupData(5));
      final text = lines.map((e) => '$e').toList();
      expect(text, contains('الخطة: عادية ← كاملة'));
      expect(text, contains('حد الموظفين: 1 ← بلا حد'));
      expect(text, contains('حظر staff2@example.com: محظور ← غير محظور'));
      expect(text, contains('الورشة: مفتوح ← حسب الخطة'));
    });

    test('a member added since the backup will be removed', () {
      final lines = diffSection(
        'members',
        previewSnapshotNow(),
        previewBackupData(1),
      );
      expect(lines.single.what, 'سيُزال: viewer@example.com');
    });

    test('a removed member comes back', () {
      final lines = diffSection(
        'members',
        previewBackupData(1),
        previewSnapshotNow(),
      );
      expect(lines.single.what, 'سيعود: viewer@example.com (مشاهد)');
    });

    test('old backups lack plan and tools', () {
      final old = previewBackupData(0);
      expect(hasSection(old, 'license'), isTrue);
      expect(hasSection(old, 'tools'), isFalse);
      final text = diffSnapshots(
        previewSnapshotNow(),
        old,
      ).map((e) => '$e').toList();
      expect(text, contains('أقل نسخة مسموحة: 30 ← 28'));
      expect(text.where((t) => t.startsWith('الخطة')), isEmpty);
    });
  });

  group('undo stack', () {
    UndoEntry e(String l) =>
        UndoEntry(label: l, sections: const ['app'], before: {}, after: {});

    test('undo then redo, a new change clears redo', () {
      final st = UndoStack.of('s');
      st.push(e('a'));
      st.push(e('b'));
      expect(st.takeUndo()!.label, 'b');
      expect(st.canRedo, isTrue);
      expect(st.takeRedo()!.label, 'b');
      st.takeUndo();
      st.push(e('c'));
      expect(st.canRedo, isFalse);
      expect(st.nextUndo!.label, 'c');
    });

    test('giveBack puts a failed undo back', () {
      final st = UndoStack.of('s');
      st.push(e('a'));
      final x = st.takeUndo()!;
      st.giveBack(x, wasUndo: true);
      expect(st.canUndo, isTrue);
      expect(st.canRedo, isFalse);
    });

    test('seeded from the log: only rows with before / after', () {
      final rows = previewHistory();
      final st = UndoStack.of('s');
      st.seed([for (final r in rows.reversed) ?UndoEntry.fromAudit(r)]);
      expect(st.nextUndo!.label, 'الخطة');
      expect('${st.nextUndo!.lines.single}', 'الخطة: كاملة ← عادية');
      st.seed([e('x')]); // once only
      expect(st.nextUndo!.label, 'الخطة');
    });
  });

  testWidgets('restore sheet picks the parts that differ', (t) async {
    t.view.physicalSize = const Size(420, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Set<String>? picked;
    await t.pumpWidget(
      MaterialApp(
        theme: hubTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (c) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async => picked = await showModalBottomSheet(
                    context: c,
                    isScrollControlled: true,
                    builder: (_) => RestoreSheet(
                      title: 'ترجيع',
                      now: previewSnapshotNow(),
                      target: previewBackupData(5),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('استعادة المحدد (3)'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('restore_tools')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('restorePicked')));
    await t.pumpAndSettle();
    expect(picked, {'license', 'members'});
  });

  testWidgets('backups tab in preview: kinds, restore and history', (t) async {
    t.view.physicalSize = const Size(420, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: hubTheme(),
        home: Scaffold(
          body: ShopBackupsTab(
            shop: HubShop('dar_dahab', 'دار دهب', 'SY', '', ''),
            hub: null,
            link: null,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('استعادة'), findsNWidgets(4));
    expect(find.text('تراجع'), findsNWidgets(2));
    expect(find.text('لا يمكن استعادته'), findsNWidgets(2));
    expect(find.textContaining('قبل ترجيع'), findsWidgets);
  });
}
