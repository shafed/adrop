// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get cancelFileSend => 'Cancel sending';

  @override
  String get fileSendCancelled => 'Sending cancelled';

  @override
  String get cancel => 'Cancel';

  @override
  String get close => 'Close';

  @override
  String get details => 'Details';

  @override
  String get back => 'Back';

  @override
  String get pair => 'Pair';

  @override
  String get pairADevice => 'Pair a device';

  @override
  String get devices => 'Devices';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'System';

  @override
  String get settings => 'Settings';

  @override
  String get shareAdrop => 'Share adrop';

  @override
  String get share => 'Share';

  @override
  String get waitingToSend => 'Waiting to send';

  @override
  String get queue => 'Queue';

  @override
  String get fingerprint => 'Fingerprint';

  @override
  String get updateCancelled => 'The install was cancelled.';

  @override
  String receivingFiles(int count, String peer) {
    return 'Receiving $count file(s) from $peer';
  }

  @override
  String receivingFailed(String peer, String error) {
    return 'Receiving from $peer failed: $error';
  }

  @override
  String pairedWithToast(String name) {
    return 'Paired with $name';
  }

  @override
  String get pairingDeclined => 'Pairing declined';

  @override
  String sentItems(int count, String target) {
    return 'Sent $count item(s) to $target';
  }

  @override
  String queuedLine(String what) {
    return 'Queued: $what';
  }

  @override
  String sendingItemsFailed(int count, String error) {
    return 'Sending $count item(s) failed: $error';
  }

  @override
  String get noPathOnClipboard => 'No file path on the clipboard';

  @override
  String get sendFilesAndText => 'Send files and text';

  @override
  String sendItems(int count) {
    return 'Send $count item(s)';
  }

  @override
  String get sendText => 'Send text';

  @override
  String get sendClipboard => 'Send clipboard';

  @override
  String get addFilesOrText => 'Add files or text to send';

  @override
  String get noDeviceSelected => 'No device selected';

  @override
  String get typeTextFirst => 'Type the text to send first';

  @override
  String pairingWithCompare(String name) {
    return 'Pairing with $name: compare the codes on both screens';
  }

  @override
  String cannotStartDaemon(String program, String error) {
    return 'Could not start the daemon: $program: $error';
  }

  @override
  String get thisPc => 'this PC';

  @override
  String get noPairedDevicesYet => 'No paired devices yet';

  @override
  String get pairOneBelow => 'Pair one below or with the QR button above.';

  @override
  String get sendTo => 'Send to';

  @override
  String get nearby => 'Nearby';

  @override
  String get nothingNearby => 'Nothing nearby';

  @override
  String get nearbyShowUpHere => 'Devices on this network show up here.';

  @override
  String get attach => 'Attach';

  @override
  String get files => 'Files';

  @override
  String get gallery => 'Gallery';

  @override
  String get camera => 'Camera';

  @override
  String get folder => 'Folder';

  @override
  String get selectDeviceToAttach => 'Select a device first to attach files.';

  @override
  String get clipboard => 'Clipboard';

  @override
  String get openFullScreen => 'Open full screen';

  @override
  String get textOrEmptyForClipboard => 'Text, or empty for clipboard';

  @override
  String get textToSend => 'Text to send';

  @override
  String get clear => 'Clear';

  @override
  String get clearReceivedTitle => 'Clear the received list?';

  @override
  String get clearReceivedBody => 'Received files stay where they were saved.';

  @override
  String get received => 'Received';

  @override
  String get receivedClipboard => 'clipboard';

  @override
  String receivedFrom(String peer, String time) {
    return 'from $peer · $time';
  }

  @override
  String sendingText(String target) {
    return 'Sending text to $target…';
  }

  @override
  String sendingClipboard(String target) {
    return 'Sending clipboard to $target…';
  }

  @override
  String sendingItems(int count, String target) {
    return 'Sending $count item(s) to $target…';
  }

  @override
  String get selectDeviceFirst => 'Select a device first';

  @override
  String cannotOpen(String path, String error) {
    return 'Could not open $path: $error';
  }

  @override
  String get startDaemon => 'Start daemon';

  @override
  String andMore(int count) {
    return 'and $count more';
  }

  @override
  String get retry => 'Retry';

  @override
  String get hideDetails => 'Hide details';

  @override
  String get letGoToSend => 'Let go to send';

  @override
  String get dropFilesHere => 'Drop files here';

  @override
  String get ctrlVHint => 'Ctrl+V sends a copied path or the clipboard';

  @override
  String get renamed => 'Renamed';

  @override
  String get revoked => 'Revoked';

  @override
  String revokeQuestion(String name) {
    return 'Revoke $name?';
  }

  @override
  String get revokeExplain =>
      'It will no longer be able to send to or receive from this device.';

  @override
  String get revoke => 'Revoke';

  @override
  String get thisDevice => 'This device';

  @override
  String get reticulumAddress => 'Reticulum address';

  @override
  String get hubs => 'Hubs';

  @override
  String get paired => 'Paired';

  @override
  String get noPairedDevicesExplain =>
      'No paired devices yet. Pairing lets you send files and the clipboard between this device and another one.';

  @override
  String get ping => 'Ping';

  @override
  String get rename => 'Rename';

  @override
  String get preparingPairingCode => 'Preparing the pairing code…';

  @override
  String get scanThisQr => 'Scan this QR with the device you want to pair.';

  @override
  String get pairing => 'Pairing…';

  @override
  String get runOnOtherDevice => 'Run on the other device:';

  @override
  String get orOnPeer => 'Or on a peer:';

  @override
  String get copyCommand => 'Copy command';

  @override
  String get waiting => 'Waiting…';

  @override
  String get pairWithOtherCode => 'Pair with another device\'s code';

  @override
  String get scanQr => 'Scan QR';

  @override
  String get pairNearbyHint =>
      'Devices on the same network also appear under Nearby on the main screen: tap Pair there and compare the 6-digit codes.';

  @override
  String get scanPairingQr => 'Scan the pairing QR';

  @override
  String pairWithQuestion(String name) {
    return 'Pair with $name?';
  }

  @override
  String get checkSameCode =>
      'Check that the other screen shows the same code:';

  @override
  String get codesMatch => 'Codes match';

  @override
  String get nothingWaiting => 'Nothing is waiting.';

  @override
  String queuedTo(String what, String peer) {
    return '$what to $peer';
  }

  @override
  String tries(int count) {
    return 'Tries: $count';
  }

  @override
  String get drop => 'Drop';

  @override
  String get settingBackground => 'Receive when the app is closed';

  @override
  String get settingBackgroundSub =>
      'Keeps a foreground service running, also after a reboot.';

  @override
  String get settingTapPair => 'Pair by code';

  @override
  String get settingTapPairSub =>
      'Devices on the same Wi-Fi can pair by tapping and comparing a 6-digit code.';

  @override
  String get settingReticulum => 'Outside this network';

  @override
  String get settingReticulumSub =>
      'Reach paired devices in other networks through public Reticulum hubs.';

  @override
  String get settingsRestartNote =>
      'Changes to pairing and Reticulum restart the service.';

  @override
  String sharingFailed(String error) {
    return 'Sharing failed: $error';
  }

  @override
  String get shareNoApp => 'No app on this phone can take it.';

  @override
  String shareCopyFailed(String error) {
    return 'Could not copy the app file: $error';
  }

  @override
  String get cannotOpenBrowser => 'Could not open the browser. The page is:';

  @override
  String version(String version) {
    return 'Version $version';
  }

  @override
  String get aboutText =>
      'adrop sends files and the clipboard between your own devices, phone and computer.';

  @override
  String get shareText =>
      'adrop sends files and the clipboard between your own devices, phone and computer. Install it on Android:';

  @override
  String get copyLink => 'Copy link';

  @override
  String get copied => 'Copied';

  @override
  String get theDownloadPage => 'The download page';

  @override
  String get theAndroidApp => 'The Android app';

  @override
  String get qrCode => 'QR code';

  @override
  String get scanToOpenDownloadPage => 'Scan it to open the download page';

  @override
  String get shareLink => 'Share link';

  @override
  String get shareLinkSub => 'Send the link to the Android app';

  @override
  String get sendAppFile => 'Send the app file';

  @override
  String get sendAppFileSub => 'The app installed here, without the internet';

  @override
  String get openDownloadPage => 'Open download page';

  @override
  String get inTheBrowser => 'In the browser';

  @override
  String get downloadAdrop => 'Download adrop';

  @override
  String updateFailed(String error) {
    return 'Update failed: $error';
  }

  @override
  String get allowInstallApps =>
      'Allow adrop to install apps in the settings that opened, then tap again.';

  @override
  String get checking => 'Checking…';

  @override
  String upToDate(String current) {
    return 'Up to date ($current).';
  }

  @override
  String newerIsOut(String latest, String current) {
    return 'Version $latest is out; this is $current.';
  }

  @override
  String downloadingVersion(String version) {
    return 'Downloading $version…';
  }

  @override
  String installingVersion(String version) {
    return 'Installing $version…';
  }

  @override
  String downloadFromOpenedPage(String version) {
    return 'Version $version: download it from the page that opened.';
  }

  @override
  String downloadFromThisPage(String version) {
    return 'Version $version: download it from this page:';
  }

  @override
  String get checkForUpdates => 'Check for updates';

  @override
  String installVersion(String version) {
    return 'Install $version';
  }

  @override
  String openPageOfVersion(String version) {
    return 'Open the page of $version';
  }

  @override
  String pairedWithLine(String name) {
    return 'paired with $name';
  }

  @override
  String pongIn(String time) {
    return 'pong in $time';
  }

  @override
  String get daemonNotRunning => 'The adrop daemon is not running.';

  @override
  String get daemonStopped => 'The daemon stopped.';

  @override
  String get daemonNoInstaller => 'The daemon did not return the installer.';

  @override
  String installerNotInDir(String dir, String path) {
    return 'The installer is not in $dir: $path';
  }

  @override
  String notArchWindow(String exe) {
    return 'This window is not the one of the Arch package ($exe): install the update with `adrop update install` or from the release page.';
  }

  @override
  String noSha256(String path) {
    return 'The daemon gave no SHA-256 for $path.';
  }

  @override
  String cannotRunPkexec(String error) {
    return 'Cannot run pkexec to install the package: $error';
  }

  @override
  String notInstalled(String error) {
    return 'Not installed: $error';
  }

  @override
  String notAuthorized(String error) {
    return 'Not authorized to install the update (pkexec): $error';
  }

  @override
  String get noPolkitAgent => 'no polkit authentication agent?';

  @override
  String pacmanFailed(int code, String error) {
    return 'pacman -U failed (exit $code): $error';
  }

  @override
  String get noOutput => 'no output';

  @override
  String daemonNotRestarted(String error) {
    return 'The update is installed, but the daemon did not restart: $error';
  }

  @override
  String get serviceNotRunning =>
      'The update is installed, but the adrop service of systemctl --user is not running: restart the daemon yourself (systemctl --user enable --now adrop).';

  @override
  String reopenWindow(String program, String error) {
    return 'The update is installed; reopen the window ($program: $error).';
  }
}
