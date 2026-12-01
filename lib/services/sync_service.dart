import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../data/cycle_store.dart';
import 'sync_crypto.dart';

enum SyncState {
  /// No Google client ID in this build.
  notConfigured,
  signedOut,

  /// Signed in, waiting for the backup passphrase.
  needsPassphrase,

  /// Google needs the user to grant Drive access again.
  needsAuthorization,
  idle,
  syncing,
  error,
}

class WrongPassphrase implements Exception {
  const WrongPassphrase();
}

/// Encrypted backup & sync through the hidden app folder of the user's own
/// Google Drive. Each phone downloads the latest copy, merges it day by day
/// (newest change wins) and uploads the result.
class SyncService extends ChangeNotifier with WidgetsBindingObserver {
  SyncService(this.store);

  static const _scope = 'https://www.googleapis.com/auth/drive.appdata';
  static const _fileName = 'bloom-sync.json';
  static const _kEmail = 'bloom.sync.email';
  static const _kKey = 'bloom.sync.key';
  static const _kSalt = 'bloom.sync.salt';
  static const _kIter = 'bloom.sync.iterations';
  static const _kLast = 'bloom.sync.last';

  final CycleStore store;

  SyncState state = googleWebClientId.isEmpty ? SyncState.notConfigured : SyncState.signedOut;
  String? email;
  String? errorMessage;
  DateTime? lastSync;

  /// True when a backup already exists in Drive (affects the passphrase screen).
  bool remoteExists = false;

  GoogleSignInAccount? _account;
  SharedPreferences? _prefs;
  List<int>? _key;
  List<int>? _salt;
  int _iterations = SyncCrypto.iterations;
  int _syncedRevision = -1;
  Timer? _debounce;
  bool _started = false;
  static bool _signInInitialized = false;

  bool get configured => state != SyncState.notConfigured;

  bool get ready => state == SyncState.idle || state == SyncState.syncing || state == SyncState.error;

  void _set(SyncState s, {String? error}) {
    state = s;
    errorMessage = error;
    notifyListeners();
  }

  // ------------------------------------------------------------ lifecycle

  Future<void> start() async {
    if (!configured || _started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    store.addListener(_onStoreChanged);
    final prefs = _prefs = await SharedPreferences.getInstance();
    email = prefs.getString(_kEmail);
    final k = prefs.getString(_kKey);
    final s = prefs.getString(_kSalt);
    if (k != null && s != null) {
      _key = base64Decode(k);
      _salt = base64Decode(s);
      _iterations = prefs.getInt(_kIter) ?? SyncCrypto.iterations;
    }
    final last = prefs.getInt(_kLast);
    if (last != null) lastSync = DateTime.fromMillisecondsSinceEpoch(last);
    try {
      await _initSignIn();
      if (email == null) return;
      _account = await GoogleSignIn.instance.attemptLightweightAuthentication();
      if (_account == null) {
        _set(SyncState.needsAuthorization);
        return;
      }
      if (_key == null) {
        _set(SyncState.needsPassphrase);
        return;
      }
      _set(SyncState.idle);
      await syncNow();
    } catch (e) {
      _set(SyncState.error, error: _describe(e));
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    if (_started) {
      WidgetsBinding.instance.removeObserver(this);
      store.removeListener(_onStoreChanged);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed && ready) syncNow();
  }

  void _onStoreChanged() {
    if (!ready || store.localRevision == _syncedRevision) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 4), syncNow);
  }

  Future<void> _initSignIn() async {
    if (_signInInitialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: googleWebClientId);
    _signInInitialized = true;
  }

  // ------------------------------------------------------------ account

