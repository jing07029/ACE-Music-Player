import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:ace_music_player/services/wallpaper/wallpaper_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late DefaultWallpaperService service;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ace_wallpaper_');
    service = DefaultWallpaperService(storageDirectory: dir);
  });
  tearDown(() async {
    await dir.delete(recursive: true);
  });
  Future<File> image(String name) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawColor(const ui.Color(0xFFFF3355), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final bitmap = await picture.toImage(4, 4);
    final bytes = await bitmap.toByteData(format: ui.ImageByteFormat.png);
    final file = await File(p.join(dir.path, name))
        .writeAsBytes(bytes!.buffer.asUint8List());
    bitmap.dispose();
    picture.dispose();
    return file;
  }

  test('copies Chinese paths, reuses hash, keeps original and deletes only imports', () async {
    final source = await image('中文壁纸.PNG');
    final imported = await service.importWallpaper(source.path);
    expect(imported, startsWith(p.join(dir.path, 'wallpapers', 'wallpaper_')));
    expect(await File(imported).readAsBytes(), await source.readAsBytes());
    expect(await service.importWallpaper(source.path), imported);
    final color = await service.extractDominantColor(imported);
    expect(color, isNotNull);
    await service.deleteWallpaperFile(source.path);
    expect(await source.exists(), isTrue);
    await source.delete();
    expect(await File(imported).exists(), isTrue);
    await service.deleteWallpaperFile(imported);
    expect(await File(imported).exists(), isFalse);
  });
  test(
    'rejects missing/unsupported input, decoding gracefully falls back',
    () async {
      await expectLater(
        service.importWallpaper(p.join(dir.path, 'missing.png')),
        throwsA(isA<FileSystemException>()),
      );
      await expectLater(
        service.importWallpaper(p.join(dir.path, 'bad.txt')),
        throwsArgumentError,
      );
      final invalid = await File(p.join(dir.path, 'invalid.png'))
          .writeAsString('broken');
      await expectLater(
        service.importWallpaper(invalid.path),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('无法解码'),
          ),
        ),
      );
      expect(
        await Directory(p.join(dir.path, 'wallpapers')).list().toList(),
        isEmpty,
      );
      expect(await service.extractDominantColor(invalid.path), isNull);
      expect(
        await service.extractDominantColor(p.join(dir.path, 'missing.png')),
        isNull,
      );
      await service.deleteWallpaperFile(
        p.join(dir.path, 'wallpapers', '..', 'invalid.png'),
      );
      expect(await invalid.exists(), isTrue);
    },
  );
  test('rejects oversized files before reading for image validation', () async {
    final oversized = await File(p.join(dir.path, 'large.png'))
        .writeAsBytes(List.filled(17, 0));
    service = DefaultWallpaperService(
      storageDirectory: dir,
      maxImportBytes: 16,
      imageValidator: (_) async => fail('size must be checked before decoding'),
    );
    await expectLater(
      service.importWallpaper(oversized.path),
      throwsA(
        isA<ArgumentError>().having(
          (error) => error.message,
          'message',
          contains('图片文件过大'),
        ),
      ),
    );
    expect(await Directory(p.join(dir.path, 'wallpapers')).exists(), isFalse);
  });
}
