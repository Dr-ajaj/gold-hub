import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/update/update_check.dart';

const _j = '''{"version":"0.0.2","build":2,"platforms":{
 "android":{"version":"0.0.2","build":2,"url":"https://x/dl/a.apk","size":10,"sha256":"ab"},
 "windows":{"version":"0.0.2","build":2,"installer_url":"https://x/dl/s.exe","url":"https://x/dl/w.zip"}}}''';

void main() {
  test('newer build offers the platform file', () {
    final u = parseHubUpdate(_j, 'android', 1)!;
    expect(u.version, '0.0.2');
    expect(u.url, 'https://x/dl/a.apk');
    expect(u.size, 10);
    expect(u.sha256, 'ab');
    expect(parseHubUpdate(_j, 'windows', 1)!.sha256, isNull);
    expect(parseHubUpdate(_j, 'windows', 1)!.url, 'https://x/dl/s.exe');
  });
  test('same or newer running build: nothing', () {
    expect(parseHubUpdate(_j, 'android', 2), isNull);
    expect(parseHubUpdate(_j, 'android', 3), isNull);
  });
  test('web falls back to top-level build', () {
    expect(parseHubUpdate(_j, 'web', 1)!.build, 2);
  });
}
