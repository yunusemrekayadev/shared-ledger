import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/ledger.dart';
import 'controller.dart';
import 'widgets.dart';

class ExpensePage extends ConsumerWidget {
  const ExpensePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = AppLocalizations.of(context)!;
    final state = ref.watch(ledgerProvider);
    final ledger = state.ledger;
    return Scaffold(
      appBar: AppBar(
        title: Text(text.addExpense),
        leading: BackButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
        ),
      ),
      body: ledger == null
          ? PageBody(children: [Text(text.unavailable)])
          : _ExpenseForm(ledger, state),
    );
  }
}

class _ExpenseForm extends ConsumerStatefulWidget {
  const _ExpenseForm(this.ledger, this.state);
  final Ledger ledger;
  final LedgerState state;

  @override
  ConsumerState<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends ConsumerState<_ExpenseForm> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _amount = TextEditingController();
  late final _exact = List.generate(
    widget.ledger.members.length,
    (_) => TextEditingController(),
  );
  late final _members = {
    for (var id = 0; id < widget.ledger.members.length; id++) id,
  };
  bool _equal = true;
  int _payer = 0;
  Category _category = Category.groceries;
  bool _badSplit = false;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    for (final controller in _exact) {
      controller.dispose();
    }
    super.dispose();
  }

  List<Share> get _exactParts => [
    for (final (id, field) in _exact.indexed)
      if (parseAmount(field.text) case final value?) Share(id, value),
  ];

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final amount = parseAmount(_amount.text)!;
    final parts = _equal ? equalShares(amount, _members) : _exactParts;
    if (parts.fold(0, (sum, share) => sum + share.amount) != amount) {
      setState(() => _badSplit = true);
      return;
    }
    final text = AppLocalizations.of(context)!;
    final saved = await ref
        .read(ledgerProvider.notifier)
        .append(
          Expense.request(_title.text.trim(), _category, _payer, amount, parts),
        );
    if (!mounted) return;
    final state = ref.read(ledgerProvider);
    if (saved || state.session?.pending != null) {
      if (saved) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(text.saved)));
      }
      context.go('/activity');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    final ledger = widget.ledger;
    final amount = parseAmount(_amount.text) ?? 0;
    final allocations = {
      for (final part in equalShares(amount, _members))
        part.member: part.amount,
    };
    final state = widget.state;
    return Form(
      key: _form,
      child: PageBody(
        children: [
          if (state.issue case final issue?) StatusCard(issueText(text, issue)),
          SectionCard(
            icon: Icons.receipt_outlined,
            title: text.expenseDetails,
            children: [
              TextFormField(
                key: const Key('expense-name'),
                controller: _title,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: text.expenseName,
                  prefixIcon: const Icon(Icons.edit_outlined),
                  counterText: '',
                ),
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? text.invalidName : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('expense-amount'),
                controller: _amount,
                maxLength: 10,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: text.amount,
                  prefixIcon: const Icon(Icons.payments_outlined),
                  suffixText: ledger.currency,
                  counterText: '',
                ),
                validator: (value) => parseAmount(value ?? '') == null
                    ? text.invalidAmount
                    : null,
                onChanged: (_) => setState(() => _badSplit = false),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _payer,
                decoration: InputDecoration(
                  labelText: text.payer,
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                ),
                borderRadius: BorderRadius.circular(16),
                isExpanded: true,
                items: [
                  for (final (id, member) in ledger.members.indexed)
                    DropdownMenuItem(
                      value: id,
                      child: Text(member, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _payer = value);
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<Category>(
                initialValue: _category,
                decoration: InputDecoration(
                  labelText: text.category,
                  prefixIcon: Icon(categoryIcon(_category)),
                ),
                borderRadius: BorderRadius.circular(16),
                isExpanded: true,
                items: [
                  for (final category in Category.values)
                    DropdownMenuItem(
                      value: category,
                      child: Text(categoryName(text, category)),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _category = value);
                },
              ),
            ],
          ),
          SectionCard(
            icon: Icons.call_split_rounded,
            title: text.split,
            children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.balance_rounded),
                    label: Text(text.equal),
                  ),
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.tune_rounded),
                    label: Text(text.exact),
                  ),
                ],
                selected: {_equal},
                onSelectionChanged: (value) => setState(() {
                  _equal = value.first;
                  _badSplit = false;
                }),
              ),
              const SizedBox(height: 14),
              Text(
                text.splitAmong,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              for (final (id, member) in ledger.members.indexed)
                if (_equal)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: CircleAvatar(
                      radius: 16,
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .secondaryContainer,
                      child: Text(
                        member.characters.firstOrNull?.toUpperCase() ?? '?',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                    title: Text(member),
                    subtitle: amount > 0 && _members.contains(id)
                        ? Text(
                            money(
                              context,
                              ledger.currency,
                              allocations[id] ?? 0,
                            ),
                          )
                        : null,
                    value: _members.contains(id),
                    onChanged: (value) => setState(() {
                      if (value ?? false) {
                        _members.add(id);
                      } else {
                        _members.remove(id);
                      }
                      _badSplit = false;
                    }),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextFormField(
                      key: ValueKey('share-$id'),
                      controller: _exact[id],
                      maxLength: 10,
                      decoration: InputDecoration(
                        labelText: member,
                        suffixText: ledger.currency,
                        counterText: '',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (value) =>
                          value != null &&
                              value.trim().isNotEmpty &&
                              parseAmount(value) == null
                          ? text.invalidAmount
                          : null,
                      onChanged: (_) => setState(() => _badSplit = false),
                    ),
                  ),
              if (!_equal)
                Text(
                  '${text.totalShare} · ${money(context, ledger.currency, _exactParts.fold(0, (sum, share) => sum + share.amount))}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
            ],
          ),
          if (_badSplit) StatusCard(text.fixSplit),
          const SizedBox(height: 4),
          if (state.busy) ...[
            LinearProgressIndicator(semanticsLabel: text.loading),
            const SizedBox(height: 10),
          ],
          FilledButton(
            key: const Key('save-expense'),
            style: FilledButton.styleFrom(minimumSize: const Size(64, 54)),
            onPressed: state.canWrite ? _save : null,
            child: Text(text.save),
          ),
        ],
      ),
    );
  }
}
