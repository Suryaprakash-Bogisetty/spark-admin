import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:spark_admin/core/api_client.dart';
import 'package:spark_admin/core/models.dart';
import 'package:spark_admin/core/providers.dart';
import 'package:spark_admin/ui/widgets.dart';

// ------------------------------------------------------------------ dashboard

final statsProvider = FutureProvider<Stats>((ref) => ref.watch(adminApiProvider).stats());

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(statsProvider);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(statsProvider.future),
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Today', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          stats.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => ErrorBox(error: e, onRetry: () => ref.invalidate(statsProvider)),
            data: (s) => Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                _StatCard('Open reports', s.openReports, Icons.flag, () => context.go('/reports')),
                _StatCard('Open appeals', s.openAppeals, Icons.gavel, () => context.go('/appeals')),
                _StatCard('Suspended accounts', s.suspendedUsers, Icons.block, () => context.go('/users')),
                _StatCard('Actions (24 h)', s.actionsToday, Icons.history, () => context.go('/audit')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard(this.label, this.value, this.icon, this.onTap);

  final String label;
  final int value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 220,
    child: Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 8),
              Text('$value', style: Theme.of(context).textTheme.headlineMedium),
              Text(label),
            ],
          ),
        ),
      ),
    ),
  );
}

// ------------------------------------------------------------------ reports

final FutureProviderFamily<List<QueueItem>, String> queueProvider = FutureProvider.family<List<QueueItem>, String>(
  (ref, status) => ref.watch(adminApiProvider).queue(status),
);

class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  String _status = 'OPEN';

  @override
  Widget build(BuildContext context) {
    final queue = ref.watch(queueProvider(_status));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
          child: Row(
            children: [
              Text('Reports', style: Theme.of(context).textTheme.headlineSmall),
              const Spacer(),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'OPEN', label: Text('Open')),
                  ButtonSegment(value: 'ACTIONED', label: Text('Actioned')),
                  ButtonSegment(value: 'DISMISSED', label: Text('Dismissed')),
                ],
                selected: {_status},
                onSelectionChanged: (s) => setState(() => _status = s.first),
              ),
            ],
          ),
        ),
        Expanded(
          child: queue.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorBox(error: e, onRetry: () => ref.invalidate(queueProvider(_status))),
            data: (items) => items.isEmpty
                ? const Center(child: Text('Nothing here. 🎉'))
                : RefreshIndicator(
                    onRefresh: () => ref.refresh(queueProvider(_status).future),
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, i) {
                        final q = items[i];
                        return Card(
                          child: InkWell(
                            key: Key('queue-${q.target.id}'),
                            onTap: () => context.go('/reports/${q.target.type}/${q.target.id}'),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        '${q.reportCount} report${q.reportCount == 1 ? '' : 's'}',
                                        style: Theme.of(context).textTheme.titleMedium,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text(q.reasons.map(humanize).join(', '))),
                                      Text(fmtTime(q.latestAt), style: Theme.of(context).textTheme.bodySmall),
                                    ],
                                  ),
                                  const Divider(),
                                  TargetCard(target: q.target, compact: true),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

final FutureProviderFamily<TargetDetail, ({String type, String id})> targetProvider =
    FutureProvider.family<TargetDetail, ({String type, String id})>(
      (ref, key) => ref.watch(adminApiProvider).target(key.type, key.id),
    );

/// One reported item: preview, reports, history, actions.
class TargetPage extends ConsumerStatefulWidget {
  const TargetPage({required this.type, required this.id, super.key});

  final String type;
  final String id;

  @override
  ConsumerState<TargetPage> createState() => _TargetPageState();
}

class _TargetPageState extends ConsumerState<TargetPage> {
  bool _busy = false;

  Future<void> _act(String action, String type, String id, String title) async {
    final reason = await askReason(context, title: title);
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(adminApiProvider).act(action, type, id, reason);
      ref
        ..invalidate(targetProvider((type: widget.type, id: widget.id)))
        ..invalidate(queueProvider)
        ..invalidate(statsProvider);
      if (mounted) snack(context, '${humanize(action)}: done');
    } on ApiException catch (e) {
      if (mounted) snack(context, e.display);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(targetProvider((type: widget.type, id: widget.id)));
    final theme = Theme.of(context);
    return detail.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorBox(error: e),
      data: (d) {
        final t = d.target;
        final owner = t.owner;
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Row(
              children: [
                IconButton(onPressed: () => context.go('/reports'), icon: const Icon(Icons.arrow_back)),
                Text('Reported ${humanize(t.type).toLowerCase()}', style: theme.textTheme.headlineSmall),
              ],
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: TargetCard(
                  target: t,
                  onOwnerTap: owner == null ? null : () => context.go('/users/${owner.userId}'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (t.isContent && t.state == 'ACTIVE')
                  FilledButton.icon(
                    key: const Key('remove'),
                    style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.error),
                    onPressed: _busy ? null : () => _act('REMOVE_CONTENT', t.type, t.id, 'Remove this content'),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Remove'),
                  ),
                if (t.isContent && t.state == 'REMOVED')
                  OutlinedButton.icon(
                    key: const Key('restore'),
                    onPressed: _busy ? null : () => _act('RESTORE_CONTENT', t.type, t.id, 'Restore this content'),
                    icon: const Icon(Icons.restore),
                    label: const Text('Restore'),
                  ),
                if (owner != null && !owner.suspended)
                  OutlinedButton.icon(
                    key: const Key('suspend'),
                    onPressed: _busy ? null : () => _act('SUSPEND_USER', 'USER', owner.userId, 'Suspend ${owner.label}'),
                    icon: const Icon(Icons.block),
                    label: Text('Suspend ${owner.label}'),
                  ),
                if (owner != null && owner.suspended)
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _act('UNSUSPEND_USER', 'USER', owner.userId, 'Unsuspend ${owner.label}'),
                    icon: const Icon(Icons.lock_open),
                    label: Text('Unsuspend ${owner.label}'),
                  ),
                if (d.reports.any((r) => r.status == 'OPEN'))
                  TextButton.icon(
                    key: const Key('dismiss'),
                    onPressed: _busy ? null : () => _act('DISMISS_REPORTS', t.type, t.id, 'Dismiss the reports'),
                    icon: const Icon(Icons.check),
                    label: const Text('Nothing wrong: dismiss'),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            Text('Reports (${d.reports.length})', style: theme.textTheme.titleMedium),
            for (final r in d.reports)
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: Text(humanize(r.reason)),
                subtitle: Text([if (r.details != null) r.details!, 'by @${r.reporter ?? '?'} · ${fmtTime(r.createdAt)}'].join('\n')),
                trailing: StateChip(r.status),
              ),
            const SizedBox(height: 16),
            Text('History', style: theme.textTheme.titleMedium),
            if (d.actions.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('No decisions yet.')),
            for (final a in d.actions) ActionTile(a),
          ],
        );
      },
    );
  }
}

