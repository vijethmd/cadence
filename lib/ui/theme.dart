import 'package:flutter/material.dart';

/// Design tokens. The look is deliberately quiet: near-monochrome surfaces,
/// hairline borders, and colour reserved for meaning.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.bg,
    required this.sidebar,
    required this.raised,
    required this.hover,
    required this.border,
    required this.text,
    required this.muted,
    required this.faint,
    required this.accent,
    required this.onAccent,
    required this.success,
    required this.warning,
    required this.danger,
    required this.tags,
  });

  final Color bg;
  final Color sidebar;
  final Color raised;
  final Color hover;
  final Color border;
  final Color text;
  final Color muted;
  final Color faint;
  final Color accent;
  final Color onAccent;
  final Color success;
  final Color warning;
  final Color danger;

  /// Label colours as (foreground, background) pairs.
  final List<TagColor> tags;

  TagColor tag(int index) => tags[index % tags.length];

  static const light = Palette(
    bg: Color(0xFFFFFFFF),
    sidebar: Color(0xFFF8F8F6),
    raised: Color(0xFFFFFFFF),
    hover: Color(0xFFF1F1EF),
    border: Color(0xFFE8E8E5),
    text: Color(0xFF2F2E2B),
    muted: Color(0xFF76756F),
    faint: Color(0xFFB3B2AD),
    accent: Color(0xFF5B5BD6),
    onAccent: Color(0xFFFFFFFF),
    success: Color(0xFF2B9A66),
    warning: Color(0xFFCB7A12),
    danger: Color(0xFFD9483B),
    tags: [
      TagColor('Iris', Color(0xFF5B5BD6), Color(0xFFEEEEFC)),
      TagColor('Blue', Color(0xFF2B7BC9), Color(0xFFE6F1FA)),
      TagColor('Green', Color(0xFF2B9A66), Color(0xFFE4F4EC)),
      TagColor('Amber', Color(0xFFC27A0E), Color(0xFFFBF0DC)),
      TagColor('Orange', Color(0xFFD9652B), Color(0xFFFBEBE2)),
      TagColor('Red', Color(0xFFD9483B), Color(0xFFFCE9E7)),
      TagColor('Pink', Color(0xFFC8458F), Color(0xFFFAE8F2)),
      TagColor('Gray', Color(0xFF76756F), Color(0xFFF1F1EF)),
    ],
  );

  static const dark = Palette(
    bg: Color(0xFF191919),
    sidebar: Color(0xFF202020),
    raised: Color(0xFF252525),
    hover: Color(0xFF2C2C2C),
    border: Color(0xFF303030),
    text: Color(0xFFE6E6E4),
    muted: Color(0xFF9B9A96),
    faint: Color(0xFF5E5E5B),
    accent: Color(0xFF8E8CF5),
    onAccent: Color(0xFF14142B),
    success: Color(0xFF4CC38A),
    warning: Color(0xFFE2A336),
    danger: Color(0xFFF2726A),
    tags: [
      TagColor('Iris', Color(0xFFA5A3FA), Color(0xFF2A2A4A)),
      TagColor('Blue', Color(0xFF70B8F0), Color(0xFF1C3145)),
      TagColor('Green', Color(0xFF5FD19B), Color(0xFF1D3A2D)),
      TagColor('Amber', Color(0xFFEDBA5A), Color(0xFF40321A)),
      TagColor('Orange', Color(0xFFF2986A), Color(0xFF43291C)),
      TagColor('Red', Color(0xFFF58B83), Color(0xFF45201D)),
      TagColor('Pink', Color(0xFFEC8CC3), Color(0xFF432036)),
      TagColor('Gray', Color(0xFFA9A8A4), Color(0xFF2E2E2E)),
    ],
  );

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) => t < 0.5 ? this : other ?? this;
}

@immutable
class TagColor {
  const TagColor(this.name, this.fg, this.bg);
  final String name;
  final Color fg;
  final Color bg;
}

extension PaletteContext on BuildContext {
  Palette get palette => Theme.of(this).extension<Palette>()!;
  TextTheme get text => Theme.of(this).textTheme;
  bool get isWide => MediaQuery.sizeOf(this).width >= Breakpoints.wide;
}

abstract final class Breakpoints {
  static const wide = 880.0;
  static const contentMax = 780.0;
}

abstract final class Motion {
  static const fast = Duration(milliseconds: 140);
  static const medium = Duration(milliseconds: 240);
  static const slow = Duration(milliseconds: 420);
  static const ease = Cubic(0.2, 0, 0, 1);
}

