import 'package:flutter/material.dart';

import 'backend/backend.dart';
import 'l10n/l10n.dart';
import 'ui/home.dart';
import 'ui/theme.dart';

void main() => runApp(AdropApp(backend: Backend()));

class AdropApp extends StatelessWidget {
  const AdropApp({super.key, required this.backend});

  final Backend backend;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'adrop',
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AdropTheme.build(Brightness.light),
      darkTheme: AdropTheme.build(Brightness.dark),
      home: HomePage(backend: backend),
    );
  }
}
