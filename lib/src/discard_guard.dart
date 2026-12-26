import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Closing a window whose text fields were changed (tap outside, back) asks
/// first. Buttons that pop the window themselves are not asked.
class DiscardGuard extends StatefulWidget {
  const DiscardGuard({super.key, required this.child});
  final Widget child;

  @override
  State<DiscardGuard> createState() => _DiscardGuardState();
}

class _DiscardGuardState extends State<DiscardGuard> {
  /// Text of each field when the window opened.
  final _initial = <TextEditingController, String>{};
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fields((c) => _initial[c] = c.text);
    });
  }

  void _fields(void Function(TextEditingController) f) {
    void visit(Element e) {
      final w = e.widget;
      if (w is EditableText && !w.readOnly) f(w.controller);
      e.visitChildren(visit);
    }

    context.visitChildElements(visit);
  }

  Future<void> _close() async {
    if (_asking) return;
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    var dirty = false;
    _fields((c) => dirty = dirty || c.text != (_initial[c] ?? ''));
    if (dirty) {
      _asking = true;
      final discard = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: HubColors.bg,
          title: Text('تجاهل التغييرات؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text('متابعة'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text('تجاهل', style: TextStyle(color: HubColors.danger)),
            ),
          ],
        ),
      );
      _asking = false;
      if (discard != true) return;
    }
    if (route?.isActive ?? false) navigator.pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _close();
    },
    child: widget.child,
  );
}
