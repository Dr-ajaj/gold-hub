import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';

/// Where the recorder writes.
Future<String> voicePath(String ext) async =>
    '${(await getTemporaryDirectory()).path}${Platform.pathSeparator}note.$ext';

Future<List<int>> voiceBytes(String path) => File(path).readAsBytes();

/// Windows cannot play from memory, so the clip goes through a file.
Future<Source> voiceSource(String base64, String mime) async {
  final f = File(
    await voicePath(mime == 'audio/mp4' ? 'play.m4a' : 'play.webm'),
  );
  await f.writeAsBytes(base64Decode(base64));
  return DeviceFileSource(f.path);
}