class ActionTile extends StatelessWidget {
  const ActionTile(this.a, {super.key});

  final ActionItem a;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.history),
    title: Text('${humanize(a.action)} · ${humanize(a.targetType)}${a.targetUsername == null ? '' : ' of @${a.targetUsername}'}'),
    subtitle: Text('${a.reason}\nby @${a.moderator ?? '?'} · ${fmtTime(a.createdAt)}'),
    isThreeLine: true,
  );
}

// ------------------------------------------------------------------ users

class UsersPage extends ConsumerStatefulWidget {
  const UsersPage({super.key});

  @override
  ConsumerState<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends ConsumerState<UsersPage> {
  final _q = TextEditingController();
  Future<List<UserCard>>? _results;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _search() {
    if (_q.text.trim().length < 2) return;
    setState(() => _results = ref.read(adminApiProvider).findUsers(_q.text.trim()));
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Text('Users', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 12),
      TextField(
        key: const Key('user-search'),
        controller: _q,
        decoration: InputDecoration(
          labelText: 'Username, name or full mobile number',
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(onPressed: _search, icon: const Icon(Icons.search)),
        ),
        onSubmitted: (_) => _search(),
      ),
      const SizedBox(height: 12),
      if (_results != null)
        FutureBuilder<List<UserCard>>(
          future: _results,
          builder: (context, snap) {
            if (snap.hasError) return ErrorBox(error: snap.error!);
            if (!snap.hasData) return const LinearProgressIndicator();
            if (snap.data!.isEmpty) return const Text('No accounts found.');
            return Column(
              children: [
                for (final u in snap.data!)
                  ListTile(
                    key: Key('user-${u.userId}'),
                    leading: CircleAvatar(child: Text((u.displayName ?? '?').characters.first)),
                    title: Text(u.displayName ?? '(no profile)'),
                    subtitle: Text('${u.label} · ${u.openReports} open reports · joined ${fmtTime(u.createdAt)}'),
                    trailing: Wrap(spacing: 8, children: [StateChip(u.status), if (u.role != 'USER') Chip(label: Text(humanize(u.role)))]),
                    onTap: () => context.go('/users/${u.userId}'),
                  ),
              ],
            );
          },
        ),
    ],
  );
}

