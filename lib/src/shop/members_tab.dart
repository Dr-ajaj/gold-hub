import '../discard_guard.dart';

import 'package:material_ui/material_ui.dart';

import '../preview_data.dart';
import '../hub_prefs.dart';
import '../shop_link.dart';
import '../theme.dart';
import '../widgets.dart';
import '../shell/overview.dart' show agoAr;
import '../shell/ui.dart';
import 'shop_ui.dart';

/// «الأعضاء» of one shop: sign-ups waiting for approval, unconfirmed
/// e-mails, «ضيف عضو», and the members list. Tapping a member opens a sheet
/// to change the role, set a new password, block, disable or remove.
///
/// [link] null = preview: sample data, every write is refused.
class ShopMembersTab extends StatefulWidget {
  const ShopMembersTab({
    super.key,
    required this.link,
    required this.shopId,
    required this.members,
    required this.onChanged,
    this.busy = false,
    this.embedded = false,
    this.presence = const [],
  });

  /// Devices of the shop (`admin_presence`): online + last_seen per email.
  final List<Map<String, dynamic>> presence;

  /// Inside a page that already scrolls: a plain column.
  final bool embedded;
  final ShopLink? link;
  final String shopId;
  final List<Map<String, dynamic>> members;

  /// Reloads the shop page (members included) after a write.
  final Future<void> Function() onChanged;
  final bool busy;

  @override
  State<ShopMembersTab> createState() => _ShopMembersTabState();
}

class _ShopMembersTabState extends State<ShopMembersTab> {
  List<Map<String, dynamic>> _pending = const [], _unconfirmed = const [];
  String? _listsError;
  bool _working = false;
  final _email = TextEditingController();
  String _addRole = 'sales';

  bool get _preview => widget.link == null;

