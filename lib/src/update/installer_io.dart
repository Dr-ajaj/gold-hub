import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import 'update_check.dart';

/// Android: download the APK and hand it to the system installer (updates in
/// place: same app id, same signing key). Windows: download the setup .exe,
/// run it silently with /RELAUNCH=1 (installer.iss restarts the app) and exit.
/// macOS / no file: open the download page.
Future<void> installHubUpdate(
  HubUpdate u,
  void Function(double? progress) onProgress,
) async {
  final url = u.url;
  final path = Uri.tryParse(url ?? '')?.path.toLowerCase() ?? '';
  final android =
      defaultTargetPlatform == TargetPlatform.android && path.endsWith('.apk');
  final windows =
      defaultTargetPlatform == TargetPlatform.windows && path.endsWith('.exe');
  if (url == null || !(android || windows)) {
    await launchUrl(Uri.parse(siteBase), mode: LaunchMode.externalApplication);
    return;
  }
  final dir = Directory(
    '${(await getTemporaryDirectory()).path}${Platform.pathSeparator}hub-updates',
  )..createSync(recursive: true);
  final file = File(
    '${dir.path}${Platform.pathSeparator}${Uri.parse(url).pathSegments.last}',
  );
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final res = await (await client.getUrl(Uri.parse(url))).close();
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
    final total = u.size ?? (res.contentLength > 0 ? res.contentLength : null);
    final sink = file.openWrite();
    var got = 0;
    await for (final c in res) {
      sink.add(c);
      got += c.length;
      onProgress(total == null ? null : (got / total).clamp(0, 1).toDouble());
    }
    await sink.close();
    if (u.size != null && file.lengthSync() != u.size) {
      throw const FileSystemException('لم يكتمل تنزيل الملف');
    }
    final want = u.sha256;
    if (want != null &&
        '${await sha256.bind(file.openRead()).first}' != want.toLowerCase()) {
      file.deleteSync();
      throw const FileSystemException('الملف غير مطابق للإصدار المنشور');
    }
  } finally {
    client.close(force: true);
  }
  if (android) {
    await OpenFilex.open(
      file.path,
      type: 'application/vnd.android.package-archive',
    );
  } else {
    await Process.start(file.path, const [
      '/VERYSILENT',
      '/SUPPRESSMSGBOXES',
      '/NORESTART',
      '/CLOSEAPPLICATIONS',
      '/RELAUNCH=1',
    ], mode: ProcessStartMode.detached);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    exit(0);
  }
}
