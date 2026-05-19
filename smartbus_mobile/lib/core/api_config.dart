import 'package:flutter/foundation.dart';

class ApiConfig {
  static String get defaultBaseUrl {
    if (kIsWeb) return 'http://localhost:3301';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000';
    }
    return 'http://localhost:3301';
  }
}
