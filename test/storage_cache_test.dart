import 'package:flutter_test/flutter_test.dart';
import 'package:duo_connect/services/storage_service.dart';

void main() {
  test('Same filename from different URLs has separate cache entries', () {
    final first = StorageService.cacheFileName(
      'https://example.test/a',
      'report.pdf',
    );
    final second = StorageService.cacheFileName(
      'https://example.test/b',
      'report.pdf',
    );
    expect(first, isNot(second));
    expect(
      first,
      StorageService.cacheFileName('https://example.test/a', 'report.pdf'),
    );
  });

  test('Remote filenames cannot escape the cache directory', () {
    for (final name in ['../../report.pdf', r'..\..\report.pdf', '', '/']) {
      final cached = StorageService.cacheFileName(
        'https://example.test/a',
        name,
      );
      expect(cached.contains('/'), isFalse);
      expect(cached.contains(r'\'), isFalse);
      expect(cached.length, lessThan(100));
    }
  });
}
