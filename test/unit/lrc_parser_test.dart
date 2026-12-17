import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ace_music_player/data/lyrics/lrc_decoder.dart';
import 'package:ace_music_player/data/lyrics/lrc_parser.dart';
import 'package:ace_music_player/domain/models/lyric_document.dart';
import 'package:ace_music_player/domain/models/lyric_line.dart';

void main() {
  test('all timestamp fractions, long minutes and repeated chorus', () {
    final doc = parseLrc(
      '[00:01.1]a\n[00:02.12]b\n[00:03.123]c\n'
      '[00:04:12]d\n[00:05]e\n[123:00.01]f\n[00:06][00:07]副歌',
    );
    expect(doc.lines.map((l) => l.timestampMs), [
      1100,
      2120,
      3123,
      4120,
      5000,
      6000,
      7000,
      7380010,
    ]);
    expect(doc.lines[5].text, '副歌');
    expect(doc.lines[6].text, '副歌');
  });

  test('metadata, offsets, word timestamps and stable bilingual merging', () {
    final doc = parseLrc(
      '\ufeff[ti:歌名]\n[ar:歌手]\n[al:专辑]\n[by:x]\n'
      '[id:1][hash:a][total:2][sign:x][qq:3][length:04:00]\n'
      '[ offset : +100 ]\n[00:02]Later\n[00:01]<00:01.00>Hello<00:01.50> world\n'
      '[00:01]你好\n[00:01]第三行\n[00:01] \n[offset:-250]\n[offset:bad]',
    );
    expect(doc.offsetMs, -250);
    expect(doc.lines.length, 2);
    expect(
      doc.lines.first,
      const LyricLine(
        timestampMs: 1000,
        text: 'Hello world',
        translation: '你好\n第三行',
      ),
    );
  });

  test('unsafe timestamps are skipped without dropping valid stamps', () {
    final doc = parseLrc(
      '[999999999999999999999:00][00:01]同行\n'
      '[100000:00]超范围\n[00:99]无效秒数\n[00:02]下一行',
    );
    expect(doc.lines.map((line) => (line.timestampMs, line.text)), [
      (1000, '同行'),
      (2000, '下一行'),
    ]);
    expect(parseLrc('[100000:00]超范围').lines, isEmpty);
  });
  test('plain text, empty and invalid timestamps degrade safely', () {
    final doc = parseLrc('[ti:标题]\n第一行\n\n第二行');
    expect(doc.isSynced, false);
    expect(doc.lines.map((l) => l.text), ['第一行', '第二行']);
    expect(doc.activeLineIndexAt(99999), -1);
    expect(parseLrc('').lines, isEmpty);
    expect(parseLrc('[00:99]invalid').isSynced, false);
    expect(parseLrc('[00:01] ').lines, isEmpty);
  });

  test('document sorting, immutability and binary search boundaries', () {
    final input = [
      const LyricLine(timestampMs: 3000, text: 'b'),
      const LyricLine(timestampMs: 1000, text: 'a'),
    ];
    final doc = LyricDocument(lines: input, isSynced: true);
    input.clear();
    expect(() => doc.lines.clear(), throwsUnsupportedError);
    expect([999, 1000, 2000, 3000, 9999].map(doc.activeLineIndexAt), [
      -1,
      0,
      0,
      1,
      1,
    ]);
    expect(
      LyricDocument(
        lines: doc.lines,
        isSynced: true,
        offsetMs: 500,
      ).activeLineIndexAt(500),
      0,
    );
    expect(
      LyricDocument(
        lines: doc.lines,
        isSynced: true,
        offsetMs: -500,
      ).activeLineIndexAt(1000),
      -1,
    );
    expect(LyricDocument(lines: [], isSynced: true).activeLineIndexAt(0), -1);
    final duplicate = LyricDocument(
      lines: [doc.lines.first, doc.lines.first],
      isSynced: true,
    );
    expect(duplicate.activeLineIndexAt(1000), 1);
  });

  test('line value semantics and nullable copyWith', () {
    const line = LyricLine(timestampMs: 10, text: 'a', translation: '甲');
    expect(line.copyWith(), line);
    expect(line.copyWith().hashCode, line.hashCode);
    expect(line.copyWith(translation: null).translation, isNull);
    expect(line.copyWith(text: 'b', timestampMs: 20), isNot(line));
  });

  test('UTF-8, BOM, actual GBK bytes and UTF-16 endian variants', () {
    const text = '[00:01]中文歌词😀';
    expect(decodeLyricBytes(utf8.encode(text)), text);
    expect(decodeLyricBytes([0xef, 0xbb, 0xbf, ...utf8.encode(text)]), text);
    for (final little in [true, false]) {
      final bytes = <int>[
        if (little) ...[0xff, 0xfe] else ...[0xfe, 0xff],
      ];
      for (final unit in text.codeUnits) {
        bytes.addAll(
          little ? [unit & 255, unit >> 8] : [unit >> 8, unit & 255],
        );
      }
      expect(decodeLyricBytes(bytes), text);
    }
    expect(
      decodeLyricBytes([0xd6, 0xd0, 0xce, 0xc4, 0xb8, 0xe8, 0xb4, 0xca]),
      '中文歌词',
    );
    expect(decodeLyricBytes([]), '');
    expect(decodeLyricBytes([0xff, 0xfe, 0x41]), '\ufffd');
    expect(() => decodeLyricBytes([0xff, 0x81]), returnsNormally);
  });
}
