class LibraryScanProgress {
  const LibraryScanProgress({
    required this.totalFiles,
    required this.processedFiles,
    required this.currentFileName,
    required this.addedCount,
    required this.reusedCount,
    required this.removedCount,
  });
  final int totalFiles;
  final int processedFiles;
  final String currentFileName;
  final int addedCount;
  final int reusedCount;
  final int removedCount;
}
