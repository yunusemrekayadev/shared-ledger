import 'ledger.dart';

enum Operation { create, append }

class Pending {
  const Pending(this.operation, this.key, this.body);
  factory Pending.fromJson(Map<String, Object?> map) => Pending(
    Operation.values
            .where((value) => value.name == map['operation'])
            .firstOrNull ??
        (throw const FormatException('Invalid operation')),
    field(map, 'key'),
    object(map['body']),
  );
  final Operation operation;
  final String key;
  final Map<String, Object?> body;

  Map<String, Object> toJson() => {
    'operation': operation.name,
    'key': key,
    'body': body,
  };
}

class LedgerSession {
  const LedgerSession(this.token, this.ledger, this.pending);
  factory LedgerSession.fromJson(Map<String, Object?> map) {
    final cached = map['ledger'];
    final pending = map['pending'];
    final token = field<String>(map, 'token');
    if (!validKey(token)) throw const FormatException('Invalid access key');
    return LedgerSession(
      token,
      cached == null ? null : Ledger.fromJson(object(cached)),
      pending == null ? null : Pending.fromJson(object(pending)),
    );
  }

  final String token;
  final Ledger? ledger;
  final Pending? pending;
  Map<String, Object?> toJson() => {
    'token': token,
    'ledger': ledger?.toJson(),
    'pending': pending?.toJson(),
  };
}

abstract interface class LedgerRepository {
  bool get demo;
  Future<Result<Ledger>> read(String token);
  Future<Result<Ledger>> write(String token, Pending operation);
}

abstract interface class SessionStore {
  Future<LedgerSession?> load();
  Future<void> save(LedgerSession? session);
}
