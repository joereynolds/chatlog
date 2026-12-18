import 'package:flutter/material.dart';

// WhatsApp's dark palette.
const _background = Color(0xFF0B141A);
const _bar = Color(0xFF1F2C34);
const _raised = Color(0xFF233138);
const _field = Color(0xFF2A3942);
const _bubble = Color(0xFF005C4B);
const _green = Color(0xFF00A884);
const _text = Color(0xFFE9EDEF);
const _muted = Color(0xFF8696A0);

final appTheme = ThemeData(
  colorScheme:
      ColorScheme.fromSeed(
        seedColor: _green,
        brightness: Brightness.dark,
      ).copyWith(
        primary: _green,
        onPrimary: _background,
        primaryContainer: _bubble,
        onPrimaryContainer: _text,
        secondaryContainer: _bubble,
        onSecondaryContainer: _text,
        surface: _background,
        onSurface: _text,
        onSurfaceVariant: _muted,
        surfaceContainerLow: _bar,
        surfaceContainer: _raised,
        surfaceContainerHigh: _raised,
        surfaceContainerHighest: _field,
        inverseSurface: _raised,
        onInverseSurface: _text,
        inversePrimary: _green,
        outline: _muted,
        outlineVariant: _field,
      ),
  appBarTheme: const AppBarTheme(
    backgroundColor: _bar,
    scrolledUnderElevation: 0,
  ),
  floatingActionButtonTheme: const FloatingActionButtonThemeData(
    backgroundColor: _green,
    foregroundColor: _background,
  ),
  // Material's default letter spacing looks loose at these sizes.
  textTheme: const TextTheme(
    titleMedium: TextStyle(letterSpacing: 0),
    bodyLarge: TextStyle(letterSpacing: 0),
    bodyMedium: TextStyle(letterSpacing: 0),
    bodySmall: TextStyle(letterSpacing: 0, color: _muted),
    labelMedium: TextStyle(letterSpacing: 0, color: _muted),
    labelSmall: TextStyle(letterSpacing: 0),
  ),
);
