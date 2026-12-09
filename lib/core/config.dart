import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../features/ledger/data/repositories.dart';
import '../features/ledger/domain/repository.dart';

class AppConfig {
  const AppConfig(this.endpoint);
  final Uri? endpoint;
  bool get demo => endpoint == null;

  static AppConfig fromEnvironment() {
    const mode = String.fromEnvironment('LEDGER_MODE', defaultValue: 'demo');
    const url = String.fromEnvironment('LEDGER_API_URL');
    if (mode == 'demo') return const AppConfig(null);
    final endpoint = Uri.tryParse(url.endsWith('/') ? url : '$url/');
    if (mode != 'mongo' ||
        endpoint == null ||
        endpoint.host.isEmpty ||
        endpoint.userInfo.isNotEmpty ||
        endpoint.hasQuery ||
        endpoint.hasFragment ||
        !(endpoint.scheme == 'https' ||
            (kDebugMode &&
                endpoint.scheme == 'http' &&
                const {
                  'localhost',
                  '127.0.0.1',
                  '10.0.2.2',
                }.contains(endpoint.host)))) {
      throw const FormatException('Invalid ledger endpoint');
    }
    return AppConfig(endpoint);
  }
}

final configProvider = Provider((ref) => const AppConfig(null));

final repositoryProvider = Provider<LedgerRepository>((ref) {
  final endpoint = ref.watch(configProvider).endpoint;
  if (endpoint == null) return DemoLedgerRepository();
  final client = http.Client();
  ref.onDispose(client.close);
  return RestLedgerRepository(endpoint, client);
});

final sessionStoreProvider = Provider<SessionStore>((ref) {
  final scope = ref.watch(configProvider).endpoint?.toString() ?? 'demo';
  return SecureSessionStore(scope);
});
