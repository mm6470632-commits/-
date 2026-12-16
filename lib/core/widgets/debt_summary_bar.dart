import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';

class DebtSummaryBar extends StatelessWidget {
  final double totalDebit;
  final double totalCredit;
  final String currencyLabel;
  final VoidCallback? onAddTap;
  final String? addTooltip;

  const DebtSummaryBar({
    super.key,
    required this.totalDebit,
    required this.totalCredit,
    this.currencyLabel = 'ريال',
    this.onAddTap,
    this.addTooltip,
  });

  @override
  Widget build(BuildContext context) {
    final balance = totalDebit - totalCredit;
    final fmt = NumberFormat('#,##0.##', 'en');
    final isDebit = balance >= 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 6,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.bottomBarBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'عليه: ${fmt.format(totalDebit)}',
                          style: const TextStyle(
                            color: AppTheme.debitRed,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          'له: ${fmt.format(totalCredit)}',
                          style: const TextStyle(
                            color: AppTheme.creditGreen,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: balance),
                      duration: const Duration(milliseconds: 450),
                      curve: Curves.easeOutCubic,
                      builder: (context, animatedVal, _) {
                        return Text(
                          'الرصيد ${isDebit ? 'عليه' : 'له'}: ${fmt.format(animatedVal.abs())} $currencyLabel',
                          style: TextStyle(
                            color: isDebit
                                ? AppTheme.debitRed
                                : AppTheme.creditGreen,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            if (onAddTap != null) ...[
              const SizedBox(width: 10),
              Tooltip(
                message: addTooltip ?? 'إضافة عملية',
                child: InkWell(
                  onTap: onAddTap,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryBlue,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x3300ABE6),
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.note_add_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