  @override
  void initState() {
    super.initState();
    _loadLists();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _loadLists() async {
    if (!HubPrefs.can('members.requests')) return;
    if (_preview) {
      setState(() {
        _pending = previewPendingUsers;
        _unconfirmed = previewUnconfirmed;
      });
      return;
    }
    final l = widget.link!;
    final r = await Future.wait<Object?>([
      l.pendingUsers().then<Object?>((v) => v, onError: (Object e) => e),
      l.unconfirmedUsers().then<Object?>((v) => v, onError: (Object e) => e),
    ]);
    if (!mounted) return;
    setState(() {
      _pending = r[0] is List ? r[0] as List<Map<String, dynamic>> : const [];
      _unconfirmed = r[1] is List
          ? [
              for (final u in r[1] as List<Map<String, dynamic>>)
                if (u['member_shop_id'] == null ||
                    '${u['member_shop_id']}' == widget.shopId)
                  u,
            ]
          : const [];
      _listsError = r[0] is List && r[1] is List
          ? null
          : 'تعذّر جلب الطلبات من الخادم';
    });
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(m), backgroundColor: HubColors.line));
  }

  /// Runs one write: preview and read-only refuse; then reloads everything
  /// and says how it went. True when it went through.
  Future<bool> _run(
    String key,
    Future<void> Function(ShopLink l) f,
    String done,
  ) async {
    if (_preview) {
      _toast('هذه معاينة، لا يوجد خادم');
      return false;
    }
    if (blockedByReadOnly(context, key)) return false;
    setState(() => _working = true);
    try {
      await f(widget.link!);
      await widget.onChanged();
      await _loadLists();
      _toast(done);
      return true;
    } catch (e) {
      _toast(shopError(e));
      return false;
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  /// The shop's owner is the admin's alone to change.
  bool _mayOpen(Map<String, dynamic> m) =>
      HubPrefs.admin ||
      m['role'] != 'owner' &&
          HubPrefs.canAny(const ['members.edit', 'members.block']);

  bool get _locked => _working || widget.busy;

  // ---------- owners ----------
  bool _isOwnerInCharge(Map<String, dynamic> m) =>
      m['role'] == 'owner' &&
      m['active'] != false &&
      m['blocked_by_developer'] != true;

  /// The only working owner of the shop: never removed, blocked, disabled
  /// or moved to another role from here.
  bool _isLastOwner(Map<String, dynamic> m) =>
      _isOwnerInCharge(m) && widget.members.where(_isOwnerInCharge).length <= 1;

  static const lastOwnerNote =
      'هذا آخر مالك فعّال في المحل. أضف مالكاً آخر أولاً، ثم يمكنك تغييره.';

  // ---------- actions ----------
  Future<void> _approve(Map<String, dynamic> p) async {
    var role = 'sales';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          backgroundColor: HubColors.bg,
          title: Text('قبول ${p['email']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              mutedText('بأي دور يدخل المحل؟'),
              SizedBox(height: 10),
              HubSeg(
                keyPrefix: 'approveRole',
                options: shopRoles.where((r) => r.$1 != 'owner').toList(),
                selected: role,
                onTap: (v) => set(() => role = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text('إلغاء'),
            ),
            ShopFillPill('قبول', onPressed: () => Navigator.pop(c, true)),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _run(
      'members.requests',
      (l) => l.approveUser('${p['id']}', '${p['email']}', widget.shopId, role),
      'قُبل ${p['email']} كـ${roleLabel(role)}',
    );
  }

  Future<void> _reject(Map<String, dynamic> p) async {
    if (_preview) return _toast('هذه معاينة، لا يوجد خادم');
    if (!await confirmDialog(
      context,
      'رفض ${p['email']}؟',
      'يُزال من قائمة الانتظار ولا يحصل على دخول للمحل.',
    )) {
      return;
    }
    await _run(
      'members.requests',
      (l) => l.rejectUser('${p['id']}', '${p['email']}'),
      'رُفض الطلب',
    );
  }

  Future<void> _add() async {
    final e = _email.text.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)) {
      _toast('اكتب إيميل صحيح');
      return;
    }
    if (_addRole == 'owner' &&
        !_preview &&
        !await confirmDialog(
          context,
          'مالك جديد؟',
          'سيحصل $e على جميع صلاحيات المالك في المحل.',
        )) {
      return;
    }
    final ok = await _run(
      'members.edit',
      (l) => l.saveMember(shopId: widget.shopId, email: e, role: _addRole),
      'أُضيف $e',
    );
    if (ok) _email.clear();
  }

  Future<void> _openMember(Map<String, dynamic> m) async {
    final act = await showModalBottomSheet<_SheetAction>(
      // A drag would skip the «تجاهل التغييرات؟» question.
      enableDrag: false,
      context: context,
      isScrollControlled: true,
      backgroundColor: HubColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => DiscardGuard(
        child: _MemberSheet(
          member: m,
          lastOwner: _isLastOwner(m),
          preview: _preview,
        ),
      ),
    );
    if (act == null || !mounted) return;
    final id = '${m['id']}', email = '${m['email']}';
    switch (act) {
      case _SaveRole(:final role):
        await _run(
          'members.edit',
          (l) => l.saveMember(
            shopId: widget.shopId,
            memberId: id,
            email: email,
            role: role,
            active: m['active'] != false,
          ),
          'أصبح ${roleLabel(role)}',
        );
      case _SetActive(:final active):
        await _run(
          'members.edit',
          (l) => l.saveMember(
            shopId: widget.shopId,
            memberId: id,
            email: email,
            role: '${m['role']}',
            active: active,
          ),
          active ? 'رجع فعّال' : 'عُطّل',
        );
      case _SetBlock(:final blocked, :final reason):
        await _run(
          'members.block',
          (l) => l.setBlocked(id, email, blocked, reason),
          blocked ? 'حُظر $email' : 'انفك الحظر',
        );
      case _SetPassword(:final password, :final confirm):
        await _run(
          'admin',
          (l) => l.setPassword(
            '${m['user_id']}',
            email,
            password,
            confirmEmail: confirm,
          ),
          confirm ? 'تغيّرت كلمة السر وتأكد الإيميل' : 'تغيّرت كلمة السر',
        );
      case _Remove():
        await _run(
          'members.block',
          (l) => l.removeMember(id, email),
          'أُزيل $email من المحل',
        );
    }
  }

  // ---------- build ----------
  bool _adding = false;

  @override
  Widget build(BuildContext context) => scrollOrColumn(widget.embedded, [
    if (_working) ...[
      LinearProgressIndicator(minHeight: 2),
      SizedBox(height: 10),
    ],
    _membersCard(),
    if (HubPrefs.can('members.requests')) _requestsCard(),
    if (_unconfirmed.isNotEmpty) _unconfirmedCard(),
  ]);

  /// (online now, last seen) of a member from the shop's devices; falls
  /// back to the last sign-in when no device of theirs is known.
  (bool, Object?) _seen(Map<String, dynamic> m) {
    final email = '${m['email']}'.toLowerCase();
    var online = false;
    DateTime? last;
    for (final p in widget.presence) {
      if ('${p['email']}'.toLowerCase() != email) continue;
      if (p['online'] == true) online = true;
      final d = DateTime.tryParse('${p['last_seen'] ?? ''}');
      if (d != null && (last == null || d.isAfter(last))) last = d;
    }
    final login = DateTime.tryParse('${m['last_login_at'] ?? ''}');
    if (login != null && (last == null || login.isAfter(last))) last = login;
    return (online, last?.toIso8601String());
  }

  /// Red = blocked, green = online now, grey = not online (or disabled).
  Color? _memberDot(Map<String, dynamic> m) => m['blocked_by_developer'] == true
      ? HubColors.danger
      : m['active'] != false && _seen(m).$1
      ? HubColors.sage
      : HubColors.outline;

  String _seenLine(Map<String, dynamic> m) {
    final (online, last) = _seen(m);
    if (online) return 'متصل الآن';
    if (last == null) return 'لم يدخل بعد';
    final ago = agoAr(DateTime.tryParse(last.toString()), DateTime.now());
    return 'آخر ظهور ${seenAt(last)}${ago == 'الآن' ? '' : ' · $ago'}';
  }

  Widget _membersCard() => Sec(
    key: ValueKey('membersCard'),
    title: 'الموظفين',
    note: '${widget.members.length}',
    children: [
      if (widget.members.isEmpty) DRow(title: 'لا يوجد موظفون'),
      for (final m in widget.members)
        DRow(
          key: ValueKey('member_${m['id']}'),
          dot: _memberDot(m),
          title: '${m['email']}',
          ltrTitle: true,
          sub: [
            roleLabel(m['role']),
            if (m['active'] == false) 'معطّل',
            if (m['blocked_by_developer'] == true) 'محظور',
            _seenLine(m),
          ].join(' · '),
          onTap: _mayOpen(m) ? () => _openMember(m) : null,
          end: [
            if (_mayOpen(m)) ActText('إدارة', onTap: () => _openMember(m)),
          ],
        ),
      if (!HubPrefs.can('members.edit'))
        ...const []
      else if (_adding)
        _addCard()
      else
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: ActText(
              '+ إضافة موظف',
              onTap: () => setState(() => _adding = true),
            ),
          ),
        ),
    ],
  );

  Widget _requestsCard() => Sec(
    key: ValueKey('pendingCard'),
    title: 'طلبات دخول',
    note: '${_pending.length}',
    children: [
      if (_listsError != null) DRow(title: _listsError!),
      if (_pending.isEmpty && _listsError == null)
        DRow(
          title: 'لا أحد بالانتظار',
          titleStyle: mutedStyle.copyWith(fontSize: 13),
        ),
      for (final p in _pending)
        DRow(
          key: ValueKey('pending_${p['id']}'),
          title: '${p['email']}',
          ltrTitle: true,
          sub: fmtDate(p['created_at']),
          end: [
            ActText(
              'رفض',
              color: HubColors.danger,
              onTap: _locked ? null : () => _reject(p),
            ),
            FillPill(
              'قبول',
              small: true,
              onPressed: _locked ? null : () => _approve(p),
            ),
          ],
        ),
    ],
  );

  Widget _unconfirmedCard() => Sec(
    key: ValueKey('unconfirmedCard'),
    title: 'ما أكدوا إيميلهن',
    note: '${_unconfirmed.length}',
    children: [
      for (final u in _unconfirmed)
        DRow(
          title: '${u['email']}',
          ltrTitle: true,
          end: [
            ActText(
              'أكّد',
              onTap: _locked
                  ? null
                  : () => _run(
                      'members.requests',
                      (l) => l.confirmEmail('${u['email']}'),
                      'تأكد إيميل ${u['email']}',
                    ),
            ),
          ],
        ),
    ],
  );

  Widget _addCard() => Padding(
    key: ValueKey('addCard'),
    padding: EdgeInsets.fromLTRB(13, 10, 13, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'موظف جديد',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        SizedBox(height: 8),
        TextField(
          key: ValueKey('addEmail'),
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(hintText: 'name@example.com'),
        ),
        SizedBox(height: 10),
        SegBar(
          keyPrefix: 'addRole',
          options: _rolesToGive,
          selected: _addRole,
          onTap: (v) => setState(() => _addRole = v),
        ),
        SizedBox(height: 10),
        Row(
          children: [
            FillPill('أضف', small: true, onPressed: _locked ? null : _add),
            SizedBox(width: 8),
            OutlinePill(
              'إلغاء',
              small: true,
              onPressed: () => setState(() => _adding = false),
            ),
          ],
        ),
      ],
    ),
  );
}

