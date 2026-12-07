import 'package:adrop_app/ui/paths.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('fileName', () {
    test('Windows paths split at backslashes', () {
      expect(fileName(r'C:\Users\me\Pictures\a.png', windows: true), 'a.png');
      expect(fileName(r'C:\Users\me/b.txt', windows: true), 'b.txt');
      expect(fileName(r'C:\Users\me\folder\', windows: true), 'folder');
    });

    test('elsewhere a backslash is part of the name', () {
      expect(fileName('/home/me/a.png', windows: false), 'a.png');
      expect(fileName(r'/home/me/a\b.txt', windows: false), r'a\b.txt');
      expect(fileName('/home/me/dir/', windows: false), 'dir');
    });
  });

  group('daemonExe', () {
    test('the installer puts the daemon one level above the window', () {
      final have = {r'C:\Apps\adrop\adrop-daemon.exe'};
      expect(
        daemonExe(r'C:\Apps\adrop\window\adrop-gui.exe', have.contains),
        r'C:\Apps\adrop\adrop-daemon.exe',
      );
    });

    test('next to the window wins', () {
      final have = {r'C:\b\adrop-daemon.exe', r'C:\b\window\adrop-daemon.exe'};
      expect(
        daemonExe(r'C:\b\window\adrop-gui.exe', have.contains),
        r'C:\b\window\adrop-daemon.exe',
      );
    });

    test('found nowhere: left to PATH', () {
      expect(
        daemonExe(r'C:\b\window\adrop-gui.exe', (_) => false),
        'adrop-daemon.exe',
      );
    });
  });

  test('inDir: only a file directly inside the folder (Windows)', () {
    const dir = r'C:\Users\u\AppData\Local\adrop\update';
    bool w(String p) => inDir(p, dir, windows: true);
    expect(w('$dir\\adrop-windows-setup.exe'), isTrue);
    expect(w(r'c:\users\U\appdata\local\adrop\update\a.exe'), isTrue);
    expect(w('$dir\\sub\\a.exe'), isFalse);
    expect(w('$dir\\..\\a.exe'), isFalse);
    expect(w(r'C:\Windows\a.exe'), isFalse);
    expect(w('a.exe'), isFalse);
    expect(w(''), isFalse);
  });

  test('inDir: only a file directly inside the folder (Linux)', () {
    const dir = '/home/u/.cache/adrop/update';
    const pkg = 'adrop-arch-x86_64.pkg.tar.zst';
    bool l(String p, [String d = dir]) => inDir(p, d, windows: false);
    expect(l('$dir/$pkg'), isTrue);
    expect(l('$dir/$pkg', '$dir/'), isTrue);
    // Case matters on Linux, and a backslash is part of a name.
    expect(l('/home/U/.cache/adrop/update/$pkg'), isFalse);
    expect(l('$dir\\$pkg'), isFalse);
    expect(l('$dir/sub/$pkg'), isFalse);
    expect(l('$dir/../$pkg'), isFalse);
    expect(l('$dir/'), isFalse);
    expect(l('/tmp/$pkg'), isFalse);
    expect(l(pkg), isFalse);
    expect(
      l('home/u/.cache/adrop/update/$pkg', 'home/u/.cache/adrop/update'),
      isFalse,
    );
    expect(l(''), isFalse);
  });
}
