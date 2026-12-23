import 'package:duas_fms_mobile/core/data/profile_mirror.dart';

class MemoryProfileMirror implements ProfileMirror {
  Map<String, dynamic>? value;

  @override
  Future<Map<String, dynamic>?> read() async => value;

  @override
  Future<void> write(Map<String, dynamic> profile) async => value = profile;
}
