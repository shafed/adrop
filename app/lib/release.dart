/// Where adrop is downloaded from: the GitHub releases of the repository
/// (scripts/publish.sh uploads them). test/release_test.dart holds these to
/// internal/update and to the asset names publish.sh uploads.
library;

/// The page of the latest release, with every build: the Windows installer,
/// the phone's APK and the Linux tarball (update.PageURL). The QR code
/// carries it, and the PC shares it.
const releasePage = 'https://github.com/shafed/adrop/releases/latest';

/// The phone's APK of the latest release: what the phone shares, as a link
/// installs it on another phone straight away.
const apkAsset = 'adrop-android-arm64.apk';
const apkLink = '$releasePage/download/$apkAsset';

/// What adrop is, in one line: the Share page's header.
const aboutText =
    'adrop sends files and the clipboard between your own devices, '
    'phone and computer.';

/// What a shared link says before the link itself.
const shareText = '$aboutText Install it on Android:';
