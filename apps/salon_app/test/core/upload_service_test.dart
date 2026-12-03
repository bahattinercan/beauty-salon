import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:salon_app/core/network/api_provider.dart';

import '../core/fake_api.dart';

/// #6: görsel yükleme de ortak/override edilebilir istemciyi kullanır.
void main() {
  test('uploadServiceProvider sahte istemciyle çalışır ve url listesi döner',
      () async {
    final api = FakeApi(responses: {
      '/upload/multiple': {
        'data': [
          {'url': 'https://cdn.test/1.jpg'},
          {'url': ''},
          {'url': 'https://cdn.test/2.jpg'},
        ],
      },
    });
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(api.client())],
    );
    addTearDown(container.dispose);

    final dir = Directory.systemTemp.createTempSync('salon_upload_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}${Platform.pathSeparator}photo-1.jpg')
      ..writeAsBytesSync([1, 2, 3, 4]);
    final xfile = XFile(file.path, name: 'photo-1.jpg');

    final urls = await container.read(uploadServiceProvider).uploadImages([xfile]);

    expect(api.called('POST', '/upload/multiple'), isTrue);
    expect(urls, ['https://cdn.test/1.jpg', 'https://cdn.test/2.jpg']);
  });

  test('boş dosya listesi için istek atılmaz', () async {
    final api = FakeApi(responses: {});
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(api.client())],
    );
    addTearDown(container.dispose);

    final urls = await container.read(uploadServiceProvider).uploadImages([]);

    expect(urls, isEmpty);
    expect(api.requests, isEmpty);
  });
}
