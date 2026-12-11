import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme.dart';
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
              Text(title, style: Theme.of(context).textTheme.headlineMedium),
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
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: Row(
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 20,
              color: colors.onSecondaryContainer,
            ),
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
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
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
    final theme = Theme.of(context);
    final palette = context.ledgerPalette;
    final (title, subtitle, icon, tint) = switch (entry) {
      Expense detail => (
        detail.title,
        text.paidBy(ledger.member(detail.payer)),
        categoryIcon(detail.category),
        palette.category(detail.category),
      ),
      Settlement(:final transfer) => (
        text.repayment,
        text.transfer(ledger.member(transfer.from), ledger.member(transfer.to)),
        Icons.swap_horiz_rounded,
        palette.positive,
      ),
    };
    final date = DateFormat.MMMd(text.localeName).format(entry.date.toLocal());
    final amount = money(context, ledger.currency, entry.amount);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(14, 6, 16, 6),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: tint.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, size: 22, color: tint),
        ),
        title: Text(title, style: theme.textTheme.titleSmall),
        subtitle: Text(
          '$subtitle · $date',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: Text(
          amount,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: entry is Settlement ? palette.positive : null,
          ),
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
                    leading: Icon(icon, color: tint),
                    title: Text(subtitle),
                    subtitle: Text(date),
                    trailing: Text(amount, style: theme.textTheme.titleMedium),
                  ),
                  const Divider(),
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
    final theme = Theme.of(context);
    final palette = context.ledgerPalette;
    final label = value > 0
        ? text.toReceive
        : value < 0
        ? text.toPay
        : text.even;
    final tone = value > 0
        ? palette.positive
        : value < 0
        ? palette.negative
        : theme.colorScheme.onSurfaceVariant;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(14, 6, 16, 6),
        leading: CircleAvatar(
          radius: 22,
          backgroundColor: tone.withValues(alpha: 0.15),
          foregroundColor: tone,
          child: Text(
            name.characters.firstOrNull?.toUpperCase() ?? '?',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        title: Text(name, style: theme.textTheme.titleSmall),
        subtitle: Row(
          children: [
            Icon(
              value > 0
                  ? Icons.south_west_rounded
                  : value < 0
                  ? Icons.north_east_rounded
                  : Icons.check_rounded,
              size: 14,
              color: tone,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(color: tone),
              ),
            ),
          ],
        ),
        trailing: Text(
          money(context, currency, value.abs()),
          style: theme.textTheme.titleMedium?.copyWith(
            color: tone,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

/// Rounded card with an icon-led title for grouping form fields.
class SectionCard extends StatelessWidget {
  const SectionCard({
    required this.icon,
    required this.title,
    required this.children,
    super.key,
  });
  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// The app mark: overlapping coins on the plum hero gradient.
class LedgerMark extends StatelessWidget {
  const LedgerMark({this.size = 34, super.key});
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.ledgerPalette;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: palette.hero,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(
        Icons.payments_outlined,
        color: palette.accent,
        size: size * 0.56,
      ),
    );
  }
}
