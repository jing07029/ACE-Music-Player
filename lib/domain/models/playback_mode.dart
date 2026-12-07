enum PlaybackMode {
  sequence('sequence', '顺序播放'),
  repeatAll('repeatAll', '列表循环'),
  repeatOne('repeatOne', '单曲循环'),
  shuffle('shuffle', '随机播放');

  const PlaybackMode(this.storageKey, this.displayName);
  final String storageKey;
  final String displayName;
  PlaybackMode get nextMode => values[(index + 1) % values.length];
  static PlaybackMode fromStorageKey(String? key) =>
      values.where((mode) => mode.storageKey == key).firstOrNull ?? repeatAll;
}
