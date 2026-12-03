import 'package:material_ui/material_ui.dart';

/// Custom theme extension holding the Obsidian Studio (Dark) and Daylight
/// Studio (Light) color tokens for GeoStamp Studio.
@immutable
class GeoThemeColors extends ThemeExtension<GeoThemeColors> {
  const GeoThemeColors({
    required this.bg,
    required this.panel,
    required this.panel2,
    required this.panel3,
    required this.stageStart,
    required this.stageEnd,
    required this.cardBg,
    required this.inputBg,
    required this.dockBg,
    required this.topBarBg,
    required this.modalBg,
    required this.titleColor,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.muted,
    required this.accent,
    required this.accentStrong,
    required this.accentSoft,
    required this.accent2,
    required this.danger,
    required this.success,
    required this.primaryButtonInk,
  });

  final Color bg;
  final Color panel;
  final Color panel2;
  final Color panel3;
  final Color stageStart;
  final Color stageEnd;
  final Color cardBg;
  final Color inputBg;
  final Color dockBg;
  final Color topBarBg;
  final Color modalBg;
  final Color titleColor;
  final Color border;
  final Color borderStrong;
  final Color text;
  final Color muted;
  final Color accent;
  final Color accentStrong;
  final Color accentSoft;
  final Color accent2;
  final Color danger;
  final Color success;
  final Color primaryButtonInk;

  /// Obsidian Darkroom theme: neutral zinc/obsidian surfaces with crisp sky-cyan accent.
  static const GeoThemeColors dark = GeoThemeColors(
    bg: Color(0xFF09090B),
    panel: Color(0xFF111114),
    panel2: Color(0xFF18181D),
    panel3: Color(0xFF23232A),
    stageStart: Color(0xFF14151A),
    stageEnd: Color(0xFF070709),
    cardBg: Color(0xFF15151A),
    inputBg: Color(0xFF0D0D11),
    dockBg: Color(0xD9121217),
    topBarBg: Color(0xD9101014),
    modalBg: Color(0xFF141419),
    titleColor: Color(0xFF7DD3FC),
    border: Color(0x18FFFFFF),
    borderStrong: Color(0x2EFFFFFF),
    text: Color(0xFFFAFAFA),
    muted: Color(0xFFA1A1AA),
    accent: Color(0xFF38BDF8),
    accentStrong: Color(0xFF0284C7),
    accentSoft: Color(0x2438BDF8),
    accent2: Color(0xFF22D3EE),
    danger: Color(0xFFF87171),
    success: Color(0xFF34D399),
    primaryButtonInk: Color(0xFF04131D),
  );

  /// Daylight Paper Studio theme: clean slate-white surfaces with cobalt-sky accent.
  static const GeoThemeColors light = GeoThemeColors(
    bg: Color(0xFFF4F5F7),
    panel: Color(0xFFFFFFFF),
    panel2: Color(0xFFEDF0F5),
    panel3: Color(0xFFE2E8F0),
    stageStart: Color(0xFFECEFF4),
    stageEnd: Color(0xFFE2E6EE),
    cardBg: Color(0xFFFFFFFF),
    inputBg: Color(0xFFF8FAFC),
    dockBg: Color(0xEBFFFFFF),
    topBarBg: Color(0xEBFFFFFF),
    modalBg: Color(0xFFFFFFFF),
    titleColor: Color(0xFF0369A1),
    border: Color(0x1A0F172A),
    borderStrong: Color(0x330F172A),
    text: Color(0xFF0F172A),
    muted: Color(0xFF64748B),
    accent: Color(0xFF0284C7),
    accentStrong: Color(0xFF0369A1),
    accentSoft: Color(0x1C0284C7),
    accent2: Color(0xFF0EA5E9),
    danger: Color(0xFFDC2626),
    success: Color(0xFF059669),
    primaryButtonInk: Color(0xFFFFFFFF),
  );

  @override
  GeoThemeColors copyWith({
    Color? bg,
    Color? panel,
    Color? panel2,
    Color? panel3,
    Color? stageStart,
    Color? stageEnd,
    Color? cardBg,
    Color? inputBg,
    Color? dockBg,
    Color? topBarBg,
    Color? modalBg,
    Color? titleColor,
    Color? border,
    Color? borderStrong,
    Color? text,
    Color? muted,
    Color? accent,
    Color? accentStrong,
    Color? accentSoft,
    Color? accent2,
    Color? danger,
    Color? success,
    Color? primaryButtonInk,
  }) {
    return GeoThemeColors(
      bg: bg ?? this.bg,
      panel: panel ?? this.panel,
      panel2: panel2 ?? this.panel2,
      panel3: panel3 ?? this.panel3,
      stageStart: stageStart ?? this.stageStart,
      stageEnd: stageEnd ?? this.stageEnd,
      cardBg: cardBg ?? this.cardBg,
      inputBg: inputBg ?? this.inputBg,
      dockBg: dockBg ?? this.dockBg,
      topBarBg: topBarBg ?? this.topBarBg,
      modalBg: modalBg ?? this.modalBg,
      titleColor: titleColor ?? this.titleColor,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      text: text ?? this.text,
      muted: muted ?? this.muted,
      accent: accent ?? this.accent,
      accentStrong: accentStrong ?? this.accentStrong,
      accentSoft: accentSoft ?? this.accentSoft,
      accent2: accent2 ?? this.accent2,
      danger: danger ?? this.danger,
      success: success ?? this.success,
      primaryButtonInk: primaryButtonInk ?? this.primaryButtonInk,
    );
  }

