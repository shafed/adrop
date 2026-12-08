import 'dart:convert';
import 'dart:io';

import 'package:adrop_app/backend/channel_backend.dart';
import 'package:adrop_app/ui/home.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _core = MethodChannel('adrop/core');
const _events = EventChannel('adrop/events');

void main() {
  testWidgets('a file shared into the open app is staged at once', (t) async {
    final m = t.binding.defaultBinaryMessenger;
    MockStreamHandlerEventSink? sink;
    m.setMockStreamHandler(
      _events,
      MockStreamHandler.inline(
        onListen: (_, s) {
          sink = s;
        },
      ),
    );
    var pending = <String>[];
    final shared = File('${Directory.systemTemp.path}/adrop-shared-photo.jpg');
    m.setMockMethodCallHandler(_core, (call) async {
      switch (call.method) {
        case 'takeShared':
          final out = pending;
          pending = [];
          return out;
        case 'devices':
          return jsonEncode([
            {'name': 'pc', 'fingerprint': 'f' * 64, 'addr': ''},
          ]);
        case 'status':
          return '{}';
        case 'nearby' || 'queue' || 'pendingPairs':
          return '[]';
        case 'getSetting':
          return false;
      }
      return null;
    });
    addTearDown(() {
      m.setMockStreamHandler(_events, null);
      m.setMockMethodCallHandler(_core, null);
    });
    t.view.physicalSize = const Size(1200, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    await t.pumpWidget(MaterialApp(home: HomePage(backend: ChannelBackend())));
    await t.pump();
    expect(find.text('adrop-shared-photo.jpg'), findsNothing);

    // MainActivity.onNewIntent copied the file and says so; the app stays
    // resumed, so no lifecycle change tells the page to look.
    pending = [shared.path];
    sink!.success(jsonEncode({'kind': 'shared'}));
    await t.pump();
    await t.pump();
    expect(find.text('adrop-shared-photo.jpg'), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });
}
