import 'package:web/web.dart' as web;

import 'update_check.dart';

/// PWA: the new files are already on the site; reloading loads them.
Future<void> installHubUpdate(
  HubUpdate u,
  void Function(double? progress) onProgress,
) async {
  web.window.location.reload();
}
