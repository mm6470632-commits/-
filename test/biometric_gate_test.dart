import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kurotak/features/auth/biometric_gate.dart';

class FakeBiometricAuthenticator implements BiometricAuthenticator {
  final bool supported;
  final bool result;

  FakeBiometricAuthenticator({this.supported = true, required this.result});

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<bool> authenticate(String reason) async => result;
}

void main() {
  testWidgets('3a. Biometric success unlocks directly to home screen',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BiometricGate(
          enabled: true,
          authenticator: FakeBiometricAuthenticator(result: true),
          child: const Scaffold(body: Text('الشاشة الرئيسية')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('الشاشة الرئيسية'), findsOneWidget);
    expect(find.text('التطبيق محمي بالبصمة'), findsNothing);
  });

  testWidgets(
      '3b. Biometric failure shows password fallback option without hanging',
      (tester) async {
    bool fallbackCalled = false;
    await tester.pumpWidget(
      MaterialApp(
        home: BiometricGate(
          enabled: true,
          authenticator: FakeBiometricAuthenticator(result: false),
          onFallbackToPassword: () => fallbackCalled = true,
          child: const Scaffold(body: Text('الشاشة الرئيسية')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('التطبيق محمي بالبصمة'), findsOneWidget);
    expect(find.text('الدخول بكلمة المرور'), findsOneWidget);

    await tester.tap(find.text('الدخول بكلمة المرور'));
    await tester.pumpAndSettle();

    expect(fallbackCalled, isTrue);
    expect(find.text('الشاشة الرئيسية'), findsOneWidget);
  });
}
