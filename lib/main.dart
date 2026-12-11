import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/config.dart';
import 'core/preferences.dart';
import 'core/theme.dart';
import 'features/ledger/presentation/dashboard.dart';
import 'features/ledger/presentation/expense_page.dart';
import 'features/ledger/presentation/group_pages.dart';
import 'l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = SharedPreferencesAsync();
  final appearance = await loadAppearance(storage);
  AppConfig? config;
  try {
    config = AppConfig.fromEnvironment();
  } on FormatException {
    // Display the localized configuration error without opening a ledger.
  }
  runApp(
    ProviderScope(
      overrides: [
        if (config != null) configProvider.overrideWithValue(config),
        initialAppearanceProvider.overrideWithValue(appearance),
        preferencesStoreProvider.overrideWithValue(storage.setString),
      ],
      child: SharedLedgerApp(invalidConfig: config == null),
    ),
  );
}

class SharedLedgerApp extends ConsumerStatefulWidget {
  const SharedLedgerApp({super.key, this.invalidConfig = false});
  final bool invalidConfig;

  @override
  ConsumerState<SharedLedgerApp> createState() => _SharedLedgerAppState();
}

class _SharedLedgerAppState extends ConsumerState<SharedLedgerApp> {
  late final _router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => widget.invalidConfig
            ? Scaffold(
                body: Center(
                  child: Text(AppLocalizations.of(context)!.configError),
                ),
              )
            : const LedgerShell(0),
      ),
      GoRoute(
        path: '/activity',
        builder: (context, state) => const LedgerShell(1),
      ),
      GoRoute(
        path: '/balances',
        builder: (context, state) => const LedgerShell(2),
      ),
      GoRoute(
        path: '/expense',
        builder: (context, state) => const ExpensePage(),
      ),
      GoRoute(
        path: '/create',
        builder: (context, state) => const SetupPage(create: true),
      ),
      GoRoute(
        path: '/join',
        builder: (context, state) => const SetupPage(create: false),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsPage(),
      ),
    ],
    redirect: (context, state) =>
        widget.invalidConfig && state.uri.path != '/' ? '/' : null,
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appearance = ref.watch(appearanceProvider);
    return MaterialApp.router(
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context)!.app,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: Locale(appearance.language),
      themeMode: appearance.theme,
      theme: buildLedgerTheme(Brightness.light),
      darkTheme: buildLedgerTheme(Brightness.dark),
    );
  }
}
