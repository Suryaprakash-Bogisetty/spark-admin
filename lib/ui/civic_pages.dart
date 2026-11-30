import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:spark_admin/core/api_client.dart';
import 'package:spark_admin/core/civic_models.dart';
import 'package:spark_admin/core/providers.dart';
import 'package:spark_admin/ui/widgets.dart';

// ------------------------------------------------------------------ verifications

final FutureProviderFamily<List<Verification>, String> verificationsProvider =
    FutureProvider.family<List<Verification>, String>(
      (ref, status) => ref.watch(adminApiProvider).verifications(status),
    );

/// Government employee requests: check the proof photo, then approve (links the account to its
/// office, which then gets the office inbox in the app) or reject.
class VerificationsPage extends ConsumerStatefulWidget {
  const VerificationsPage({super.key});

  @override
  ConsumerState<VerificationsPage> createState() => _VerificationsPageState();
}

class _VerificationsPageState extends ConsumerState<VerificationsPage> {
  String _status = 'PENDING';

  Future<void> _decide(Verification v, {required bool approve}) async {
    String? note;
    if (!approve) {
      note = await askReason(context, title: 'Reject @${v.username}?', confirm: 'Reject');
      if (note == null) return;
    }
    try {
      await ref.read(adminApiProvider).decideVerification(v.id, approve: approve, note: note);
      ref.invalidate(verificationsProvider);
      if (mounted) snack(context, approve ? 'Approved' : 'Rejected');
    } on ApiException catch (e) {
      if (mounted) snack(context, e.display);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(verificationsProvider(_status));
    return Column(
      children: [
        _Header(
          title: 'Government verifications',
          trailing: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'PENDING', label: Text('Pending')),
              ButtonSegment(value: 'APPROVED', label: Text('Approved')),
              ButtonSegment(value: 'REJECTED', label: Text('Rejected')),
            ],
            selected: {_status},
            onSelectionChanged: (s) => setState(() => _status = s.first),
          ),
        ),
        Expanded(
          child: list.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorBox(error: e, onRetry: () => ref.invalidate(verificationsProvider(_status))),
            data: (items) => items.isEmpty
                ? const Center(child: Text('Nothing here.'))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, i) {
                      final v = items[i];
                      return Card(
                        key: Key('verification-${v.id}'),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (v.proofUrl != null)
                                InkWell(
                                  onTap: () => showDialog<void>(
                                    context: context,
                                    builder: (_) => Dialog(child: InteractiveViewer(child: Image.network(v.proofUrl!))),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.network(
                                      v.proofUrl!,
                                      width: 120,
                                      height: 120,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const SizedBox(
                                        width: 120,
                                        height: 120,
                                        child: Icon(Icons.broken_image_outlined),
                                      ),
                                    ),
                                  ),
                                ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${v.displayName ?? ''} @${v.username ?? '?'}',
                                      style: Theme.of(context).textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 4),
                                    Text('${v.designation} at ${v.institution?.name ?? 'unknown office'}'),
                                    if (v.institution?.locationName != null)
                                      Text(v.institution!.locationName!, style: Theme.of(context).textTheme.bodySmall),
                                    Text(fmtTime(v.createdAt), style: Theme.of(context).textTheme.bodySmall),
                                    if (v.note != null) Text('Note: ${v.note}'),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        StateChip(v.status),
                                        const Spacer(),
                                        if (v.status == 'PENDING') ...[
                                          TextButton(
                                            key: Key('reject-${v.id}'),
                                            onPressed: () => _decide(v, approve: false),
                                            child: const Text('Reject'),
                                          ),
                                          const SizedBox(width: 8),
                                          FilledButton(
                                            key: Key('approve-${v.id}'),
                                            onPressed: () => _decide(v, approve: true),
                                            child: const Text('Approve'),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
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

// ------------------------------------------------------------------ institutions

final institutionsProvider = FutureProvider<List<Institution>>((ref) => ref.watch(adminApiProvider).institutions());

/// Offices that receive issues: each handles some categories in an area (that location and
/// everything under it). Routing picks the most local one.
class InstitutionsPage extends ConsumerWidget {
  const InstitutionsPage({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, [Institution? existing]) async {
    final saved = await showDialog<bool>(context: context, builder: (_) => _InstitutionDialog(existing: existing));
    if (saved ?? false) ref.invalidate(institutionsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(institutionsProvider);
    return Column(
      children: [
        _Header(
          title: 'Offices',
          trailing: FilledButton.icon(
            key: const Key('add-institution'),
            onPressed: () => _edit(context, ref),
            icon: const Icon(Icons.add),
            label: const Text('Add office'),
          ),
        ),
        Expanded(
          child: list.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorBox(error: e, onRetry: () => ref.invalidate(institutionsProvider)),
            data: (items) => items.isEmpty
                ? const Center(child: Text('No offices yet. Add one so issues can be routed.'))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                    children: [
                      for (final o in items)
                        Card(
                          child: ListTile(
                            key: Key('institution-${o.id}'),
                            title: Text(o.name),
                            subtitle: Text(
                              '${o.department} · ${o.locationName ?? '?'} · ${o.memberCount} verified staff\n'
                              '${o.categories.map(humanize).join(', ')}',
                            ),
                            isThreeLine: true,
                            trailing: o.active ? null : const StateChip('INACTIVE'),
                            onTap: () => _edit(context, ref, o),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _InstitutionDialog extends ConsumerStatefulWidget {
  const _InstitutionDialog({this.existing});

  final Institution? existing;

  @override
  ConsumerState<_InstitutionDialog> createState() => _InstitutionDialogState();
}

class _InstitutionDialogState extends ConsumerState<_InstitutionDialog> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _nameTe = TextEditingController(text: widget.existing?.nameTe);
  late final _department = TextEditingController(text: widget.existing?.department);
  final _place = TextEditingController();
  late final Set<String> _categories = {...?widget.existing?.categories};
  late String? _locationId = widget.existing?.locationId;
  late String? _locationName = widget.existing?.locationName;
  late bool _active = widget.existing?.active ?? true;
  List<PlaceOption> _places = const [];
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _nameTe.dispose();
    _department.dispose();
    _place.dispose();
    super.dispose();
  }

  Future<void> _search(String q) async {
    if (q.trim().length < 2) return;
    try {
      final found = await ref.read(adminApiProvider).searchPlaces(q.trim());
      if (mounted) setState(() => _places = found);
    } on ApiException catch (e) {
      if (mounted) snack(context, e.display);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(adminApiProvider).saveInstitution(
            id: widget.existing?.id,
            name: _name.text.trim(),
            nameTe: _nameTe.text.trim().isEmpty ? null : _nameTe.text.trim(),
            department: _department.text.trim(),
            categories: _categories.toList(),
            locationId: _locationId!,
            active: _active,
          );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) snack(context, e.display);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _name.text.trim().length >= 2 &&
        _department.text.trim().length >= 2 &&
        _categories.isNotEmpty &&
        _locationId != null &&
        !_saving;
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add office' : 'Edit office'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const Key('inst-name'),
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name (e.g. Addanki Municipality)'),
                onChanged: (_) => setState(() {}),
              ),
              TextField(controller: _nameTe, decoration: const InputDecoration(labelText: 'Name in Telugu')),
              TextField(
                key: const Key('inst-department'),
                controller: _department,
                decoration: const InputDecoration(labelText: 'Department'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              Text('Area: ${_locationName ?? 'not chosen'}', style: Theme.of(context).textTheme.titleSmall),
              TextField(
                key: const Key('inst-place'),
                controller: _place,
                decoration: const InputDecoration(labelText: 'Search town / mandal / district'),
                onChanged: _search,
              ),
              for (final p in _places.take(6))
                ListTile(
                  key: Key('place-${p.id}'),
                  dense: true,
                  title: Text(p.name),
                  subtitle: Text(humanize(p.type)),
                  selected: p.id == _locationId,
                  onTap: () => setState(() {
                    _locationId = p.id;
                    _locationName = p.name;
                  }),
                ),
              const SizedBox(height: 16),
              Text('Handles', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in issueCategories)
                    FilterChip(
                      key: Key('inst-cat-$c'),
                      label: Text(humanize(c)),
                      selected: _categories.contains(c),
                      onSelected: (on) => setState(() => on ? _categories.add(c) : _categories.remove(c)),
                    ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active (receives new issues)'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(key: const Key('inst-save'), onPressed: ready ? _save : null, child: const Text('Save')),
      ],
    );
  }
}

// ------------------------------------------------------------------ issues

final FutureProviderFamily<List<IssueRow>, String> adminIssuesProvider =
    FutureProvider.family<List<IssueRow>, String>((ref, filter) => ref.watch(adminApiProvider).issues(filter));

/// Issues that need staff: no office found (route them), or overdue.
class IssuesPage extends ConsumerStatefulWidget {
  const IssuesPage({super.key});

  @override
  ConsumerState<IssuesPage> createState() => _IssuesPageState();
}

class _IssuesPageState extends ConsumerState<IssuesPage> {
  String _filter = 'unrouted';

  Future<void> _route(IssueRow issue) async {
    final offices = await ref.read(institutionsProvider.future);
    if (!mounted) return;
    final chosen = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('Send "${issue.title}" to'),
        children: [
          for (final o in offices.where((o) => o.active))
            SimpleDialogOption(
              key: Key('route-to-${o.id}'),
              onPressed: () => Navigator.pop(context, o.id),
              child: Text('${o.name} (${o.locationName ?? '?'})'),
            ),
        ],
      ),
    );
    if (chosen == null) return;
    try {
      await ref.read(adminApiProvider).routeIssue(issue.id, chosen);
      ref.invalidate(adminIssuesProvider);
      if (mounted) snack(context, 'Sent');
    } on ApiException catch (e) {
      if (mounted) snack(context, e.display);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(adminIssuesProvider(_filter));
    return Column(
      children: [
        _Header(
          title: 'Civic issues',
          trailing: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'unrouted', label: Text('No office')),
              ButtonSegment(value: 'overdue', label: Text('Overdue')),
              ButtonSegment(value: 'all', label: Text('All')),
            ],
            selected: {_filter},
            onSelectionChanged: (s) => setState(() => _filter = s.first),
          ),
        ),
        Expanded(
          child: list.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorBox(error: e, onRetry: () => ref.invalidate(adminIssuesProvider(_filter))),
            data: (items) => items.isEmpty
                ? const Center(child: Text('Nothing here.'))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                    children: [
                      for (final i in items)
                        Card(
                          child: ListTile(
                            key: Key('issue-${i.id}'),
                            title: Text(i.title),
                            subtitle: Text(
                              '${humanize(i.category)} · ${i.communityName ?? '?'} · ${i.supportersCount} supporters'
                              ' · ${fmtTime(i.createdAt)}\n'
                              '${i.institutionName ?? 'No office'}${i.isOverdue ? ' · overdue' : ''}'
                              '${i.isPublic ? ' · public' : ''}',
                            ),
                            isThreeLine: true,
                            trailing: Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                StateChip(i.status),
                                OutlinedButton(
                                  key: Key('route-${i.id}'),
                                  onPressed: () => unawaited(_route(i)),
                                  child: Text(i.institutionName == null ? 'Route' : 'Re-route'),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.trailing});

  final String title;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
    child: Wrap(
      spacing: 16,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [Text(title, style: Theme.of(context).textTheme.headlineSmall), trailing],
    ),
  );
}
