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

  test('inDir: only a file directly inside the folder', () {
    const dir = r'C:\Users\u\AppData\Local\adrop\update';
    expect(inDir('$dir\\adrop-windows-setup.exe', dir), isTrue);
    expect(inDir(r'c:\users\U\appdata\local\adrop\update\a.exe', dir), isTrue);
    expect(inDir('$dir\\sub\\a.exe', dir), isFalse);
    expect(inDir('$dir\\..\\a.exe', dir), isFalse);
    expect(inDir(r'C:\Windows\a.exe', dir), isFalse);
    expect(inDir('a.exe', dir), isFalse);
    expect(inDir('', dir), isFalse);
  });
}
