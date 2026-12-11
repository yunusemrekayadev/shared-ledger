import 'package:flutter/material.dart';

import '../features/ledger/domain/ledger.dart';

/// Brand tokens for Shared Ledger: a plum and amethyst palette with a warm
/// gold accent, mint for money owed to a member, and coral for money a
/// member still owes.
@immutable
class LedgerPalette extends ThemeExtension<LedgerPalette> {
  const LedgerPalette({
    required this.heroStart,
    required this.heroEnd,
    required this.onHero,
    required this.onHeroMuted,
    required this.accent,
    required this.onAccent,
    required this.positive,
    required this.negative,
    required this.groceries,
    required this.dining,
    required this.travel,
    required this.home,
    required this.other,
  });

  final Color heroStart;
  final Color heroEnd;
  final Color onHero;
  final Color onHeroMuted;
  final Color accent;
  final Color onAccent;
  final Color positive;
  final Color negative;
  final Color groceries;
  final Color dining;
  final Color travel;
  final Color home;
  final Color other;

  static const light = LedgerPalette(
    heroStart: Color(0xff2a1f55),
    heroEnd: Color(0xff5b3b7d),
    onHero: Colors.white,
    onHeroMuted: Color(0xffe6dcff),
    accent: Color(0xffe8a33d),
    onAccent: Color(0xff2b1700),
    positive: Color(0xff1f7a5c),
    negative: Color(0xffc2453b),
    groceries: Color(0xff2e7d4f),
    dining: Color(0xffc2552f),
    travel: Color(0xff2f6db5),
    home: Color(0xff8a4fa3),
    other: Color(0xff6b6478),
  );

  static const dark = LedgerPalette(
    heroStart: Color(0xff3a2c6e),
    heroEnd: Color(0xff6a4691),
    onHero: Colors.white,
    onHeroMuted: Color(0xffe6dcff),
    accent: Color(0xfff5be6a),
    onAccent: Color(0xff2b1700),
    positive: Color(0xff7fdcb8),
    negative: Color(0xffff9e94),
    groceries: Color(0xff86d6a4),
    dining: Color(0xffffa57f),
    travel: Color(0xff9cc3ff),
    home: Color(0xffdcaaf0),
    other: Color(0xffc3bcd0),
  );

  LinearGradient get hero => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [heroStart, heroEnd],
  );

  Color category(Category category) => switch (category) {
    Category.groceries => groceries,
    Category.dining => dining,
    Category.travel => travel,
    Category.home => home,
    Category.other => other,
  };

  @override
  LedgerPalette copyWith({Color? accent, Color? positive, Color? negative}) =>
      LedgerPalette(
        heroStart: heroStart,
        heroEnd: heroEnd,
        onHero: onHero,
        onHeroMuted: onHeroMuted,
        accent: accent ?? this.accent,
        onAccent: onAccent,
        positive: positive ?? this.positive,
        negative: negative ?? this.negative,
        groceries: groceries,
        dining: dining,
        travel: travel,
        home: home,
        other: other,
      );

  @override
  LedgerPalette lerp(LedgerPalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return LedgerPalette(
      heroStart: mix(heroStart, other.heroStart),
      heroEnd: mix(heroEnd, other.heroEnd),
      onHero: mix(onHero, other.onHero),
      onHeroMuted: mix(onHeroMuted, other.onHeroMuted),
      accent: mix(accent, other.accent),
      onAccent: mix(onAccent, other.onAccent),
      positive: mix(positive, other.positive),
      negative: mix(negative, other.negative),
      groceries: mix(groceries, other.groceries),
      dining: mix(dining, other.dining),
      travel: mix(travel, other.travel),
      home: mix(home, other.home),
      other: mix(this.other, other.other),
    );
  }
}

extension LedgerThemeContext on BuildContext {
  LedgerPalette get ledgerPalette =>
      Theme.of(this).extension<LedgerPalette>() ?? LedgerPalette.light;
}

ThemeData buildLedgerTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final colors =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff5b4596),
        brightness: brightness,
      ).copyWith(
        surface: light ? const Color(0xfffaf8ff) : const Color(0xff15131c),
        surfaceContainerLowest: light ? Colors.white : const Color(0xff100e16),
        surfaceContainerLow: light
            ? const Color(0xfff4f1fb)
            : const Color(0xff1c1924),
        surfaceContainer: light
            ? const Color(0xffefebf7)
            : const Color(0xff221f2b),
        surfaceContainerHigh: light
            ? const Color(0xffe9e4f3)
            : const Color(0xff2a2634),
        surfaceContainerHighest: light
            ? const Color(0xffe2dcef)
            : const Color(0xff332e3e),
      );
  final radius = BorderRadius.circular(16);
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    brightness: brightness,
  );
  final text = base.textTheme.copyWith(
    headlineMedium: base.textTheme.headlineMedium?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -0.8,
    ),
    headlineSmall: base.textTheme.headlineSmall?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -0.5,
    ),
    titleLarge: base.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -0.3,
    ),
    titleMedium: base.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
    ),
    labelLarge: base.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w700,
    ),
  );
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
      );
  return base.copyWith(
    scaffoldBackgroundColor: colors.surface,
    textTheme: text,
    extensions: [light ? LedgerPalette.light : LedgerPalette.dark],
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge?.copyWith(
        color: colors.onSurface,
        fontSize: 22,
        letterSpacing: -0.6,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.7)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: border(colors.outlineVariant),
      enabledBorder: border(colors.outlineVariant),
      focusedBorder: border(colors.primary, 2),
      errorBorder: border(colors.error),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: text.labelLarge?.copyWith(fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: radius),
        side: BorderSide(color: colors.outline),
        textStyle: text.labelLarge?.copyWith(fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: text.labelLarge,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      elevation: 0,
      backgroundColor: colors.surfaceContainerLow,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelMedium?.copyWith(
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w800
              : FontWeight.w500,
        ),
      ),
    ),
    badgeTheme: BadgeThemeData(
      backgroundColor: light
          ? LedgerPalette.light.accent
          : LedgerPalette.dark.accent,
      textColor: light
          ? LedgerPalette.light.onAccent
          : LedgerPalette.dark.onAccent,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: text.labelLarge,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbIcon: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const Icon(Icons.check_rounded)
            : null,
      ),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: colors.primary,
      linearTrackColor: colors.primaryContainer,
    ),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, space: 1),
  );
}
