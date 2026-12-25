import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

/// Design tokens, mirrored from the web version.
@immutable
class Tokens extends ThemeExtension<Tokens> {
  const Tokens({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.ink,
    required this.muted,
    required this.line,
    required this.accent,
    required this.accentSoft,
    required this.accentInk,
    required this.danger,
    required this.dangerSoft,
    required this.ok,
    required this.okSoft,
  });

  final Color bg, surface, surface2, ink, muted, line;
  final Color accent, accentSoft, accentInk, danger, dangerSoft, ok, okSoft;

  static const light = Tokens(
    bg: Color(0xFFECEFF5),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFF4F6FA),
    ink: Color(0xFF141B2D),
    muted: Color(0xFF5A6378),
    line: Color(0xFFDCE1EA),
    accent: Color(0xFFE9862A),
    accentSoft: Color(0xFFFCEBD9),
    accentInk: Color(0xFF3A1F05),
    danger: Color(0xFFCF3B33),
    dangerSoft: Color(0xFFFBE4E2),
    ok: Color(0xFF1C9467),
    okSoft: Color(0xFFDDF3EA),
  );

  static const dark = Tokens(
    bg: Color(0xFF0C111D),
    surface: Color(0xFF151C2D),
    surface2: Color(0xFF1B2337),
    ink: Color(0xFFE9EDF6),
    muted: Color(0xFF939CB2),
    line: Color(0xFF283149),
    accent: Color(0xFFF5A04A),
    accentSoft: Color(0xFF3A2814),
    accentInk: Color(0xFF1E1103),
    danger: Color(0xFFFF6B60),
    dangerSoft: Color(0xFF3B1C1D),
    ok: Color(0xFF3CCB8F),
    okSoft: Color(0xFF14302A),
  );

  @override
  Tokens copyWith() => this;

  @override
  Tokens lerp(ThemeExtension<Tokens>? other, double t) {
    if (other is! Tokens) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return Tokens(
      bg: l(bg, other.bg),
      surface: l(surface, other.surface),
      surface2: l(surface2, other.surface2),
      ink: l(ink, other.ink),
      muted: l(muted, other.muted),
      line: l(line, other.line),
      accent: l(accent, other.accent),
      accentSoft: l(accentSoft, other.accentSoft),
      accentInk: l(accentInk, other.accentInk),
      danger: l(danger, other.danger),
      dangerSoft: l(dangerSoft, other.dangerSoft),
      ok: l(ok, other.ok),
      okSoft: l(okSoft, other.okSoft),
    );
  }
}

extension TokensX on BuildContext {
  Tokens get c => Theme.of(this).extension<Tokens>()!;
}

/// Fonts are bundled in assets/fonts (see pubspec.yaml).
TextStyle _font(String family, TextStyle base) => base.copyWith(fontFamily: family);

TextStyle display(BuildContext context, double size, {FontWeight weight = FontWeight.w700, Color? color}) =>
    _font('Bricolage Grotesque',
        TextStyle(fontSize: size, fontWeight: weight, letterSpacing: -0.4, height: 1.1, color: color ?? context.c.ink));

TextStyle mono(BuildContext context, double size, {FontWeight weight = FontWeight.w600, Color? color}) =>
    _font('JetBrains Mono',
        TextStyle(fontSize: size, fontWeight: weight, color: color ?? context.c.ink,
            fontFeatures: const [FontFeature.tabularFigures()]));

ThemeData buildTheme(Brightness b) {
  final t = b == Brightness.light ? Tokens.light : Tokens.dark;
  final scheme = ColorScheme(
    brightness: b,
    primary: t.ink,
    onPrimary: t.bg,
    secondary: t.accent,
    onSecondary: t.accentInk,
    error: t.danger,
    onError: Colors.white,
    surface: t.surface,
    onSurface: t.ink,
    surfaceContainerHighest: t.surface2,
    outline: t.line,
  );
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Figtree',
    brightness: b,
    colorScheme: scheme,
    scaffoldBackgroundColor: t.bg,
    extensions: [t],
    dividerColor: t.line,
    splashFactory: InkSparkle.splashFactory,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: t.ink, displayColor: t.ink),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: t.surface2,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: t.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: t.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: t.accent, width: 2)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: t.ink,
        foregroundColor: t.bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: t.ink,
        side: BorderSide(color: t.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: t.ink,
      contentTextStyle: TextStyle(color: t.bg, fontWeight: FontWeight.w600),
      actionTextColor: t.accent,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: t.surface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.accent : t.line),
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
  );
}
