import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../features/auth/pin_lock_screen.dart';
import '../features/host/host_profile.dart';
import '../features/host/host_setup_screen.dart';
import '../providers/app_preferences_provider.dart';
import '../screens/home_shell.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final host = ref.watch(hostProfileProvider);

  String initialLocation = '/setup';
  if (host.isSetupComplete) {
    initialLocation = host.hasPin ? '/pin' : '/home';
  }

  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/setup',
        builder: (context, state) => const HostSetupScreen(),
      ),
      GoRoute(
        path: '/pin',
        builder: (context, state) => const PinLockScreen(),
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) {
          final prefs = ref.watch(appPreferencesProvider);
          return HomeShell(
            isTelugu: prefs.isTelugu,
            isDarkMode: prefs.isDarkMode,
            onToggleLanguage: () =>
                ref.read(appPreferencesProvider.notifier).toggleLanguage(),
            onToggleTheme: () =>
                ref.read(appPreferencesProvider.notifier).toggleTheme(),
          );
        },
      ),
    ],
  );
});
