import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../theme.dart';
import '../widgets.dart';
import 'installer.dart';
import 'update_check.dart';

/// Small (optional) update offer at the top of the home screen. Hidden when
/// up to date; never blocks the app.
class UpdateBanner extends StatefulWidget {
  const UpdateBanner({super.key});

  @override
  State<UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends State<UpdateBanner> {
  HubUpdate? _update;
  bool _busy = false;
  double? _progress;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (previewScreen == 'update') {
      _update = const HubUpdate(version: '0.0.2', build: 2);
    } else if (previewScreen.isEmpty) {
      checkHubUpdate().then((u) {
        if (mounted) setState(() => _update = u);
      });
    }
  }

  Future<void> _install() async {
    setState(() {
      _busy = true;
      _error = null;
      _progress = null;
    });
    try {
      await installHubUpdate(_update!, (p) {
        if (mounted) setState(() => _progress = p);
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'ما زبط التنزيل، جرّب كمان مرة');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = _update;
    if (u == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.system_update_outlined, color: HubColors.line),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'في تحديث جديد',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        _error ?? 'الإصدار ${u.version}',
                        textDirection: _error == null
                            ? TextDirection.rtl
                            : null,
                        style: TextStyle(
                          color: _error == null
                              ? HubColors.label
                              : HubColors.danger,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 120,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                    ),
                    onPressed: _busy ? null : _install,
                    child: Text(_busy ? 'عم ينزل…' : 'حدّث'),
                  ),
                ),
              ],
            ),
            if (_busy) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: _progress,
                  minHeight: 6,
                  color: HubColors.line,
                  backgroundColor: HubColors.bg,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
