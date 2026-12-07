import 'package:path/path.dart' as p;

final _sdVolume = RegExp(r'^[0-9a-fA-F]{4}-[0-9a-fA-F]{4}$');

String? resolveAndroidDocumentTreePath(String treeUri) {
  try {
    final uri = Uri.parse(treeUri);
    final segments = uri.pathSegments;
    if (uri.scheme != 'content' ||
        uri.authority != 'com.android.externalstorage.documents' ||
        segments.length != 2 ||
        segments.first != 'tree') {
      return null;
    }

    final document = segments.last;
    final colon = document.indexOf(':');
    if (colon < 0) return null;
    final volume = document.substring(0, colon);
    final path = document.substring(colon + 1);
    final components = path.isEmpty ? <String>[] : path.split('/');
    if (components.any(
      (part) =>
          part.isEmpty ||
          part == '.' ||
          part == '..' ||
          part.contains(r'\') ||
          part.contains('\x00'),
    )) {
      return null;
    }

    final String root;
    if (volume == 'primary') {
      root = '/storage/emulated/0';
    } else if (_sdVolume.hasMatch(volume)) {
      root = p.posix.join('/storage', volume);
    } else {
      return null;
    }
    return p.posix.joinAll([root, ...components]);
  } on FormatException {
    return null;
  }
}
