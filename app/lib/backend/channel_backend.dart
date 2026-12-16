import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import 'backend.dart';
import 'models.dart';

/// The core embedded in the Android app (core/, gomobile), reached through
/// the AdropService in Kotlin.
class ChannelBackend implements Backend, CancellableFiles {
  static const _calls = MethodChannel('adrop/core');
  static const _events = EventChannel('adrop/events');

  Future<T> _call<T>(String method, [Object? args]) async {
    try {
      return await _calls.invokeMethod<T>(method, args) as T;
    } on PlatformException catch (e) {
      throw BackendException(e.message ?? e.code, code: e.code);
    }
  }

  Future<dynamic> _json(String method, [Object? args]) async =>
      jsonDecode(await _call<String>(method, args));

  /// One platform listen shared by every caller, as the channel is. Each
  /// receiveBroadcastStream() call takes the channel's message handler over,
  /// and cancelling it leaves the channel with none, so a second listener
  /// (a send's progress, the pairing page) would silence the home page.
  static final Stream<AdropEvent> _shared = _events
      .receiveBroadcastStream()
      .map(
        (raw) => AdropEvent.fromJson(
          jsonDecode(raw as String) as Map<String, dynamic>,
        ),
      );

  @override
  Stream<AdropEvent> events() => _shared;

  @override
  Future<Status> status() async => Status.fromJson(await _json('status'));

  /// The installed APK's versionName (PackageInfo).
  @override
  Future<String> version() async => await _call<String?>('version') ?? '';

  @override
  Future<List<Device>> devices() async =>
      listOf(await _json('devices'), Device.fromJson);

  @override
  Future<List<NearbyDevice>> nearby() async =>
      listOf(await _json('nearby'), NearbyDevice.fromJson);

  @override
  Future<void> rename(String target, String name) =>
      _call('rename', {'target': target, 'name': name});

  @override
  Future<void> revoke(String target) => _call('revoke', target);

  @override
  PairSession showPairing() => _ChannelPairSession(this);

  @override
  Future<String> pairUri(String uri) async =>
      systemL10n().pairedWithLine(await _call<String>('pair', uri.trim()));

  @override
  Future<String> pairWith(String target) async =>
      systemL10n().pairedWithLine(await _call<String>('pairWith', target));

  @override
  Future<List<PairInfo>> pendingPairs() async =>
      listOf(await _json('pendingPairs'), PairInfo.fromJson);

  @override
  Future<void> confirmPair(String id, bool ok) =>
      _call('confirmPair', {'id': id, 'ok': ok});

  @override
  Future<String> sendFiles(
    String target,
    List<String> paths,
    void Function(String) progress,
  ) => sendCancellableFiles('', target, paths, progress);

  @override
  Future<void> cancelFileSend(String id) => unqueue(id);

  @override
  Future<String> sendCancellableFiles(
    String id,
    String target,
    List<String> paths,
    void Function(String) progress,
  ) async {
    final sub = events()
        .where((e) => e.kind == 'send-progress' && e.transferId == id)
        .listen((e) => progress(e.file));
    try {
      return await _call<String>('sendFiles', {
        'id': id,
        'target': target,
        'paths': jsonEncode(paths),
      });
    } finally {
      await sub.cancel();
    }
  }

  @override
  Future<String> sendText(
    String target,
    String? text, [
    void Function(String)? progress,
  ]) async {
    final sub = events()
        .where((e) => e.kind == 'send-progress' && e.transferId.isEmpty)
        .listen((e) => progress?.call(e.file));
    try {
      return await _call<String>('sendText', {
        'target': target,
        'text': text ?? '',
      });
    } finally {
      await sub.cancel();
    }
  }

  @override
  Future<List<QueueItem>> queue() async =>
      listOf(await _json('queue'), QueueItem.fromJson);

  @override
  Future<void> unqueue(String id) => _call('unqueue', id);

  @override
  Future<String> ping(String target) async =>
      systemL10n().pongIn(await _call<String>('ping', target));

  @override
  Future<UpdateInfo> updateCheck() async =>
      UpdateInfo.fromJson(await _json('updateCheck'));

  /// The core downloads the APK, Kotlin hands it to PackageInstaller and
  /// answers when the system has: "install-permission" when the app may not
  /// install apps yet (Android's setting for it is opened), "update-cancelled"
  /// when the user declined.
  @override
  Future<void> updateInstall() => _call('updateInstall');

  @override
  bool get canSendOwnClipboard => false;

  /// Settings kept by the app (Kotlin SharedPreferences).
  Future<bool> setting(String key) async =>
      await _call<bool>('getSetting', key);
  Future<void> setSetting(String key, bool value) =>
      _call('setSetting', {'key': key, 'value': value});

  /// Files shared into the app ("Поделиться"), copied to its cache.
  Future<List<String>> takeShared() async =>
      List<String>.from(await _call<List<Object?>>('takeShared'));

  /// Lets the user pick a folder and copies it into the app's cache, where
  /// the core can send it; null when cancelled.
  Future<String?> pickFolder() => _call<String?>('pickFolder');

  /// Opens a received file with the system viewer.
  Future<void> open(String path) => _call('open', path);

  /// Android's share sheet with [text] (Share in Kotlin).
  Future<void> shareLink(String text) => _call('shareLink', text);

  /// Android's share sheet with the installed APK, copied to the app's
  /// cache first; the codes of a failure are Share.kt's ("share-copy",
  /// "share-none").
  Future<void> shareApk() => _call('shareApk');
}

/// The QR window the core opens for 'showPairing' lasts while the page shows
/// the code: close() ends it with 'hidePairing', as `adrop pair show` ends it
/// with its connection. Kotlin runs calls on a thread pool, so 'hidePairing'
/// goes only after 'showPairing' has answered, or it could run first.
class _ChannelPairSession implements PairSession {
  _ChannelPairSession(this._b) {
    () async {
      try {
        final uri = await _b._call<String>('showPairing');
        _opened = true;
        // The page may have been left while the core answered.
        if (_lines.isClosed) {
          _hide();
          return;
        }
        _lines.add(uri);
        _sub = _b.events().where((e) => e.kind == 'paired').listen((e) {
          if (!_lines.isClosed) _lines.add(systemL10n().pairedWithLine(e.peer));
        });
      } catch (e) {
        if (!_lines.isClosed) _lines.addError(e);
      }
    }();
  }

  final ChannelBackend _b;
  final _lines = StreamController<String>();
  StreamSubscription<AdropEvent>? _sub;
  bool _opened = false;

  void _hide() => _b._call<void>('hidePairing').catchError((_) {});

  @override
  Stream<String> get lines => _lines.stream;

  @override
  void close() {
    _sub?.cancel();
    if (_lines.isClosed) return;
    _lines.close();
    if (_opened) _hide();
  }
}
