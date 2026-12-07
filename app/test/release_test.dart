import 'dart:io';

import 'package:adrop_app/release.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Share page's links are Dart constants; the Go side and the release
/// script have their own. These hold them together. flutter test runs in
/// app/, so the repository root is one folder up.
void main() {
  test('the release page is update.PageURL', () {
    final go = File('../internal/update/update.go').readAsStringSync();
    final m = RegExp(r'PageURL\s*=\s*"([^"]+)"').firstMatch(go);
    expect(m, isNotNull, reason: 'PageURL not found in internal/update');
    expect(releasePage, m!.group(1));
  });

  test('the APK link names the asset publish.sh uploads', () {
    final sh = File('../scripts/publish.sh').readAsStringSync();
    final m = RegExp(r'^assets=\(([^)]*)\)', multiLine: true).firstMatch(sh);
    expect(m, isNotNull, reason: 'assets=(…) not found in publish.sh');
    expect(m!.group(1)!.split(RegExp(r'\s+')), contains(apkAsset));
    // GitHub serves an asset of the latest release at
    // <page>/download/<asset>, as update.ManifestURL does latest.json.
    expect(apkLink, '$releasePage/download/$apkAsset');
    final go = File('../internal/update/update.go').readAsStringSync();
    expect(go, contains('"$releasePage/download/latest.json"'));
  });
}
