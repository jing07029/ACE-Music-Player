import 'dart:io';

import 'package:file_selector/file_selector.dart' as selector;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../constants/supported_formats.dart';
import 'android_saf_storage.dart';
import 'platform_service.dart';

const _channel = MethodChannel('ace_music_player/android_storage');

final localFilePickerProvider = Provider<LocalFilePicker>(
  (ref) => const PlatformLocalFilePicker(),
);

final androidSafStorageProvider = Provider<AndroidSafStorage?>(
  (ref) =>
      PlatformService.isAndroid ? const _PlatformAndroidSafStorage() : null,
);

class _PlatformAndroidSafStorage implements AndroidSafStorage {
  const _PlatformAndroidSafStorage();

  Future<T?> _invoke<T>(String method, Map<String, Object> arguments) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<List<SafLyricEntry>> listLyrics(
    String directoryPath, {
    bool recursive = true,
  }) async {
    final entries = await _invoke<List<Object?>>('listSafLyrics', {
      'directoryPath': directoryPath,
      'recursive': recursive,
    });
    return [
      for (final entry in (entries ?? const []).cast<Map<Object?, Object?>>())
        SafLyricEntry(
          uri: entry['uri'] as String,
          name: entry['name'] as String,
          virtualPath: entry['virtualPath'] as String,
        ),
    ];
  }

  @override
  Future<Uint8List?> readBytes(String contentUri) =>
      _invoke<Uint8List>('readSafFileBytes', {'uri': contentUri});

  @override
  Future<bool> canReadDirectory(String directoryPath) async =>
      await _invoke<bool>('canReadSafDirectory', {
        'directoryPath': directoryPath,
      }) ??
      false;
}

class AndroidStoragePermissionStatus {
  const AndroidStoragePermissionStatus({
    required this.audioGranted,
    required this.allFilesGranted,
    required this.notificationGranted,
    required this.sdkInt,
  });

  final bool audioGranted, allFilesGranted, notificationGranted;
  final int sdkInt;
  bool get canReadAudio => audioGranted || allFilesGranted;
}

abstract interface class LocalFilePicker {
  bool get isAndroid;
  Future<String?> pickDirectoryPath({bool forLyrics = false});
  Future<String?> pickLyricFile();
  Future<String?> pickWallpaperImage();
  Future<AndroidStoragePermissionStatus> checkStoragePermissions();
  Future<AndroidStoragePermissionStatus> requestAudioPermissions();
  Future<void> requestAllFilesAccess();
  Future<void> openAppSettings();
  Future<List<String>> detectCommonMusicDirectories();
}

class PlatformLocalFilePicker implements LocalFilePicker {
  const PlatformLocalFilePicker();

  @override
  bool get isAndroid => PlatformService.isAndroid;

  @override
  Future<String?> pickDirectoryPath({bool forLyrics = false}) async {
    if (!isAndroid) return selector.getDirectoryPath();
    if (!forLyrics) {
      var permissions = await checkStoragePermissions();
      if (!permissions.canReadAudio) {
        permissions = await requestAudioPermissions();
      }
      if (!permissions.canReadAudio) return null;
    }
    return _channel.invokeMethod<String>('pickDirectoryPath', {
      'forLyrics': forLyrics,
    });
  }

  @override
  Future<String?> pickLyricFile() async {
    final picked = await selector.openFile(
      acceptedTypeGroups: [
        const selector.XTypeGroup(
          label: 'LRC 歌词',
          extensions: ['lrc'],
          mimeTypes: ['text/plain', 'application/octet-stream', '*/*'],
        ),
      ],
    );
    if (picked == null || !isAndroid) return picked?.path;
    if (p.extension(picked.path).toLowerCase() != '.lrc') {
      throw const FormatException('请选择 .lrc 歌词文件');
    }

    // Android's file selector copies the document to a cache. The binding must
    // survive cache eviction, so store it in application support before returning.
    final support = await getApplicationSupportDirectory();
    final imports = await Directory(p.join(support.path, 'imported_lyrics'))
        .create(recursive: true);
    final directory = await imports.createTemp('lyric_');
    try {
      final saved = await File(picked.path)
          .copy(p.join(directory.path, p.basename(picked.path)));
      return saved.path;
    } catch (_) {
      await directory.delete(recursive: true);
      rethrow;
    }
  }

  @override
  Future<String?> pickWallpaperImage() async => (await selector.openFile(
    acceptedTypeGroups: [
      selector.XTypeGroup(
        label: '壁纸图片',
        extensions: supportedWallpaperExtensions
            .map((extension) => extension.substring(1))
            .toList(),
        mimeTypes: const ['image/*'],
      ),
    ],
  ))?.path;

  Future<AndroidStoragePermissionStatus> _permissions(String method) async {
    if (!isAndroid) {
      return const AndroidStoragePermissionStatus(
        audioGranted: true,
        allFilesGranted: true,
        notificationGranted: true,
        sdkInt: 0,
      );
    }
    final status = (await _channel.invokeMapMethod<String, Object?>(method))!;
    return AndroidStoragePermissionStatus(
      audioGranted: status['audioGranted'] == true,
      allFilesGranted: status['allFilesGranted'] == true,
      notificationGranted: status['notificationGranted'] == true,
      sdkInt: status['sdkInt'] as int,
    );
  }

  @override
  Future<AndroidStoragePermissionStatus> checkStoragePermissions() =>
      _permissions('checkPermissions');

  @override
  Future<AndroidStoragePermissionStatus> requestAudioPermissions() =>
      _permissions('requestAudioPermissions');

  @override
  Future<void> requestAllFilesAccess() async {
    if (isAndroid) await _channel.invokeMethod<void>('requestAllFilesAccess');
  }

  @override
  Future<void> openAppSettings() async {
    if (isAndroid) await _channel.invokeMethod<void>('openAppSettings');
  }

  @override
  Future<List<String>> detectCommonMusicDirectories() async => isAndroid
      ? await _channel.invokeListMethod<String>(
              'detectCommonMusicDirectories',
            ) ??
            const []
      : const [];
}

/// Shared by the library and settings so either page can refresh grants.
final androidStoragePermissionsProvider =
    FutureProvider<AndroidStoragePermissionStatus>((ref) {
      final picker = ref.watch(localFilePickerProvider);
      if (picker.isAndroid) {
        final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
        ref.onDispose(lifecycle.dispose);
      }
      return picker.checkStoragePermissions();
    });
