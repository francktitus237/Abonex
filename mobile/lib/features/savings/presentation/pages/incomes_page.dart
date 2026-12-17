import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:toastification/toastification.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/animated_fade_in.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/loading_skeletons.dart';
import '../../../workspace/data/datasources/workspace_remote_datasource.dart';

/// Revenus de l'espace (objectif v2) : salaires, loyers perçus,
/// activités… servent au rapprochement charges/revenus de
/// l'analyse intelligente et au « reste à vivre » réel.
class IncomesPage extends StatefulWidget {
  const IncomesPage({super.key});

  @override
  State<IncomesPage> createState() => _IncomesPageState();
}

class _IncomesPageState extends State<IncomesPage> {
  List<Map<String, dynamic>>? _items;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final list = await getIt<WorkspaceRemoteDataSource>().incomes();
      if (mounted) setState(() => _items = list);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    toastification.show(
      context: context,
      type: error ? ToastificationType.error : ToastificationType.success,
      title: Text(msg),
      autoCloseDuration: const Duration(seconds: 2),
    );
  }

  Future<void> _delete(Map<String, dynamic> income) async {
    try {
      await getIt<WorkspaceRemoteDataSource>()
          .deleteIncome(income['id'] as int);
      if (!mounted) return;
      _toast(context.tr('inc.deleted'));
      await _load();
    } catch (_) {
      if (mounted) {
        _toast(context.tr('common.unexpected'), error: true);
      }
    }
  }

  Future<void> _toggleActive(Map<String, dynamic> income) async {
    try {
      await getIt<WorkspaceRemoteDataSource>().updateIncome(
        income['id'] as int,
        {'active': !(income['active'] as bool? ?? true)},
      );
      await _load();
    } catch (_) {
      if (mounted) {
        _toast(context.tr('common.unexpected'), error: true);
      }
    }
  }

  Future<void> _edit([Map<String, dynamic>? income]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _IncomeSheet(existing: income),
    );
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_failed) {
      body = EmptyState(
        icon: LucideIcons.cloudOff,
        title: context.tr('common.loadError'),
        action: FilledButton.tonalIcon(
          onPressed: _load,
          icon: const Icon(LucideIcons.refreshCw, size: 18),
          label: Text(context.tr('common.retry')),
        ),
      );
    } else if (_items == null) {
      body = const SkeletonListView();
    } else if (_items!.isEmpty) {
      body = EmptyState(
        icon: LucideIcons.wallet,
        title: context.tr('inc.empty'),
        subtitle: context.tr('inc.emptySub'),
        action: FilledButton.icon(
          onPressed: () => _edit(),
          icon: const Icon(LucideIcons.plus, size: 18),
          label: Text(context.tr('common.add')),
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
          itemCount: _items!.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final inc = _items![i];
            final active = inc['active'] as bool? ?? true;
            final amount =
                double.tryParse('${inc['amount']}') ?? 0;
            return AnimatedFadeIn(
              delay: Duration(milliseconds: 40 * i),
              child: Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: active ? 0.12 : 0.05),
                    child: Icon(
                      LucideIcons.wallet,
                      size: 18,
                      color: active
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  title: Text(
                    '${inc['name'] ?? ''}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: active
                              ? null
                              : Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                        ),
                  ),
                  subtitle: Text(
                    context.tr(
                      'cycle.${inc['cycle'] ?? 'monthly'}',
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        AppFormatters.money(
                          amount,
                          '${inc['currency'] ?? 'XAF'}',
                        ),
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      PopupMenuButton<String>(
                        icon: const Icon(
                          LucideIcons.ellipsisVertical,
                          size: 18,
                        ),
                        onSelected: (v) {
                          switch (v) {
                            case 'edit':
                              _edit(inc);
                            case 'toggle':
                              _toggleActive(inc);
                            case 'delete':
                              _delete(inc);
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'edit',
                            child: Text(context.tr('common.edit')),
                          ),
                          PopupMenuItem(
                            value: 'toggle',
                            child: Text(context.tr('inc.active')),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text(context.tr('common.delete')),
                          ),
                        ],
                      ),
                    ],
                  ),
                  onTap: () => _edit(inc),
                ),
              ),
            );
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('inc.title'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(LucideIcons.plus, size: 20),
        label: Text(context.tr('common.add')),
      ),
      body: body,
    );
  }
}

/// Feuille d'ajout/édition d'une source de revenu.
class _IncomeSheet extends StatefulWidget {
  const _IncomeSheet({this.existing});

  final Map<String, dynamic>? existing;

  @override
  State<_IncomeSheet> createState() => _IncomeSheetState();
}

class _IncomeSheetState extends State<_IncomeSheet> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _amount = TextEditingController();
  String _cycle = 'monthly';
  bool _submitting = false;

  static const _cycles = [
    'monthly',
    'weekly',
    'quarterly',
    'yearly',
    'once',
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _name.text = '${e['name'] ?? ''}';
      _amount.text = '${e['amount'] ?? ''}';
      _cycle = '${e['cycle'] ?? 'monthly'}';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _submitting = true);
    final payload = {
      'name': _name.text.trim(),
      'amount': _amount.text.trim(),
      'cycle': _cycle,
    };
    try {
      final ds = getIt<WorkspaceRemoteDataSource>();
      final id = widget.existing?['id'] as int?;
      if (id != null) {
        await ds.updateIncome(id, payload);
      } else {
        await ds.createIncome(payload);
      }
      if (mounted) {
        toastification.show(
          context: context,
          type: ToastificationType.success,
          title: Text(
            context.tr(id != null ? 'inc.updated' : 'inc.added'),
          ),
          autoCloseDuration: const Duration(seconds: 2),
        );
        Navigator.of(context).pop(true);
      }
    } catch (_) {
      if (mounted) {
        toastification.show(
          context: context,
          type: ToastificationType.error,
          title: Text(context.tr('common.unexpected')),
          autoCloseDuration: const Duration(seconds: 3),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr('inc.title'),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(
                labelText: context.tr('inc.name'),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? context.tr('common.requiredShort')
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: context.tr('inc.amount'),
              ),
              validator: (v) =>
                  (double.tryParse(v ?? '') == null)
                      ? context.tr('common.requiredShort')
                      : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _cycle,
              decoration: InputDecoration(
                labelText: context.tr('inc.cycle'),
              ),
              items: [
                for (final c in _cycles)
                  DropdownMenuItem(
                    value: c,
                    child: Text(context.tr('cycle.$c')),
                  ),
              ],
              onChanged: (v) => setState(() => _cycle = v ?? _cycle),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(context.tr('common.save')),
            ),
          ],
        ),
      ),
    );
  }
}
