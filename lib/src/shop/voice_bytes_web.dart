import 'package:audioplayers/audioplayers.dart';
import 'package:http/http.dart' as http;

/// The browser keeps the recording in memory; no path is needed.
Future<String> voicePath(String ext) async => '';

/// [path] is the recording's `blob:` address.
Future<List<int>> voiceBytes(String path) async =>
    (await http.get(Uri.parse(path))).bodyBytes;

Future<Source> voiceSource(String base64, String mime) async =>
    UrlSource('data:$mime;base64,$base64');
