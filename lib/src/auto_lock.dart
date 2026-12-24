import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'auth.dart';
import 'hub_prefs.dart';
import 'mfa_screens.dart';
import 'security.dart';
import 'theme.dart';
import 'tool_screens_2.dart' show pillInput;

/// «قفل تلقائي»: after [HubPrefs.lockMinutes] without a touch or a key, the
/// hub covers itself and asks for the password again (PIN/biometric later).
class AutoLock extends StatefulWidget {
  const AutoLock({super.key, required this.auth, required this.child});
  final HubAuth? auth;
  final Widget child;
  @override
  State<AutoLock> createState() => _AutoLockState();
}

class _AutoLockState extends State<AutoLock> {
  Timer? _t;
  bool _locked = false, _busy = false, _hide = true, _needsCode = false;
  String? _err;
  final _pass = TextEditingController();

  void _poke([Object? _]) {
    _t?.cancel();
    if (!HubPrefs.autoLock || widget.auth?.session == null || _locked) return;
    _t = Timer(Duration(minutes: HubPrefs.lockMinutes), () {
      if (mounted && HubPrefs.autoLock) {
        setState(() => _locked = true);
        _tryBio();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _poke();
  }

  @override
  void dispose() {
    _t?.cancel();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _tryBio() async {
    if (await HubSecurity.bio('افتح قاعدة البيانات') && mounted) _open();
  }

  /// Uncovers the hub, or asks for the second code when the session owes it
  /// (the password opens a new session, which always does).
  void _open() {
    setState(() {
      _err = null;
      _pass.clear();
      _locked = _needsCode = widget.auth?.mfa.needsCode ?? false;
    });
    _poke();
  }

  Future<void> _unlock() async {
    final auth = widget.auth;
    final email = auth?.session?.user.email;
    if (auth == null || email == null) return;
    if (HubSecurity.hasPin && HubSecurity.validPin(_pass.text)) {
      if (await HubSecurity.checkPin(_pass.text)) {
        if (mounted) _open();
        return;
      }
      setState(() => _err = 'الـ PIN غلط');
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    final e = await auth.signIn(email, _pass.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _err = e;
    });
    if (e == null) _open();
  }

  Future<String?> _code(String code) async {
    final e = await widget.auth!.enterCode(code);
    if (e == null && mounted) _open();
    return e;
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _poke,
    onPointerSignal: _poke,
    child: Stack(
      children: [
        widget.child,
        if (_locked)
          Positioned.fill(
            // Text fields need an overlay, and the navigator's is below this.
            child: Overlay.wrap(
              child: Material(
                color: HubColors.bg,
                child: _needsCode
                    ? CodeCard(
                        server: 'قاعدة البيانات',
                        onCode: _code,
                        onCancel: () => setState(() => _needsCode = false),
                        cancel: 'رجوع',
                      )
                    : Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: 380),
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.lock_outline,
                                  size: 54,
                                  color: HubColors.line,
                                ),
                                SizedBox(height: 12),
                                Text(
                                  'القاعدة مقفلة',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    color: HubColors.text,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  widget.auth?.session?.user.email ?? '',
                                  style: TextStyle(color: HubColors.label),
                                ),
                                SizedBox(height: 20),
                                TextField(
                                  controller: _pass,
                                  obscureText: _hide,
                                  onSubmitted: (_) => _unlock(),
                                  decoration:
                                      pillInput(
                                        HubSecurity.hasPin
                                            ? 'PIN أو كلمة السر'
                                            : 'كلمة السر',
                                      ).copyWith(
                                        suffixIcon: IconButton(
                                          icon: Icon(
                                            _hide
                                                ? Icons.visibility_off_outlined
                                                : Icons.visibility_outlined,
                                          ),
                                          onPressed: () =>
                                              setState(() => _hide = !_hide),
                                        ),
                                      ),
                                ),
                                if (HubSecurity.bioOn) ...[
                                  SizedBox(height: 10),
                                  TextButton.icon(
                                    onPressed: _tryBio,
                                    icon: Icon(Icons.fingerprint),
                                    label: Text('افتح بالبصمة'),
                                  ),
                                ],
                                if (_err != null) ...[
                                  SizedBox(height: 8),
                                  Text(
                                    _err!,
                                    style: TextStyle(color: HubColors.danger),
                                  ),
                                ],
                                SizedBox(height: 16),
                                SizedBox(
                                  width: double.infinity,
                                  height: 56,
                                  child: FilledButton(
                                    onPressed: _busy ? null : _unlock,
                                    child: Text(_busy ? 'لحظة…' : 'افتح'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
      ],
    ),
  );
}
