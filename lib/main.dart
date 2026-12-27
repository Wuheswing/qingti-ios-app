import 'package:flutter/material.dart';

import 'screens/home_shell.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final appState = AppStateController();
  await appState.initialize();
  runApp(QingTiApp(appState: appState));
}

class QingTiApp extends StatelessWidget {
  final AppStateController appState;

  const QingTiApp({super.key, required this.appState});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final fontScale = appState.settings.fontScale.clamp(0.85, 1.4);
        return MaterialApp(
          title: '轻题',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode:
              appState.settings.darkMode ? ThemeMode.dark : ThemeMode.light,
          builder: (context, child) {
            final mediaQuery = MediaQuery.of(context);
            return MediaQuery(
              data: mediaQuery.copyWith(
                textScaler: TextScaler.linear(fontScale),
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: HomeShell(appState: appState),
        );
      },
    );
  }
}
