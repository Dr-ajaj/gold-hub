import 'dart:io';

import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

/// Saves [text] as a file and opens its folder. Returns the path.
Future<String> saveTextFile(String name, String text) async {
  final dir =
      await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
  final f = File('${dir.path}${Platform.pathSeparator}$name');
  await f.writeAsString(text);
  try {
    await OpenFilex.open(dir.path);
  } catch (_) {}
  return f.path;
}
