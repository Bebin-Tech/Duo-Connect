import 'package:flutter/services.dart';

class OngoingCallService {
  static const _channel = MethodChannel('duoconnect/call_lifecycle');
  static Future<void> start({required bool video}) => _channel
      .invokeMethod<void>('start', {'video': video})
      .timeout(const Duration(seconds: 5));
  static Future<void> stop() async {
    try {
      await _channel
          .invokeMethod<void>('stop')
          .timeout(const Duration(seconds: 3));
    } catch (_) {}
  }
}
