import 'package:flutter/services.dart';

abstract class SmsSender {
  Future<void> sendSms({
    required String phone,
    required String message,
  });
}

class MethodChannelSmsSender implements SmsSender {
  static const _channel = MethodChannel('com.kurotak.app/sms');

  @override
  Future<void> sendSms({
    required String phone,
    required String message,
  }) async {
    await _channel.invokeMethod('sendSms', {
      'phone': phone,
      'message': message,
    });
  }
}
