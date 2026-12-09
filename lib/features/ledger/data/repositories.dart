import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../domain/ledger.dart';
import '../domain/repository.dart';

class SecureSessionStore implements SessionStore {
  SecureSessionStore(String scope) : _key = 'shared-ledger/v1/$scope';
  final String _key;
  static const _vault = FlutterSecureStorage();

  @override
  Future<LedgerSession?> load() async {
    final value = await _vault.read(key: _key);
    return value == null
        ? null
        : LedgerSession.fromJson(object(jsonDecode(value)));
  }

  @override
  Future<void> save(LedgerSession? session) => session == null
      ? _vault.delete(key: _key)
      : _vault.write(key: _key, value: jsonEncode(session.toJson()));
}

class RestLedgerRepository implements LedgerRepository {
  const RestLedgerRepository(this.endpoint, this.client);
  final Uri endpoint;
  final http.Client client;

  @override
  bool get demo => false;

  @override
  Future<Result<Ledger>> read(String token) => _call('GET', 'ledger', token);

  @override
  Future<Result<Ledger>> write(String token, Pending operation) => _call(
    'POST',
    operation.operation == Operation.create ? 'groups' : 'entries',
    token,
    operation,
  );

  Future<Result<Ledger>> _call(
    String method,
    String path,
    String token, [
    Pending? action,
  ]) async {
    try {
      final request = http.Request(method, endpoint.resolve(path))
        ..followRedirects = false
        ..headers['Authorization'] = 'Bearer $token';
      if (action != null) {
        request.headers['Idempotency-Key'] = action.key;
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(action.body);
      }
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 12));
      final body = object(jsonDecode(utf8.decode(response.bodyBytes)));
      if (response.statusCode == 200 || response.statusCode == 201) {
        return Success(Ledger.fromJson(body));
      }
      if ({400, 401, 404, 409, 413, 415}.contains(response.statusCode)) {
        return Failure(
          LedgerIssue.values
                  .where((issue) => issue.name == body['code'])
                  .firstOrNull ??
              LedgerIssue.unavailable,
        );
      }
    } on Exception {
      // A lost response may follow a successful write. The controller retains its intent.
    }
    return const Failure(LedgerIssue.unavailable);
  }
}

class DemoLedgerRepository implements LedgerRepository {
  DemoLedgerRepository() : _ledger = _seed();

  Ledger _ledger;
  bool online = true;
  final _applied = <String>{};
  @override
  bool get demo => true;

  void restore(Ledger? previous) {
    if (previous != null) _ledger = previous;
  }

  @override
  Future<Result<Ledger>> read(String token) async =>
      online ? Success(_ledger) : const Failure(LedgerIssue.unavailable);

  @override
  Future<Result<Ledger>> write(String token, Pending operation) async {
    if (!online) return const Failure(LedgerIssue.unavailable);
    if (operation.operation != Operation.append) {
      return const Failure(LedgerIssue.invalid);
    }
    if (_applied.contains(operation.key)) return Success(_ledger);
    final revision = _ledger.revision + 1;
    final entry = Entry.fromJson({
      ...operation.body,
      'revision': revision,
      'date': DateTime.now().toUtc().toIso8601String(),
    });
    final update = _add(_ledger, entry);
    if (update case Success(:final value)) {
      _ledger = value;
      _applied.add(operation.key);
    }
    return update;
  }
}

Ledger _seed() {
  final now = DateTime.now().toUtc();
  var ledger = const Ledger(
    name: 'Aegean Weekend',
    currency: 'TRY',
    members: ['Deniz', 'Maya', 'Ege', 'Selin'],
    revision: 0,
    balances: [0, 0, 0, 0],
    total: 0,
    expenseCount: 0,
    entries: [],
  );
  final fixtures = [
    ('Market groceries', Category.groceries, 0, 184500, {0, 1, 2, 3}),
    ('Ferry tickets', Category.travel, 1, 128000, {0, 1, 2, 3}),
    ('Dinner by the harbor', Category.dining, 0, 226000, {0, 1, 2, 3}),
    ('Morning coffee', Category.dining, 2, 46000, {0, 1, 2, 3}),
  ];
  for (final (index, (name, category, payer, amount, members))
      in fixtures.indexed) {
    final entry = Expense(
      index + 1,
      now.subtract(Duration(hours: (4 - index) * 8)),
      amount,
      name,
      category,
      payer,
      equalShares(amount, members),
    );
    ledger = (_add(ledger, entry) as Success<Ledger>).value;
  }
  return ledger;
}

Result<Ledger> _add(Ledger ledger, Entry entry) {
  final balances = ledger.balances.toList();
  switch (entry) {
    case Expense():
      balances[entry.payer] += entry.amount;
      for (final share in entry.parts) {
        balances[share.member] -= share.amount;
      }
    case Settlement(:final transfer):
      if (transfer.amount > -balances[transfer.from] ||
          transfer.amount > balances[transfer.to]) {
        return const Failure(LedgerIssue.balanceChanged);
      }
      balances[transfer.from] += transfer.amount;
      balances[transfer.to] -= transfer.amount;
  }
  return Success(
    Ledger(
      name: ledger.name,
      currency: ledger.currency,
      members: ledger.members,
      revision: entry.revision,
      balances: balances,
      total: ledger.total + (entry is Expense ? entry.amount : 0),
      expenseCount: ledger.expenseCount + (entry is Expense ? 1 : 0),
      entries: [entry, ...ledger.entries.take(49)],
    ),
  );
}
