import 'package:shared_ledger/features/ledger/domain/repository.dart';

class MemoryStore implements SessionStore {
  LedgerSession? session;
  bool failWrites = false;

  @override
  Future<LedgerSession?> load() async => session;

  @override
  Future<void> save(LedgerSession? value) async {
    if (failWrites) {
      throw const FormatException('Test store rejected the write');
    }
    session = value;
  }
}
