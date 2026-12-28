import 'package:material_ui/material_ui.dart';

import '../models/air_quality_models.dart';

class AppColors {
  static const Color lightBg = Color(0xFFF4F6F8);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceAlt = Color(0xFFF8FAFC);
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color lightText = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF64748B);
  static const Color lightAccent = Color(0xFF0F766E);
  static const Color lightAccentSoft = Color(0xFFCCFBF1);

  static const Color darkBg = Color(0xFF0B1220);
  static const Color darkSurface = Color(0xFF111A2B);
  static const Color darkSurfaceAlt = Color(0xFF162033);
  static const Color darkBorder = Color(0xFF243247);
  static const Color darkText = Color(0xFFE6EDF5);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkAccent = Color(0xFF2DD4BF);
  static const Color darkAccentSoft = Color(0xFF113C3A);

  static const Color goodLight = Color(0xFF15803D);
  static const Color moderateLight = Color(0xFFB45309);
  static const Color poorLight = Color(0xFFB91C1C);
  static const Color offline = Color(0xFF94A3B8);

  static const Color goodDark = Color(0xFF4ADE80);
  static const Color moderateDark = Color(0xFFFBBF24);
  static const Color poorDark = Color(0xFFF87171);

  // Fixed, separate colors per metric.
  static const Color tempLight = Color(0xFFC2410C);
  static const Color tempDark = Color(0xFFFDBA74);
  static const Color humidityLight = Color(0xFF1D4ED8);
  static const Color humidityDark = Color(0xFF93C5FD);
  static const Color gasLight = Color(0xFF6D28D9);
  static const Color gasDark = Color(0xFFC4B5FD);
  static const Color dustLight = Color(0xFF92400E);
  static const Color dustDark = Color(0xFFFCD34D);

  static const List<Color> chartSeriesLight = [
    Color(0xFF0F766E),
    Color(0xFFC2410C),
    Color(0xFF1D4ED8),
    Color(0xFF7E22CE),
  ];

  static const List<Color> chartSeriesDark = [
    Color(0xFF2DD4BF),
    Color(0xFFFDBA74),
    Color(0xFF93C5FD),
    Color(0xFFD8B4FE),
  ];

  static Color statusColor(AirQualityStatus? status, {required bool isDark}) {
    if (status == null) return offline;
    switch (status) {
      case AirQualityStatus.good:
        return isDark ? goodDark : goodLight;
      case AirQualityStatus.moderate:
        return isDark ? moderateDark : moderateLight;
      case AirQualityStatus.poor:
        return isDark ? poorDark : poorLight;
    }
  }

  static Color deviceStatusColor(DeviceStatus status, {required bool isDark}) {
    switch (status) {
      case DeviceStatus.normal:
        return isDark ? goodDark : goodLight;
      case DeviceStatus.warning:
        return isDark ? moderateDark : moderateLight;
      case DeviceStatus.alarm:
      case DeviceStatus.sensorFault:
        return isDark ? poorDark : poorLight;
    }
  }

  static Color metricColor(String metric, {required bool isDark}) {
    switch (metric) {
      case 'temp':
        return isDark ? tempDark : tempLight;
      case 'hum':
        return isDark ? humidityDark : humidityLight;
      case 'gas':
        return isDark ? gasDark : gasLight;
      case 'dust':
      default:
        return isDark ? dustDark : dustLight;
    }
  }
}

class AppTheme {
  static ThemeData get lightTheme => _buildTheme(Brightness.light);
  static ThemeData get darkTheme => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final bg = isDark ? AppColors.darkBg : AppColors.lightBg;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final surfaceAlt = isDark ? AppColors.darkSurfaceAlt : AppColors.lightSurfaceAlt;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final text = isDark ? AppColors.darkText : AppColors.lightText;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final accent = isDark ? AppColors.darkAccent : AppColors.lightAccent;

    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    ).copyWith(
      primary: accent,
      onPrimary: isDark ? const Color(0xFF06211F) : Colors.white,
      secondary: accent,
      onSecondary: isDark ? const Color(0xFF06211F) : Colors.white,
      surface: surface,
      onSurface: text,
      error: isDark ? AppColors.poorDark : AppColors.poorLight,
      onError: isDark ? const Color(0xFF2B0A0A) : Colors.white,
      outline: border,
      outlineVariant: border,
      surfaceContainerHighest: surfaceAlt,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
    );

    final textTheme = base.textTheme
        .apply(bodyColor: text, displayColor: text)
        .copyWith(
          headlineSmall: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: text, letterSpacing: -0.2),
          titleLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: text, letterSpacing: -0.1),
          titleMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: text),
          titleSmall: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: text),
          bodyMedium: TextStyle(fontSize: 14, color: text, height: 1.45),
          bodySmall: TextStyle(fontSize: 12, color: textSecondary, height: 1.4),
          labelLarge: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: text),
        );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: Border(bottom: BorderSide(color: border, width: 1)),
        titleTextStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: text),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: surface,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: border, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceAlt,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
        labelStyle: TextStyle(color: textSecondary, fontSize: 13),
        hintStyle: TextStyle(color: textSecondary, fontSize: 13),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: isDark ? const Color(0xFF06211F) : Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          side: BorderSide(color: border),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceAlt,
        selectedColor: isDark ? AppColors.darkAccentSoft : AppColors.lightAccentSoft,
        side: BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        labelStyle: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: text),
        secondaryLabelStyle: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: accent),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: surface,
        indicatorColor: isDark ? AppColors.darkAccentSoft : AppColors.lightAccentSoft,
        selectedIconTheme: IconThemeData(color: accent, size: 22),
        unselectedIconTheme: IconThemeData(color: textSecondary, size: 22),
        selectedLabelTextStyle: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w600),
        unselectedLabelTextStyle: TextStyle(color: textSecondary, fontSize: 12, fontWeight: FontWeight.w500),
        labelType: NavigationRailLabelType.all,
        minWidth: 72,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: isDark ? AppColors.darkAccentSoft : AppColors.lightAccentSoft,
        elevation: 0,
        height: 68,
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? accent : textSecondary, size: 22);
        }),
      ),
      dataTableTheme: DataTableThemeData(
        headingTextStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: textSecondary),
        dataTextStyle: TextStyle(fontSize: 13, color: text),
        dividerThickness: 1,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFF0F172A),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(6),
        ),
        textStyle: TextStyle(
          color: isDark ? const Color(0xFF0F172A) : Colors.white,
          fontSize: 12,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: accent),
    );
  }
}
