import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import '../../core/theme/app_theme.dart';

abstract class BiometricAuthenticator {
  Future<bool> isSupported();
  Future<bool> authenticate(String reason);
}

class LocalAuthBiometricAuthenticator implements BiometricAuthenticator {
  final LocalAuthentication _auth = LocalAuthentication();

  @override
  Future<bool> isSupported() async {
    return await _auth.canCheckBiometrics || await _auth.isDeviceSupported();
  }

  @override
  Future<bool> authenticate(String reason) {
    return _auth.authenticate(
      localizedReason: reason,
      options: const AuthenticationOptions(
        biometricOnly: false,
        stickyAuth: true,
      ),
    );
  }
}

class BiometricGate extends StatefulWidget {
  final bool enabled;
  final Widget child;
  final VoidCallback? onFallbackToPassword;
  final BiometricAuthenticator? authenticator;

  const BiometricGate({
    super.key,
    required this.enabled,
    required this.child,
    this.onFallbackToPassword,
    this.authenticator,
  });

  @override
  State<BiometricGate> createState() => _BiometricGateState();
}

class _BiometricGateState extends State<BiometricGate> {
  late final BiometricAuthenticator _auth;
  bool _unlocked = false;
  bool _checking = false;
  bool _bypassedForPassword = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _auth = widget.authenticator ?? LocalAuthBiometricAuthenticator();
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
      setState(() {
        _unlocked = true;
        _bypassedForPassword = false;
      });
    } else if (widget.enabled && !oldWidget.enabled) {
      // User just enabled biometric lock inside Settings: keep unlocked in current session.
      _unlocked = true;
    }
  }

  Future<void> _authenticate() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final canCheck = await _auth.isSupported();
      if (!canCheck) {
        if (mounted) {
          setState(() {
            _unlocked = true;
            _checking = false;
          });
        }
        return;
      }
      final didAuth = await _auth.authenticate(
        'تأكيد الهوية للدخول إلى تطبيق كروتك',
      );
      if (mounted) {
        setState(() {
          _unlocked = didAuth;
          _checking = false;
          if (!didAuth) {
            _error = 'لم يتم التحقق من البصمة. يمكنك إعادة المحاولة أو الدخول بكلمة المرور.';
          }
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
    if (_unlocked || !widget.enabled || _bypassedForPassword) {
      return widget.child;
    }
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
                    icon: const Icon(Icons.fingerprint),
                    label: const Text('فتح القفل بالبصمة'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      setState(() => _bypassedForPassword = true);
                      widget.onFallbackToPassword?.call();
                    },
                    icon: const Icon(Icons.password),
                    label: const Text('الدخول بكلمة المرور'),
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
