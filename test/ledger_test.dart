import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_ledger/core/config.dart';
import 'package:shared_ledger/features/ledger/data/repositories.dart';
import 'package:shared_ledger/features/ledger/domain/ledger.dart';
import 'package:shared_ledger/features/ledger/domain/repository.dart';
import 'package:shared_ledger/features/ledger/presentation/controller.dart';

import 'support/memory_store.dart';

void main() {
  test(
    'creates a group, disconnects locally, and rejoins with its saved code',
    () async {
      final store = MemoryStore();
      final group = const NewGroup('Road trip', 'EUR', ['Deniz', 'Maya']);
      final snapshot = Ledger(
        name: group.name,
        currency: group.currency,
        members: group.members,
        revision: 0,
        balances: const [0, 0],
        total: 0,
        expenseCount: 0,
        entries: const [],
      );
      String? issuedToken;
      final client = MockClient((request) async {
        final bearer = request.headers['authorization']!;
        final token = bearer.substring('Bearer '.length);
        if (request.method == 'POST') {
          expect(validKey(token), isTrue);
          expect(jsonDecode(request.body), group.toJson());
          issuedToken = token;
          return http.Response(jsonEncode(snapshot.toJson()), 201);
        }
        if (token == issuedToken) {
          return http.Response(jsonEncode(snapshot.toJson()), 200);
        }
        return http.Response('{"code":"missing"}', 404);
      });
      addTearDown(client.close);
      final repository = RestLedgerRepository(
        Uri.parse('https://example.test/'),
        client,
      );
      final container = _scope(store, repository);
      addTearDown(container.dispose);
      final controller = container.read(ledgerProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      expect(await controller.create(group), isTrue);
      expect(store.session?.token, issuedToken);
      expect(store.session?.pending, isNull);
      expect(await controller.leave(), isTrue);
      expect(store.session, isNull);
      expect(await controller.join(randomKey()), isFalse);
      expect(container.read(ledgerProvider).issue, LedgerIssue.missing);
      expect(await controller.join(issuedToken!), isTrue);
      expect(store.session?.ledger?.currency, 'EUR');
    },
  );
  test('parses minor units without doubles or grouping ambiguity', () {
    expect(parseAmount(' 32,07 '), 3207);
    expect(parseAmount('32.7'), 3270);
    expect(parseAmount('1000000'), maxAmount);
    for (final invalid in [
      '0',
      '1,000',
      '1e2',
      '10.201',
      '-1',
      '1000000.01',
      '',
    ]) {
      expect(parseAmount(invalid), isNull);
    }
  });

  test('assigns remaining cents to members in stable order', () {
    expect(
      equalShares(100, {
        2,
        0,
        1,
      }).map((part) => (part.member, part.amount)).toList(),
      [(0, 34), (1, 33), (2, 33)],
    );
    expect(equalShares(1, {2, 0, 1}).single.member, 0);
    expect(equalShares(100, {}), isEmpty);
  });

  test('suggestions settle every balance with integer transfers', () {
    final values = [92, -24, -70, 2];
    final suggested = suggestedTransfers(values);
    expect(
      (suggested.first.from, suggested.first.to, suggested.first.amount),
      (2, 0, 70),
    );
    for (final payment in suggested) {
      expect(payment.amount, greaterThan(0));
      values[payment.from] += payment.amount;
      values[payment.to] -= payment.amount;
    }
    expect(values, [0, 0, 0, 0]);
    expect(suggestedTransfers(values), isEmpty);
  });

  test('serializes a ledger and parses exact entry types', () async {
    final demo = DemoLedgerRepository();
    final baseline = (await demo.read('fixture') as Success<Ledger>).value;
    final payment = suggestedTransfers(baseline.balances).first;
    final result = await demo.write(
      'fixture',
      Pending(Operation.append, randomKey(), payment.toJson()),
    );
    final original = (result as Success<Ledger>).value;
    final decoded = Ledger.fromJson(
      object(jsonDecode(jsonEncode(original.toJson()))),
    );
    expect(decoded.entries.first, isA<Settlement>());
    expect(decoded.entries.last, isA<Expense>());
    expect(decoded.total, baseline.total);
    expect(decoded.balances.fold<int>(0, (sum, value) => sum + value), 0);
    expect(
      () => Ledger.fromJson({...decoded.toJson(), 'currency': 'GBP'}),
      throwsFormatException,
    );
  });

  test('restores the saved request after a lost response and retries the original key', () async {
    final store = MemoryStore();
    final remote = _LostResponse();
    final ledger = (await remote.read('fixture') as Success<Ledger>).value;
    store.session = LedgerSession(randomKey(), ledger, null);
    final first = _scope(store, remote);
    final controller = first.read(ledgerProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    final body = Expense.request(
      'Towels',
      Category.home,
      1,
      10000,
      equalShares(10000, {0, 1}),
    );
    expect(await controller.append(body), isFalse);
    final pending = store.session!.pending!;
    final saved = LedgerSession.fromJson(
      object(jsonDecode(jsonEncode(store.session!.toJson()))),
    );
    expect(saved.pending?.key, pending.key);
    expect(first.read(ledgerProvider).issue, LedgerIssue.unavailable);
    first.dispose();

    final second = _scope(store, remote);
    addTearDown(second.dispose);
    final resumed = second.read(ledgerProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    expect(second.read(ledgerProvider).canWrite, isFalse);
    expect(await resumed.retry(), isTrue);
    expect(remote.keys, [pending.key, pending.key]);
    expect(store.session!.pending, isNull);
    expect(store.session!.ledger!.revision, ledger.revision + 1);
    expect(store.session!.ledger!.total, ledger.total + 10000);
  });

  test('does not send a write when the protected store fails', () async {
    final store = MemoryStore();
    final remote = _LostResponse();
    final ledger = (await remote.read('fixture') as Success<Ledger>).value;
    store.session = LedgerSession(randomKey(), ledger, null);
    final container = _scope(store, remote);
    addTearDown(container.dispose);
    final controller = container.read(ledgerProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    store.failWrites = true;
    expect(
      await controller.append(
        suggestedTransfers(ledger.balances).first.toJson(),
      ),
      isFalse,
    );
    expect(remote.keys, isEmpty);
    expect(container.read(ledgerProvider).issue, LedgerIssue.storage);
  });

  test(
    'sends token and idempotency key via headers and maps a stale repayment',
    () async {
      final token = randomKey();
      final key = randomKey();
      final client = MockClient((request) async {
        expect(request.url.path, '/v1/entries');
        expect(request.headers['authorization'], 'Bearer $token');
        expect(request.headers['idempotency-key'], key);
        expect(request.url.query, isEmpty);
        expect(jsonDecode(request.body), const Transfer(1, 0, 3000).toJson());
        return http.Response('{"code":"balanceChanged"}', 409);
      });
      addTearDown(client.close);
      final repository = RestLedgerRepository(
        Uri.parse('https://example.test/v1/'),
        client,
      );
      final response = await repository.write(
        token,
        Pending(Operation.append, key, const Transfer(1, 0, 3000).toJson()),
      );
      expect((response as Failure<Ledger>).issue, LedgerIssue.balanceChanged);
    },
  );
}

ProviderContainer _scope(MemoryStore store, LedgerRepository repo) =>
    ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(store),
        repositoryProvider.overrideWithValue(repo),
      ],
    );

class _LostResponse implements LedgerRepository {
  final _demo = DemoLedgerRepository();
  final keys = <String>[];

  @override
  bool get demo => false;

  @override
  Future<Result<Ledger>> read(String token) => _demo.read(token);

  @override
  Future<Result<Ledger>> write(String token, Pending operation) async {
    keys.add(operation.key);
    final committed = await _demo.write(token, operation);
    return keys.length == 1
        ? const Failure(LedgerIssue.unavailable)
        : committed;
  }
}
