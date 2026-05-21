// lib/main.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'screens/project_list_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const ProviderScope(
      child: RoboPlatformApp(),
    ),
  );
}

class RoboPlatformApp extends StatelessWidget {
  const RoboPlatformApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RoboPlatform Control Center',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        // Define color scheme matching the dashboard's Catppuccin theme
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF89B4FA),       // Lavender / blue
          secondary: Color(0xFFFAB387),     // Warning peach / orange
          surface: Color(0xFF1E1E2E),       // Slate base card color
          background: Color(0xFF11111B),    // Dark shell black
          error: Color(0xFFF38BA8),         // Safety alert red
        ),
        // Modern typography styles
        textTheme: const TextTheme(
          displayLarge: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold),
          titleLarge: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold),
          bodyMedium: TextStyle(fontFamily: 'Inter'),
          bodySmall: TextStyle(fontFamily: 'Inter'),
        ),
        cardTheme: const CardThemeData(
          color: Color(0xFF1E1E2E),
          elevation: 4,
        ),
        switchTheme: SwitchThemeData(
          thumbColor: MaterialStateProperty.resolveWith((states) {
            if (states.contains(MaterialState.selected)) {
              return const Color(0xFFFAB387);
            }
            return const Color(0xFF89B4FA);
          }),
          trackColor: MaterialStateProperty.resolveWith((states) {
            if (states.contains(MaterialState.selected)) {
              return const Color(0xFFFAB387).withOpacity(0.3);
            }
            return const Color(0xFF89B4FA).withOpacity(0.3);
          }),
        ),
      ),
      home: const ProjectListScreen(),
    );
  }
}