ThemeData buildTheme(Brightness brightness) {
  final p = brightness == Brightness.light ? Palette.light : Palette.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: p.accent,
        brightness: brightness,
      ).copyWith(
        primary: p.accent,
        onPrimary: p.onAccent,
        surface: p.bg,
        onSurface: p.text,
        onSurfaceVariant: p.muted,
        outline: p.border,
        outlineVariant: p.border,
        error: p.danger,
        surfaceContainerLowest: p.bg,
        surfaceContainerLow: p.raised,
        surfaceContainer: p.raised,
        surfaceContainerHigh: p.raised,
        surfaceContainerHighest: p.hover,
        secondaryContainer: p.hover,
        onSecondaryContainer: p.text,
      );

  TextStyle style(
    double size,
    FontWeight weight, {
    double? height,
    double? spacing,
    Color? color,
  }) => TextStyle(
    fontFamily: 'Inter',
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: spacing,
    color: color ?? p.text,
  );

  final textTheme = TextTheme(
    displaySmall: style(34, FontWeight.w700, height: 1.15, spacing: -0.8),
    headlineMedium: style(26, FontWeight.w700, height: 1.2, spacing: -0.5),
    headlineSmall: style(21, FontWeight.w600, height: 1.25, spacing: -0.3),
    titleLarge: style(18, FontWeight.w600, height: 1.3, spacing: -0.2),
    titleMedium: style(15, FontWeight.w600, height: 1.35, spacing: -0.1),
    titleSmall: style(13.5, FontWeight.w600, height: 1.35),
    bodyLarge: style(15, FontWeight.w400, height: 1.45),
    bodyMedium: style(14, FontWeight.w400, height: 1.45),
    bodySmall: style(12.5, FontWeight.w400, height: 1.4, color: p.muted),
    labelLarge: style(14, FontWeight.w500, height: 1.2),
    labelMedium: style(12.5, FontWeight.w500, height: 1.2),
    labelSmall: style(
      11.5,
      FontWeight.w500,
      height: 1.2,
      spacing: 0.2,
      color: p.muted,
    ),
  );

  final fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(color: p.border),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Inter',
    textTheme: textTheme,
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.bg,
    dividerColor: p.border,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: p.hover,
    extensions: [p],
    dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: p.muted, size: 20),
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: textTheme.titleMedium,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        textStyle: textTheme.labelLarge,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        minimumSize: const Size(0, 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.text,
        textStyle: textTheme.labelLarge,
        side: BorderSide(color: p.border),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        minimumSize: const Size(0, 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.muted,
        textStyle: textTheme.labelLarge,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        minimumSize: const Size(0, 36),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: p.muted,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: p.bg,
      hintStyle: textTheme.bodyMedium!.copyWith(color: p.faint),
      labelStyle: textTheme.bodyMedium!.copyWith(color: p.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: fieldBorder.copyWith(
        borderSide: BorderSide(color: p.accent, width: 1.5),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.raised,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: p.border),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.raised,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.raised,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      textStyle: textTheme.bodyMedium,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: p.border),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.bg,
      surfaceTintColor: Colors.transparent,
      indicatorColor: p.hover,
      height: 64,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => textTheme.labelSmall!.copyWith(
          color: states.contains(WidgetState.selected) ? p.text : p.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 22,
          color: states.contains(WidgetState.selected) ? p.text : p.muted,
        ),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.accent,
      foregroundColor: p.onAccent,
      elevation: 2,
      highlightElevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: brightness == Brightness.light
          ? const Color(0xFF2F2E2B)
          : const Color(0xFF3A3A3A),
      contentTextStyle: textTheme.bodyMedium!.copyWith(color: Colors.white),
      actionTextColor: brightness == Brightness.light
          ? const Color(0xFFB4B3F7)
          : const Color(0xFFA5A3FA),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      width: 380,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? p.onAccent : p.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? p.accent : p.hover,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? p.accent : p.border,
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: p.accent,
      inactiveTrackColor: p.hover,
      thumbColor: p.accent,
      overlayColor: p.accent.withValues(alpha: 0.12),
      trackHeight: 4,
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 500),
      textStyle: textTheme.labelSmall!.copyWith(color: Colors.white),
      decoration: BoxDecoration(
        color: const Color(0xFF2F2E2B),
        borderRadius: BorderRadius.circular(6),
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: p.raised,
      surfaceTintColor: Colors.transparent,
    ),
    timePickerTheme: TimePickerThemeData(backgroundColor: p.raised),
  );
}
