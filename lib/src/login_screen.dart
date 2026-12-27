import 'package:material_ui/material_ui.dart';

import 'auth.dart';
import 'mfa_screens.dart';
import 'theme.dart';

class LoginScreen extends StatefulWidget {
  LoginScreen({super.key, required this.auth, required this.onSignedIn});
  final HubAuth? auth;
  final VoidCallback onSignedIn;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _codeField = TextEditingController();

  /// «أول دخول»: a one-time code from the admin instead of a password.
  bool _first = false;
  bool _hide = true, _busy = false, _remember = true;
  late bool _needsCode = widget.auth?.mfa.needsCode ?? false;
  String? _error, _info;

  Future<void> _go() async {
    if (_email.text.trim().isEmpty ||
        _pass.text.isEmpty ||
        (_first && _codeField.text.trim().isEmpty)) {
      setState(
        () => _error = _first
            ? 'اكتب الإيميل والرمز وكلمة سر جديدة'
            : 'اكتب الإيميل وكلمة السر',
      );
      return;
    }
    if (_first && _pass.text.length < 10) {
      setState(() => _error = 'اختر كلمة سر من 10 أحرف على الأقل');
      return;
    }
    final auth = widget.auth;
    if (auth == null) return;
    setState(() {
      _busy = true;
      _error = _info = null;
    });
    final err = _first
        ? await auth.firstSignIn(_email.text, _codeField.text, _pass.text)
        : await auth.signIn(_email.text, _pass.text, remember: _remember);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
      _needsCode = err == null && auth.mfa.needsCode;
      _pass.clear();
    });
    if (err == null && !_needsCode) widget.onSignedIn();
  }

  Future<String?> _code(String code) async {
    final auth = widget.auth!;
    final err = await auth.enterCode(code);
    if (!mounted) return null;
    if (err == null) {
      widget.onSignedIn();
    } else if (auth.session == null) {
      setState(() {
        _needsCode = false;
        _error = err;
      });
    }
    return err;
  }

  Future<void> _cancelCode() async {
    await widget.auth?.signOut();
    if (mounted) setState(() => _needsCode = false);
  }

  Future<void> _forgot() async {
    if (_email.text.trim().isEmpty) {
      setState(() => _error = 'اكتب بريدك أولاً، ثم اضغط «نسيت كلمة السر»');
      return;
    }
    final auth = widget.auth;
    if (auth == null) return;
    setState(() => _busy = true);
    final err = await auth.sendReset(_email.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
      _info = err == null
          ? 'إذا كان البريد مسجّلاً فسيصلك رابط تغيير كلمة السر'
          : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_needsCode) {
      return Scaffold(
        body: SafeArea(
          child: CodeCard(
            server: 'قاعدة البيانات',
            onCode: _code,
            onCancel: _cancelCode,
          ),
        ),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 460),
              child: Container(
                padding: EdgeInsets.fromLTRB(26, 36, 26, 30),
                decoration: BoxDecoration(
                  color: HubColors.card,
                  borderRadius: BorderRadius.circular(34),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 18,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'قاعدة البيانات',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        color: HubColors.text,
                      ),
                    ),
                    SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(width: 36, height: 1, color: HubColors.line),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: Icon(
                            Icons.diamond_outlined,
                            size: 14,
                            color: HubColors.sage,
                          ),
                        ),
                        Container(width: 36, height: 1, color: HubColors.line),
                      ],
                    ),
                    SizedBox(height: 10),
                    Text(
                      'لوحة التحكم بكل المحلات',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, color: HubColors.label),
                    ),
                    SizedBox(height: 40),
                    _PillField(
                      icon: Icons.mail_outline,
                      hint: 'الإيميل',
                      controller: _email,
                      keyboard: TextInputType.emailAddress,
                      autofill: AutofillHints.email,
                    ),
                    SizedBox(height: 16),
                    if (_first) ...[
                      _PillField(
                        icon: Icons.pin_outlined,
                        hint: 'الرمز الذي وصلك',
                        controller: _codeField,
                        keyboard: TextInputType.number,
                        autofill: AutofillHints.oneTimeCode,
                      ),
                      SizedBox(height: 16),
                    ],
                    _PillField(
                      icon: Icons.lock_outline,
                      hint: _first ? 'كلمة سر جديدة' : 'كلمة السر',
                      controller: _pass,
                      obscure: _hide,
                      autofill: AutofillHints.password,
                      onSubmitted: _go,
                      trailing: IconButton(
                        color: HubColors.label,
                        icon: Icon(
                          _hide
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(() => _hide = !_hide),
                      ),
                    ),
                    SizedBox(height: 10),
                    Row(
                      children: [
                        Checkbox(
                          value: _remember,
                          onChanged: (v) =>
                              setState(() => _remember = v ?? true),
                        ),
                        GestureDetector(
                          onTap: () => setState(() => _remember = !_remember),
                          child: Text(
                            'تذكّرني',
                            style: TextStyle(color: HubColors.label),
                          ),
                        ),
                        Spacer(),
                        if (!_first)
                        TextButton(
                          onPressed: _busy ? null : _forgot,
                          child: Text('نسيت كلمة السر؟'),
                        ),
                      ],
                    ),
                    if (_error != null || _info != null) ...[
                      SizedBox(height: 6),
                      Text(
                        _error ?? _info!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _error != null
                              ? HubColors.danger
                              : HubColors.sage,
                        ),
                      ),
                    ],
                    SizedBox(height: 22),
                    FilledButton(
                      onPressed: _busy ? null : _go,
                      child: _busy
                          ? SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: HubColors.onSand,
                              ),
                            )
                          : Text(_first ? 'حفظ ودخول' : 'دخول'),
                    ),
                    SizedBox(height: 8),
                    TextButton(
                      key: ValueKey('firstSignIn'),
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _first = !_first;
                              _error = _info = null;
                              _pass.clear();
                            }),
                      child: Text(
                        _first ? 'عندي كلمة سر' : 'أول دخول؟ عندي رمز',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pill field with a round icon capsule on the leading side.
class _PillField extends StatelessWidget {
  _PillField({
    required this.icon,
    required this.hint,
    required this.controller,
    this.obscure = false,
    this.keyboard,
    this.autofill,
    this.onSubmitted,
    this.trailing,
  });
  final IconData icon;
  final String hint;
  final TextEditingController controller;
  final bool obscure;
  final TextInputType? keyboard;
  final String? autofill;
  final VoidCallback? onSubmitted;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 58,
      padding: EdgeInsets.all(5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: HubColors.outline, width: 1.4),
      ),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 46,
            decoration: BoxDecoration(
              color: HubColors.line,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Icon(icon, color: HubColors.bg),
          ),
          SizedBox(width: 14),
          Expanded(
            child: TextField(
              controller: controller,
              obscureText: obscure,
              keyboardType: keyboard,
              textDirection: TextDirection.ltr,
              autofillHints: autofill == null ? null : [autofill!],
              onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
              style: TextStyle(color: HubColors.text, fontSize: 16),
              cursorColor: HubColors.sand,
              decoration: InputDecoration(
                hintText: hint,
                hintTextDirection: TextDirection.rtl,
                hintStyle: TextStyle(color: HubColors.label),
                border: InputBorder.none,
                isCollapsed: true,
              ),
            ),
          ),
          ?trailing,
          if (trailing == null) SizedBox(width: 18),
        ],
      ),
    );
  }
}
