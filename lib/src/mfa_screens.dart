import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Second sign-in code of the developer (preview only, not wired yet).
class MfaCard extends StatelessWidget {
  const MfaCard({super.key, required this.title, required this.server, required this.children});
  final String title, server;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Container(
              padding: const EdgeInsets.fromLTRB(26, 36, 26, 30),
              decoration: BoxDecoration(color: HubColors.card, borderRadius: BorderRadius.circular(34)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: HubColors.text),
                  ),
                  const SizedBox(height: 6),
                  Text(server, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: HubColors.label)),
                  const SizedBox(height: 26),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Six digits in one pill.
class CodeField extends StatelessWidget {
  const CodeField({super.key, this.controller});
  final TextEditingController? controller;

  @override
  Widget build(BuildContext context) => Container(
    height: 58,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: HubColors.outline, width: 1.4),
    ),
    child: TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      maxLength: 6,
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      style: TextStyle(color: HubColors.text, fontSize: 24, letterSpacing: 10),
      decoration: InputDecoration(
        counterText: '',
        hintText: '000000',
        hintStyle: TextStyle(color: HubColors.outline),
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        isCollapsed: true,
      ),
    ),
  );
}
