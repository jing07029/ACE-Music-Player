import 'dart:io';
import 'dart:math';

final _random = Random.secure();
int _tempSequence = 0;

Future<void> writeFileAtomically(
  File file,
  Future<void> Function(File temporary) write,
) async {
  final temporary = File(
    '${file.path}.$pid.${_random.nextInt(1 << 32)}.${_tempSequence++}.tmp',
  );
  try {
    await write(temporary);
    for (var attempt = 0; ; attempt++) {
      try {
        await temporary.rename(file.path);
        return;
      } on FileSystemException catch (error) {
        // Windows can briefly deny replacement while another handle is open.
        if (!Platform.isWindows ||
            attempt == 5 ||
            !const {5, 32, 33}.contains(error.osError?.errorCode)) {
          rethrow;
        }
        await Future<void>.delayed(Duration(milliseconds: 5 << attempt));
      }
    }
  } finally {
    if (await temporary.exists()) await temporary.delete();
  }
}
