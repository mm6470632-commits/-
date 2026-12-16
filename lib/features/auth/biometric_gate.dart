import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import '../../core/theme/app_theme.dart';

class BiometricGate extends StatefulWidget {
  final bool enabled;
  final Widget child;

  const BiometricGate({
    super.key,
    required this.enabled,
    required this.child,
  });

  @override
  State<BiometricGate> createState() => _BiometricGateState();
}

class _BiometricGateState extends State<BiometricGate> {
  final LocalAuthentication _auth = LocalAuthentication();
  bool _unlocked = false;
  bool _checking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (!widget.enabled) {
      _unlocked = true;
    } else {
      _authenticate();
    }
  }

  @override
  void didUpdateWidget(covariant BiometricGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && !_unlocked) {
      setState(() => _unlocked = true);
    }
  }

  Future<void> _authenticate() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final canCheck =
          await _auth.canCheckBiometrics || await _auth.isDeviceSupported();
      if (!canCheck) {
        setState(() {
          _unlocked = true;
          _checking = false;
        });
        return;
      }
      final didAuth = await _auth.authenticate(
        localizedReason: 'تأكيد الهوية للدخول إلى تطبيق كروتك',
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
        ),
      );
      if (mounted) {
        setState(() {
          _unlocked = didAuth;
          _checking = false;
          if (!didAuth) _error = 'لم يتم التحقق من البصمة';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _checking = false;
          _error = 'تعذر التحقق بالبصمة: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_unlocked || !widget.enabled) return widget.child;
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.fingerprint_rounded,
                    size: 72,
                    color: AppTheme.primaryBlue,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'التطبيق محمي بالبصمة',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: const TextStyle(color: AppTheme.debitRed),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: _checking ? null : _authenticate,
                    icon: const Icon(Icons.lock_open_rounded),
                    label: const Text('فتح القفل'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
