import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config.dart';
import '../data/repositories.dart';
import '../domain/ledger.dart';
import '../domain/repository.dart';

final ledgerProvider = NotifierProvider<LedgerController, LedgerState>(
  LedgerController.new,
);

class LedgerState {
  const LedgerState({
    this.session,
    this.busy = false,
    this.fresh = false,
    this.issue,
    this.protected = true,
  });
  final LedgerSession? session;
  final bool busy;
  final bool fresh;
  final bool protected;
  final LedgerIssue? issue;
  Ledger? get ledger => session?.ledger;
  bool get canWrite => fresh && protected && !busy && session?.pending == null;
}

class LedgerController extends Notifier<LedgerState> {
  late LedgerRepository _repository;
  late SessionStore _store;
  bool get demo => _repository.demo;

  @override
  LedgerState build() {
    _repository = ref.watch(repositoryProvider);
    _store = ref.watch(sessionStoreProvider);
    unawaited(Future<void>.microtask(_load));
    return const LedgerState(busy: true);
  }

  Future<void> _load() async {
    if (!ref.mounted) return;
    LedgerSession? session;
    try {
      session = await _store.load();
    } on Exception {
      _emit(const LedgerState(issue: LedgerIssue.storage, protected: false));
      return;
    }
    if (_repository case final DemoLedgerRepository demo) {
      demo.restore(session?.ledger);
      session ??= LedgerSession(randomKey(), null, null);
    }
    _emit(LedgerState(session: session));
    await refresh();
  }

  Future<void> recoverStorage() async {
    if (state.protected || state.busy) return;
    _emit(const LedgerState(busy: true));
    await _load();
  }

  Future<void> refresh() async {
    if (!ref.mounted || state.busy) return;
    final session = state.session;
    if (session == null || session.pending?.operation == Operation.create) {
      return;
    }
    _emit(LedgerState(session: session, busy: true));
    final result = await _repository.read(session.token);
    switch (result) {
      case Success(:final value):
        await _save(
          LedgerSession(session.token, value, session.pending),
          fresh: true,
        );
      case Failure(:final issue):
        _emit(LedgerState(session: session, issue: issue));
    }
  }

  Future<bool> join(String token) async {
    if (state.busy || !state.protected || state.session != null) return false;
    if (!validKey(token)) {
      _emit(const LedgerState(issue: LedgerIssue.invalid));
      return false;
    }
    _emit(const LedgerState(busy: true));
    switch (await _repository.read(token)) {
      case Success(:final value):
        return _save(LedgerSession(token, value, null), fresh: true);
      case Failure(:final issue):
        _emit(LedgerState(issue: issue));
        return false;
    }
  }

  Future<bool> create(NewGroup group) async {
    if (state.busy || !state.protected || state.session != null) return false;
    final token = randomKey();
    final pending = LedgerSession(
      token,
      null,
      Pending(Operation.create, token, group.toJson()),
    );
    return _start(pending);
  }

  Future<bool> append(Map<String, Object> body) async {
    final current = state.session;
    if (!state.canWrite || current == null || current.ledger == null) {
      return false;
    }
    final pending = LedgerSession(
      current.token,
      current.ledger,
      Pending(Operation.append, randomKey(), body),
    );
    return _start(pending);
  }

  Future<bool> _start(LedgerSession pending) async {
    if (!await _save(pending, busy: true)) return false;
    return _submit(pending);
  }

  Future<bool> retry() async {
    if (state.busy || !state.protected) return false;
    final session = state.session;
    if (session == null || session.pending == null) return false;
    _emit(LedgerState(session: session, busy: true));
    return _submit(session);
  }

  Future<bool> _submit(LedgerSession session) async {
    if (!ref.mounted) return false;
    switch (await _repository.write(session.token, session.pending!)) {
      case Success(:final value):
        return _save(LedgerSession(session.token, value, null), fresh: true);
      case Failure(:final issue):
        if (issue == LedgerIssue.unavailable || issue == LedgerIssue.mismatch) {
          _emit(LedgerState(session: session, issue: issue));
          return false;
        }
        final cleared = session.ledger == null
            ? null
            : LedgerSession(session.token, session.ledger, null);
        final saved = await _save(cleared, issue: issue);
        if (saved &&
            cleared != null &&
            issue == LedgerIssue.balanceChanged &&
            ref.mounted) {
          await refresh();
          if (ref.mounted && state.fresh) {
            _emit(
              LedgerState(session: state.session, fresh: true, issue: issue),
            );
          }
        }
        return false;
    }
  }

  Future<bool> leave() async {
    if (state.busy || state.session?.pending != null) return false;
    return _save(null);
  }

  Future<void> offline(bool value) async {
    if (state.busy) return;
    if (_repository case final DemoLedgerRepository repository) {
      repository.online = !value;
      await refresh();
    }
  }

  Future<bool> _save(
    LedgerSession? session, {
    bool busy = false,
    bool fresh = false,
    LedgerIssue? issue,
  }) async {
    if (!ref.mounted) return false;
    final previous = state.session;
    _emit(LedgerState(session: previous, busy: true));
    try {
      await _store.save(session);
    } on Exception {
      _emit(LedgerState(session: previous, issue: LedgerIssue.storage));
      return false;
    }
    _emit(
      LedgerState(session: session, busy: busy, fresh: fresh, issue: issue),
    );
    return ref.mounted;
  }

  void _emit(LedgerState value) {
    if (ref.mounted) state = value;
  }
}
