import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gold_hub/src/push_setup.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('secret is 32 random bytes, base64url, no padding', () {
    final s = newPushSecret();
    expect(s.length, 43);
    expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(s), isTrue);
    expect(base64Url.decode('$s='), hasLength(32));
    expect(newPushSecret(), isNot(s));
  });

  test('same random source gives the same secret (seeded)', () {
    expect(newPushSecret(Random(7)), newPushSecret(Random(7)));
  });

  test('hash matches the push function (sha256 hex)', () {
    expect(
      pushSecretHash('abc'),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
    expect(
      RegExp(r'^[0-9a-f]{64}$').hasMatch(pushSecretHash(newPushSecret())),
      isTrue,
    );
  });

  test('push url points at the hub push function', () {
    expect(hubPushUrl, endsWith('/functions/v1/push'));
    expect(hubPushUrl, startsWith('https://'));
  });

  test('missing shop function is recognised', () {
    expect(
      isMissingShopFunction(
        const PostgrestException(message: 'x', code: 'PGRST202'),
      ),
      isTrue,
    );
    expect(
      isMissingShopFunction(
        const PostgrestException(message: 'x', code: '42883'),
      ),
      isTrue,
    );
    expect(
      isMissingShopFunction(
        const PostgrestException(message: 'developer only', code: '42501'),
      ),
      isFalse,
    );
    expect(isMissingShopFunction(Exception('net')), isFalse);
  });

  test('messages for each outcome', () {
    expect(
      const PushSetupResult(PushSetupStatus.done, 'دار دهب').message,
      contains('رُبطت الإشعارات'),
    );
    expect(
      const PushSetupResult(PushSetupStatus.needsShopUpdate, 'دار دهب').message,
      contains('يحتاج إلى التحديث'),
    );
    expect(
      const PushSetupResult(PushSetupStatus.notConnected, 'دار دهب').message,
      contains('غير متصل'),
    );
    final f = const PushSetupResult(PushSetupStatus.failed, 'دار دهب', 'سبب');
    expect(f.message, contains('تعذّر'));
    expect(f.message, contains('(سبب)'));
    expect(f.ok, isFalse);
    expect(const PushSetupResult(PushSetupStatus.done, 'x').ok, isTrue);
  });
}
