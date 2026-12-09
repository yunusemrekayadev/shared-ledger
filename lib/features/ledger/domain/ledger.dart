import 'dart:math';

const maxAmount = 100000000;
const currencies = ['TRY', 'EUR', 'USD'];

enum Category { groceries, dining, travel, home, other }

enum LedgerIssue {
  invalid,
  unauthorized,
  missing,
  mismatch,
  balanceChanged,
  limit,
  unavailable,
  storage,
}

sealed class Result<T> {
  const Result();
}

final class Success<T> extends Result<T> {
  const Success(this.value);
  final T value;
}

final class Failure<T> extends Result<T> {
  const Failure(this.issue);
  final LedgerIssue issue;
}

Map<String, Object?> object(Object? value) {
  if (value is Map<String, Object?>) return value;
  throw const FormatException('Expected object');
}

List<Object?> array(Object? value) {
  if (value is List<Object?>) return value;
  throw const FormatException('Expected array');
}

T field<T>(Map<String, Object?> map, String name) {
  if (map[name] case final T value) return value;
  throw FormatException('Invalid field: $name');
}

String randomKey() {
  final random = Random.secure();
  return List.generate(
    32,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

bool validKey(String value) => RegExp(r'^[a-f0-9]{64}$').hasMatch(value);

int? parseAmount(String value) {
  final parts = RegExp(r'^(\d{1,7})(?:[.,](\d{1,2}))?$')
      .firstMatch(value.trim());
  if (parts == null) return null;
  final whole = int.parse(parts.group(1)!);
  final fraction = int.parse((parts.group(2) ?? '').padRight(2, '0'));
  final total = whole * 100 + fraction;
  return total > 0 && total <= maxAmount ? total : null;
}

class Share {
  const Share(this.member, this.amount);
  factory Share.fromJson(Map<String, Object?> map) =>
      Share(field(map, 'member'), field(map, 'amount'));

  final int member;
  final int amount;
  Map<String, int> toJson() => {'member': member, 'amount': amount};
}

List<Share> equalShares(int amount, Set<int> members) {
  if (amount < 1 || members.isEmpty) return const [];
  final ids = members.toList()..sort();
  final base = amount ~/ ids.length;
  final remainder = amount % ids.length;
  return [
    for (final (index, id) in ids.indexed)
      if (base > 0 || index < remainder)
        Share(id, base + (index < remainder ? 1 : 0)),
  ];
}

class Transfer {
  const Transfer(this.from, this.to, this.amount);
  final int from;
  final int to;
  final int amount;

  Map<String, Object> toJson() => {
    'kind': 'settlement',
    'from': from,
    'to': to,
    'amount': amount,
  };
}

List<Transfer> suggestedTransfers(List<int> balances) {
  final open = balances.toList();
  final transfers = <Transfer>[];
  final debtors = [
    for (final (id, amount) in balances.indexed)
      if (amount < 0) id,
  ];
  final creditors = [
    for (final (id, amount) in balances.indexed)
      if (amount > 0) id,
  ];
  debtors.sort((a, b) => _bySize(a, b, balances));
  creditors.sort((a, b) => _bySize(a, b, balances));
  for (final from in debtors) {
    for (final to in creditors) {
      if (open[from] == 0) break;
      if (open[to] == 0) continue;
      final amount = min(-open[from], open[to]);
      transfers.add(Transfer(from, to, amount));
      open[from] += amount;
      open[to] -= amount;
    }
  }
  return transfers;
}

int _bySize(int a, int b, List<int> balances) {
  final rank = balances[b].abs().compareTo(balances[a].abs());
  return rank == 0 ? a.compareTo(b) : rank;
}

class NewGroup {
  const NewGroup(this.name, this.currency, this.members);
  final String name;
  final String currency;
  final List<String> members;

  Map<String, Object> toJson() => {
    'name': name,
    'currency': currency,
    'members': members,
  };
}

sealed class Entry {
  const Entry(this.revision, this.date, this.amount);

  factory Entry.fromJson(Map<String, Object?> map) {
    final revision = field<int>(map, 'revision');
    final date = DateTime.parse(field(map, 'date'));
    final amount = field<int>(map, 'amount');
    return switch (map['kind']) {
      'expense' => Expense(
        revision,
        date,
        amount,
        field(map, 'title'),
        Category.values
                .where((value) => value.name == map['category'])
                .firstOrNull ??
            Category.other,
        field(map, 'payer'),
        array(map['parts'])
            .map((part) => Share.fromJson(object(part)))
            .toList(growable: false),
      ),
      'settlement' => Settlement(
        revision,
        date,
        Transfer(field(map, 'from'), field(map, 'to'), amount),
      ),
      _ => throw const FormatException('Invalid entry kind'),
    };
  }

  final int revision;
  final DateTime date;
  final int amount;
  Map<String, Object> payload();
  Map<String, Object> toJson() => {
    ...payload(),
    'revision': revision,
    'date': date.toIso8601String(),
  };
}

class Expense extends Entry {
  const Expense(
    super.revision,
    super.date,
    super.amount,
    this.title,
    this.category,
    this.payer,
    this.parts,
  );
  final String title;
  final Category category;
  final int payer;
  final List<Share> parts;

  static Map<String, Object> request(
    String title,
    Category category,
    int payer,
    int amount,
    List<Share> parts,
  ) => {
    'kind': 'expense',
    'title': title,
    'category': category.name,
    'payer': payer,
    'amount': amount,
    'parts': parts.map((part) => part.toJson()).toList(growable: false),
  };

  @override
  Map<String, Object> payload() =>
      request(title, category, payer, amount, parts);
}

class Settlement extends Entry {
  Settlement(int revision, DateTime date, this.transfer)
    : super(revision, date, transfer.amount);
  final Transfer transfer;

  @override
  Map<String, Object> payload() => transfer.toJson();
}

class Ledger {
  const Ledger({
    required this.name,
    required this.currency,
    required this.members,
    required this.revision,
    required this.balances,
    required this.total,
    required this.expenseCount,
    required this.entries,
  });

  factory Ledger.fromJson(Map<String, Object?> data) {
    final members = array(data['members'])
        .whereType<String>()
        .toList(growable: false);
    final balances = array(data['balances'])
        .whereType<int>()
        .toList(growable: false);
    final currency = field<String>(data, 'currency');
    if (members.length < 2 ||
        members.length > 8 ||
        members.length != balances.length ||
        balances.fold(0, (sum, value) => sum + value) != 0 ||
        !currencies.contains(currency)) {
      throw const FormatException('Invalid group ledger');
    }
    final entries = array(data['entries'])
        .map((value) => Entry.fromJson(object(value)))
        .toList(growable: false);
    return Ledger(
      name: field(data, 'name'),
      currency: currency,
      members: members,
      revision: field(data, 'revision'),
      balances: balances,
      total: field(data, 'total'),
      expenseCount: field(data, 'expenseCount'),
      entries: entries,
    );
  }

  final String name;
  final String currency;
  final List<String> members;
  final int revision;
  final List<int> balances;
  final int total;
  final int expenseCount;
  final List<Entry> entries;

  String member(int id) => id >= 0 && id < members.length ? members[id] : '—';

  Map<String, Object> toJson() => {
    'name': name,
    'currency': currency,
    'members': members,
    'revision': revision,
    'balances': balances,
    'total': total,
    'expenseCount': expenseCount,
    'entries': entries.map((entry) => entry.toJson()).toList(growable: false),
  };
}
