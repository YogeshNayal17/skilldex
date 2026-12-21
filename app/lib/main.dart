import 'package:flutter/material.dart';

import 'home_screen.dart';

void main() => runApp(const SkillApp());

class SkillApp extends StatelessWidget {
  const SkillApp({super.key});

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness b) => ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.indigo,
        brightness: b,
      ),
      useMaterial3: true,
    );
    return MaterialApp(
      title: 'SkillDex',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      home: const HomeScreen(),
    );
  }
}
