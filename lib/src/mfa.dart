import 'package:supabase_flutter/supabase_flutter.dart';

/// Second sign-in code (TOTP) of the developer on one server (the hub's own,
/// or a shop's). The server enforces it: hub v011, shop v161.
class Mfa {
  Mfa(this.auth);
  final GoTrueClient auth;

  bool get _passed =>
      auth.mfa.getAuthenticatorAssuranceLevel().currentLevel ==
      AuthenticatorAssuranceLevels.aal2;

  /// This session still owes the code, as far as this device knows.
  bool get needsCode =>
      auth.currentSession != null &&
      !_passed &&
      _verified(auth.currentUser).isNotEmpty;

  /// Same, but asks the server (codes turned on from another device).
  Future<bool> check() async {
    if (auth.currentSession == null || _passed) return false;
    if (needsCode) return true;
    try {
      return (await phones()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static List<Factor> _verified(User? u) => [
    for (final f in u?.factors ?? const <Factor>[])
      if (f.factorType == FactorType.totp && f.status == FactorStatus.verified)
        f,
  ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  /// The phones that give codes for this account, oldest first.
  Future<List<Factor>> phones() async => _verified((await auth.getUser()).user);

  /// Null when [code] opened the session, else why not. Each phone has its
  /// own code, so every one is tried.
  Future<String?> verify(String code) => _say(() async {
    for (final f in await phones()) {
      try {
        await auth.mfa.challengeAndVerify(factorId: f.id, code: code.trim());
        return null;
      } on AuthException catch (e) {
        if (e.code != 'mfa_verification_failed') rethrow;
      }
    }
    return wrongCode;
  });

  /// Starts adding a phone; nothing changes until [confirm].
  Future<AuthMFAEnrollResponse> start(String issuer) async {
    // Attempts that were never finished.
    for (final f in (await auth.getUser()).user?.factors ?? const <Factor>[]) {
      if (f.status == FactorStatus.unverified) await auth.mfa.unenroll(f.id);
    }
    return auth.mfa.enroll(
      issuer: issuer,
      friendlyName: 'phone-${DateTime.now().millisecondsSinceEpoch}',
    );
  }

  Future<String?> confirm(String id, String code) => _say(() async {
    await auth.mfa.challengeAndVerify(factorId: id, code: code.trim());
    return null;
  });

  Future<String?> remove(String id) => _say(() async {
    await auth.mfa.unenroll(id);
    await auth.refreshSession();
    return null;
  });

  static const wrongCode = 'الرمز غير صحيح';

  static Future<String?> _say(Future<String?> Function() f) async {
    try {
      return await f();
    } catch (e) {
      return errorText(e);
    }
  }

  static String errorText(Object e) => switch (e) {
    AuthRetryableFetchException() => 'لا يوجد اتصال بالخادم',
    AuthException(code: 'mfa_verification_failed') => wrongCode,
    AuthException(statusCode: '429') => 'محاولات كثيرة، انتظر قليلاً',
    AuthException(code: 'mfa_totp_enroll_not_enabled') =>
      'رمز التحقق غير مفعّل على هذا الخادم',
    AuthException() => 'تعذّرت العملية، حاول مرة أخرى',
    _ => 'لا يوجد اتصال بالخادم',
  };
}
