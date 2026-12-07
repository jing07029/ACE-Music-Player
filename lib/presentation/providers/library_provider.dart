import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/storage/library_repository_impl.dart';
import '../../domain/models/library_index.dart';
import '../../domain/models/library_scan_progress.dart';
import '../../domain/repositories/library_repository.dart';

final libraryRepositoryProvider = Provider<LibraryRepository>(
  (ref) => LibraryRepositoryImpl(),
);
final libraryProvider = NotifierProvider<LibraryNotifier, LibraryState>(
  LibraryNotifier.new,
);
const _unset = Object();

class LibraryState {
  LibraryState({
    LibraryIndex? index,
    this.isLoading = true,
    this.isScanning = false,
    this.scanProgress,
    this.selectedFolder,
    this.selectedTrackId,
    this.errorMessage,
  }) : index = index ?? LibraryIndex();
  final LibraryIndex index;
  final bool isLoading;
  final bool isScanning;
  final LibraryScanProgress? scanProgress;
  final String? selectedFolder;
  final String? selectedTrackId;
  final String? errorMessage;
  LibraryState copyWith({
    LibraryIndex? index,
    bool? isLoading,
    bool? isScanning,
    Object? scanProgress = _unset,
    Object? selectedFolder = _unset,
    Object? selectedTrackId = _unset,
    Object? errorMessage = _unset,
  }) => LibraryState(
    index: index ?? this.index,
    isLoading: isLoading ?? this.isLoading,
    isScanning: isScanning ?? this.isScanning,
    scanProgress: identical(scanProgress, _unset)
        ? this.scanProgress
        : scanProgress as LibraryScanProgress?,
    selectedFolder: identical(selectedFolder, _unset)
        ? this.selectedFolder
        : selectedFolder as String?,
    selectedTrackId: identical(selectedTrackId, _unset)
        ? this.selectedTrackId
        : selectedTrackId as String?,
    errorMessage: identical(errorMessage, _unset)
        ? this.errorMessage
        : errorMessage as String?,
  );
}

class LibraryNotifier extends Notifier<LibraryState> {
  @override
  LibraryState build() {
    final repository = ref.watch(libraryRepositoryProvider);
    unawaited(Future.microtask(() => _load(repository)));
    return LibraryState();
  }

  Future<void> _load(LibraryRepository repository) async {
    try {
      final index = await repository.loadIndex();
      if (ref.mounted) state = state.copyWith(index: index, isLoading: false);
    } catch (error) {
      if (ref.mounted) {
        state = state.copyWith(isLoading: false, errorMessage: '加载曲库失败：$error');
      }
    }
  }

  Future<void> _run(Future<LibraryIndex> Function() action) async {
    if (state.isLoading || state.isScanning) return;
    state = state.copyWith(
      isScanning: true,
      errorMessage: null,
      scanProgress: null,
    );
    try {
      final index = await action();
      if (!ref.mounted) return;
      state = state.copyWith(
        index: index,
        isScanning: false,
        scanProgress: null,
        selectedTrackId: index.tracks.any((t) => t.id == state.selectedTrackId)
            ? state.selectedTrackId
            : null,
        selectedFolder:
            index.tracks.any((t) => t.folderName == state.selectedFolder)
            ? state.selectedFolder
            : null,
      );
    } catch (error) {
      if (ref.mounted) {
        state = state.copyWith(
          isScanning: false,
          scanProgress: null,
          errorMessage: '更新曲库失败：$error',
        );
      }
    }
  }

  void _progress(LibraryScanProgress progress) {
    if (ref.mounted) state = state.copyWith(scanProgress: progress);
  }

  Future<void> addDirectory(String path) => _run(
    () => ref
        .read(libraryRepositoryProvider)
        .addDirectory(path, onProgress: _progress),
  );
  Future<void> rescanAll() => _run(
    () => ref
        .read(libraryRepositoryProvider)
        .scanDirectories(state.index.rootDirectories, onProgress: _progress),
  );
  Future<void> removeDirectory(String path) =>
      _run(() => ref.read(libraryRepositoryProvider).removeDirectory(path));
  Future<void> updateTrackCustomLyric(String trackId, String? lyricPath) async {
    final index = await ref
        .read(libraryRepositoryProvider)
        .updateTrackCustomLyric(trackId, lyricPath);
    if (ref.mounted) state = state.copyWith(index: index);
  }

  void selectFolder(String? folder) =>
      state = state.copyWith(selectedFolder: folder);
  void selectTrack(String trackId) =>
      state = state.copyWith(selectedTrackId: trackId);
  void reportError(Object error) =>
      state = state.copyWith(errorMessage: '选择文件夹失败：$error');
}
