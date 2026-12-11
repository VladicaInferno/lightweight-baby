import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class C {
  static const bg = Color(0xFF000000);
  static const surface = Color(0xFF0D0D0D);
  static const card = Color(0xFF141414);
  static const cardHi = Color(0xFF1C1C1C);
  static const line = Color(0xFF262626);
  static const red = Color(0xFFE10600);
  static const redHi = Color(0xFFFF2A1F);
  static const redDim = Color(0xFF3A0705);
  static const text = Color(0xFFFFFFFF);
  static const text2 = Color(0xFFA3A3A3);
  static const text3 = Color(0xFF666666);
  static const green = Color(0xFF2ECC71);
}

const display = 'BebasNeue';

TextStyle disp(double size, {Color color = C.text, double spacing = 1}) =>
    TextStyle(
      fontFamily: display,
      fontSize: size,
      color: color,
      letterSpacing: spacing,
      height: 1.0,
      fontFamilyFallback: displayFallback,
      fontVariations: displayVariations,
    );

/// Bebas Neue has no Cyrillic: Ukrainian letters fall back to Oswald.
const displayFallback = ['Oswald'];
const displayVariations = [FontVariation('wght', 500)];

ThemeData buildTheme() {
  final scheme = const ColorScheme.dark(
    primary: C.red,
    onPrimary: Colors.white,
    secondary: C.red,
    onSecondary: Colors.white,
    surface: C.bg,
    onSurface: C.text,
    surfaceContainerHighest: C.card,
    surfaceContainerHigh: C.card,
    surfaceContainer: C.surface,
    surfaceContainerLow: C.surface,
    surfaceContainerLowest: C.bg,
    outline: C.line,
    outlineVariant: C.line,
    error: C.redHi,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: C.bg,
    canvasColor: C.bg,
    splashFactory: InkSparkle.splashFactory,
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: C.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: display,
        fontFamilyFallback: displayFallback,
        fontVariations: displayVariations,
        fontSize: 30,
        letterSpacing: 1.5,
        color: C.text,
      ),
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: C.bg,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: C.bg,
      surfaceTintColor: Colors.transparent,
      indicatorColor: C.redDim,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: s.contains(WidgetState.selected) ? C.text : C.text3,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? C.red : C.text3,
        ),
      ),
    ),
    cardTheme: const CardThemeData(
      color: C.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: C.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(22)),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: C.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: C.line,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.red, width: 1.5),
      ),
      labelStyle: const TextStyle(color: C.text2),
      hintStyle: const TextStyle(color: C.text3),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.red,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.text,
        side: const BorderSide(color: C.line),
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: C.red),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: C.card,
      selectedColor: C.redDim,
      side: BorderSide(color: C.line),
      labelStyle: TextStyle(color: C.text),
      shape: StadiumBorder(),
    ),
    dividerTheme: const DividerThemeData(color: C.line, thickness: 1, space: 1),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : C.text3,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? C.red : C.card,
      ),
      trackOutlineColor: WidgetStateProperty.all(C.line),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: C.cardHi,
      contentTextStyle: TextStyle(color: C.text),
      behavior: SnackBarBehavior.floating,
    ),
    listTileTheme: const ListTileThemeData(iconColor: C.text2),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: C.red),
    timePickerTheme: const TimePickerThemeData(
      backgroundColor: C.card,
      dialHandColor: C.red,
    ),
  );
}
