import 'dart:io';

import 'channel_backend.dart';
import 'ipc_backend.dart';
import 'models.dart';

/// What the UI needs from adrop. On Linux the window is a client of the
/// resident daemon (IpcBackend); on Android the core runs inside the app's
/// foreground service (ChannelBackend).
abstract class Backend {
  factory Backend() => Platform.isAndroid ? ChannelBackend() : IpcBackend();

  /// Daemon events: receives (with the landed file), pairing requests, the
  /// queue. Reconnects by itself; errors mean the daemon is down.
  Stream<AdropEvent> events();

  Future<Status> status();

  /// This build's version, without a leading v: the daemon's on the PC (it
  /// and the window are one release), the installed APK's on the phone.
  Future<String> version();
  Future<List<Device>> devices();
  Future<List<NearbyDevice>> nearby();
  Future<void> rename(String target, String name);
  Future<void> revoke(String target);

  /// Shows this device's pairing QR for as long as the returned session is
  /// open; the stream yields the URI, then "paired with …" when someone pairs.
  PairSession showPairing();
  Future<String> pairUri(String uri);
  Future<String> pairWith(String target);
  Future<List<PairInfo>> pendingPairs();
  Future<void> confirmPair(String id, bool ok);

  /// Sends files and folders as one session; [progress] gets the daemon's
  /// progress lines. Returns a non-empty reason when the send was queued.
  Future<String> sendFiles(
    String target,
    List<String> paths,
    void Function(String) progress,
  );

  /// Sends text, or this device's clipboard when [text] is null (PC only);
  /// [progress] gets the route the send is trying ("trying a direct
  /// channel", "sending through reticulum hubs").
  Future<String> sendText(
    String target,
    String? text, [
    void Function(String)? progress,
  ]);

  Future<List<QueueItem>> queue();
  Future<void> unqueue(String id);
  Future<String> ping(String target);

  /// Compares this build with the latest release. Goes to the network only
  /// when called: the user asked.
  Future<UpdateInfo> updateCheck();

  /// Downloads the newer release's installer, verified against the
  /// release's SHA-256, and starts it: on Windows the installer replaces the
  /// app and this window exits; on Linux (the Arch package) pkexec runs
  /// pacman, the daemon restarts and the new window replaces this one; on
  /// Android the system installs the APK and
  /// this returns once it has (throws when it was refused or cancelled).
  /// Only for an [UpdateInfo.installable] update.
  Future<void> updateInstall();

  /// Whether the device can read its own clipboard to send it (the PC can).
  bool get canSendOwnClipboard;
}

/// The sending backends can cancel a particular file transfer without
/// interrupting other requests or waiting for the queue's next retry.
abstract interface class CancellableFiles {
  Future<String> sendCancellableFiles(
    String id,
    String target,
    List<String> paths,
    void Function(String) progress,
  );

  Future<void> cancelFileSend(String id);
}

abstract class PairSession {
  Stream<String> get lines;
  void close();
}

class BackendException implements Exception {
  BackendException(this.message, {this.code = ''});
  final String message;

  /// Why, for the failures the UI tells apart (e.g. "install-permission").
  final String code;
  @override
  String toString() => message;
}