final FutureProviderFamily<UserDetail, String> userProvider = FutureProvider.family<UserDetail, String>(
  (ref, id) => ref.watch(adminApiProvider).user(id),
);

class UserPage extends ConsumerStatefulWidget {
  const UserPage({required this.id, super.key});

  final String id;

  @override
  ConsumerState<UserPage> createState() => _UserPageState();
}

class _UserPageState extends ConsumerState<UserPage> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() call, String done) async {
    setState(() => _busy = true);
    try {
      await call();
      ref
        ..invalidate(userProvider(widget.id))
        ..invalidate(statsProvider);
      if (mounted) snack(context, done);
    } on ApiException catch (e) {
      if (mounted) snack(context, e.display);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _suspend(UserDetail u, {required bool suspend}) async {
    final reason = await askReason(context, title: '${suspend ? 'Suspend' : 'Unsuspend'} ${u.card.label}');
    if (reason == null) return;
    await _run(
      () => ref.read(adminApiProvider).act(suspend ? 'SUSPEND_USER' : 'UNSUSPEND_USER', 'USER', u.card.userId, reason),
      suspend ? 'Suspended' : 'Unsuspended',
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProvider(widget.id));
    final isAdmin = ref.watch(sessionProvider).me?.isAdmin ?? false;
    final theme = Theme.of(context);
    return user.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorBox(error: e),
      data: (u) => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Row(
            children: [
              IconButton(onPressed: () => context.go('/users'), icon: const Icon(Icons.arrow_back)),
              Expanded(child: Text(u.card.displayName ?? '(no profile)', style: theme.textTheme.headlineSmall)),
              StateChip(u.card.status),
            ],
          ),
          Text(
            '${u.card.label} · ${u.phoneMasked} · ${u.accountsOnNumber} account(s) on this number · '
            'joined ${fmtTime(u.card.createdAt)}',
          ),
          Text('${u.postsCount} posts · ${u.followersCount} followers · ${u.followingCount} following · '
              '${u.card.openReports} open reports'),  // fmt: skip
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!u.card.suspended)
                FilledButton.icon(
                  key: const Key('suspend-user'),
                  style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.error),
                  onPressed: _busy ? null : () => _suspend(u, suspend: true),
                  icon: const Icon(Icons.block),
                  label: const Text('Suspend'),
                )
              else
                OutlinedButton.icon(
                  key: const Key('unsuspend-user'),
                  onPressed: _busy ? null : () => _suspend(u, suspend: false),
                  icon: const Icon(Icons.lock_open),
                  label: const Text('Unsuspend'),
                ),
              if (isAdmin)
                DropdownMenu<String>(
                  key: const Key('role'),
                  label: const Text('Role'),
                  initialSelection: u.card.role,
                  enabled: !_busy,
                  dropdownMenuEntries: const [
                    DropdownMenuEntry(value: 'USER', label: 'User'),
                    DropdownMenuEntry(value: 'MODERATOR', label: 'Moderator'),
                    DropdownMenuEntry(value: 'ADMIN', label: 'Admin'),
                  ],
                  onSelected: (role) {
                    if (role != null && role != u.card.role) {
                      unawaited(
                        _run(() => ref.read(adminApiProvider).setRole(u.card.userId, role), 'Role set to ${humanize(role)}'),
                      );
                    }
                  },
                )
              else
                Chip(label: Text('Role: ${humanize(u.card.role)}')),
            ],
          ),
          const SizedBox(height: 24),
          Text('Recent posts', style: theme.textTheme.titleMedium),
          if (u.recentPosts.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('No posts.')),
          for (final p in u.recentPosts)
            Card(
              child: InkWell(
                onTap: () => context.go('/reports/POST/${p.id}'),
                child: Padding(padding: const EdgeInsets.all(12), child: TargetCard(target: p, compact: true)),
              ),
            ),
          const SizedBox(height: 16),
          Text('Decisions about this account', style: theme.textTheme.titleMedium),
          if (u.actions.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('None.')),
          for (final a in u.actions) ActionTile(a),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ appeals

