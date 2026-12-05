import 'package:supabase_flutter/supabase_flutter.dart';

/// Signs in with e-mail + password, then asks the hub whether this account
/// is the developer. Anyone else is signed out straight away.
class HubAuth {
  HubAuth(this.db);
  final SupabaseClient db;

  Session? get session => db.auth.currentSession;

  Future<String?> signIn(String email, String password) async {
    try {
      await db.auth.signInWithPassword(email: email.trim().toLowerCase(), password: password);
    } on AuthException catch (e) {
      final m = e.message.toLowerCase();
      if (m.contains('invalid login')) return 'الإيميل أو كلمة السر غلط';
      if (m.contains('not confirmed')) return 'لازم تأكد إيميلك أول';
      return 'ما زبط الدخول، جرّب كمان مرة';
    } catch (_) {
      return 'ما في اتصال بالسيرفر';
    }
    if (!await isDeveloper()) {
      await db.auth.signOut();
      return 'هالحساب ما إله صلاحية';
    }
    return null;
  }

  Future<bool> isDeveloper() async {
    try {
      final r = await db.rpc('hub_whoami');
      return (r as Map)['developer'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> signOut() => db.auth.signOut();
}
