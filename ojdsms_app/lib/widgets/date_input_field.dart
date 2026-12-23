import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'common_widgets.dart';

/// Locale-independent Date Picker field that ALWAYS displays `dd/mm/yy`.
class DateInputField extends StatelessWidget {
  final String label;
  final String value; // YYYY-MM-DD
  final ValueChanged<String> onChanged;
  final bool required;
  final DateTime? firstDate;
  final DateTime? lastDate;

  const DateInputField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.required = false,
    this.firstDate,
    this.lastDate,
  });

  Future<void> _pick(BuildContext context) async {
    final initial = DateTime.tryParse(value) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate ?? DateTime(1950),
      lastDate: lastDate ?? DateTime(2100),
    );
    if (picked != null) {
      onChanged(toInputDate(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final display = value.isNotEmpty ? fmtDate(value) : 'dd/mm/yy';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          required ? '$label *' : label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
          ),
        ),
        const SizedBox(height: 6),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _pick(context),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0D1622) : const Color(0xFFFCFBF9),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark ? const Color(0xFF263951) : const Color(0xFFC4BDB0),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  display,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: value.isNotEmpty
                        ? (isDark ? AppColors.darkText : AppColors.lightText)
                        : (isDark ? AppColors.darkMuted : AppColors.lightMuted),
                  ),
                ),
                Icon(
                  Icons.calendar_today_outlined,
                  size: 16,
                  color: isDark ? AppColors.darkMuted : AppColors.lightMuted,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