final FutureProviderFamily<List<AppealItem>, String> appealsProvider =
    FutureProvider.family<List<AppealItem>, String>((ref, status) => ref.watch(adminApiProvider).appeals(status));

class AppealsPage extends ConsumerStatefulWidget {
  const AppealsPage({super.key});

  @override
  ConsumerState<AppealsPage> createState() => _AppealsPageState();
}

class _AppealsPageState extends ConsumerState<AppealsPage> {
  String _status = 'OPEN';

  Future<void> _decide(AppealItem a, {required bool overturn}) async {
    final note = await askReason(
      context,
      title: overturn ? 'Overturn: restore / unsuspend' : 'Keep the decision',
      confirm: overturn ? 'Overturn' : 'Keep',
    );
    if (note == null) return;
    try {
      await ref.read(adminApiProvider).decideAppeal(a.id, overturn: overturn, note: note);
      ref
        ..invalidate(appealsProvider)
        ..invalidate(statsProvider);
      if (mounted) snack(context, overturn ? 'Overturned' : 'Kept');
    } on ApiException catch (e) {
      if (mounted) snack(context, e.display);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appeals = ref.watch(appealsProvider(_status));
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
          child: Row(
            children: [
              Text('Appeals', style: theme.textTheme.headlineSmall),
              const Spacer(),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'OPEN', label: Text('Open')),
                  ButtonSegment(value: 'UPHELD', label: Text('Kept')),
                  ButtonSegment(value: 'OVERTURNED', label: Text('Overturned')),
                ],
                selected: {_status},
                onSelectionChanged: (s) => setState(() => _status = s.first),
              ),
            ],
          ),
        ),
        Expanded(
          child: appeals.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorBox(error: e, onRetry: () => ref.invalidate(appealsProvider(_status))),
            data: (items) => items.isEmpty
                ? const Center(child: Text('No appeals.'))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, i) {
                      final a = items[i];
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Decision: ${humanize(a.action.action)} — ${a.action.reason}',
                                  style: theme.textTheme.titleSmall),  // fmt: skip
                              Text('by @${a.action.moderator ?? '?'} · ${fmtTime(a.action.createdAt)}',
                                  style: theme.textTheme.bodySmall),  // fmt: skip
                              const SizedBox(height: 8),
                              Text('Appeal: "${a.message}"'),
                              Text(fmtTime(a.createdAt), style: theme.textTheme.bodySmall),
                              if (a.decisionNote != null) Text('Note: ${a.decisionNote}'),
                              const Divider(),
                              TargetCard(target: a.target, compact: true),
                              if (a.status == 'OPEN') ...[
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    FilledButton(
                                      key: Key('overturn-${a.id}'),
                                      onPressed: () => _decide(a, overturn: true),
                                      child: const Text('Overturn'),
                                    ),
                                    OutlinedButton(
                                      key: Key('keep-${a.id}'),
                                      onPressed: () => _decide(a, overturn: false),
                                      child: const Text('Keep decision'),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ audit

class AuditPageView extends ConsumerStatefulWidget {
  const AuditPageView({super.key});

  @override
  ConsumerState<AuditPageView> createState() => _AuditPageViewState();
}

class _AuditPageViewState extends ConsumerState<AuditPageView> {
  final List<ActionItem> _items = [];
  String? _cursor;
  bool _loading = false;
  bool _done = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_more());
  }

  Future<void> _more() async {
    if (_loading || _done) return;
    setState(() => _loading = true);
    try {
      final page = await ref.read(adminApiProvider).audit(cursor: _cursor);
      setState(() {
        _items.addAll(page.items);
        _cursor = page.nextCursor;
        _done = page.nextCursor == null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Text('Audit log', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 8),
      if (_error != null) ErrorBox(error: _error!),
      for (final a in _items) ActionTile(a),
      if (_items.isEmpty && !_loading) const Text('No decisions yet.'),
      if (!_done) Center(child: TextButton(onPressed: _loading ? null : _more, child: const Text('Load more'))),
    ],
  );
}