Widget _avatar(String email) => Container(
  width: 40,
  height: 40,
  alignment: Alignment.center,
  decoration: BoxDecoration(color: HubColors.bg, shape: BoxShape.circle),
  child: Text(
    email.isEmpty ? '?' : email[0].toUpperCase(),
    style: TextStyle(fontWeight: FontWeight.w700, color: HubColors.line),
  ),
);

// ---------------------------------------------------------------- sheet

List<(String, String)> get _rolesToGive => HubPrefs.admin
    ? shopRoles
    : shopRoles.where((r) => r.$1 != 'owner').toList();

sealed class _SheetAction {}

class _SaveRole extends _SheetAction {
  _SaveRole(this.role);
  final String role;
}

class _SetActive extends _SheetAction {
  _SetActive(this.active);
  final bool active;
}

class _SetBlock extends _SheetAction {
  _SetBlock(this.blocked, this.reason);
  final bool blocked;
  final String reason;
}

/// Carries the password only from the sheet to the RPC call.
class _SetPassword extends _SheetAction {
  _SetPassword(this.password, this.confirm);
  final String password;
  final bool confirm;
}

class _Remove extends _SheetAction {}

class _MemberSheet extends StatefulWidget {
  const _MemberSheet({
    required this.member,
    required this.lastOwner,
    required this.preview,
  });
  final Map<String, dynamic> member;
  final bool lastOwner;

