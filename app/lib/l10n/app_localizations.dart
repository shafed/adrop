import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ru'),
  ];

  /// No description provided for @cancelFileSend.
  ///
  /// In en, this message translates to:
  /// **'Cancel sending'**
  String get cancelFileSend;

  /// No description provided for @fileSendCancelled.
  ///
  /// In en, this message translates to:
  /// **'Sending cancelled'**
  String get fileSendCancelled;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// Expands hidden details: device keys, a full error text.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get details;

  /// Tooltip of the bar's back arrow.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// Button: pair with this device; the bar's caption for the pairing page.
  ///
  /// In en, this message translates to:
  /// **'Pair'**
  String get pair;

  /// No description provided for @pairADevice.
  ///
  /// In en, this message translates to:
  /// **'Pair a device'**
  String get pairADevice;

  /// No description provided for @devices.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get devices;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// Settings, Language: follow the language of the system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// Title of the page that tells others about the app.
  ///
  /// In en, this message translates to:
  /// **'Share adrop'**
  String get shareAdrop;

  /// The bar's short caption for the Share adrop page.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// Title of the queue page: sends waiting for a channel to their device.
  ///
  /// In en, this message translates to:
  /// **'Waiting to send'**
  String get waitingToSend;

  /// The bar's short caption for the queue page.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get queue;

  /// A device key's fingerprint.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint'**
  String get fingerprint;

  /// No description provided for @updateCancelled.
  ///
  /// In en, this message translates to:
  /// **'The install was cancelled.'**
  String get updateCancelled;

  /// No description provided for @receivingFiles.
  ///
  /// In en, this message translates to:
  /// **'Receiving {count} file(s) from {peer}'**
  String receivingFiles(int count, String peer);

  /// No description provided for @receivingFailed.
  ///
  /// In en, this message translates to:
  /// **'Receiving from {peer} failed: {error}'**
  String receivingFailed(String peer, String error);

  /// No description provided for @pairedWithToast.
  ///
  /// In en, this message translates to:
  /// **'Paired with {name}'**
  String pairedWithToast(String name);

  /// No description provided for @pairingDeclined.
  ///
  /// In en, this message translates to:
  /// **'Pairing declined'**
  String get pairingDeclined;

  /// An item is a file or a folder.
  ///
  /// In en, this message translates to:
  /// **'Sent {count} item(s) to {target}'**
  String sentItems(int count, String target);

  /// What the daemon put in the queue, in its own words.
  ///
  /// In en, this message translates to:
  /// **'Queued: {what}'**
  String queuedLine(String what);

  /// No description provided for @sendingItemsFailed.
  ///
  /// In en, this message translates to:
  /// **'Sending {count} item(s) failed: {error}'**
  String sendingItemsFailed(int count, String error);

  /// No description provided for @noPathOnClipboard.
  ///
  /// In en, this message translates to:
  /// **'No file path on the clipboard'**
  String get noPathOnClipboard;

  /// No description provided for @sendFilesAndText.
  ///
  /// In en, this message translates to:
  /// **'Send files and text'**
  String get sendFilesAndText;

  /// No description provided for @sendItems.
  ///
  /// In en, this message translates to:
  /// **'Send {count} item(s)'**
  String sendItems(int count);

  /// No description provided for @sendText.
  ///
  /// In en, this message translates to:
  /// **'Send text'**
  String get sendText;

  /// Sends this computer's own clipboard.
  ///
  /// In en, this message translates to:
  /// **'Send clipboard'**
  String get sendClipboard;

  /// The disabled send button: nothing to send yet.
  ///
  /// In en, this message translates to:
  /// **'Add files or text to send'**
  String get addFilesOrText;

  /// No description provided for @noDeviceSelected.
  ///
  /// In en, this message translates to:
  /// **'No device selected'**
  String get noDeviceSelected;

  /// No description provided for @typeTextFirst.
  ///
  /// In en, this message translates to:
  /// **'Type the text to send first'**
  String get typeTextFirst;

  /// No description provided for @pairingWithCompare.
  ///
  /// In en, this message translates to:
  /// **'Pairing with {name}: compare the codes on both screens'**
  String pairingWithCompare(String name);

  /// No description provided for @cannotStartDaemon.
  ///
  /// In en, this message translates to:
  /// **'Could not start the daemon: {program}: {error}'**
  String cannotStartDaemon(String program, String error);

  /// Marks this computer in the Nearby list.
  ///
  /// In en, this message translates to:
  /// **'this PC'**
  String get thisPc;

  /// No description provided for @noPairedDevicesYet.
  ///
  /// In en, this message translates to:
  /// **'No paired devices yet'**
  String get noPairedDevicesYet;

  /// No description provided for @pairOneBelow.
  ///
  /// In en, this message translates to:
  /// **'Pair one below or with the QR button above.'**
  String get pairOneBelow;

  /// Section title: the paired device to send to.
  ///
  /// In en, this message translates to:
  /// **'Send to'**
  String get sendTo;

  /// Section title: unpaired devices on this network.
  ///
  /// In en, this message translates to:
  /// **'Nearby'**
  String get nearby;

  /// No description provided for @nothingNearby.
  ///
  /// In en, this message translates to:
  /// **'Nothing nearby'**
  String get nothingNearby;

  /// No description provided for @nearbyShowUpHere.
  ///
  /// In en, this message translates to:
  /// **'Devices on this network show up here.'**
  String get nearbyShowUpHere;

  /// Section title: buttons to pick files to send.
  ///
  /// In en, this message translates to:
  /// **'Attach'**
  String get attach;

  /// No description provided for @files.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get files;

  /// No description provided for @gallery.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get gallery;

  /// No description provided for @camera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get camera;

  /// No description provided for @folder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get folder;

  /// No description provided for @selectDeviceToAttach.
  ///
  /// In en, this message translates to:
  /// **'Select a device first to attach files.'**
  String get selectDeviceToAttach;

  /// Section title: the text field and the clipboard.
  ///
  /// In en, this message translates to:
  /// **'Clipboard'**
  String get clipboard;

  /// Tooltip of the button in the Clipboard field that opens the text on a whole page.
  ///
  /// In en, this message translates to:
  /// **'Open full screen'**
  String get openFullScreen;

  /// Hint of the text field on the computer: sent empty, it sends the clipboard.
  ///
  /// In en, this message translates to:
  /// **'Text, or empty for clipboard'**
  String get textOrEmptyForClipboard;

  /// No description provided for @textToSend.
  ///
  /// In en, this message translates to:
  /// **'Text to send'**
  String get textToSend;

  /// Button by the Received title that empties the list.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @clearReceivedTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear the received list?'**
  String get clearReceivedTitle;

  /// No description provided for @clearReceivedBody.
  ///
  /// In en, this message translates to:
  /// **'Received files stay where they were saved.'**
  String get clearReceivedBody;

  /// Section title: what came in.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get received;

  /// A received clipboard in the Received list, in place of a file name.
  ///
  /// In en, this message translates to:
  /// **'clipboard'**
  String get receivedClipboard;

  /// No description provided for @receivedFrom.
  ///
  /// In en, this message translates to:
  /// **'from {peer} · {time}'**
  String receivedFrom(String peer, String time);

  /// No description provided for @sendingText.
  ///
  /// In en, this message translates to:
  /// **'Sending text to {target}…'**
  String sendingText(String target);

  /// No description provided for @sendingClipboard.
  ///
  /// In en, this message translates to:
  /// **'Sending clipboard to {target}…'**
  String sendingClipboard(String target);

  /// No description provided for @sendingItems.
  ///
  /// In en, this message translates to:
  /// **'Sending {count} item(s) to {target}…'**
  String sendingItems(int count, String target);

  /// No description provided for @selectDeviceFirst.
  ///
  /// In en, this message translates to:
  /// **'Select a device first'**
  String get selectDeviceFirst;

  /// No description provided for @cannotOpen.
  ///
  /// In en, this message translates to:
  /// **'Could not open {path}: {error}'**
  String cannotOpen(String path, String error);

  /// No description provided for @startDaemon.
  ///
  /// In en, this message translates to:
  /// **'Start daemon'**
  String get startDaemon;

  /// Under the first five staged files.
  ///
  /// In en, this message translates to:
  /// **'and {count} more'**
  String andMore(int count);

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @hideDetails.
  ///
  /// In en, this message translates to:
  /// **'Hide details'**
  String get hideDetails;

  /// Files are dragged over the drop zone.
  ///
  /// In en, this message translates to:
  /// **'Let go to send'**
  String get letGoToSend;

  /// No description provided for @dropFilesHere.
  ///
  /// In en, this message translates to:
  /// **'Drop files here'**
  String get dropFilesHere;

  /// No description provided for @ctrlVHint.
  ///
  /// In en, this message translates to:
  /// **'Ctrl+V sends a copied path or the clipboard'**
  String get ctrlVHint;

  /// No description provided for @renamed.
  ///
  /// In en, this message translates to:
  /// **'Renamed'**
  String get renamed;

  /// No description provided for @revoked.
  ///
  /// In en, this message translates to:
  /// **'Revoked'**
  String get revoked;

  /// Revoking ends the pairing with that device.
  ///
  /// In en, this message translates to:
  /// **'Revoke {name}?'**
  String revokeQuestion(String name);

  /// No description provided for @revokeExplain.
  ///
  /// In en, this message translates to:
  /// **'It will no longer be able to send to or receive from this device.'**
  String get revokeExplain;

  /// Ends the pairing with a device.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get revoke;

  /// No description provided for @thisDevice.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get thisDevice;

  /// No description provided for @reticulumAddress.
  ///
  /// In en, this message translates to:
  /// **'Reticulum address'**
  String get reticulumAddress;

  /// The Reticulum hubs this device is reachable through.
  ///
  /// In en, this message translates to:
  /// **'Hubs'**
  String get hubs;

  /// Section title: the paired devices.
  ///
  /// In en, this message translates to:
  /// **'Paired'**
  String get paired;

  /// No description provided for @noPairedDevicesExplain.
  ///
  /// In en, this message translates to:
  /// **'No paired devices yet. Pairing lets you send files and the clipboard between this device and another one.'**
  String get noPairedDevicesExplain;

  /// Checks that a device answers over Reticulum.
  ///
  /// In en, this message translates to:
  /// **'Ping'**
  String get ping;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @preparingPairingCode.
  ///
  /// In en, this message translates to:
  /// **'Preparing the pairing code…'**
  String get preparingPairingCode;

  /// No description provided for @scanThisQr.
  ///
  /// In en, this message translates to:
  /// **'Scan this QR with the device you want to pair.'**
  String get scanThisQr;

  /// No description provided for @pairing.
  ///
  /// In en, this message translates to:
  /// **'Pairing…'**
  String get pairing;

  /// Above a command to run on the other device.
  ///
  /// In en, this message translates to:
  /// **'Run on the other device:'**
  String get runOnOtherDevice;

  /// Above the same command, offered as an alternative.
  ///
  /// In en, this message translates to:
  /// **'Or on a peer:'**
  String get orOnPeer;

  /// No description provided for @copyCommand.
  ///
  /// In en, this message translates to:
  /// **'Copy command'**
  String get copyCommand;

  /// No description provided for @waiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting…'**
  String get waiting;

  /// No description provided for @pairWithOtherCode.
  ///
  /// In en, this message translates to:
  /// **'Pair with another device\'s code'**
  String get pairWithOtherCode;

  /// No description provided for @scanQr.
  ///
  /// In en, this message translates to:
  /// **'Scan QR'**
  String get scanQr;

  /// No description provided for @pairNearbyHint.
  ///
  /// In en, this message translates to:
  /// **'Devices on the same network also appear under Nearby on the main screen: tap Pair there and compare the 6-digit codes.'**
  String get pairNearbyHint;

  /// Title of the camera page.
  ///
  /// In en, this message translates to:
  /// **'Scan the pairing QR'**
  String get scanPairingQr;

  /// No description provided for @pairWithQuestion.
  ///
  /// In en, this message translates to:
  /// **'Pair with {name}?'**
  String pairWithQuestion(String name);

  /// No description provided for @checkSameCode.
  ///
  /// In en, this message translates to:
  /// **'Check that the other screen shows the same code:'**
  String get checkSameCode;

  /// No description provided for @codesMatch.
  ///
  /// In en, this message translates to:
  /// **'Codes match'**
  String get codesMatch;

  /// No description provided for @nothingWaiting.
  ///
  /// In en, this message translates to:
  /// **'Nothing is waiting.'**
  String get nothingWaiting;

  /// What waits (in the daemon's words) and the device it waits for.
  ///
  /// In en, this message translates to:
  /// **'{what} to {peer}'**
  String queuedTo(String what, String peer);

  /// No description provided for @tries.
  ///
  /// In en, this message translates to:
  /// **'Tries: {count}'**
  String tries(int count);

  /// Removes a send from the queue.
  ///
  /// In en, this message translates to:
  /// **'Drop'**
  String get drop;

  /// No description provided for @settingBackground.
  ///
  /// In en, this message translates to:
  /// **'Receive when the app is closed'**
  String get settingBackground;

  /// Android: a foreground service, shown with a notification.
  ///
  /// In en, this message translates to:
  /// **'Keeps a foreground service running, also after a reboot.'**
  String get settingBackgroundSub;

  /// No description provided for @settingTapPair.
  ///
  /// In en, this message translates to:
  /// **'Pair by code'**
  String get settingTapPair;

  /// No description provided for @settingTapPairSub.
  ///
  /// In en, this message translates to:
  /// **'Devices on the same Wi-Fi can pair by tapping and comparing a 6-digit code.'**
  String get settingTapPairSub;

  /// No description provided for @settingReticulum.
  ///
  /// In en, this message translates to:
  /// **'Outside this network'**
  String get settingReticulum;

  /// No description provided for @settingReticulumSub.
  ///
  /// In en, this message translates to:
  /// **'Reach paired devices in other networks through public Reticulum hubs.'**
  String get settingReticulumSub;

  /// No description provided for @settingsRestartNote.
  ///
  /// In en, this message translates to:
  /// **'Changes to pairing and Reticulum restart the service.'**
  String get settingsRestartNote;

  /// No description provided for @sharingFailed.
  ///
  /// In en, this message translates to:
  /// **'Sharing failed: {error}'**
  String sharingFailed(String error);

  /// No description provided for @shareNoApp.
  ///
  /// In en, this message translates to:
  /// **'No app on this phone can take it.'**
  String get shareNoApp;

  /// No description provided for @shareCopyFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not copy the app file: {error}'**
  String shareCopyFailed(String error);

  /// The page's address follows below.
  ///
  /// In en, this message translates to:
  /// **'Could not open the browser. The page is:'**
  String get cannotOpenBrowser;

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String version(String version);

  /// What adrop is, in one line: the Share page's header.
  ///
  /// In en, this message translates to:
  /// **'adrop sends files and the clipboard between your own devices, phone and computer.'**
  String get aboutText;

  /// What a shared link says before the link itself (the link follows on the next line).
  ///
  /// In en, this message translates to:
  /// **'adrop sends files and the clipboard between your own devices, phone and computer. Install it on Android:'**
  String get shareText;

  /// No description provided for @copyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get copyLink;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// No description provided for @theDownloadPage.
  ///
  /// In en, this message translates to:
  /// **'The download page'**
  String get theDownloadPage;

  /// No description provided for @theAndroidApp.
  ///
  /// In en, this message translates to:
  /// **'The Android app'**
  String get theAndroidApp;

  /// No description provided for @qrCode.
  ///
  /// In en, this message translates to:
  /// **'QR code'**
  String get qrCode;

  /// No description provided for @scanToOpenDownloadPage.
  ///
  /// In en, this message translates to:
  /// **'Scan it to open the download page'**
  String get scanToOpenDownloadPage;

  /// No description provided for @shareLink.
  ///
  /// In en, this message translates to:
  /// **'Share link'**
  String get shareLink;

  /// No description provided for @shareLinkSub.
  ///
  /// In en, this message translates to:
  /// **'Send the link to the Android app'**
  String get shareLinkSub;

  /// No description provided for @sendAppFile.
  ///
  /// In en, this message translates to:
  /// **'Send the app file'**
  String get sendAppFile;

  /// No description provided for @sendAppFileSub.
  ///
  /// In en, this message translates to:
  /// **'The app installed here, without the internet'**
  String get sendAppFileSub;

  /// No description provided for @openDownloadPage.
  ///
  /// In en, this message translates to:
  /// **'Open download page'**
  String get openDownloadPage;

  /// No description provided for @inTheBrowser.
  ///
  /// In en, this message translates to:
  /// **'In the browser'**
  String get inTheBrowser;

  /// No description provided for @downloadAdrop.
  ///
  /// In en, this message translates to:
  /// **'Download adrop'**
  String get downloadAdrop;

  /// No description provided for @updateFailed.
  ///
  /// In en, this message translates to:
  /// **'Update failed: {error}'**
  String updateFailed(String error);

  /// No description provided for @allowInstallApps.
  ///
  /// In en, this message translates to:
  /// **'Allow adrop to install apps in the settings that opened, then tap again.'**
  String get allowInstallApps;

  /// No description provided for @checking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get checking;

  /// No description provided for @upToDate.
  ///
  /// In en, this message translates to:
  /// **'Up to date ({current}).'**
  String upToDate(String current);

  /// No description provided for @newerIsOut.
  ///
  /// In en, this message translates to:
  /// **'Version {latest} is out; this is {current}.'**
  String newerIsOut(String latest, String current);

  /// No description provided for @downloadingVersion.
  ///
  /// In en, this message translates to:
  /// **'Downloading {version}…'**
  String downloadingVersion(String version);

  /// No description provided for @installingVersion.
  ///
  /// In en, this message translates to:
  /// **'Installing {version}…'**
  String installingVersion(String version);

  /// No description provided for @downloadFromOpenedPage.
  ///
  /// In en, this message translates to:
  /// **'Version {version}: download it from the page that opened.'**
  String downloadFromOpenedPage(String version);

  /// No description provided for @downloadFromThisPage.
  ///
  /// In en, this message translates to:
  /// **'Version {version}: download it from this page:'**
  String downloadFromThisPage(String version);

  /// No description provided for @checkForUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkForUpdates;

  /// No description provided for @installVersion.
  ///
  /// In en, this message translates to:
  /// **'Install {version}'**
  String installVersion(String version);

  /// No description provided for @openPageOfVersion.
  ///
  /// In en, this message translates to:
  /// **'Open the page of {version}'**
  String openPageOfVersion(String version);

  /// The phone's answer to a pairing, as the computer's daemon words it.
  ///
  /// In en, this message translates to:
  /// **'paired with {name}'**
  String pairedWithLine(String name);

  /// Answer to a ping: the round trip time.
  ///
  /// In en, this message translates to:
  /// **'pong in {time}'**
  String pongIn(String time);

  /// No description provided for @daemonNotRunning.
  ///
  /// In en, this message translates to:
  /// **'The adrop daemon is not running.'**
  String get daemonNotRunning;

  /// No description provided for @daemonStopped.
  ///
  /// In en, this message translates to:
  /// **'The daemon stopped.'**
  String get daemonStopped;

  /// No description provided for @daemonNoInstaller.
  ///
  /// In en, this message translates to:
  /// **'The daemon did not return the installer.'**
  String get daemonNoInstaller;

  /// No description provided for @installerNotInDir.
  ///
  /// In en, this message translates to:
  /// **'The installer is not in {dir}: {path}'**
  String installerNotInDir(String dir, String path);

  /// No description provided for @notArchWindow.
  ///
  /// In en, this message translates to:
  /// **'This window is not the one of the Arch package ({exe}): install the update with `adrop update install` or from the release page.'**
  String notArchWindow(String exe);

  /// No description provided for @noSha256.
  ///
  /// In en, this message translates to:
  /// **'The daemon gave no SHA-256 for {path}.'**
  String noSha256(String path);

  /// No description provided for @cannotRunPkexec.
  ///
  /// In en, this message translates to:
  /// **'Cannot run pkexec to install the package: {error}'**
  String cannotRunPkexec(String error);

  /// No description provided for @notInstalled.
  ///
  /// In en, this message translates to:
  /// **'Not installed: {error}'**
  String notInstalled(String error);

  /// No description provided for @notAuthorized.
  ///
  /// In en, this message translates to:
  /// **'Not authorized to install the update (pkexec): {error}'**
  String notAuthorized(String error);

  /// No description provided for @noPolkitAgent.
  ///
  /// In en, this message translates to:
  /// **'no polkit authentication agent?'**
  String get noPolkitAgent;

  /// No description provided for @pacmanFailed.
  ///
  /// In en, this message translates to:
  /// **'pacman -U failed (exit {code}): {error}'**
  String pacmanFailed(int code, String error);

  /// No description provided for @noOutput.
  ///
  /// In en, this message translates to:
  /// **'no output'**
  String get noOutput;

  /// No description provided for @daemonNotRestarted.
  ///
  /// In en, this message translates to:
  /// **'The update is installed, but the daemon did not restart: {error}'**
  String daemonNotRestarted(String error);

  /// No description provided for @serviceNotRunning.
  ///
  /// In en, this message translates to:
  /// **'The update is installed, but the adrop service of systemctl --user is not running: restart the daemon yourself (systemctl --user enable --now adrop).'**
  String get serviceNotRunning;

  /// No description provided for @reopenWindow.
  ///
  /// In en, this message translates to:
  /// **'The update is installed; reopen the window ({program}: {error}).'**
  String reopenWindow(String program, String error);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