  /// Interactive sign-in + Drive permission. Call from a button.
  Future<void> signIn() async {
    if (!configured) return;
    try {
      await _initSignIn();
      final account = await GoogleSignIn.instance.authenticate(scopeHint: const [_scope]);
      await account.authorizationClient.authorizeScopes(const [_scope]);
      _account = account;
      email = account.email;
      await _prefs?.setString(_kEmail, account.email);
      final envelope = await _downloadEnvelope();
      remoteExists = envelope != null;
      if (_key != null) {
        _set(SyncState.idle);
        await syncNow();
      } else {
        _set(SyncState.needsPassphrase);
      }
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        _set(email == null ? SyncState.signedOut : state);
      } else {
        _set(SyncState.error, error: _describe(e));
      }
    } catch (e) {
      _set(SyncState.error, error: _describe(e));
    }
  }

  /// Sets the passphrase. If a backup exists it must match it.
  /// Throws [WrongPassphrase] if it doesn't.
  Future<void> setPassphrase(String passphrase) async {
    final envelope = await _downloadEnvelope();
    List<int> salt;
    int iterations;
    if (envelope != null) {
      salt = SyncCrypto.saltOf(envelope);
      iterations = SyncCrypto.iterationsOf(envelope);
    } else {
      salt = SyncCrypto.randomBytes(16);
      iterations = SyncCrypto.iterations;
    }
    final key = await SyncCrypto.deriveKey(passphrase, salt, iterations: iterations);
    if (envelope != null) {
      try {
        await SyncCrypto.open(envelope, key);
      } catch (_) {
        throw const WrongPassphrase();
      }
    }
    _key = key;
    _salt = salt;
    _iterations = iterations;
    await _prefs?.setString(_kKey, base64Encode(key));
    await _prefs?.setString(_kSalt, base64Encode(salt));
    await _prefs?.setInt(_kIter, iterations);
    _set(SyncState.idle);
    await syncNow();
  }

  /// Signs out and forgets the key on this phone. The Drive backup stays.
  Future<void> signOut() async {
    _debounce?.cancel();
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    _account = null;
    email = null;
    _key = null;
    _salt = null;
    lastSync = null;
    remoteExists = false;
    for (final k in [_kEmail, _kKey, _kSalt, _kIter, _kLast]) {
      await _prefs?.remove(k);
    }
    _set(configured ? SyncState.signedOut : SyncState.notConfigured);
  }

  /// Deletes the backup from Google Drive, then signs out.
  Future<void> deleteRemoteBackup() async {
    final headers = await _headers();
    final id = await _findFileId(headers);
    if (id != null) {
      final r = await http.delete(
        Uri.https('www.googleapis.com', '/drive/v3/files/$id'),
        headers: headers,
      );
      _check(r);
    }
    await signOut();
  }

  // ------------------------------------------------------------ syncing

  /// Download → merge → upload.
  Future<void> syncNow() async {
    if (state == SyncState.syncing || _key == null || _salt == null) return;
    _set(SyncState.syncing);
    try {
      final headers = await _headers();
      final id = await _findFileId(headers);
      if (id != null) {
        final envelope = await _download(id, headers);
        final plain = await SyncCrypto.open(envelope, _key!);
        store.mergeSyncPayload(jsonDecode(plain) as Map<String, dynamic>);
      }
      final revision = store.localRevision;
      final sealed = await SyncCrypto.seal(
        jsonEncode(store.syncPayload()),
        key: _key!,
        salt: _salt!,
        iterations: _iterations,
      );
      await _upload(id, jsonEncode(sealed), headers);
      _syncedRevision = revision;
      remoteExists = true;
      lastSync = DateTime.now();
      await _prefs?.setInt(_kLast, lastSync!.millisecondsSinceEpoch);
      _set(SyncState.idle);
    } on _NeedsAuth {
      _set(SyncState.needsAuthorization);
    } catch (e) {
      _set(SyncState.error, error: _describe(e));
    }
  }

  /// Re-grants Drive access after Google revoked or expired it. Call from a button.
  Future<void> reauthorize() async {
    try {
      await _initSignIn();
      _account ??= await GoogleSignIn.instance.attemptLightweightAuthentication();
      _account ??= await GoogleSignIn.instance.authenticate(scopeHint: const [_scope]);
      await _account!.authorizationClient.authorizeScopes(const [_scope]);
      email = _account!.email;
      _set(_key == null ? SyncState.needsPassphrase : SyncState.idle);
      if (_key != null) await syncNow();
    } catch (e) {
      _set(SyncState.needsAuthorization, error: _describe(e));
    }
  }

  // ------------------------------------------------------------ Drive REST

  Future<Map<String, String>> _headers() async {
    final account = _account;
    if (account == null) throw const _NeedsAuth();
    final h = await account.authorizationClient.authorizationHeaders(const [_scope]);
    if (h == null) throw const _NeedsAuth();
    return h;
  }

  Future<String?> _findFileId(Map<String, String> headers) async {
    final r = await http.get(
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'spaces': 'appDataFolder',
        'q': "name = '$_fileName' and trashed = false",
        'fields': 'files(id,modifiedTime)',
        'orderBy': 'modifiedTime desc',
        'pageSize': '1',
      }),
      headers: headers,
    );
    _check(r);
    final files = (jsonDecode(r.body) as Map<String, dynamic>)['files'] as List;
    return files.isEmpty ? null : (files.first as Map)['id'] as String;
  }

  Future<Map<String, dynamic>> _download(String id, Map<String, String> headers) async {
    final r = await http.get(
      Uri.https('www.googleapis.com', '/drive/v3/files/$id', {'alt': 'media'}),
      headers: headers,
    );
    _check(r);
    return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>?> _downloadEnvelope() async {
    final headers = await _headers();
    final id = await _findFileId(headers);
    if (id == null) return null;
    return _download(id, headers);
  }

  Future<void> _upload(String? id, String content, Map<String, String> headers) async {
    if (id != null) {
      final r = await http.patch(
        Uri.https('www.googleapis.com', '/upload/drive/v3/files/$id', {'uploadType': 'media'}),
        headers: {...headers, 'Content-Type': 'application/json; charset=UTF-8'},
        body: utf8.encode(content),
      );
      _check(r);
      return;
    }
    const boundary = 'bloom-sync-boundary';
    final metadata = jsonEncode({
      'name': _fileName,
      'parents': ['appDataFolder'],
      'mimeType': 'application/json',
    });
    final body = '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$metadata\r\n'
        '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$content\r\n'
        '--$boundary--';
    final r = await http.post(
      Uri.https('www.googleapis.com', '/upload/drive/v3/files', {'uploadType': 'multipart'}),
      headers: {...headers, 'Content-Type': 'multipart/related; boundary=$boundary'},
      body: utf8.encode(body),
    );
    _check(r);
  }

  void _check(http.Response r) {
    if (r.statusCode == 401 || r.statusCode == 403) {
      final auth = r.request?.headers['Authorization'];
      final token = auth?.startsWith('Bearer ') == true ? auth!.substring(7) : null;
      if (token != null) {
        _account?.authorizationClient.clearAuthorizationToken(accessToken: token);
      }
      throw const _NeedsAuth();
    }
    if (r.statusCode >= 300) {
      throw Exception('Google Drive error ${r.statusCode}');
    }
  }

  String _describe(Object e) {
    if (e is GoogleSignInException) {
      if (e.code == GoogleSignInExceptionCode.clientConfigurationError ||
          e.code == GoogleSignInExceptionCode.providerConfigurationError) {
        return 'Google sign-in is not set up correctly for this app.';
      }
      return e.description ?? 'Google sign-in failed.';
    }
    final text = e.toString();
    if (text.contains('SocketException') || text.contains('ClientException')) {
      return 'No internet connection.';
    }
    if (text.contains('SecretBox') || text.contains('MAC')) {
      return 'The backup could not be decrypted with this passphrase.';
    }
    return text.replaceFirst('Exception: ', '');
  }
}

class _NeedsAuth implements Exception {
  const _NeedsAuth();
}

/// Makes the sync service available to the widget tree.
class SyncScope extends InheritedNotifier<SyncService> {
  const SyncScope({super.key, required SyncService sync, required super.child})
      : super(notifier: sync);

  static SyncService of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SyncScope>()!.notifier!;
}
