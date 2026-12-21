import 'package:flutter/material.dart';

abstract final class LiftTheme {
  static const background = Color(0xFF181625);
  static const surface = Color(0xFF242136);
  static const elevated = Color(0xFF302B46);
  static const line = Color(0xFF443C59);
  static const text = Color(0xFFF6F1FF);
  static const muted = Color(0xFFC5BDD6);
  static const accent = Color(0xFFD4BBFF);
  static const violet = Color(0xFFA171FF);
  static const health = Color(0xFFFF8394);
  static const amber = Color(0xFFFFC589);
  static const display = 'HomeDisplay';

  static final data = ThemeData(
    useMaterial3: true,
    fontFamily: 'Roboto',
    colorScheme: const ColorScheme.dark(
      primary: accent,
      onPrimary: Color(0xFF2B174E),
      secondary: violet,
      surface: surface,
      onSurface: text,
      onSurfaceVariant: muted,
      surfaceContainerHighest: elevated,
      outline: line,
      error: health,
    ),
    scaffoldBackgroundColor: background,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        ...const PageTransitionsTheme().builders,
        TargetPlatform.android: const PredictiveBackPageTransitionsBuilder(
          fallbackColor: background,
        ),
      },
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: background,
      foregroundColor: text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 21,
        fontWeight: FontWeight.w700,
        color: text,
      ),
    ),
    dividerTheme: const DividerThemeData(color: line, thickness: 1),
    listTileTheme: const ListTileThemeData(iconColor: accent, textColor: text),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: background,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );

  static const months = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];

  static String date(DateTime day) => '${day.day} ${months[day.month - 1]}';

  static String dateLabel(Object? value) {
    final day = value is String ? DateTime.tryParse(value) : null;
    return day == null ? 'Sin fecha' : date(day.toLocal());
  }
}

class LiftPanel extends StatelessWidget {
  const LiftPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Material(
    color: LiftTheme.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: LiftTheme.line),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

class LiftNotice extends StatelessWidget {
  const LiftNotice({
    super.key,
    required this.icon,
    required this.message,
    this.onRetry,
  });

  final IconData icon;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => LiftPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: LiftTheme.accent),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        if (onRetry != null)
          TextButton(onPressed: onRetry, child: const Text('Reintentar')),
      ],
    ),
  );
}
