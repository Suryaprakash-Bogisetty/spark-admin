import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:spark_admin/core/providers.dart';
import 'package:spark_admin/ui/civic_pages.dart';
import 'package:spark_admin/ui/login_screen.dart';
import 'package:spark_admin/ui/pages.dart';
import 'package:spark_admin/ui/shell.dart';

/// Where the session state allows staff to be.
String? portalRedirect(SessionStatus status, String location) => switch (status) {
  SessionStatus.loading || SessionStatus.offline => location == '/loading' ? null : '/loading',
  SessionStatus.signedOut => location == '/login' ? null : '/login',
  SessionStatus.notStaff => location == '/denied' ? null : '/denied',
  SessionStatus.ready => const {'/login', '/denied', '/loading'}.contains(location) ? '/' : null,
};

final routerProvider = Provider<GoRouter>((ref) {
  final status = ValueNotifier<SessionStatus>(ref.read(sessionProvider).status);
  ref
    ..listen(sessionProvider, (_, next) => status.value = next.status)
    ..onDispose(status.dispose);
  return GoRouter(
    initialLocation: '/loading',
    refreshListenable: status,
    redirect: (_, state) => portalRedirect(status.value, state.matchedLocation),
    routes: [
      GoRoute(path: '/loading', builder: (_, _) => const _Loading()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/denied', builder: (_, _) => const NotStaffScreen()),
      ShellRoute(
        builder: (_, state, child) => PortalShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(path: '/', builder: (_, _) => const DashboardPage()),
          GoRoute(path: '/reports', builder: (_, _) => const ReportsPage()),
          GoRoute(
            path: '/reports/:type/:id',
            builder: (_, s) => TargetPage(type: s.pathParameters['type']!, id: s.pathParameters['id']!),
          ),
          GoRoute(path: '/users', builder: (_, _) => const UsersPage()),
          GoRoute(path: '/users/:id', builder: (_, s) => UserPage(id: s.pathParameters['id']!)),
          GoRoute(path: '/appeals', builder: (_, _) => const AppealsPage()),
          GoRoute(path: '/audit', builder: (_, _) => const AuditPageView()),
          GoRoute(path: '/issues', builder: (_, _) => const IssuesPage()),
          GoRoute(path: '/verifications', builder: (_, _) => const VerificationsPage()),
          GoRoute(path: '/offices', builder: (_, _) => const InstitutionsPage()),
        ],
      ),
    ],
  );
});

class SparkAdminApp extends ConsumerWidget {
  const SparkAdminApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ThemeData theme(Brightness b) => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF493EE5), brightness: b),
    );
    return MaterialApp.router(
      title: 'Spark admin',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      routerConfig: ref.watch(routerProvider),
    );
  }
}

class _Loading extends ConsumerWidget {
  const _Loading();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    return Scaffold(
      body: Center(
        child: session.status == SessionStatus.offline
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(session.message ?? "Can't reach the Spark API"),
                  const SizedBox(height: 12),
                  OutlinedButton(onPressed: () => ref.read(sessionProvider.notifier).check(), child: const Text('Retry')),
                ],
              )
            : const CircularProgressIndicator(),
      ),
    );
  }
}
