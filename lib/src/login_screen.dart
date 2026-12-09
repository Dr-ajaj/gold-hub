import 'package:material_ui/material_ui.dart';

import 'auth.dart';
import 'theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.auth, required this.onSignedIn});
  final HubAuth? auth;
  final VoidCallback onSignedIn;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _hide = true, _busy = false, _remember = true;
  String? _error, _info;

  Future<void> _go() async {
    if (_email.text.trim().isEmpty || _pass.text.isEmpty) {
      setState(() => _error = 'اكتب الإيميل وكلمة السر');
      return;
    }
    final auth = widget.auth;
    if (auth == null) return;
    setState(() {
      _busy = true;
      _error = _info = null;
    });
    final err = await auth.signIn(_email.text, _pass.text, remember: _remember);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
    if (err == null) widget.onSignedIn();
  }

  Future<void> _forgot() async {
    if (_email.text.trim().isEmpty) {
      setState(() => _error = 'اكتب إيميلك أول، وبعدين كبسة «نسيت كلمة السر»');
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
          ? 'إذا الإيميل مسجّل، رح يوصلك رابط تغيير كلمة السر'
          : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                padding: const EdgeInsets.fromLTRB(26, 36, 26, 30),
                decoration: BoxDecoration(
                  color: HubColors.card,
                  borderRadius: BorderRadius.circular(34),
                  boxShadow: const [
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
                    const Text(
                      'قاعدة البيانات',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        color: HubColors.text,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(width: 36, height: 1, color: HubColors.line),
                        const Padding(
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
                    const SizedBox(height: 10),
                    const Text(
                      'لوحة التحكم بكل المحلات',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, color: HubColors.label),
                    ),
                    const SizedBox(height: 40),
                    _PillField(
                      icon: Icons.mail_outline,
                      hint: 'الإيميل',
                      controller: _email,
                      keyboard: TextInputType.emailAddress,
                      autofill: AutofillHints.email,
                    ),
                    const SizedBox(height: 16),
                    _PillField(
                      icon: Icons.lock_outline,
                      hint: 'كلمة السر',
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
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Checkbox(
                          value: _remember,
                          onChanged: (v) =>
                              setState(() => _remember = v ?? true),
                        ),
                        GestureDetector(
                          onTap: () => setState(() => _remember = !_remember),
                          child: const Text(
                            'تذكّرني',
                            style: TextStyle(color: HubColors.label),
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: _busy ? null : _forgot,
                          child: const Text('نسيت كلمة السر؟'),
                        ),
                      ],
                    ),
                    if (_error != null || _info != null) ...[
                      const SizedBox(height: 6),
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
                    const SizedBox(height: 22),
                    FilledButton(
                      onPressed: _busy ? null : _go,
                      child: _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: HubColors.onSand,
                              ),
                            )
                          : const Text('دخول'),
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
  const _PillField({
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
      padding: const EdgeInsets.all(5),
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
          const SizedBox(width: 14),
          Expanded(
            child: TextField(
              controller: controller,
              obscureText: obscure,
              keyboardType: keyboard,
              textDirection: TextDirection.ltr,
              autofillHints: autofill == null ? null : [autofill!],
              onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
              style: const TextStyle(color: HubColors.text, fontSize: 16),
              cursorColor: HubColors.sand,
              decoration: InputDecoration(
                hintText: hint,
                hintTextDirection: TextDirection.rtl,
                hintStyle: const TextStyle(color: HubColors.label),
                border: InputBorder.none,
                isCollapsed: true,
              ),
            ),
          ),
          ?trailing,
          if (trailing == null) const SizedBox(width: 18),
        ],
      ),
    );
  }
}
