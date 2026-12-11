import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/ledger.dart';
import 'controller.dart';
import 'widgets.dart';

class LedgerShell extends ConsumerWidget {
  const LedgerShell(this.tab, {super.key});
  final int tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(ledgerProvider);
    final controller = ref.read(ledgerProvider.notifier);
    final text = AppLocalizations.of(context)!;
    final ledger = state.ledger;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const LedgerMark(),
            const SizedBox(width: 10),
            Flexible(child: Text(text.app, overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          if (state.session != null)
            IconButton(
              tooltip: text.refresh,
              onPressed: state.busy ? null : controller.refresh,
              icon: const Icon(Icons.refresh),
            ),
          IconButton(
            tooltip: text.settings,
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: ledger == null
          ? PageBody(
              children: [
                _Connection(state),
                if (state.session == null &&
                    !state.busy &&
                    state.protected) ...[
                  const SizedBox(height: 30),
                  const Center(child: LedgerMark(size: 84)),
                  const SizedBox(height: 20),
                  Text(
                    text.welcome,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 10),
                  Text(text.welcomeBody, textAlign: TextAlign.center),
                  const SizedBox(height: 26),
                  FilledButton.icon(
                    onPressed: () => context.push('/create'),
                    icon: const Icon(Icons.add),
                    label: Text(text.createGroup),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/join'),
                    icon: const Icon(Icons.key_rounded),
                    label: Text(text.joinGroup),
                  ),
                ],
              ],
            )
          : switch (tab) {
              0 => _Overview(ledger, controller.demo, state),
              1 => _Activity(ledger, state),
              _ => _Balances(ledger, state),
            },
      bottomNavigationBar: ledger == null
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (index) =>
                  context.go(const ['/', '/activity', '/balances'][index]),
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.space_dashboard_outlined),
                  selectedIcon: const Icon(Icons.space_dashboard),
                  label: text.overview,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.receipt_long_outlined),
                  selectedIcon: const Icon(Icons.receipt_long),
                  label: text.activity,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  selectedIcon: const Icon(Icons.account_balance_wallet),
                  label: text.balances,
                ),
              ],
            ),
    );
  }
}

class _Connection extends ConsumerWidget {
  const _Connection(this.state);
  final LedgerState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = AppLocalizations.of(context)!;
    final controller = ref.read(ledgerProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.busy) LinearProgressIndicator(semanticsLabel: text.loading),
        if (state.issue case final issue?)
          StatusCard(
            issueText(text, issue),
            action: !state.protected
                ? TextButton(
                    onPressed: controller.recoverStorage,
                    child: Text(text.retry),
                  )
                : null,
          ),
        if (state.session?.pending != null)
          StatusCard(
            text.pending,
            action: TextButton(
              onPressed: state.busy ? null : controller.retry,
              child: Text(text.retry),
            ),
          )
        else if (state.ledger != null && !state.fresh && !state.busy)
          StatusCard(text.stale),
      ],
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview(this.ledger, this.demo, this.state);
  final Ledger ledger;
  final bool demo;
  final LedgerState state;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final palette = context.ledgerPalette;
    return PageBody(
      children: [
        _Connection(state),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: palette.hero,
            boxShadow: [
              BoxShadow(
                color: palette.heroStart.withValues(alpha: 0.28),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                right: -34,
                bottom: -40,
                child: Icon(
                  Icons.groups_rounded,
                  size: 170,
                  color: palette.onHero.withValues(alpha: 0.07),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ledger.name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: palette.onHero,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      demo
                          ? '${text.demo} · ${text.memberCount(ledger.members.length)}'
                          : text.memberCount(ledger.members.length),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.onHeroMuted,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            text.totalSpent,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: palette.onHeroMuted,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.account_balance_wallet_outlined,
                          color: palette.accent,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      money(context, ledger.currency, ledger.total),
                      style: theme.textTheme.displaySmall?.copyWith(
                        color: palette.onHero,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.4,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _HeroChip(
                          icon: Icons.receipt_long_outlined,
                          label: text.expenseCount(ledger.expenseCount),
                        ),
                        for (final name in ledger.members.take(4))
                          _HeroChip(label: name),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          key: const Key('new-expense'),
          style: FilledButton.styleFrom(minimumSize: const Size(64, 54)),
          onPressed: state.canWrite ? () => context.push('/expense') : null,
          icon: const Icon(Icons.add_rounded),
          label: Text(text.addExpense),
        ),
        SectionTitle(
          text.recent,
          action: TextButton(
            onPressed: () => context.go('/activity'),
            child: Text(text.allActivity),
          ),
        ),
        if (ledger.entries.isEmpty) _Empty(text.emptyActivity),
        for (final entry in ledger.entries.take(3)) EntryTile(entry, ledger),
      ],
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({required this.label, this.icon});
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = context.ledgerPalette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.onHero.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon case final icon?) ...[
              Icon(icon, size: 14, color: palette.onHero),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: palette.onHero,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: theme.colorScheme.primaryContainer,
            child: Icon(
              Icons.receipt_long_outlined,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Activity extends StatelessWidget {
  const _Activity(this.ledger, this.state);
  final Ledger ledger;
  final LedgerState state;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    return PageBody(
      heading: text.activity,
      children: [
        _Connection(state),
        if (ledger.entries.isEmpty) _Empty(text.emptyActivity),
        for (final entry in ledger.entries) EntryTile(entry, ledger),
        if (ledger.revision > 50) Text(text.recentLimit),
      ],
    );
  }
}

class _Balances extends ConsumerWidget {
  const _Balances(this.ledger, this.state);
  final Ledger ledger;
  final LedgerState state;

  Future<void> _record(
    BuildContext context,
    WidgetRef ref,
    Transfer transfer,
  ) async {
    final text = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(text.recordPayment),
        content: Text(
          '${text.transfer(ledger.member(transfer.from), ledger.member(transfer.to))}\n'
          '${money(context, ledger.currency, transfer.amount)}\n\n${text.confirmPayment}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(text.cancel),
          ),
          FilledButton(
            key: const Key('repay-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(text.record),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final saved = await ref
        .read(ledgerProvider.notifier)
        .append(transfer.toJson());
    if (saved && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(text.saved)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = AppLocalizations.of(context)!;
    final transfers = suggestedTransfers(ledger.balances);
    return PageBody(
      heading: text.groupBalance,
      children: [
        _Connection(state),
        for (final (id, balance) in ledger.balances.indexed)
          BalanceTile(ledger.members[id], balance, ledger.currency),
        SectionTitle(text.suggested),
        if (transfers.isEmpty) _Empty(text.emptyBalances),
        for (final transfer in transfers)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.tertiaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.east_rounded,
                      color: Theme.of(context).colorScheme.onTertiaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          text.transfer(
                            ledger.member(transfer.from),
                            ledger.member(transfer.to),
                          ),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          money(context, ledger.currency, transfer.amount),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonal(
                    key: ValueKey('repay-${transfer.from}-${transfer.to}'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 44),
                    ),
                    onPressed: state.canWrite
                        ? () => _record(context, ref, transfer)
                        : null,
                    child: Text(text.record),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
