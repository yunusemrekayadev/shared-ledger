import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
        title: Text(
          text.app,
          style: const TextStyle(fontWeight: FontWeight.w800),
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
                  Icon(
                    Icons.groups_outlined,
                    size: 70,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    text.welcome,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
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
                  OutlinedButton(
                    onPressed: () => context.push('/join'),
                    child: Text(text.joinGroup),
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
                  label: text.activity,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.account_balance_wallet_outlined),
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
    final dark = theme.brightness == Brightness.dark;
    return PageBody(
      children: [
        _Connection(state),
        Text(
          ledger.name,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          demo
              ? '${text.demo} · ${text.memberCount(ledger.members.length)}'
              : text.memberCount(ledger.members.length),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 15),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? const [Color(0xff362a55), Color(0xff53376c)]
                  : const [Color(0xff261d48), Color(0xff47325e)],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(21, 21, 21, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        text.totalSpent,
                        style: const TextStyle(
                          color: Color(0xffefe2ff),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.account_balance_wallet_outlined,
                      color: Color(0xffffc891),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  money(context, ledger.currency, ledger.total),
                  style: theme.textTheme.displaySmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.4,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  text.expenseCount(ledger.expenseCount),
                  style: const TextStyle(color: Color(0xffefe2ff)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 13),
        FilledButton.icon(
          key: const Key('new-expense'),
          onPressed: state.canWrite ? () => context.push('/expense') : null,
          icon: const Icon(Icons.add),
          label: Text(text.addExpense),
        ),
        SectionTitle(
          text.recent,
          action: TextButton(
            onPressed: () => context.go('/activity'),
            child: Text(text.allActivity),
          ),
        ),
        if (ledger.entries.isEmpty) Text(text.emptyActivity),
        for (final entry in ledger.entries.take(3)) EntryTile(entry, ledger),
      ],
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
        if (ledger.entries.isEmpty) Text(text.emptyActivity),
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
        if (transfers.isEmpty) Text(text.emptyBalances),
        for (final transfer in transfers)
          Card(
            elevation: 0,
            child: ListTile(
              title: Text(
                text.transfer(
                  ledger.member(transfer.from),
                  ledger.member(transfer.to),
                ),
              ),
              subtitle: Text(money(context, ledger.currency, transfer.amount)),
              trailing: TextButton(
                key: ValueKey('repay-${transfer.from}-${transfer.to}'),
                onPressed: state.canWrite
                    ? () => _record(context, ref, transfer)
                    : null,
                child: Text(text.record),
              ),
            ),
          ),
      ],
    );
  }
}
