import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'mfa.dart';
import 'shell/ui.dart';
import 'theme.dart';
import 'widgets.dart';

/// Rounded card of the second-code screens (same look as the login card).
class MfaCard extends StatelessWidget {
  const MfaCard({
    super.key,
    required this.title,
    required this.server,
    required this.children,
  });
  final String title, server;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          padding: const EdgeInsets.fromLTRB(26, 36, 26, 30),
          decoration: BoxDecoration(
            color: HubColors.card,
            borderRadius: BorderRadius.circular(34),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: HubColors.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                server,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: HubColors.label),
              ),
              const SizedBox(height: 26),
              ...children,
            ],
          ),
        ),
      ),
    ),
  );
}

/// Six digits in one pill, the error under it and the button.
class CodeForm extends StatefulWidget {
  const CodeForm({super.key, required this.button, required this.onCode});
  final String button;

  /// Null = accepted, else the text to show.
  final Future<String?> Function(String code) onCode;

  @override
  State<CodeForm> createState() => _CodeFormState();
}

class _CodeFormState extends State<CodeForm> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_busy) return;
    if (_code.text.length != 6) {
      setState(() => _error = 'الرمز 6 أرقام');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final e = await widget.onCode(_code.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = e;
      _code.clear();
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        height: 58,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: HubColors.outline, width: 1.4),
        ),
        child: TextField(
          key: const ValueKey('mfaCode'),
          controller: _code,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          onSubmitted: (_) => _go(),
          style: TextStyle(
            color: HubColors.text,
            fontSize: 24,
            letterSpacing: 10,
          ),
          decoration: InputDecoration(
            hintText: '000000',
            hintStyle: TextStyle(color: HubColors.outline),
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            isCollapsed: true,
          ),
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: 10),
        Text(
          _error!,
          textAlign: TextAlign.center,
          style: TextStyle(color: HubColors.danger),
        ),
      ],
      const SizedBox(height: 22),
      FilledButton(
        onPressed: _busy ? null : _go,
        child: Text(_busy ? 'لحظة…' : widget.button),
      ),
    ],
  );
}

/// «رمز التحقق» after the password.
class CodeCard extends StatelessWidget {
  const CodeCard({
    super.key,
    required this.server,
    required this.onCode,
    required this.onCancel,
    this.cancel = 'تسجيل الخروج',
  });
  final String server;
  final Future<String?> Function(String code) onCode;
  final VoidCallback onCancel;
  final String cancel;

  @override
  Widget build(BuildContext context) => MfaCard(
    title: 'رمز التحقق',
    server: server,
    children: [
      CodeForm(button: 'تأكيد', onCode: onCode),
      const SizedBox(height: 8),
      TextButton(onPressed: onCancel, child: Text(cancel)),
    ],
  );
}

/// The phones that give codes for [server]: add one, remove one.
class MfaScreen extends StatefulWidget {
  const MfaScreen({
    super.key,
    required this.server,
    required this.mfa,
    this.onChanged,
  });
  final String server;
  final Mfa mfa;

  /// The session changed (a shop's is saved by its link).
  final Future<void> Function()? onChanged;

  @override
  State<MfaScreen> createState() => _MfaScreenState();
}

const _ordinals = ['الأول', 'الثاني', 'الثالث', 'الرابع', 'الخامس'];
String phoneName(int i) =>
    'الجهاز ${i < _ordinals.length ? _ordinals[i] : i + 1}';

class _MfaScreenState extends State<MfaScreen> {
  /// (id, created at) of each phone; null while loading.
  List<(String, DateTime)>? _phones;
  ({String id, String uri, String secret})? _adding;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await widget.mfa.phones();
      if (mounted) {
        setState(() => _phones = [for (final f in l) (f.id, f.createdAt)]);
      }
    } catch (e) {
      if (mounted) setState(() => _error = Mfa.errorText(e));
    }
  }

  Future<void> _add() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await widget.mfa.start(widget.server);
      _adding = (id: r.id, uri: r.totp!.uri, secret: r.totp!.secret);
    } catch (e) {
      _error = Mfa.errorText(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<String?> _confirm(String code) async {
    final e = await widget.mfa.confirm(_adding!.id, code);
    if (e != null) return e;
    await widget.onChanged?.call();
    _adding = null;
    await _load();
    return null;
  }

  Future<void> _remove(int i) async {
    final last = _phones!.length == 1;
    if (!await confirmDialog(
      context,
      'إزالة ${phoneName(i)}؟',
      last ? 'سيتوقف رمز التحقق على ${widget.server}.' : widget.server,
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    final e = await widget.mfa.remove(_phones![i].$1);
    if (e == null) await widget.onChanged?.call();
    await _load();
    if (mounted) {
      setState(() {
        _busy = false;
        _error = e;
      });
    }
  }

  List<Widget> _list() => [
    for (final (i, p) in _phones!.indexed) ...[
      DRow(
        title: phoneName(i),
        sub: fmtDate(p.$2.toIso8601String()),
        end: [
          OutlinePill(
            'إزالة',
            small: true,
            danger: true,
            onPressed: _busy ? null : () => _remove(i),
          ),
        ],
      ),
      Divider(height: 1, color: HubColors.edge),
    ],
    if (_error != null) ...[
      const SizedBox(height: 10),
      Text(
        _error!,
        textAlign: TextAlign.center,
        style: TextStyle(color: HubColors.danger),
      ),
    ],
    const SizedBox(height: 22),
    FilledButton(
      onPressed: _busy ? null : _add,
      child: Text(_phones!.isEmpty ? 'تفعيل' : 'إضافة جهاز'),
    ),
  ];

  List<Widget> _enroll() => [
    Center(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
        ),
        child: QrImageView(
          data: _adding!.uri,
          size: 176,
          padding: EdgeInsets.zero,
        ),
      ),
    ),
    const SizedBox(height: 14),
    TextButton.icon(
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: _adding!.secret));
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('نُسخ المفتاح')));
      },
      icon: const Icon(Icons.copy, size: 18),
      label: const Text('نسخ المفتاح'),
    ),
    const SizedBox(height: 14),
    CodeForm(key: ValueKey(_adding!.id), button: 'تفعيل', onCode: _confirm),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: _phones == null
        ? Center(
            child: _error == null
                ? const CircularProgressIndicator()
                : Text(_error!, style: TextStyle(color: HubColors.danger)),
          )
        : MfaCard(
            title: _adding == null ? 'رمز التحقق' : 'تفعيل رمز التحقق',
            server: _adding == null
                ? widget.server
                : '${widget.server} · ${phoneName(_phones!.length)}',
            children: _adding == null ? _list() : _enroll(),
          ),
  );
}