  /// Preview: no confirmation dialogs (the write is refused anyway).
  final bool preview;
  @override
  State<_MemberSheet> createState() => _MemberSheetState();
}

class _MemberSheetState extends State<_MemberSheet> {
  late String _role = '${widget.member['role']}';
  final _pass = TextEditingController();
  late final _reason = TextEditingController(
    text: (widget.member['blocked_reason'] as String?) ?? '',
  );
  bool _confirmMail = false;
  String? _note;

  Map<String, dynamic> get m => widget.member;
  bool get _blocked => m['blocked_by_developer'] == true;
  bool get _active => m['active'] != false;
  String get _email => '${m['email']}';

  @override
  void dispose() {
    _pass.clear();
    _pass.dispose();
    _reason.dispose();
    super.dispose();
  }

  /// True (and says why) when this is the shop's last working owner.
  bool _ownerGuard() {
    if (!widget.lastOwner) return false;
    setState(() => _note = _ShopMembersTabState.lastOwnerNote);
    return true;
  }

  void _done(_SheetAction a) => Navigator.pop(context, a);

  Future<bool> _ask(String title, String body) async =>
      widget.preview || await confirmDialog(context, title, body);

  Future<void> _password() async {
    final userId = m['user_id'];
    if (userId == null) return;
    final pw = _pass.text;
    if (pw.length < adminMinPasswordLength) {
      setState(
        () => _note = 'يجب ألا تقل كلمة السر عن $adminMinPasswordLength أحرف',
      );
      return;
    }
    _pass.clear();
    if (!await _ask(
      'كلمة سر جديدة؟',
      'تبطل كلمة السر القديمة لـ $_email، ويخرج من جميع أجهزته.',
    )) {
      return;
    }
    if (mounted) _done(_SetPassword(pw, _confirmMail));
  }

