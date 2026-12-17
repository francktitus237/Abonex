import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:toastification/toastification.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/animated_fade_in.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/loading_skeletons.dart';
import '../../../workspace/data/datasources/workspace_remote_datasource.dart';

/// Économies (objectif v2) : analyse intelligente revenus /
/// charges / reste à vivre, veille tarifaire (meilleures offres
/// du marché par abonnement), migrations de fournisseur
/// pilotées (checklist + lettre de résiliation générées) et
/// offres partenaires adaptées au budget dégagé.
class SavingsPage extends StatefulWidget {
  const SavingsPage({super.key});

  @override
  State<SavingsPage> createState() => _SavingsPageState();
}

class _SavingsPageState extends State<SavingsPage> {
  Map<String, dynamic>? _analysis;
  Map<String, dynamic>? _watch;
  List<Map<String, dynamic>>? _switchRequests;
  bool _failed = false;
  // Demandes de migration en cours de création (par abonnement).
  final Set<int> _migrating = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final ds = getIt<WorkspaceRemoteDataSource>();
      final results = await Future.wait([
        ds.analysis(),
        ds.marketWatch(),
        ds.switchRequests(),
      ]);
      if (!mounted) return;
      setState(() {
        _analysis = results[0] as Map<String, dynamic>;
        _watch = results[1] as Map<String, dynamic>;
        _switchRequests = results[2] as List<Map<String, dynamic>>;
      });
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

  double _num(Object? v) =>
      v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

  /// Lance la procédure de migration vers l'offre détectée :
  /// le serveur génère checklist + lettre de résiliation.
  Future<void> _startSwitch(Map<String, dynamic> opp) async {
    final subId = opp['subscription_id'] as int;
    setState(() => _migrating.add(subId));
    try {
      final offer = opp['best_offer'] as Map<String, dynamic>;
      await getIt<WorkspaceRemoteDataSource>().createSwitchRequest({
        'subscription': subId,
        'target_provider': offer['provider'],
        'target_plan': offer['label'],
        'target_amount': offer['monthly'],
        'target_currency': opp['currency'],
      });
      if (!mounted) return;
      _toast(context.tr('sav.requestCreated'));
      _switchRequests = await getIt<WorkspaceRemoteDataSource>()
          .switchRequests();
      setState(() {});
    } catch (_) {
      if (mounted) {
        _toast(context.tr('common.unexpected'), error: true);
      }
    } finally {
      if (mounted) setState(() => _migrating.remove(subId));
    }
  }

