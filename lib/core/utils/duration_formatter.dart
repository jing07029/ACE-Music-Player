String formatDuration(int milliseconds) {
  if (milliseconds <= 0) return '00:00';
  final seconds = milliseconds ~/ 1000;
  final minutes = seconds ~/ 60;
  final ss = (seconds % 60).toString().padLeft(2, '0');
  if (minutes < 60) return '${minutes.toString().padLeft(2, '0')}:$ss';
  return '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}:$ss';
}
