import 'package:flutter/services.dart';

class MockLocationChannel {
  static const _channel = MethodChannel('mock_location_channel');

  static Future<void> startMock({
    required double lat,
    required double lng,
    double accuracy = 5,
    double speed = 0,
    int intervalMs = 1000,
  }) async {
    try {
      await _channel.invokeMethod('startMock', {
        'lat': lat,
        'lng': lng,
        'accuracy': accuracy,
        'speed': speed,
        'intervalMs': intervalMs,
      });
    } on PlatformException catch (e) {
      print("Mock start failed: ${e.message}");
    }
  }

  static Future<void> stopMock() async {
    try {
      await _channel.invokeMethod('stopMock');
    } on PlatformException catch (e) {
      print("Mock stop failed: ${e.message}");
    }
  }

  // Listen for system notifications (like when mock is stopped by system)
  static void setMethodCallHandler(Function(MethodCall) handler) {
    _channel.setMethodCallHandler((call) async {
      handler(call);
    });
  }
}
