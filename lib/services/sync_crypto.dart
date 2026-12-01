import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

/// End-to-end encryption for the Google Drive backup.
///
/// The key is derived on the phone from the user's passphrase with
/// PBKDF2-HMAC-SHA256, and data is sealed with AES-256-GCM. Google only ever
/// stores the encrypted envelope.
class SyncCrypto {
  SyncCrypto._();

  static const format = 'bloom-sync-encrypted';
  static const iterations = 120000;

  static final _aes = AesGcm.with256bits();

  static List<int> randomBytes(int n) {
    final r = Random.secure();
    return List<int>.generate(n, (_) => r.nextInt(256));
  }

  static Future<List<int>> deriveKey(String passphrase, List<int> salt,
      {int iterations = SyncCrypto.iterations}) async {
    final kdf = Pbkdf2.hmacSha256(iterations: iterations, bits: 256);
    final key = await kdf.deriveKeyFromPassword(password: passphrase, nonce: salt);
    return key.extractBytes();
  }

  static Future<Map<String, dynamic>> seal(
    String plainText, {
    required List<int> key,
    required List<int> salt,
    int iterations = SyncCrypto.iterations,
  }) async {
    final box = await _aes.encrypt(utf8.encode(plainText), secretKey: SecretKey(key));
    return {
      'format': format,
      'v': 1,
      'kdf': 'pbkdf2-sha256',
      'iterations': iterations,
      'salt': base64Encode(salt),
      'nonce': base64Encode(box.nonce),
      'mac': base64Encode(box.mac.bytes),
      'data': base64Encode(box.cipherText),
      'updated': DateTime.now().toUtc().toIso8601String(),
    };
  }

  /// Throws [SecretBoxAuthenticationError] if the key (passphrase) is wrong.
  static Future<String> open(Map<String, dynamic> envelope, List<int> key) async {
    final box = SecretBox(
      base64Decode(envelope['data'] as String),
      nonce: base64Decode(envelope['nonce'] as String),
      mac: Mac(base64Decode(envelope['mac'] as String)),
    );
    final bytes = await _aes.decrypt(box, secretKey: SecretKey(key));
    return utf8.decode(bytes);
  }

  static List<int> saltOf(Map<String, dynamic> envelope) =>
      base64Decode(envelope['salt'] as String);

  static int iterationsOf(Map<String, dynamic> envelope) =>
      envelope['iterations'] is int ? envelope['iterations'] as int : iterations;
}
