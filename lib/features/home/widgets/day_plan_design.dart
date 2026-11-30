import '../../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';

/// V4.38: scoped visual system for the approved Today Plan design.
/// Uses Flutter's real date picker (keyboard entry, localization, range checks).
class DayPlanDesign {
  static const navy = Color(0xFF063C88);
  static const blue = Color(0xFF087DF4);
  static const cyan = Color(0xFF00D6F5);
  static const violet = Color(0xFF7542F5);
  static const ink = Color(0xFF102C66);

  static Future<DateTime?> pickDate(
      BuildContext context, DateTime initialDate) {
    return showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: 'اختيار التاريخ',
      cancelText: 'إلغاء',
      confirmText: 'حسنًا',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: blue,
            onPrimary: Colors.white,
            secondary: violet,
            onSecondary: Colors.white,
            surface: Color(0xFFF4F9FF),
            onSurface: ink,
          ),
          datePickerTheme: DatePickerThemeData(
            backgroundColor: const Color(0xFFF4F9FF),
            headerBackgroundColor: navy,
            headerForegroundColor: Colors.white,
            shape: RoundedRectangleBorder(
                borderRadius: AcademyDesignMetrics.scaled(context, 26)),
            dayShape: WidgetStatePropertyAll(RoundedRectangleBorder(
                borderRadius: AcademyDesignMetrics.scaled(context, 12))),
            todayBorder: const BorderSide(color: cyan, width: 2),
            cancelButtonStyle: TextButton.styleFrom(foregroundColor: ink),
            confirmButtonStyle: TextButton.styleFrom(foregroundColor: blue),
          ),
        ),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
    );
  }

  static Widget addTaskButton({required VoidCallback? onPressed}) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(colors: [cyan, blue, violet]),
        boxShadow: [
          BoxShadow(
              color: blue.withValues(alpha: .24),
              blurRadius: 20,
              offset: const Offset(0, 7))
        ],
      ),
      padding: const EdgeInsets.all(2),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onPressed,
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 18, horizontal: 22),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.playlist_add_check_circle_rounded,
                  color: blue, size: 29),
              SizedBox(width: 16),
              Flexible(
                  child: Text('مهمة جديدة',
                      style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: ink))),
              SizedBox(width: 12),
              Icon(Icons.add_circle_rounded, color: violet, size: 32),
            ]),
          ),
        ),
      ),
    );
  }
}
