import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';
import 'web_passkey.dart';

/// «بصمة و PIN» + «تأكيد بالبصمة» (2026-12-10).
/// PIN: 4–6 digits, kept on this device only as a salted SHA-256.
/// Biometric: the device's own fingerprint / face (on the web: a local passkey).
class HubSecurity {
  static const _kHash = 'pin_hash', _kSalt = 'pin_salt', _kBio = 'bio_on';
  static const _kConfirm = 'secure_confirm';
  static bool hasPin = false, bioOn = false, secureConfirm = true;

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    hasPin = p.getString(_kHash) != null;
    bioOn = p.getBool(_kBio) ?? false;
    secureConfirm = p.getBool(_kConfirm) ?? true;
  }

  static String hashPin(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  static bool validPin(String pin) => RegExp(r'^\d{4,6}$').hasMatch(pin);

  static Future<void> setPin(String? pin) async {
    final p = await SharedPreferences.getInstance();
    if (pin == null) {
      await p.remove(_kHash);
      await p.remove(_kSalt);
      hasPin = false;
      return;
    }
    final r = Random.secure();
    final salt = base64Url.encode([
      for (var i = 0; i < 16; i++) r.nextInt(256),
    ]);
    await p.setString(_kSalt, salt);
    await p.setString(_kHash, hashPin(pin, salt));
    hasPin = true;
  }

  static Future<bool> checkPin(String pin) async {
    final p = await SharedPreferences.getInstance();
    final h = p.getString(_kHash), s = p.getString(_kSalt);
    return h != null && s != null && hashPin(pin, s) == h;
  }

  static Future<bool> bioAvailable() async {
    if (kIsWeb) return webBioAvailable();
    try {
      final a = LocalAuthentication();
      return await a.isDeviceSupported() && await a.canCheckBiometrics;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setBio(bool v) async {
    bioOn = v;
    await (await SharedPreferences.getInstance()).setBool(_kBio, v);
  }

  static Future<void> setSecureConfirm(bool v) async {
    secureConfirm = v;
    await (await SharedPreferences.getInstance()).setBool(_kConfirm, v);
  }

  static Future<bool> bio(String reason) async {
    if (!bioOn) return false;
    if (kIsWeb) return webBio();
    try {
      return await LocalAuthentication().authenticate(localizedReason: reason);
    } catch (_) {
      return false;
    }
  }

  /// Asks for the fingerprint (if on) or the PIN. True when nothing is set.
  static Future<bool> verify(BuildContext context, String reason) async {
    if (!hasPin && !bioOn) return true;
    if (await bio(reason)) return true;
    if (!hasPin || !context.mounted) return false;
    final pin = await askPin(context, reason);
    return pin != null && await checkPin(pin);
  }
}

/// Small dialog that asks for a PIN (digits, hidden).
Future<String?> askPin(BuildContext context, String title) async {
  final c = TextEditingController();
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: HubColors.bg,
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        obscureText: true,
        keyboardType: TextInputType.number,
        maxLength: 6,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 24, letterSpacing: 10),
        onSubmitted: (v) => Navigator.pop(ctx, v),
        decoration: InputDecoration(
          hintText: 'PIN',
          counterText: '',
          filled: true,
          fillColor: HubColors.card,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(22),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: Size(110, 46)),
          onPressed: () => Navigator.pop(ctx, c.text),
          child: Text('تمام'),
        ),
      ],
    ),
  );
  c.dispose();
  return r?.trim();
}
