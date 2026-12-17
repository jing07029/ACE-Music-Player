import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/constants/supported_formats.dart';
import '../../data/storage/atomic_file_writer.dart';

abstract interface class WallpaperService {
  Future<String> importWallpaper(String sourceFilePath);
  Future<int?> extractDominantColor(String imagePath);
  Future<void> deleteWallpaperFile(String filePath);
}

class DefaultWallpaperService implements WallpaperService {
  DefaultWallpaperService({
    this._storageDirectory,
    this.maxImportBytes = 30 * 1024 * 1024,
    Future<void> Function(File)? imageValidator,
  }) : _imageValidator = imageValidator ?? _validateImage;

  final Directory? _storageDirectory;
  final int maxImportBytes;
  final Future<void> Function(File) _imageValidator;
  Future<Directory> _directory() async => Directory(
    p.join(
      (_storageDirectory ?? await getApplicationSupportDirectory()).path,
      'wallpapers',
    ),
  );
  @override
  Future<String> importWallpaper(String sourceFilePath) async {
    final source = File(sourceFilePath);
    final ext = p.extension(sourceFilePath).toLowerCase();
    if (!supportedWallpaperExtensions.contains(ext)) {
      throw ArgumentError('不支持的图片格式');
    }
    if (!await source.exists()) {
      throw FileSystemException('图片不存在', sourceFilePath);
    }
    void checkSize(int bytes) {
      if (bytes > maxImportBytes) {
        final limit = maxImportBytes == 30 * 1024 * 1024
            ? '30 MB'
            : '$maxImportBytes 字节';
        throw ArgumentError('图片文件过大（超过 $limit），请选择较小的图片');
      }
    }

    checkSize(await source.length());
    final dir = await _directory();
    await dir.create(recursive: true);
    final staging = await dir.createTemp('.import_');
    try {
      final staged = File(p.join(staging.path, 'image$ext'));
      final sink = staged.openWrite();
      var size = 0;
      try {
        await sink.addStream(
          source.openRead().map((chunk) {
            size += chunk.length;
            checkSize(size);
            return chunk;
          }),
        );
        await sink.flush();
      } finally {
        await sink.close();
      }
      final digest = await sha256.bind(staged.openRead()).first;
      try {
        await _imageValidator(staged);
      } catch (_) {
        throw const FormatException('图片文件已损坏或无法解码');
      }
      final target = File(
        p.join(dir.path, 'wallpaper_${digest.toString().substring(0, 24)}$ext'),
      );
      if (!await target.exists() ||
          await target.length() != size ||
          await sha256.bind(target.openRead()).first != digest) {
        await writeFileAtomically(target, (temporary) async {
          await staged.rename(temporary.path);
        });
      }
      return target.path;
    } finally {
      await staging.delete(recursive: true);
    }
  }

  static Future<void> _validateImage(File file) async {
    final codec = await ui.instantiateImageCodec(
      await file.readAsBytes(),
      targetWidth: 32,
      targetHeight: 32,
    );
    try {
      (await codec.getNextFrame()).image.dispose();
    } finally {
      codec.dispose();
    }
  }

  @override
  Future<int?> extractDominantColor(String imagePath) async {
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(
        await File(imagePath).readAsBytes(),
        targetWidth: 32,
        targetHeight: 32,
      );
      image = (await codec.getNextFrame()).image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      final buckets = <int, List<HSLColor>>{};
      for (var i = 0; i < data.lengthInBytes; i += 4) {
        if (data.getUint8(i + 3) < 128) continue;
        final hsl = HSLColor.fromColor(
          Color.fromARGB(
            255,
            data.getUint8(i),
            data.getUint8(i + 1),
            data.getUint8(i + 2),
          ),
        );
        if (hsl.lightness < 0.08 ||
            hsl.lightness > 0.92 ||
            hsl.saturation < 0.15) {
          continue;
        }
        (buckets[(hsl.hue / 20).floor()] ??= []).add(hsl);
      }
      if (buckets.isEmpty) return null;
      final dominant = buckets.values.reduce(
        (a, b) => a.length >= b.length ? a : b,
      );
      final color = dominant[dominant.length ~/ 2];
      return color
          .withSaturation(color.saturation.clamp(0.40, 0.72))
          .withLightness(color.lightness.clamp(0.65, 0.78))
          .toColor()
          .toARGB32();
    } catch (_) {
      return null;
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }

  @override
  Future<void> deleteWallpaperFile(String filePath) async {
    final dir = await _directory();
    if (!await dir.exists()) return;
    final root = await dir.resolveSymbolicLinks();
    final storage = await dir.parent.resolveSymbolicLinks();
    if (!p.isWithin(storage, root)) return;
    final file = File(filePath);
    if (await FileSystemEntity.type(filePath, followLinks: false) !=
        FileSystemEntityType.file) {
      return;
    }
    final resolved = await file.resolveSymbolicLinks();
    if (p.isWithin(root, resolved) &&
        p.basename(resolved).startsWith('wallpaper_')) {
      await file.delete();
    }
  }
}
