import 'package:material_ui/material_ui.dart';

import '../preview_data.dart';
import '../shop_link.dart';
import '../theme.dart';
import '../widgets.dart';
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
  });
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
          : 'ما قدرت جيب الطلبات من السيرفر';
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
  Future<bool> _run(Future<void> Function(ShopLink l) f, String done) async {
    if (_preview) {
      _toast('هي معاينة، ما في سيرفر');
      return false;
    }
    if (blockedByReadOnly(context)) return false;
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
      'هاد آخر مالك شغّال بالمحل. ضيف مالك تاني أول، وبعدين فيك تغيّرو.';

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
              mutedText('بأي دور بيدخل عالمحل؟'),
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
      (l) => l.approveUser('${p['id']}', '${p['email']}', widget.shopId, role),
      'انقبل ${p['email']} كـ${roleLabel(role)}',
    );
  }

  Future<void> _reject(Map<String, dynamic> p) async {
    if (_preview) return _toast('هي معاينة، ما في سيرفر');
    if (!await confirmDialog(
      context,
      'رفض ${p['email']}؟',
      'بينشال من قائمة الانتظار وما بياخد دخول عالمحل.',
    )) {
      return;
    }
    await _run(
      (l) => l.rejectUser('${p['id']}', '${p['email']}'),
      'انرفض الطلب',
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
          '$e رح ياخد كل صلاحيات المالك بالمحل.',
        )) {
      return;
    }
    final ok = await _run(
      (l) => l.saveMember(shopId: widget.shopId, email: e, role: _addRole),
      'انضاف $e',
    );
    if (ok) _email.clear();
  }

  Future<void> _openMember(Map<String, dynamic> m) async {
    final act = await showModalBottomSheet<_SheetAction>(
      context: context,
      isScrollControlled: true,
      backgroundColor: HubColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _MemberSheet(
        member: m,
        lastOwner: _isLastOwner(m),
        preview: _preview,
      ),
    );
    if (act == null || !mounted) return;
    final id = '${m['id']}', email = '${m['email']}';
    switch (act) {
      case _SaveRole(:final role):
        await _run(
          (l) => l.saveMember(
            shopId: widget.shopId,
            memberId: id,
            email: email,
            role: role,
            active: m['active'] != false,
          ),
          'صار ${roleLabel(role)}',
        );
      case _SetActive(:final active):
        await _run(
          (l) => l.saveMember(
            shopId: widget.shopId,
            memberId: id,
            email: email,
            role: '${m['role']}',
            active: active,
          ),
          active ? 'رجع فعّال' : 'انعطّل',
        );
      case _SetBlock(:final blocked, :final reason):
        await _run(
          (l) => l.setBlocked(id, email, blocked, reason),
          blocked ? 'انحظر $email' : 'انفك الحظر',
        );
      case _SetPassword(:final password, :final confirm):
        await _run(
          (l) => l.setPassword(
            '${m['user_id']}',
            email,
            password,
            confirmEmail: confirm,
          ),
          confirm ? 'تغيّرت كلمة السر وتأكد الإيميل' : 'تغيّرت كلمة السر',
        );
      case _Remove():
        await _run((l) => l.removeMember(id, email), 'انشال $email من المحل');
    }
  }

  // ---------- build ----------
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final wide = c.maxWidth >= 760;
      final requests = _requestsCard(), add = _addCard();
      return ListView(
        padding: EdgeInsets.all(20),
        children: [
          if (_working) ...[
            LinearProgressIndicator(minHeight: 2),
            SizedBox(height: 10),
          ],
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: requests),
                SizedBox(width: 14),
                Expanded(child: add),
              ],
            )
          else ...[
            requests,
            SizedBox(height: 14),
            add,
          ],
          SizedBox(height: 14),
          _membersCard(),
        ],
      );
    },
  );

  Widget _requestsCard() => Panel(
    key: ValueKey('pendingCard'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        cardTitle('ناطرين موافقتك', trailing: PillTag('${_pending.length}')),
        if (_listsError != null) mutedText(_listsError!),
        if (_pending.isEmpty && _listsError == null)
          mutedText('ما في حدا ناطر'),
        for (final p in _pending)
          _line(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${p['email']}',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                mutedText(fmtDate(p['created_at'])),
              ],
            ),
            [
              ShopFillPill('قبول', onPressed: _locked ? null : () => _approve(p)),
              OutlinePill(
                'رفض',
                danger: true,
                onPressed: _locked ? null : () => _reject(p),
              ),
            ],
          ),
        SizedBox(height: 16),
        cardTitle('ما أكدوا إيميلهن'),
        if (_unconfirmed.isEmpty) mutedText('كلهن مأكدين'),
        for (final u in _unconfirmed)
          _line(Text('${u['email']}', textDirection: TextDirection.ltr), [
            OutlinePill(
              'أكّد',
              onPressed: _locked
                  ? null
                  : () => _run(
                      (l) => l.confirmEmail('${u['email']}'),
                      'تأكد إيميل ${u['email']}',
                    ),
            ),
          ]),
      ],
    ),
  );

  Widget _addCard() => Panel(
    key: ValueKey('addCard'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        cardTitle('ضيف عضو'),
        mutedText('الإيميل'),
        SizedBox(height: 6),
        TextField(
          key: ValueKey('addEmail'),
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          decoration: ovalInput('name@example.com'),
        ),
        SizedBox(height: 12),
        mutedText('الدور'),
        SizedBox(height: 6),
        HubSeg(
          keyPrefix: 'addRole',
          options: shopRoles,
          selected: _addRole,
          onTap: (v) => setState(() => _addRole = v),
        ),
        SizedBox(height: 14),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ShopFillPill('ضيف', onPressed: _locked ? null : _add),
        ),
      ],
    ),
  );

  Widget _membersCard() => Panel(
    key: ValueKey('membersCard'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        cardTitle(
          'الأعضاء',
          trailing: mutedText('${widget.members.length} عضو'),
        ),
        if (widget.members.isEmpty) mutedText('ما في أعضاء'),
        for (final m in widget.members)
          InkWell(
            key: ValueKey('member_${m['id']}'),
            borderRadius: BorderRadius.circular(18),
            onTap: () => _openMember(m),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Row(
                children: [
                  _avatar('${m['email']}'),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${m['email']}',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        mutedText(
                          m['last_login_at'] == null
                              ? 'ما دخل لسا'
                              : 'آخر دخول ${fmtDate(m['last_login_at'])}',
                        ),
                      ],
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      PillTag(roleLabel(m['role'])),
                      if (m['active'] == false) PillTag('معطّل'),
                      if (m['blocked_by_developer'] == true)
                        PillTag('محظور', filled: true, color: HubColors.danger),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  Widget _line(Widget main, List<Widget> actions) => Padding(
    padding: EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(child: main),
        for (final a in actions) ...[SizedBox(width: 8), a],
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
        () => _note =
            'كلمة السر لازم تكون $adminMinPasswordLength أحرف على الأقل',
      );
      return;
    }
    _pass.clear();
    if (!await _ask(
      'كلمة سر جديدة؟',
      'كلمة السر القديمة لـ $_email بتبطل، وبيطلع من كل أجهزتو.',
    )) {
      return;
    }
    if (mounted) _done(_SetPassword(pw, _confirmMail));
  }

  Future<void> _remove() async {
    if (_ownerGuard()) return;
    if (!await _ask(
      'تشيل $_email من المحل؟',
      'بيطلع من المحل وما بيقدر يدخل. فيك ترجع تضيفو بعدين.',
    )) {
      return;
    }
    if (mounted) _done(_Remove());
  }

  Future<void> _block() async {
    if (_blocked) return _done(_SetBlock(false, ''));
    if (_ownerGuard()) return;
    if (!await _ask(
      'تحظر $_email؟',
      'ما بيقدر يفتح التطبيق لحد ما تفك الحظر.',
    )) {
      return;
    }
    if (mounted) _done(_SetBlock(true, _reason.text.trim()));
  }

  Future<void> _toggleActive() async {
    if (!_active) return _done(_SetActive(true));
    if (_ownerGuard()) return;
    if (!await _ask(
      'تعطّل $_email؟',
      'بيضل بالقائمة بس ما بيقدر يدخل لحد ما تفعّلو.',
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
                              ? 'ما دخل لسا'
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
            _label('الدور'),
            HubSeg(
              keyPrefix: 'memberRole',
              options: shopRoles,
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
            _label('كلمة سر جديدة'),
            if (m['user_id'] == null)
              mutedText('لسا ما عمل حساب بالتطبيق، فما في كلمة سر لتتغيّر.')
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
                  Expanded(child: Text('أكّد إيميلو كمان')),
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
            _label(_blocked ? 'محظور، والسبب' : 'سبب الحظر'),
            TextField(
              controller: _reason,
              enabled: !_blocked,
              decoration: ovalInput('مثلاً: ترك الشغل'),
            ),
            SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinePill(
                  _blocked ? 'فك الحظر' : 'احظر',
                  danger: !_blocked,
                  onPressed: _block,
                ),
                OutlinePill(
                  _active ? 'عطّل' : 'فعّل',
                  onPressed: _toggleActive,
                ),
                OutlinePill('شيلو من المحل', danger: true, onPressed: _remove),
                OutlinePill('سكّر', onPressed: () => Navigator.pop(context)),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
