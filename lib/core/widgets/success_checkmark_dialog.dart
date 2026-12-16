import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class SuccessCheckmarkDialog extends StatefulWidget {
  final String message;

  const SuccessCheckmarkDialog({super.key, required this.message});

  static Future<void> show(BuildContext context, String message) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => SuccessCheckmarkDialog(message: message),
    );
  }

  @override
  State<SuccessCheckmarkDialog> createState() => _SuccessCheckmarkDialogState();
}

class _SuccessCheckmarkDialogState extends State<SuccessCheckmarkDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _scale = CurvedAnimation(parent: _controller, curve: Curves.elasticOut);
    _controller.forward();
    Future.delayed(const Duration(milliseconds: 1100), () {
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ScaleTransition(
              scale: _scale,
              child: Container(
                width: 68,
                height: 68,
                decoration: const BoxDecoration(
                  color: AppTheme.creditGreen,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 42,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