  /// Fiche de suivi d'une migration : étapes cochables, lettre
  /// de résiliation copiable, annulation.
  Future<void> _openSwitchDetail(Map<String, dynamic> req) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _SwitchDetailSheet(
        request: req,
        onChanged: () {
          getIt<WorkspaceRemoteDataSource>()
              .switchRequests()
              .then((list) {
                if (mounted) setState(() => _switchRequests = list);
              });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    Widget body;
    if (_failed) {
      body = EmptyState(
        icon: LucideIcons.cloudOff,
        title: context.tr('sav.loadError'),
        action: FilledButton.tonalIcon(
          onPressed: _load,
          icon: const Icon(LucideIcons.refreshCw, size: 18),
          label: Text(context.tr('common.retry')),
        ),
      );
    } else if (_analysis == null || _watch == null) {
      body = const SkeletonListView();
    } else {
      final a = _analysis!;
      final ccy = (a['currency'] as String?) ?? 'XAF';
      final opportunities =
          (a['opportunities'] as List?)?.cast<Map<String, dynamic>>() ??
              (_watch!['opportunities'] as List?)
                  ?.cast<Map<String, dynamic>>() ??
              [];
      final suggestions =
          (a['suggestions'] as List?)?.cast<Map<String, dynamic>>() ??
              [];
      final offers =
          (a['offers'] as List?)?.cast<Map<String, dynamic>>() ?? [];
      final requests = _switchRequests ?? [];

      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            // ---------- Synthèse ----------
            AnimatedFadeIn(
              child: _SummaryCard(
                charges: _num(a['monthly_charges']),
                incomes: _num(a['reference_income']),
                rest: a['reste_a_vivre'] == null
                    ? null
                    : _num(a['reste_a_vivre']),
                potential: _num(a['saving_potential_monthly']),
                currency: ccy,
              ),
            ),

            // ---------- Suggestions ----------
            if (suggestions.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(
                context.tr('sav.suggestions'),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              AnimatedFadeIn(
                delay: const Duration(milliseconds: 80),
                child: Column(
                  children: [
                    for (final s in suggestions)
                      _SuggestionTile(text: '${s['text'] ?? ''}'),
                  ],
                ),
              ),
            ],

            // ---------- Meilleures offres du marché ----------
            const SizedBox(height: 24),
            Text(
              context.tr('sav.opportunities'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            AnimatedFadeIn(
              delay: const Duration(milliseconds: 120),
              child: opportunities.isEmpty
                  ? _InfoCard(
                      icon: LucideIcons.badgeCheck,
                      text: context.tr('sav.noOpp'),
                    )
                  : Column(
                      children: [
                        for (final o in opportunities)
                          _OpportunityCard(
                            opp: o,
                            busy: _migrating.contains(
                              o['subscription_id'],
                            ),
                            onMigrate: () => _startSwitch(o),
                          ),
                      ],
                    ),
            ),

            // ---------- Migrations en cours ----------
            const SizedBox(height: 24),
            Text(
              context.tr('sav.switchRequests'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            AnimatedFadeIn(
              delay: const Duration(milliseconds: 160),
              child: requests.isEmpty
                  ? _InfoCard(
                      icon: LucideIcons.arrowRightLeft,
                      text: context.tr('sav.noSwitch'),
                    )
                  : Column(
                      children: [
                        for (final r in requests)
                          _SwitchRequestTile(
                            req: r,
                            onTap: () => _openSwitchDetail(r),
                          ),
                      ],
                    ),
            ),

            // ---------- Offres partenaires ----------
            const SizedBox(height: 24),
            Text(
              context.tr('sav.offers'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              context.tr('sav.offersSub'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            AnimatedFadeIn(
              delay: const Duration(milliseconds: 200),
              child: offers.isEmpty
                  ? _InfoCard(
                      icon: LucideIcons.palmtree,
                      text: context.tr('sav.noOffers'),
                    )
                  : Column(
                      children: [
                        for (final o in offers) _OfferCard(offer: o),
                      ],
                    ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('sav.title'))),
      body: body,
    );
  }
}

/// Carte synthèse : charges / revenus / reste à vivre /
/// économies déblocables.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.charges,
    required this.incomes,
    required this.rest,
    required this.potential,
    required this.currency,
  });

  final double charges;
  final double incomes;
  final double? rest;
  final double potential;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    Widget row(IconData icon, String label, String value, Color? c) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Icon(icon, size: 18, color: c ?? scheme.onSurfaceVariant),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                value,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: c,
                ),
              ),
            ],
          ),
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('sav.summary'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            row(
              LucideIcons.wallet,
              context.tr('sav.incomes'),
              AppFormatters.money(incomes, currency),
              null,
            ),
            row(
              LucideIcons.receipt,
              context.tr('sav.charges'),
              AppFormatters.money(charges, currency),
              null,
            ),
            if (rest != null)
              row(
                LucideIcons.piggyBank,
                context.tr('sav.rest'),
                AppFormatters.money(rest!, currency),
                rest! >= 0 ? scheme.primary : scheme.error,
              ),
            const Divider(height: 20),
            row(
              LucideIcons.trendingDown,
              context.tr('sav.potential'),
              '${AppFormatters.money(potential, currency)}'
                  '${context.tr('sav.perMonth')}',
              potential > 0 ? const Color(0xFF10B981) : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(
          LucideIcons.lightbulb,
          size: 20,
          color: scheme.primary,
        ),
        title: Text(
          text,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, size: 20, color: scheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opportunité d'économie : abonnement actuel vs meilleure
/// offre du marché + bouton « Migrer ».
class _OpportunityCard extends StatelessWidget {
  const _OpportunityCard({
    required this.opp,
    required this.busy,
    required this.onMigrate,
  });

  final Map<String, dynamic> opp;
  final bool busy;
  final VoidCallback onMigrate;

  double _num(Object? v) =>
      v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final ccy = '${opp['currency'] ?? 'XAF'}';
    final offer = (opp['best_offer'] as Map?) ?? {};
    final saving = _num(opp['saving_monthly']);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${opp['subscription'] ?? ''}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    context.tr('sav.saveMonth', {
                      'v': AppFormatters.money(saving, ccy),
                    }),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: const Color(0xFF10B981),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('sav.current'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        '${opp['provider'] ?? opp['subscription']} — '
                        '${AppFormatters.money(_num(opp['current_monthly']), ccy)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Icon(LucideIcons.arrowRight, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('sav.offer'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.primary,
                        ),
                      ),
                      Text(
                        '${offer['provider'] ?? ''} '
                        '${offer['label'] ?? ''} — '
                        '${AppFormatters.money(_num(offer['monthly']), ccy)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: scheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                onPressed: busy ? null : onMigrate,
                icon: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LucideIcons.arrowRightLeft, size: 16),
                label: Text(context.tr('sav.migrate')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ligne d'une demande de migration : libellé + statut.
class _SwitchRequestTile extends StatelessWidget {
  const _SwitchRequestTile({required this.req, required this.onTap});

  final Map<String, dynamic> req;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final statusKey =
        'sav.switchStatus.${req['status'] ?? 'requested'}';
    final status = '${req['status']}';
    final (Color c, IconData i) = switch (status) {
      'done' => (const Color(0xFF10B981), LucideIcons.circleCheck),
      'cancelled' => (scheme.onSurfaceVariant, LucideIcons.circleX),
      'in_progress' => (scheme.primary, LucideIcons.loaderCircle),
      _ => (scheme.tertiary, LucideIcons.clock),
    };
    final steps = (req['steps'] as List?) ?? [];
    final done = steps.where((s) => s is Map && s['done'] == true).length;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(i, size: 20, color: c),
        title: Text(
          '${req['subscription_name'] ?? ''} → '
          '${req['target_provider'] ?? ''} '
          '${req['target_plan'] ?? ''}'.trim(),
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          '${context.tr(statusKey)}'
          '${steps.isNotEmpty ? ' · $done/${steps.length}' : ''}',
        ),
        trailing: const Icon(LucideIcons.chevronRight, size: 18),
        onTap: onTap,
      ),
    );
  }
}

/// Feuille de suivi : étapes cochables (PATCH), lettre de
/// résiliation copiable, annulation de la demande.
class _SwitchDetailSheet extends StatefulWidget {
  const _SwitchDetailSheet({required this.request, required this.onChanged});

  final Map<String, dynamic> request;
  final VoidCallback onChanged;

  @override
  State<_SwitchDetailSheet> createState() => _SwitchDetailSheetState();
}

class _SwitchDetailSheetState extends State<_SwitchDetailSheet> {
  late List<Map<String, dynamic>> _steps;
  late String _status;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _status = '${widget.request['status'] ?? 'requested'}';
    _steps = [
      for (final s in (widget.request['steps'] as List?) ?? [])
        if (s is Map)
          {'label': '${s['label'] ?? ''}', 'done': s['done'] == true},
    ];
  }

  void _toast(String msg, {bool error = false}) {
    toastification.show(
      context: context,
      type: error ? ToastificationType.error : ToastificationType.success,
      title: Text(msg),
      autoCloseDuration: const Duration(seconds: 2),
    );
  }

  Future<void> _toggleStep(int index, bool done) async {
    setState(() {
      _steps[index]['done'] = done;
      _busy = true;
    });
    try {
      final res = await getIt<WorkspaceRemoteDataSource>()
          .updateSwitchRequest(
            widget.request['id'] as int,
            {'steps': _steps},
          );
      _status = '${res['status'] ?? _status}';
      widget.onChanged();
    } catch (_) {
      if (mounted) {
        setState(() => _steps[index]['done'] = !done);
        _toast(context.tr('common.unexpected'), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    setState(() => _busy = true);
    try {
      await getIt<WorkspaceRemoteDataSource>().cancelSwitchRequest(
        widget.request['id'] as int,
      );
      widget.onChanged();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        _toast(context.tr('common.unexpected'), error: true);
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _copyLetter() async {
    final letter = '${widget.request['letter'] ?? ''}';
    if (letter.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: letter));
    if (mounted) _toast(context.tr('sav.letterCopied'));
  }

  /// Envoi réel de la lettre par e-mail au fournisseur
  /// (SMTP serveur) — coche l'étape « Envoyer » au retour.
  Future<void> _sendLetter() async {
    final controller = TextEditingController();
    final email = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('sav.sendLetter')),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: ctx.tr('sav.providerEmail'),
            hintText: 'resiliation@fournisseur.com',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(ctx.tr('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: Text(ctx.tr('common.send')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (email == null || !email.contains('@') || !mounted) return;
    setState(() => _busy = true);
    try {
      final res = await getIt<WorkspaceRemoteDataSource>()
          .sendSwitchLetter(widget.request['id'] as int, email);
      _status = '${res['status'] ?? _status}';
      final steps = res['steps'] as List? ?? [];
      for (var i = 0; i < steps.length && i < _steps.length; i++) {
        if (steps[i] is Map) _steps[i]['done'] = steps[i]['done'] == true;
      }
      widget.onChanged();
      if (mounted) {
        setState(() {});
        _toast(context.tr('sav.letterSent'));
      }
    } catch (_) {
      if (mounted) {
        _toast(context.tr('sav.letterSendError'), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final letter = '${widget.request['letter'] ?? ''}';
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(
            '${widget.request['subscription_name'] ?? ''} → '
            '${widget.request['target_provider'] ?? ''}',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            context.tr('sav.steps'),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _steps.length; i++)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              enabled: !_busy && _status != 'cancelled',
              value: _steps[i]['done'] == true,
              onChanged: (v) => _toggleStep(i, v ?? false),
              title: Text(
                '${_steps[i]['label']}',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          if (letter.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('sav.letter'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _busy ? null : _sendLetter,
                  icon: const Icon(LucideIcons.mail, size: 16),
                  label: Text(context.tr('sav.sendLetter')),
                ),
                TextButton.icon(
                  onPressed: _copyLetter,
                  icon: const Icon(LucideIcons.copy, size: 16),
                  label: Text(context.tr('sav.copyLetter')),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(AppTheme.radius),
              ),
              child: SelectableText(
                letter,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
              ),
            ),
          ],
          if (_status != 'cancelled' && _status != 'done') ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _busy ? null : _cancel,
              icon: const Icon(LucideIcons.circleX, size: 18),
              label: Text(context.tr('sav.cancelRequest')),
            ),
          ],
        ],
      ),
    );
  }
}

/// Offre partenaire (vacances, séjour, mieux-vivre).
class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.offer});

  final Map<String, dynamic> offer;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final price = offer['price'];
    final priceText = price == null
        ? ''
        : AppFormatters.money(
            price is num ? price : double.tryParse('$price') ?? 0,
            '${offer['currency'] ?? 'XAF'}',
          );

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: scheme.primary.withValues(alpha: 0.1),
          child: Icon(
            LucideIcons.palmtree,
            size: 18,
            color: scheme.primary,
          ),
        ),
        title: Text(
          '${offer['title'] ?? ''}',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          [
            '${offer['partner'] ?? ''}',
            '${offer['description'] ?? ''}',
          ].where((s) => s.isNotEmpty).join(' — '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: priceText.isEmpty
            ? null
            : Text(
                priceText,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                ),
              ),
      ),
    );
  }
}
