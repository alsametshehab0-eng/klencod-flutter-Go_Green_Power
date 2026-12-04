import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/auth/auth_state.dart';
import 'core/storage/local_store.dart';
import 'core/sync/sync_service.dart';
import 'core/sync/background_sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await BackgroundSyncScheduler.instance.initialize();
  } catch (_) {
    // Foreground synchronization remains available if Android scheduling cannot initialize.
  }
  runApp(const ProviderScope(child: GoGreenApp()));
}

class GoGreenApp extends ConsumerStatefulWidget {
  const GoGreenApp({super.key});
  @override
  ConsumerState<GoGreenApp> createState() => _GoGreenAppState();
}

class _GoGreenAppState extends ConsumerState<GoGreenApp> with WidgetsBindingObserver {
  StreamSubscription<List<ConnectivityResult>>? _connectivity;
  Timer? _debounce;
  bool _syncing = false;
  bool _wasAuthenticated = false;
  DateTime? _lastSync;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _connectivity = Connectivity().onConnectivityChanged.listen((results) {
      if (!results.contains(ConnectivityResult.none)) _scheduleSync();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _scheduleSync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectivity?.cancel();
    _debounce?.cancel();
    super.dispose();
  }

  void _scheduleSync() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), _syncIfNeeded);
  }

  Future<void> _syncIfNeeded() async {
    if (!mounted || _syncing || !ref.read(authProvider).authenticated) return;
    final last = _lastSync;
    if (last != null && DateTime.now().difference(last) < const Duration(seconds: 30)) return;
    _syncing = true;
    try {
      final store = await LocalStore.open();
      try {
        await SyncService(store, ref.read(apiClientProvider)).syncNow();
        _lastSync = DateTime.now();
      } finally {
        await store.close();
      }
    } catch (_) {
      // Keep the outbox intact; the next connectivity/resume event can retry.
    } finally {
      _syncing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final authenticated = ref.watch(authProvider).authenticated;
    if (authenticated && !_wasAuthenticated) {
      _scheduleSync();
      BackgroundSyncScheduler.instance.scheduleImmediate().catchError((_) {});
    }
    if (!authenticated && _wasAuthenticated) {
      // The worker also checks the secure access token before every run.
      BackgroundSyncScheduler.instance.cancelImmediate().catchError((_) {});
    }
    _wasAuthenticated = authenticated;
    return MaterialApp.router(
    title: 'Go Green Power', debugShowCheckedModeBanner: false,
    locale: const Locale('ar'), supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
    theme: AppTheme.light, darkTheme: AppTheme.dark, themeMode: ThemeMode.system,
    routerConfig: ref.watch(appRouterProvider),
  );
  }
}
