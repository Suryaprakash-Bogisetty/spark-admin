import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:spark_admin/core/admin_api.dart';
import 'package:spark_admin/core/api_client.dart';
import 'package:spark_admin/core/models.dart';
import 'package:spark_admin/core/providers.dart';

/// Staff sign in with the same mobile number + code as the app.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  String? _challengeId;
  PickAccount? _pick;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() step) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await step();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.display);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() => _run(() async {
    final (id, devCode) = await ref.read(adminApiProvider).sendOtp(_phone.text.trim());
    setState(() {
      _challengeId = id;
      if (devCode != null) _code.text = devCode; // development servers only
    });
  });

  Future<void> _verify() => _run(() async {
    final step = await ref.read(adminApiProvider).verifyOtp(_challengeId!, _code.text.trim());
    switch (step) {
      case SignedIn():
        await ref.read(sessionProvider.notifier).check();
      case PickAccount():
        setState(() => _pick = step);
    }
  });

  Future<void> _choose(AccountOption a) => _run(() async {
    await ref.read(adminApiProvider).selectAccount(_pick!.selectionToken, a.userId);
    await ref.read(sessionProvider.notifier).check();
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final notice = ref.watch(sessionProvider.select((s) => s.message));
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Card(
            margin: const EdgeInsets.all(24),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.shield_outlined, color: theme.colorScheme.primary),
                      const SizedBox(width: 8),
                      Text('Spark admin', style: theme.textTheme.headlineSmall),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('For the Spark team only. Sign in with your mobile number.', style: theme.textTheme.bodySmall),
                  if (notice != null) ...[const SizedBox(height: 12), Text(notice, style: theme.textTheme.bodySmall)],
                  const SizedBox(height: 20),
                  if (_pick != null) ...[
                    Text('This number has several accounts. Which one is your staff account?',
                        style: theme.textTheme.bodyMedium),  // fmt: skip
                    const SizedBox(height: 8),
                    for (final a in _pick!.accounts)
                      ListTile(
                        key: Key('pick-${a.userId}'),
                        enabled: !a.suspended && !_busy,
                        leading: const Icon(Icons.person_outline),
                        title: Text(a.displayName ?? 'Unfinished account'),
                        subtitle: Text(a.username == null ? '' : '@${a.username}'),
                        onTap: () => _choose(a),
                      ),
                  ] else ...[
                    TextField(
                      key: const Key('phone'),
                      controller: _phone,
                      enabled: _challengeId == null,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                      decoration: const InputDecoration(
                        labelText: 'Mobile number',
                        prefixText: '+91 ',
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                    if (_challengeId != null) ...[
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('code'),
                        controller: _code,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
                        decoration: const InputDecoration(labelText: 'Code', border: OutlineInputBorder()),
                        onSubmitted: (_) => _verify(),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      key: const Key('submit'),
                      onPressed: _busy ? null : (_challengeId == null ? _send : _verify),
                      child: Text(_challengeId == null ? 'Send code' : 'Sign in'),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Signed in, but the account has no staff role.
class NotStaffScreen extends ConsumerWidget {
  const NotStaffScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock_outline, size: 40),
          const SizedBox(height: 12),
          const Text('This account is not part of the Spark team.'),
          const SizedBox(height: 4),
          const Text('Ask an admin to give it the Moderator role.'),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () => ref.read(sessionProvider.notifier).signOut(),
            child: const Text('Sign out'),
          ),
        ],
      ),
    ),
  );
}
