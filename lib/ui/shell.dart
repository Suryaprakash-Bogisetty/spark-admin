import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:spark_admin/core/providers.dart';
import 'package:spark_admin/ui/widgets.dart';

/// Navigation rail (wide screens) / drawer-less bottom bar (narrow) around the portal pages.
class PortalShell extends ConsumerWidget {
  const PortalShell({required this.location, required this.child, super.key});

  static const List<({String path, String label, IconData icon})> pages = [
    (path: '/', label: 'Dashboard', icon: Icons.dashboard_outlined),
    (path: '/reports', label: 'Reports', icon: Icons.flag_outlined),
    (path: '/users', label: 'Users', icon: Icons.people_outline),
    (path: '/appeals', label: 'Appeals', icon: Icons.gavel_outlined),
    (path: '/issues', label: 'Issues', icon: Icons.campaign_outlined),
    (path: '/verifications', label: 'Gov staff', icon: Icons.verified_user_outlined),
    (path: '/offices', label: 'Offices', icon: Icons.account_balance_outlined),
    (path: '/audit', label: 'Audit log', icon: Icons.history),
  ];

  final String location;
  final Widget child;

  int get _index {
    for (var i = pages.length - 1; i > 0; i--) {
      if (location.startsWith(pages[i].path)) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).me;
    final wide = MediaQuery.sizeOf(context).width >= 800;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Spark admin'),
        actions: [
          if (me != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(child: Text('@${me.username ?? me.userId.substring(0, 8)} · ${humanize(me.role)}')),
            ),
          IconButton(
            key: const Key('sign-out'),
            tooltip: 'Sign out',
            onPressed: () => ref.read(sessionProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _index,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: (i) => context.go(pages[i].path),
                  destinations: [
                    for (final p in pages) NavigationRailDestination(icon: Icon(p.icon), label: Text(p.label)),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: child),
              ],
            )
          : child,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => context.go(pages[i].path),
              destinations: [for (final p in pages) NavigationDestination(icon: Icon(p.icon), label: p.label)],
            ),
    );
  }
}
