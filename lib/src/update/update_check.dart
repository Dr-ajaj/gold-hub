import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../config.dart';

/// A newer release published in `<siteBase>latest.json` for this platform.
/// Small (optional) update only: the app keeps working, a banner offers it.
@immutable
class HubUpdate {
  const HubUpdate({
    required this.version,
    required this.build,
    this.url,
    this.size,
    this.sha256,
  });
  final String version;
  final int build;

  /// Direct file for this platform (Android .apk, Windows setup .exe, macOS
  /// .zip); null on the web (the PWA reloads itself).
  final String? url;
  final int? size;

  /// SHA-256 of the file (hex) when latest.json has it.
  final String? sha256;
}

int _int(Object? v) =>
    v is num ? v.toInt() : int.tryParse('${v ?? ''}'.trim()) ?? 0;

/// `android` / `windows` / `macos` / `web` (others: none).
String? hubPlatformKey() {
  if (kIsWeb) return 'web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.windows => 'windows',
    TargetPlatform.macOS => 'macos',
    _ => null,
  };
}

/// Pure: the update in [json] newer than [currentBuild], or null.
HubUpdate? parseHubUpdate(String json, String platform, int currentBuild) {
  final j = (jsonDecode(json) as Map).cast<String, Object?>();
  final p = ((j['platforms'] as Map?)?[platform] as Map?)
      ?.cast<String, Object?>();
  final build = _int(p?['build'] ?? j['build']);
  if (build <= currentBuild || currentBuild <= 0) return null;
  final size = _int(p?['size']);
  return HubUpdate(
    version: '${p?['version'] ?? j['version'] ?? ''}',
    build: build,
    url: (p?['installer_url'] ?? p?['url']) as String?,
    size: size > 0 ? size : null,
    sha256: p?['sha256'] as String?,
  );
}

/// Reads latest.json; null when up to date, offline, or nothing published.
Future<HubUpdate?> checkHubUpdate() async {
  final platform = hubPlatformKey();
  if (platform == null) return null;
  try {
    final info = await PackageInfo.fromPlatform();
    final res = await http
        .get(
          Uri.parse(
            '${siteBase}latest.json?t=${DateTime.now().millisecondsSinceEpoch}',
          ),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    return parseHubUpdate(
      utf8.decode(res.bodyBytes),
      platform,
      int.tryParse(info.buildNumber) ?? 0,
    );
  } catch (_) {
    return null;
  }
}