  Future<void> _remove() async {
    if (_ownerGuard()) return;
    if (!await _ask(
      'تشيل $_email من المحل؟',
      'يخرج من المحل ولا يستطيع الدخول. يمكنك إضافته لاحقاً.',
    )) {
      return;
    }
    if (mounted) _done(_Remove());
  }

  Future<void> _block() async {
    if (_blocked) return _done(_SetBlock(false, ''));
    if (_ownerGuard()) return;
    if (!await _ask('تحظر $_email؟', 'لا يستطيع فتح التطبيق حتى ترفع الحظر.')) {
      return;
    }
    if (mounted) _done(_SetBlock(true, _reason.text.trim()));
  }

  Future<void> _toggleActive() async {
    if (!_active) return _done(_SetActive(true));
    if (_ownerGuard()) return;
    if (!await _ask(
      'تعطّل $_email؟',
      'يبقى في القائمة لكنه لا يستطيع الدخول حتى تفعّله.',
    )) {
      return;
    }
    if (mounted) _done(_SetActive(false));
  }

  void _saveRole() {
    if (_role == m['role']) return;
    if (m['role'] == 'owner' && _ownerGuard()) return;
    _done(_SaveRole(_role));
  }

  Widget _label(String t) => Padding(
    padding: EdgeInsets.only(top: 18, bottom: 8),
    child: Text(t, style: TextStyle(color: HubColors.label, fontSize: 14)),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
    child: SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(22, 22, 22, 22),
        child: Column(
          key: ValueKey('memberSheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _avatar(_email),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _email,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      mutedText(
                        [
                          roleLabel(m['role']),
                          if (!_active) 'معطّل',
                          if (_blocked) 'محظور',
                          m['last_login_at'] == null
                              ? 'لم يدخل بعد'
                              : 'آخر دخول ${fmtDate(m['last_login_at'])}',
                        ].join(' · '),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_note != null) ...[
              SizedBox(height: 12),
              Text(_note!, style: TextStyle(color: HubColors.danger)),
            ],
            if (HubPrefs.can('members.edit')) ...[
            _label('الدور'),
            HubSeg(
              keyPrefix: 'memberRole',
              options: _rolesToGive,
              selected: _role,
              onTap: (v) => setState(() => _role = v),
            ),
            if (_role != m['role']) ...[
              SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ShopFillPill('احفظ الدور', onPressed: _saveRole),
              ),
            ],
            ],
            if (HubPrefs.admin) ...[
            _label('كلمة سر جديدة'),
            if (m['user_id'] == null)
              mutedText(
                'لم ينشئ حساباً في التطبيق بعد، فلا توجد كلمة سر لتغييرها.',
              )
            else ...[
              TextField(
                key: ValueKey('newPassword'),
                controller: _pass,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                textDirection: TextDirection.ltr,
                decoration: ovalInput('على الأقل $adminMinPasswordLength أحرف'),
              ),
              SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: Text('أكّد بريده أيضاً')),
                  Switch(
                    key: ValueKey('confirmMail'),
                    value: _confirmMail,
                    activeTrackColor: HubColors.sage,
                    onChanged: (v) => setState(() => _confirmMail = v),
                  ),
                ],
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinePill('غيّر كلمة السر', onPressed: _password),
              ),
            ],
            ],
            if (HubPrefs.can('members.block')) ...[
            _label(_blocked ? 'محظور، والسبب' : 'سبب الحظر'),
            TextField(
              controller: _reason,
              enabled: !_blocked,
              decoration: ovalInput('مثلاً: ترك العمل'),
            ),
            ],
            SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (HubPrefs.can('members.block'))
                OutlinePill(
                  _blocked ? 'فك الحظر' : 'احظر',
                  danger: !_blocked,
                  onPressed: _block,
                ),
                if (HubPrefs.can('members.edit'))
                OutlinePill(
                  _active ? 'عطّل' : 'فعّل',
                  onPressed: _toggleActive,
                ),
                if (HubPrefs.can('members.block'))
                OutlinePill('شيلو من المحل', danger: true, onPressed: _remove),
                OutlinePill('أغلق', onPressed: () => Navigator.pop(context)),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
