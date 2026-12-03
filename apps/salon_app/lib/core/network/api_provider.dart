import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api_client.dart';
import 'upload_service.dart';

/// Tüm veri katmanları HTTP erişimini bu provider üzerinden alır.
/// Testlerde `ProviderOverride(apiClientProvider, ApiClient(dio: fakeDio))`
/// ile sahte bir istemci verilebilir.
final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());

/// Görsel yükleme istekleri de ortak istemciyi kullanır: ayrı bir Dio kurulmaz,
/// testler `apiClientProvider` override'ı ile yüklemeyi de sahteler (#6).
final uploadServiceProvider = Provider<UploadService>(
  (ref) => UploadService(dio: ref.watch(apiClientProvider).dio),
);