  @override
  GeoThemeColors lerp(ThemeExtension<GeoThemeColors>? other, double t) {
    if (other is! GeoThemeColors) return this;
    return GeoThemeColors(
      bg: Color.lerp(bg, other.bg, t)!,
      panel: Color.lerp(panel, other.panel, t)!,
      panel2: Color.lerp(panel2, other.panel2, t)!,
      panel3: Color.lerp(panel3, other.panel3, t)!,
      stageStart: Color.lerp(stageStart, other.stageStart, t)!,
      stageEnd: Color.lerp(stageEnd, other.stageEnd, t)!,
      cardBg: Color.lerp(cardBg, other.cardBg, t)!,
      inputBg: Color.lerp(inputBg, other.inputBg, t)!,
      dockBg: Color.lerp(dockBg, other.dockBg, t)!,
      topBarBg: Color.lerp(topBarBg, other.topBarBg, t)!,
      modalBg: Color.lerp(modalBg, other.modalBg, t)!,
      titleColor: Color.lerp(titleColor, other.titleColor, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      text: Color.lerp(text, other.text, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentStrong: Color.lerp(accentStrong, other.accentStrong, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      accent2: Color.lerp(accent2, other.accent2, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      success: Color.lerp(success, other.success, t)!,
      primaryButtonInk:
          Color.lerp(primaryButtonInk, other.primaryButtonInk, t)!,
    );
  }
}

/// Builds Material 3 [ThemeData] for Obsidian Dark and Daylight Light themes.
abstract final class AppTheme {
  static ThemeData dark() => _build(
        brightness: Brightness.dark,
        colors: GeoThemeColors.dark,
      );

  static ThemeData light() => _build(
        brightness: Brightness.light,
        colors: GeoThemeColors.light,
      );

  static ThemeData _build({
    required Brightness brightness,
    required GeoThemeColors colors,
  }) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: colors.accent,
      onPrimary: colors.primaryButtonInk,
      primaryContainer: colors.accentSoft,
      onPrimaryContainer: colors.titleColor,
      secondary: colors.accentStrong,
      onSecondary: Colors.white,
      secondaryContainer: colors.panel2,
      onSecondaryContainer: colors.text,
      tertiary: colors.accent2,
      onTertiary: colors.primaryButtonInk,
      error: colors.danger,
      onError: Colors.white,
      surface: colors.panel,
      onSurface: colors.text,
      surfaceContainerLowest: colors.bg,
      surfaceContainerLow: colors.inputBg,
      surfaceContainer: colors.panel,
      surfaceContainerHigh: colors.panel2,
      surfaceContainerHighest: colors.panel3,
      onSurfaceVariant: colors.muted,
      outline: colors.borderStrong,
      outlineVariant: colors.border,
    );

    final baseText = ThemeData(brightness: brightness).textTheme.apply(
          bodyColor: colors.text,
          displayColor: colors.text,
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.bg,
      canvasColor: colors.panel,
      cardColor: colors.cardBg,
      dividerColor: colors.border,
      textTheme: baseText,
      iconTheme: IconThemeData(color: colors.text, size: 18),
      extensions: <ThemeExtension<dynamic>>[colors],
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.inputBg,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 11,
          vertical: 10,
        ),
        hintStyle: TextStyle(color: colors.muted, fontSize: 12),
        labelStyle: TextStyle(color: colors.muted, fontSize: 11.5),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colors.borderStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colors.accent, width: 1.5),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colors.borderStrong),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: colors.accent,
        inactiveTrackColor: colors.borderStrong,
        thumbColor: colors.accent,
        overlayColor: colors.accentSoft,
        trackHeight: 3.5,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return colors.primaryButtonInk;
          }
          return colors.muted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return colors.accent;
          }
          return colors.panel2;
        }),
        trackOutlineColor: WidgetStateProperty.all(colors.borderStrong),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return colors.accent;
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(colors.primaryButtonInk),
        side: BorderSide(color: colors.borderStrong, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.modalBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: colors.borderStrong),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? const Color(0xFF18181E) : colors.text,
        contentTextStyle: TextStyle(
          color: isDark ? const Color(0xFFFAFAFA) : Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.borderStrong),
        ),
      ),
    );
  }
}

/// Convenience accessor for [GeoThemeColors] from [BuildContext].
extension GeoThemeBuildContext on BuildContext {
  GeoThemeColors get geoColors =>
      Theme.of(this).extension<GeoThemeColors>() ?? GeoThemeColors.dark;
}
