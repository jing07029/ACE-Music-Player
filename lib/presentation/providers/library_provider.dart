import 'dart:async';

import '../../domain/models/library_sort.dart';
import 'playback_provider.dart';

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
    this.searchQuery = '',
    this.sortConfig = const LibrarySortConfig(),
    this.selectionMode = false,
    Set<String> selectedTrackIds = const {},
  }) : selectedTrackIds = Set.unmodifiable(selectedTrackIds),
       index = index ?? LibraryIndex();
  final String searchQuery;
  final LibrarySortConfig sortConfig;
  final bool selectionMode;
  final Set<String> selectedTrackIds;
  final LibraryIndex index;
  final bool isLoading;
  final bool isScanning;
  final LibraryScanProgress? scanProgress;
  final String? selectedFolder;
  final String? selectedTrackId;
  final String? errorMessage;
  LibraryState copyWith({
    LibraryIndex? index,
    String? searchQuery,
    LibrarySortConfig? sortConfig,
    bool? selectionMode,
    Set<String>? selectedTrackIds,
    bool? isLoading,
    bool? isScanning,
    Object? scanProgress = _unset,
    Object? selectedFolder = _unset,
    Object? selectedTrackId = _unset,
    Object? errorMessage = _unset,
  }) => LibraryState(
    index: index ?? this.index,
    searchQuery: searchQuery ?? this.searchQuery,
    sortConfig: sortConfig ?? this.sortConfig,
    selectionMode: selectionMode ?? this.selectionMode,
    selectedTrackIds: selectedTrackIds ?? this.selectedTrackIds,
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
  // Playback registers a guard instead of a reverse provider dependency:
  // playback already listens to the library for queue reconciliation.
  Future<void> Function(Set<String>)? beforeFileDeletion;
  int _sortRevision = 0;
  Future<void> _sortSave = Future.value();
  @override
  LibraryState build() {
    final repository = ref.watch(libraryRepositoryProvider);
    unawaited(Future.microtask(() => _load(repository)));
    return LibraryState();
  }

  Future<void> _load(LibraryRepository repository) async {
    try {
      final revision = _sortRevision;
      final settings = ref.read(settingsRepositoryProvider);
      final index = await repository.loadIndex();
      final sort = await settings.loadLibrarySortConfig();
      if (ref.mounted) {
        state = state.copyWith(
          index: index,
          isLoading: false,
          sortConfig: revision == _sortRevision ? sort : state.sortConfig,
        );
      }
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
        selectedTrackIds: state.selectedTrackIds.intersection(
          index.tracks.map((t) => t.id).toSet(),
        ),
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
  Future<void> addDirectories(List<String> paths) => _run(
    () => ref
        .read(libraryRepositoryProvider)
        .scanDirectories(
          {...state.index.rootDirectories, ...paths}.toList(),
          onProgress: _progress,
        ),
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

  void setSearchQuery(String query) =>
      state = state.copyWith(searchQuery: query);
  Future<void> _setSort(LibrarySortConfig config) {
    ++_sortRevision;
    state = state.copyWith(sortConfig: config);
    final settings = ref.read(settingsRepositoryProvider);
    _sortSave = _sortSave
        .then((_) => settings.saveLibrarySortConfig(config))
        .catchError((Object error) {
          if (ref.mounted) {
            state = state.copyWith(errorMessage: '排序保存失败：$error');
          }
        });
    return _sortSave;
  }

  Future<void> setSortField(LibrarySortField field) =>
      _setSort(state.sortConfig.copyWith(field: field));
  Future<void> toggleSortDirection() => _setSort(
    state.sortConfig.copyWith(ascending: !state.sortConfig.ascending),
  );
  void toggleSelectionMode([bool? enabled]) => state = state.copyWith(
    selectionMode: enabled ?? !state.selectionMode,
    selectedTrackIds: {},
  );
  void toggleTrackSelection(String trackId) {
    if (!state.selectionMode ||
        state.isScanning ||
        !state.index.tracks.any((t) => t.id == trackId)) {
      return;
    }
    final ids = state.selectedTrackIds.toSet();
    if (!ids.add(trackId)) ids.remove(trackId);
    state = state.copyWith(selectedTrackIds: ids);
  }

  void selectAllTracks(Iterable<String> trackIds) => state = state.copyWith(
    selectedTrackIds: trackIds.toSet().intersection(
      state.index.tracks.map((t) => t.id).toSet(),
    ),
  );
  void clearSelection() => state = state.copyWith(selectedTrackIds: {});
  Future<void> removeSelectedTracks({bool deleteFiles = false}) async {
    if (state.selectedTrackIds.isEmpty) return;
    final ids = state.selectedTrackIds.toSet();
    await _run(() async {
      if (deleteFiles) {
        await beforeFileDeletion?.call(ids);
      }
      return ref
          .read(libraryRepositoryProvider)
          .removeTracks(ids, deleteFiles: deleteFiles);
    });
  }

  void selectFolder(String? folder) =>
      state = state.copyWith(selectedFolder: folder);
  void selectTrack(String trackId) =>
      state = state.copyWith(selectedTrackId: trackId);
  void reportError(Object error) =>
      state = state.copyWith(errorMessage: '选择文件夹失败：$error');
}
