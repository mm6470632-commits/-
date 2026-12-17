import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class DeviceIdProvider {
  static const _key = 'kurotak_unique_device_id';

  static Future<String> getOrCreateDeviceId(SharedPreferences prefs) async {
    final existing = prefs.getString(_key);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final raw = const Uuid().v4().replaceAll('-', '').toUpperCase();
    final id = 'KRT-${raw.substring(0, 4)}-${raw.substring(4, 8)}-${raw.substring(8, 12)}';
    await prefs.setString(_key, id);
    return id;
  }
}
