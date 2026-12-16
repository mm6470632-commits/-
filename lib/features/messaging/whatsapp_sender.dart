import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

abstract class WhatsAppSender {
  Future<bool> sendMessage({
    required String phone,
    required String message,
  });
}

/// Default implementation: opens WhatsApp with a pre-filled message.
class WhatsAppUrlLauncherSender implements WhatsAppSender {
  @override
  Future<bool> sendMessage({
    required String phone,
    required String message,
  }) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri.parse(
      'https://wa.me/$cleaned?text=${Uri.encodeComponent(message)}',
    );
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

/// Swappable automatic sender using WhatsApp Business Cloud API.
class WhatsAppBusinessApiSender implements WhatsAppSender {
  final String phoneNumberId;
  final String accessToken;
  final http.Client _client;

  WhatsAppBusinessApiSender({
    required this.phoneNumberId,
    required this.accessToken,
    http.Client? client,
  }) : _client = client ?? http.Client();

  @override
  Future<bool> sendMessage({
    required String phone,
    required String message,
  }) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final url = Uri.parse(
      'https://graph.facebook.com/v20.0/$phoneNumberId/messages',
    );
    final res = await _client.post(
      url,
      headers: {
        'Authorization': 'Bearer $accessToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'messaging_product': 'whatsapp',
        'to': cleaned,
        'type': 'text',
        'text': {'body': message},
      }),
    );
    return res.statusCode >= 200 && res.statusCode < 300;
  }
}
