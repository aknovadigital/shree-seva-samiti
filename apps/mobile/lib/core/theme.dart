import 'package:material_ui/material_ui.dart';

class C {
  static const saffron = Color(0xFFE87520), saffronInk = Color(0xFFA94A08), maroon = Color(0xFF701C2B), deep = Color(0xFF5A1522), gold = Color(0xFFC89B4A), ivory = Color(0xFFFFF9F0), sand = Color(0xFFF9EFE0), line = Color(0xFFEBDDC8);
  static const text = Color(0xFF241C19), muted = Color(0xFF71645D), success = Color(0xFF18864B), warning = Color(0xFFA85A04), error = Color(0xFFC62828);
}

ThemeData appTheme({required bool senior}) {
  final cs = ColorScheme.fromSeed(seedColor: C.maroon, primary: C.maroon, onPrimary: Colors.white, secondary: C.saffron, onSecondary: C.text, surface: C.ivory, onSurface: C.text, onSurfaceVariant: senior ? C.text : C.muted, error: C.error, outline: C.line, outlineVariant: C.line, surfaceContainerHighest: C.sand);
  const fb = ['NotoGujarati', 'NotoDevanagari'];
  TextStyle h(double s, [FontWeight w = FontWeight.w600]) => TextStyle(fontFamily: 'Poppins', fontFamilyFallback: fb, fontSize: s, fontWeight: w, height: 1.25, color: C.text);
  final base = ThemeData(colorScheme: cs, fontFamily: 'Inter', fontFamilyFallback: fb, useMaterial3: true);
  final radius = BorderRadius.circular(14);
  return base.copyWith(
    scaffoldBackgroundColor: C.ivory,
    textTheme: base.textTheme.copyWith(displaySmall: h(34), headlineMedium: h(26), headlineSmall: h(22), titleLarge: h(19), titleMedium: h(16)).apply(bodyColor: C.text, displayColor: C.text),
    appBarTheme: AppBarTheme(backgroundColor: C.ivory, surfaceTintColor: Colors.transparent, foregroundColor: C.text, centerTitle: false, titleTextStyle: h(19), elevation: 0, scrolledUnderElevation: .5),
    cardTheme: CardThemeData(color: Colors.white, elevation: 0, margin: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: radius, side: const BorderSide(color: C.line))),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: Size(64, senior ? 58 : 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), textStyle: h(16))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: Size(64, senior ? 58 : 48), foregroundColor: C.maroon, side: const BorderSide(color: C.gold), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), textStyle: h(15, FontWeight.w500))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: C.saffronInk, minimumSize: const Size(48, 48), textStyle: h(15, FontWeight.w500))),
    inputDecorationTheme: InputDecorationThemeData(filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.line)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.line)), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.saffron, width: 2)), contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14)),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: Colors.white, indicatorColor: const Color(0xFFFBE0CB), height: senior ? 84 : 72, labelTextStyle: WidgetStatePropertyAll(TextStyle(fontFamily: 'Inter', fontFamilyFallback: fb, fontSize: senior ? 14 : 12.5, fontWeight: FontWeight.w600, color: C.text))),
    chipTheme: base.chipTheme.copyWith(backgroundColor: Colors.white, selectedColor: const Color(0xFFFBE0CB), side: const BorderSide(color: C.line), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
    dividerTheme: const DividerThemeData(color: C.line, space: 1),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    listTileTheme: const ListTileThemeData(iconColor: C.maroon, minVerticalPadding: 12),
    pageTransitionsTheme: senior ? PageTransitionsTheme(builders: {for (final p in TargetPlatform.values) p: const _NoMotion()}) : null,
  );
}

class _NoMotion extends PageTransitionsBuilder {
  const _NoMotion();
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> a, Animation<double> b, Widget child) => child;
}
