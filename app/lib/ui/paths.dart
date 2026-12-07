import 'dart:io';

/// The last part of [path]. On Windows paths use backslashes (file_selector,
/// desktop_drop and pasted paths all give them), elsewhere a backslash is an
/// ordinary character of a name.
String fileName(String path, {bool? windows}) {
  final parts = path
      .split((windows ?? Platform.isWindows) ? RegExp(r'[\\/]') : RegExp('/'))
      .where((s) => s.isNotEmpty);
  return parts.isEmpty ? path : parts.last;
}

/// adrop-daemon.exe for the window at [guiExe]: next to it, or one folder up
/// where the installer puts it (window\ holds the window's bundle); else the
/// bare name, left to PATH.
String daemonExe(String guiExe, bool Function(String) exists) {
  var dir = guiExe.substring(0, guiExe.lastIndexOf(RegExp(r'[\\/]')) + 1);
  for (var i = 0; i < 2 && dir.isNotEmpty; i++) {
    final p = '${dir}adrop-daemon.exe';
    if (exists(p)) return p;
    final up = dir.substring(0, dir.length - 1).lastIndexOf(RegExp(r'[\\/]'));
    dir = up < 0 ? '' : dir.substring(0, up + 1);
  }
  return 'adrop-daemon.exe';
}

/// Whether [path] is a file directly inside [dir] (Windows paths, compared
/// without regard to case; `..` is never accepted).
bool inDir(String path, String dir) {
  if (path.isEmpty || dir.isEmpty || path.contains('..')) return false;
  final cut = path.lastIndexOf(RegExp(r'[\\/]'));
  if (cut <= 0) return false;
  String norm(String s) =>
      s.replaceAll('/', r'\').replaceAll(RegExp(r'\\+$'), '').toLowerCase();
  return norm(path.substring(0, cut)) == norm(dir);
}
