import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A second copy of the signed-in profile, outside the core database.
///
/// Every module needs the profile, so it must survive that database failing.
abstract class ProfileMirror {
  Future<Map<String, dynamic>?> read();
  Future<void> write(Map<String, dynamic> profile);
}

class SecureProfileMirror implements ProfileMirror {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _key = 'fms_profile_mirror_v1';

  @override
  Future<Map<String, dynamic>?> read() async {
    final raw = await _storage.read(key: _key);
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  @override
  Future<void> write(Map<String, dynamic> profile) =>
      _storage.write(key: _key, value: jsonEncode(profile));
}
