import 'package:ace_music_player/core/utils/android_tree_uri.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const tree = 'content://com.android.externalstorage.documents/tree/';

  test('resolves primary, SD card and percent-encoded document IDs', () {
    const cases = {
      'primary%3A': '/storage/emulated/0',
      'primary%3AMusic%2FFLAC': '/storage/emulated/0/Music/FLAC',
      'primary%3A%E9%9F%B3%E4%B9%90%2F%E6%97%A0%E6%8D%9F':
          '/storage/emulated/0/音乐/无损',
      'AB12-34CD%3ALossless': '/storage/AB12-34CD/Lossless',
      'AB12-34CD%3A': '/storage/AB12-34CD',
      'primary%3AMusic%2BAlbums%2FBest..Hits':
          '/storage/emulated/0/Music+Albums/Best..Hits',
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      expect(resolveAndroidDocumentTreePath('$tree$key'), value, reason: key);
    }
  });

  test('rejects traversal, unknown volumes and virtual documents', () {
    for (final uri in [
      '${tree}primary%3AMusic%2F..%2FSecret',
      '${tree}primary%3AMusic%2F%2E%2E%2FSecret',
      '${tree}primary%3A%2FSecret',
      '${tree}primary%3AMusic%5C..%5CSecret',
      '${tree}primary%3AMusic%00',
      '${tree}primary%3A%FF',
      '${tree}primary',
      '${tree}virtual%3AMusic',
      'content://com.android.providers.downloads.documents/tree/primary%3A',
      'file:///storage/emulated/0/Music',
    ]) {
      expect(resolveAndroidDocumentTreePath(uri), isNull, reason: uri);
    }
  });
}
