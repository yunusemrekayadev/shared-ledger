import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/ledger.dart';

String money(BuildContext context, String currency, int minor) =>
    NumberFormat.simpleCurrency(
      locale: Localizations.localeOf(context).toLanguageTag(),
      name: currency,
      decimalDigits: 2,
    ).format(minor / 100);

String categoryName(AppLocalizations text, Category category) =>
    switch (category) {
      Category.groceries => text.groceries,
      Category.dining => text.dining,
      Category.travel => text.travel,
      Category.home => text.home,
      Category.other => text.other,
    };

IconData categoryIcon(Category category) => switch (category) {
  Category.groceries => Icons.shopping_bag_outlined,
  Category.dining => Icons.restaurant_outlined,
  Category.travel => Icons.directions_boat_outlined,
  Category.home => Icons.cottage_outlined,
  Category.other => Icons.receipt_long_outlined,
};

String issueText(AppLocalizations text, LedgerIssue issue) => switch (issue) {
  LedgerIssue.invalid => text.invalid,
  LedgerIssue.unauthorized => text.auth,
  LedgerIssue.missing => text.missing,
  LedgerIssue.mismatch => text.mismatch,
  LedgerIssue.balanceChanged => text.balanceChanged,
  LedgerIssue.limit => text.limit,
  LedgerIssue.unavailable => text.unavailable,
  LedgerIssue.storage => text.storage,
};

class PageBody extends StatelessWidget {
  const PageBody({
    required this.children,
    super.key,
    this.heading,
    this.bottomPadding = 26,
  });
  final List<Widget> children;
  final String? heading;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, bottomPadding),
          children: [
            if (heading case final title?) ...[
              Text(
                title,
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
            ],
            ...children,
          ],
        ),
      ),
    ),
  );
}

class StatusCard extends StatelessWidget {
  const StatusCard(this.message, {this.action, super.key});
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.secondaryContainer,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: colors.onSecondaryContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  style: TextStyle(color: colors.onSecondaryContainer),
                ),
              ),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {this.action, super.key});
  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 19, bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        ?action,
      ],
    ),
  );
}

class EntryTile extends StatelessWidget {
  const EntryTile(this.entry, this.ledger, {super.key});
  final Entry entry;
  final Ledger ledger;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    final color = Theme.of(context).colorScheme;
    final (title, subtitle, icon) = switch (entry) {
      Expense detail => (
        detail.title,
        text.paidBy(ledger.member(detail.payer)),
        categoryIcon(detail.category),
      ),
      Settlement(:final transfer) => (
        text.repayment,
        text.transfer(ledger.member(transfer.from), ledger.member(transfer.to)),
        Icons.swap_horiz,
      ),
    };
    final date = DateFormat.MMMd(text.localeName).format(entry.date.toLocal());
    final amount = money(context, ledger.currency, entry.amount);
    return Card(
      margin: const EdgeInsets.only(bottom: 7),
      elevation: 0,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: CircleAvatar(
          backgroundColor: color.secondaryContainer,
          foregroundColor: color.onSecondaryContainer,
          child: Icon(icon, size: 20),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('$subtitle · $date'),
        trailing: Text(
          amount,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (context) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom,
            ),
            child: FractionallySizedBox(
              heightFactor: 0.65,
              child: PageBody(
                heading: title,
                children: [
                  ListTile(
                    leading: Icon(icon),
                    title: Text(subtitle),
                    subtitle: Text(date),
                    trailing: Text(amount),
                  ),
                  if (entry case Expense(:final parts))
                    for (final share in parts)
                      ListTile(
                        title: Text(ledger.member(share.member)),
                        trailing: Text(
                          money(context, ledger.currency, share.amount),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BalanceTile extends StatelessWidget {
  const BalanceTile(this.name, this.value, this.currency, {super.key});
  final String name;
  final int value;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final label = value > 0
        ? text.toReceive
        : value < 0
        ? text.toPay
        : text.even;
    final foreground = value > 0 ? colors.tertiary : colors.onSurface;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: colors.secondaryContainer,
        foregroundColor: colors.onSecondaryContainer,
        child: Text(name.characters.firstOrNull?.toUpperCase() ?? '?'),
      ),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(label),
      trailing: Text(
        money(context, currency, value.abs()),
        style: TextStyle(color: foreground, fontWeight: FontWeight.w800),
      ),
    );
  }
}
