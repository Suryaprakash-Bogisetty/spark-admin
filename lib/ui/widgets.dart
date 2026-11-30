import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:spark_admin/core/api_client.dart';
import 'package:spark_admin/core/models.dart';

final _time = DateFormat('d MMM y, HH:mm');
String fmtTime(DateTime t) => _time.format(t);

String humanize(String code) => code.isEmpty ? code : code[0] + code.substring(1).toLowerCase().replaceAll('_', ' ');

class ErrorBox extends StatelessWidget {
  const ErrorBox({required this.error, super.key, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error, size: 36),
          const SizedBox(height: 8),
          Text(error is ApiException ? (error as ApiException).display : '$error', textAlign: TextAlign.center),
          if (onRetry != null) ...[const SizedBox(height: 12), OutlinedButton(onPressed: onRetry, child: const Text('Retry'))],
        ],
      ),
    ),
  );
}

/// Coloured state chip: ACTIVE / REMOVED / SUSPENDED / OPEN / ...
class StateChip extends StatelessWidget {
  const StateChip(this.state, {super.key});

  final String state;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (state) {
      'ACTIVE' || 'OVERTURNED' || 'DISMISSED' => Colors.green.shade700,
      'REMOVED' || 'SUSPENDED' || 'ACTIONED' => scheme.error,
      'OPEN' => scheme.tertiary,
      _ => scheme.outline,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(border: Border.all(color: color), borderRadius: BorderRadius.circular(999)),
      child: Text(humanize(state), style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// A reported item as staff see it (including removed content).
class TargetCard extends StatelessWidget {
  const TargetCard({required this.target, super.key, this.compact = false, this.onOwnerTap});

  final TargetPreview target;
  final bool compact;
  final VoidCallback? onOwnerTap;

  @override
  Widget build(BuildContext context) {
    final t = target;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Chip(label: Text(humanize(t.type)), visualDensity: VisualDensity.compact),
            StateChip(t.state),
            if (t.owner != null)
              InkWell(
                onTap: onOwnerTap,
                child: Text(
                  '${t.owner!.label}${t.owner!.suspended ? ' (suspended)' : ''}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: onOwnerTap == null ? null : theme.colorScheme.primary,
                    decoration: onOwnerTap == null ? null : TextDecoration.underline,
                  ),
                ),
              ),
            Text(fmtTime(t.createdAt), style: theme.textTheme.bodySmall),
          ],
        ),
        if (t.text != null && t.text!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(t.text!, maxLines: compact ? 3 : null, overflow: compact ? TextOverflow.ellipsis : null),
        ],
        if (t.type == 'USER' && t.owner != null) ...[
          const SizedBox(height: 8),
          Text('${t.owner!.displayName ?? ''} · ${t.owner!.openReports} open reports · role ${humanize(t.owner!.role)}'),
        ],
        if (t.media.isNotEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: compact ? 72 : 200,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: t.media.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  compact ? t.media[i].thumbUrl : t.media[i].url,
                  fit: BoxFit.cover,
                  width: compact ? 72 : null,
                  errorBuilder: (_, _, _) => Container(
                    width: compact ? 72 : 200,
                    color: theme.colorScheme.surfaceContainerHigh,
                    child: const Icon(Icons.broken_image),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Asks for the reason that is recorded with every action (shown in the audit log).
Future<String?> askReason(BuildContext context, {required String title, String confirm = 'Confirm'}) =>
    showDialog<String>(context: context, builder: (_) => _ReasonDialog(title: title, confirm: confirm));

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.title, required this.confirm});

  final String title;
  final String confirm;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _c = TextEditingController();

  @override
  void initState() {
    super.initState();
    _c.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 420,
      child: TextField(
        key: const Key('reason-field'),
        controller: _c,
        autofocus: true,
        maxLength: 500,
        minLines: 2,
        maxLines: 4,
        decoration: const InputDecoration(
          labelText: 'Reason (recorded in the audit log)',
          border: OutlineInputBorder(),
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        key: const Key('reason-confirm'),
        onPressed: _c.text.trim().length < 3 ? null : () => Navigator.pop(context, _c.text.trim()),
        child: Text(widget.confirm),
      ),
    ],
  );
}

void snack(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
