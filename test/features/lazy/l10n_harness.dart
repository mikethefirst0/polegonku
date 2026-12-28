import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:opennutritracker/generated/l10n.dart';

MaterialApp lazyApp({
  required Widget home,
  TransitionBuilder? builder,
  ThemeData? theme,
  Locale locale = const Locale('ru'),
  bool debugShowCheckedModeBanner = true,
  Map<String, WidgetBuilder> routes = const {},
}) => MaterialApp(
  locale: locale,
  localizationsDelegates: const [
    S.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: S.supportedLocales,
  theme: theme,
  debugShowCheckedModeBanner: debugShowCheckedModeBanner,
  builder: builder,
  routes: routes,
  home: home,
);
