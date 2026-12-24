import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'mfa.dart';

/// Signs in with e-mail + password, then asks the hub whether this account
/// is the developer. Anyone else is signed out straight away.
class HubAuth {
  HubAuth(this.db);
  final SupabaseClient db;

  /// Second sign-in code. After [signIn] ask [Mfa.needsCode]: the hub opens
  /// only once [enterCode] accepted it.
  late final mfa = Mfa(db.auth);

  Session? get session => db.auth.currentSession;

  Future<String?> signIn(
    String email,
    String password, {
    bool remember = true,
  }) async {
    try {
      await db.auth.signInWithPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
    } on AuthException catch (e) {
      final m = e.message.toLowerCase();
      if (m.contains('invalid login')) return 'الإيميل أو كلمة السر غلط';
      if (m.contains('not confirmed')) return 'يجب تأكيد بريدك أولاً';
      return 'تعذّر الدخول، حاول مرة أخرى';
    } catch (_) {
      return 'لا يوجد اتصال بالخادم';
    }
    await (await SharedPreferences.getInstance()).setBool('remember', remember);
    // The server says "not a developer" until the code is entered.
    return mfa.needsCode ? null : _onlyDeveloper();
  }

  /// Second step of [signIn].
  Future<String?> enterCode(String code) async =>
      await mfa.verify(code) ?? await _onlyDeveloper();

  Future<String?> _onlyDeveloper() async {
    if (await isDeveloper()) return null;
    await db.auth.signOut();
    return 'ليست لهذا الحساب صلاحية';
  }

  Future<bool> isDeveloper() async {
    try {
      final r = await db.rpc('hub_whoami');
      return (r as Map)['developer'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Without «تذكّرني» the saved session is dropped at the next start.
  Future<void> applyRemember() async {
    final keep =
        (await SharedPreferences.getInstance()).getBool('remember') ?? true;
    if (!keep && session != null) await db.auth.signOut();
  }

  Future<String?> sendReset(String email) async {
    try {
      await db.auth.resetPasswordForEmail(email.trim().toLowerCase());
      return null;
    } catch (_) {
      return 'تعذّر الإرسال، حاول بعد قليل';
    }
  }

  Future<void> signOut() => db.auth.signOut();
}
