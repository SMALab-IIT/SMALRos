// lib/main.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'screens/teach_pendant_screen.dart';
import 'services/providers.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  initialThemeIsDark = await loadThemePreference();
  runApp(
    const ProviderScope(
      child: RoboPlatformApp(),
    ),
  );
}


class RoboPlatformApp extends ConsumerWidget {
  const RoboPlatformApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDarkMode = ref.watch(isDarkModeProvider);

    return MaterialApp(
      title: 'SMAL ROS',
      debugShowCheckedModeBanner: false,
      themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        brightness: Brightness.light,
        useMaterial3: true,
        colorScheme: const ColorScheme.light(
          primary: Color(0xFFD92B2B),        // JAKA Industrial Red
          secondary: Color(0xFFE28413),      // Amber for light background
          surface: Color(0xFFFFFFFF),        // White card background
          background: Color(0xFFF4F4F6),     // Light gray background
          onBackground: Color(0xFF121212),   // Dark text
          onSurface: Color(0xFF1A1A1A),      // Dark text
          error: Color(0xFFC0392B),
        ),
        textTheme: const TextTheme(
          displayLarge: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold, color: Color(0xFF121212)),
          titleLarge: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold, color: Color(0xFF121212)),
          bodyMedium: TextStyle(fontFamily: 'Inter', color: Color(0xFF242424)),
          bodySmall: TextStyle(fontFamily: 'Inter', color: Color(0xFF555555)),
        ),
        cardTheme: const CardThemeData(
          color: Color(0xFFFFFFFF),
          elevation: 2,
        ),
        dividerColor: const Color(0xFFE2E2E6),
        switchTheme: SwitchThemeData(
          thumbColor: MaterialStateProperty.resolveWith((states) {
            if (states.contains(MaterialState.selected)) {
              return const Color(0xFFE28413);
            }
            return const Color(0xFFD92B2B);
          }),
          trackColor: MaterialStateProperty.resolveWith((states) {
            if (states.contains(MaterialState.selected)) {
              return const Color(0xFFE28413).withOpacity(0.3);
            }
            return const Color(0xFFD92B2B).withOpacity(0.3);
          }),
        ),
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFD92B2B),        // JAKA Industrial Red
          secondary: Color(0xFFFAB387),      // Soft Industrial Amber
          surface: Color(0xFF1A1A1A),        // Slate/charcoal base card color
          background: Color(0xFF121212),     // Graphite deepest black
          onBackground: Colors.white,
          onSurface: Colors.white,
          error: Color(0xFFC0392B),          // Safety emergency red
        ),
        textTheme: const TextTheme(
          displayLarge: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold, color: Colors.white),
          titleLarge: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold, color: Colors.white),
          bodyMedium: TextStyle(fontFamily: 'Inter', color: Color(0xFFCDD6F4)),
          bodySmall: TextStyle(fontFamily: 'Inter', color: Colors.grey),
        ),
        cardTheme: const CardThemeData(
          color: Color(0xFF1A1A1A),
          elevation: 4,
        ),
        dividerColor: const Color(0xFF222222),
        switchTheme: SwitchThemeData(
          thumbColor: MaterialStateProperty.resolveWith((states) {
            if (states.contains(MaterialState.selected)) {
              return const Color(0xFFFAB387);
            }
            return const Color(0xFFD92B2B);
          }),
          trackColor: MaterialStateProperty.resolveWith((states) {
            if (states.contains(MaterialState.selected)) {
              return const Color(0xFFFAB387).withOpacity(0.3);
            }
            return const Color(0xFFD92B2B).withOpacity(0.3);
          }),
        ),
      ),
      home: const TeachPendantScreen(),
    );
  }
}
