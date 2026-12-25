import 'package:flutter/material.dart';

/// Design tokens from the prototype (validated data-viz palette).
class Pal {
  const Pal(this.dark);

  factory Pal.of(BuildContext context) => Pal(Theme.of(context).brightness == Brightness.dark);

  final bool dark;

  Color get page => dark ? const Color(0xFF0D0D0D) : const Color(0xFFF9F9F7);
  Color get card => dark ? const Color(0xFF1A1A19) : const Color(0xFFFFFFFF);
  Color get text => dark ? const Color(0xFFF0EFEC) : const Color(0xFF0B0B0B);
  Color get text2 => dark ? const Color(0xFFC3C2B7) : const Color(0xFF52514E);
  Color get muted => const Color(0xFF898781);
  Color get grid => dark ? const Color(0xFF2C2C2A) : const Color(0xFFE1E0D9);
  Color get axis => dark ? const Color(0xFF383835) : const Color(0xFFC3C2B7);
  Color get border => dark ? const Color(0x1AFFFFFF) : const Color(0x1A0B0B0B);
  Color get accent => dark ? const Color(0xFF3987E5) : const Color(0xFF2A78D6);
  Color get accentSoft => dark ? const Color(0xFF1D2A3A) : const Color(0xFFE3EEFB);
  Color get up => dark ? const Color(0xFF0CA30C) : const Color(0xFF006300);
  Color get down => const Color(0xFFD03B3B);
  Color get other => const Color(0xFF898781);

  /// Categorical series, fixed order (never cycled).
  List<Color> get series => dark
      ? const [
          Color(0xFF3987E5), Color(0xFFD95926), Color(0xFF199E70), Color(0xFFC98500),
          Color(0xFFD55181), Color(0xFF008300), Color(0xFF9085E9), Color(0xFFE66767),
        ]
      : const [
          Color(0xFF2A78D6), Color(0xFFEB6834), Color(0xFF1BAF7A), Color(0xFFEDA100),
          Color(0xFFE87BA4), Color(0xFF008300), Color(0xFF6250D6), Color(0xFFE34948),
        ];

  /// Sequential blue ramp (low -> high).
  List<Color> get seq => dark
      ? const [Color(0xFF184F95), Color(0xFF1C5CAB), Color(0xFF256ABF), Color(0xFF3987E5), Color(0xFF6DA7EC), Color(0xFF9EC5F4)]
      : const [Color(0xFFCDE2FB), Color(0xFF9EC5F4), Color(0xFF6DA7EC), Color(0xFF3987E5), Color(0xFF256ABF), Color(0xFF184F95)];

  /// Status colors: always paired with an icon + label.
  static const good = Color(0xFF0CA30C);
  static const warning = Color(0xFFFAB219);
  static const serious = Color(0xFFEC835A);
  static const critical = Color(0xFFD03B3B);

  /// Fixed color per life area for charts; areas outside the first seven fold into "other".
  Color areaColor(String key) {
    const idx = {'health': 0, 'career': 1, 'relationships': 2, 'learning': 3, 'rest': 4, 'spirit': 5, 'mind': 6};
    final i = idx[key];
    return i == null ? other : series[i];
  }

  /// Sequential color for 0..1 (null -> transparent, 0 -> grid).
  Color seqColor(double? v) {
    if (v == null) return Colors.transparent;
    if (v <= 0) return grid;
    final i = (v * 5.999).floor().clamp(0, 5).toInt();
    return seq[i];
  }

  /// Whether text on a sequential cell should be light.
  bool seqIsDark(double? v) => v != null && (dark ? v < 0.45 : v > 0.55);
}

ThemeData buildTheme(Brightness brightness) {
  final pal = Pal(brightness == Brightness.dark);
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2A78D6), brightness: brightness).copyWith(
    primary: pal.accent,
    onPrimary: Colors.white,
    surface: pal.page,
    onSurface: pal.text,
    error: Pal.critical,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: pal.page,
    appBarTheme: AppBarTheme(
      backgroundColor: pal.page,
      foregroundColor: pal.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: pal.text),
    ),
    dividerColor: pal.border,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: pal.card,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: pal.border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: pal.border)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: BorderSide(color: pal.border),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: pal.card,
      indicatorColor: pal.accentSoft,
      surfaceTintColor: Colors.transparent,
      height: 68,
    ),
  );
}
