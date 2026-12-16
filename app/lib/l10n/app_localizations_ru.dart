// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get cancelFileSend => 'Отменить отправку';

  @override
  String get fileSendCancelled => 'Отправка отменена';

  @override
  String get cancel => 'Отмена';

  @override
  String get close => 'Закрыть';

  @override
  String get details => 'Подробности';

  @override
  String get back => 'Назад';

  @override
  String get pair => 'Сопрячь';

  @override
  String get pairADevice => 'Сопрячь устройство';

  @override
  String get devices => 'Устройства';

  @override
  String get language => 'Язык';

  @override
  String get languageSystem => 'Как в системе';

  @override
  String get settings => 'Настройки';

  @override
  String get shareAdrop => 'Поделиться adrop';

  @override
  String get share => 'Поделиться';

  @override
  String get waitingToSend => 'Ожидают отправки';

  @override
  String get queue => 'Очередь';

  @override
  String get fingerprint => 'Отпечаток';

  @override
  String get updateCancelled => 'Установка отменена.';

  @override
  String receivingFiles(int count, String peer) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count файла',
      many: '$count файлов',
      few: '$count файла',
      one: '$count файл',
    );
    return 'Приём от $peer: $_temp0';
  }

  @override
  String receivingFailed(String peer, String error) {
    return 'Не удалось принять от $peer: $error';
  }

  @override
  String pairedWithToast(String name) {
    return 'Сопряжено с $name';
  }

  @override
  String get pairingDeclined => 'Сопряжение отклонено';

  @override
  String sentItems(int count, String target) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Отправлено $count элемента',
      many: 'Отправлено $count элементов',
      few: 'Отправлено $count элемента',
      one: 'Отправлен $count элемент',
    );
    return '$_temp0 на $target';
  }

  @override
  String queuedLine(String what) {
    return 'В очереди: $what';
  }

  @override
  String sendingItemsFailed(int count, String error) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не удалось отправить $count элемента',
      many: 'Не удалось отправить $count элементов',
      few: 'Не удалось отправить $count элемента',
      one: 'Не удалось отправить $count элемент',
    );
    return '$_temp0: $error';
  }

  @override
  String get noPathOnClipboard => 'В буфере обмена нет пути к файлу';

  @override
  String get sendFilesAndText => 'Отправить файлы и текст';

  @override
  String sendItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Отправить $count элемента',
      many: 'Отправить $count элементов',
      few: 'Отправить $count элемента',
      one: 'Отправить $count элемент',
    );
    return '$_temp0';
  }

  @override
  String get sendText => 'Отправить текст';

  @override
  String get sendClipboard => 'Отправить буфер обмена';

  @override
  String get addFilesOrText => 'Добавьте файлы или текст';

  @override
  String get noDeviceSelected => 'Устройство не выбрано';

  @override
  String get typeTextFirst => 'Сначала введите текст';

  @override
  String pairingWithCompare(String name) {
    return 'Сопряжение с $name: сравните коды на обоих экранах';
  }

  @override
  String cannotStartDaemon(String program, String error) {
    return 'Не удалось запустить демон: $program: $error';
  }

  @override
  String get thisPc => 'этот ПК';

  @override
  String get noPairedDevicesYet => 'Сопряжённых устройств пока нет';

  @override
  String get pairOneBelow => 'Сопрягите устройство ниже или кнопкой QR вверху.';

  @override
  String get sendTo => 'Куда отправить';

  @override
  String get nearby => 'Рядом';

  @override
  String get nothingNearby => 'Рядом никого нет';

  @override
  String get nearbyShowUpHere => 'Здесь появятся устройства из этой сети.';

  @override
  String get attach => 'Прикрепить';

  @override
  String get files => 'Файлы';

  @override
  String get gallery => 'Галерея';

  @override
  String get camera => 'Камера';

  @override
  String get folder => 'Папка';

  @override
  String get selectDeviceToAttach =>
      'Чтобы прикрепить файлы, сначала выберите устройство.';

  @override
  String get clipboard => 'Буфер обмена';

  @override
  String get openFullScreen => 'Развернуть на весь экран';

  @override
  String get textOrEmptyForClipboard => 'Текст или пусто — буфер обмена';

  @override
  String get textToSend => 'Текст для отправки';

  @override
  String get clear => 'Очистить';

  @override
  String get clearReceivedTitle => 'Очистить список принятого?';

  @override
  String get clearReceivedBody =>
      'Принятые файлы останутся там, куда сохранены.';

  @override
  String get received => 'Получено';

  @override
  String get receivedClipboard => 'буфер обмена';

  @override
  String receivedFrom(String peer, String time) {
    return 'от $peer · $time';
  }

  @override
  String sendingText(String target) {
    return 'Отправка текста на $target…';
  }

  @override
  String sendingClipboard(String target) {
    return 'Отправка буфера обмена на $target…';
  }

  @override
  String sendingItems(int count, String target) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Отправка $count элемента',
      many: 'Отправка $count элементов',
      few: 'Отправка $count элементов',
      one: 'Отправка $count элемента',
    );
    return '$_temp0 на $target…';
  }

  @override
  String get selectDeviceFirst => 'Сначала выберите устройство';

  @override
  String cannotOpen(String path, String error) {
    return 'Не удалось открыть $path: $error';
  }

  @override
  String get startDaemon => 'Запустить демон';

  @override
  String andMore(int count) {
    return 'и ещё $count';
  }

  @override
  String get retry => 'Повторить';

  @override
  String get hideDetails => 'Скрыть подробности';

  @override
  String get letGoToSend => 'Отпустите, чтобы отправить';

  @override
  String get dropFilesHere => 'Перетащите файлы сюда';

  @override
  String get ctrlVHint => 'Ctrl+V отправит скопированный путь или буфер обмена';

  @override
  String get renamed => 'Переименовано';

  @override
  String get revoked => 'Отозвано';

  @override
  String revokeQuestion(String name) {
    return 'Отозвать $name?';
  }

  @override
  String get revokeExplain =>
      'Оно больше не сможет ни отправлять на это устройство, ни получать с него.';

  @override
  String get revoke => 'Отозвать';

  @override
  String get thisDevice => 'Это устройство';

  @override
  String get reticulumAddress => 'Адрес Reticulum';

  @override
  String get hubs => 'Хабы Reticulum';

  @override
  String get paired => 'Сопряжённые';

  @override
  String get noPairedDevicesExplain =>
      'Сопряжённых устройств пока нет. После сопряжения можно передавать файлы и буфер обмена между этим устройством и другим.';

  @override
  String get ping => 'Пинг';

  @override
  String get rename => 'Переименовать';

  @override
  String get preparingPairingCode => 'Подготовка кода сопряжения…';

  @override
  String get scanThisQr =>
      'Отсканируйте этот QR устройством, которое хотите сопрячь.';

  @override
  String get pairing => 'Сопряжение…';

  @override
  String get runOnOtherDevice => 'Выполните на другом устройстве:';

  @override
  String get orOnPeer => 'Или на другом устройстве:';

  @override
  String get copyCommand => 'Копировать команду';

  @override
  String get waiting => 'Ожидание…';

  @override
  String get pairWithOtherCode => 'Код другого устройства';

  @override
  String get scanQr => 'Сканировать QR';

  @override
  String get pairNearbyHint =>
      'Устройства в той же сети видны и в разделе «Рядом» на главном экране: нажмите там «Сопрячь» и сравните 6-значные коды.';

  @override
  String get scanPairingQr => 'QR-код сопряжения';

  @override
  String pairWithQuestion(String name) {
    return 'Сопрячь с $name?';
  }

  @override
  String get checkSameCode => 'Убедитесь, что на другом экране тот же код:';

  @override
  String get codesMatch => 'Коды совпадают';

  @override
  String get nothingWaiting => 'Очередь пуста.';

  @override
  String queuedTo(String what, String peer) {
    return '$what → $peer';
  }

  @override
  String tries(int count) {
    return 'Попыток: $count';
  }

  @override
  String get drop => 'Убрать';

  @override
  String get settingBackground => 'Принимать при закрытом приложении';

  @override
  String get settingBackgroundSub =>
      'Служба остаётся запущенной с уведомлением, в том числе после перезагрузки.';

  @override
  String get settingTapPair => 'Сопряжение по коду';

  @override
  String get settingTapPairSub =>
      'Устройства в одной сети Wi-Fi сопрягаются нажатием и сверкой 6-значного кода.';

  @override
  String get settingReticulum => 'За пределами этой сети';

  @override
  String get settingReticulumSub =>
      'Связь с сопряжёнными устройствами в других сетях через публичные хабы Reticulum.';

  @override
  String get settingsRestartNote =>
      'Изменения сопряжения и Reticulum перезапускают службу.';

  @override
  String sharingFailed(String error) {
    return 'Не удалось поделиться: $error';
  }

  @override
  String get shareNoApp =>
      'На этом телефоне нет приложения, которое это примет.';

  @override
  String shareCopyFailed(String error) {
    return 'Не удалось скопировать файл приложения: $error';
  }

  @override
  String get cannotOpenBrowser => 'Не удалось открыть браузер. Адрес страницы:';

  @override
  String version(String version) {
    return 'Версия $version';
  }

  @override
  String get aboutText =>
      'adrop передаёт файлы и буфер обмена между вашими устройствами — телефоном и компьютером.';

  @override
  String get shareText =>
      'adrop передаёт файлы и буфер обмена между вашими устройствами — телефоном и компьютером. Установите на Android:';

  @override
  String get copyLink => 'Копировать ссылку';

  @override
  String get copied => 'Скопировано';

  @override
  String get theDownloadPage => 'Страница загрузки';

  @override
  String get theAndroidApp => 'Приложение для Android';

  @override
  String get qrCode => 'QR-код';

  @override
  String get scanToOpenDownloadPage =>
      'Отсканируйте, чтобы открыть страницу загрузки';

  @override
  String get shareLink => 'Поделиться ссылкой';

  @override
  String get shareLinkSub => 'Отправить ссылку на приложение для Android';

  @override
  String get sendAppFile => 'Отправить файл приложения';

  @override
  String get sendAppFileSub => 'Установленное здесь приложение, без интернета';

  @override
  String get openDownloadPage => 'Открыть страницу загрузки';

  @override
  String get inTheBrowser => 'В браузере';

  @override
  String get downloadAdrop => 'Скачать adrop';

  @override
  String updateFailed(String error) {
    return 'Не удалось обновить: $error';
  }

  @override
  String get allowInstallApps =>
      'Разрешите adrop устанавливать приложения в открывшихся настройках и нажмите ещё раз.';

  @override
  String get checking => 'Проверка…';

  @override
  String upToDate(String current) {
    return 'Установлена последняя версия ($current).';
  }

  @override
  String newerIsOut(String latest, String current) {
    return 'Вышла версия $latest, установлена $current.';
  }

  @override
  String downloadingVersion(String version) {
    return 'Загрузка $version…';
  }

  @override
  String installingVersion(String version) {
    return 'Установка $version…';
  }

  @override
  String downloadFromOpenedPage(String version) {
    return 'Версия $version: скачайте её на открывшейся странице.';
  }

  @override
  String downloadFromThisPage(String version) {
    return 'Версия $version: скачайте её с этой страницы:';
  }

  @override
  String get checkForUpdates => 'Проверить обновления';

  @override
  String installVersion(String version) {
    return 'Установить $version';
  }

  @override
  String openPageOfVersion(String version) {
    return 'Открыть страницу $version';
  }

  @override
  String pairedWithLine(String name) {
    return 'сопряжено с $name';
  }

  @override
  String pongIn(String time) {
    return 'ответ за $time';
  }

  @override
  String get daemonNotRunning => 'Демон adrop не запущен.';

  @override
  String get daemonStopped => 'Демон остановился.';

  @override
  String get daemonNoInstaller => 'Демон не вернул установщик.';

  @override
  String installerNotInDir(String dir, String path) {
    return 'Установщик не в $dir: $path';
  }

  @override
  String notArchWindow(String exe) {
    return 'Это окно не из пакета Arch ($exe): установите обновление командой `adrop update install` или со страницы выпуска.';
  }

  @override
  String noSha256(String path) {
    return 'Демон не передал SHA-256 для $path.';
  }

  @override
  String cannotRunPkexec(String error) {
    return 'Не удаётся запустить pkexec для установки пакета: $error';
  }

  @override
  String notInstalled(String error) {
    return 'Не установлено: $error';
  }

  @override
  String notAuthorized(String error) {
    return 'Нет прав на установку обновления (pkexec): $error';
  }

  @override
  String get noPolkitAgent => 'нет агента аутентификации polkit?';

  @override
  String pacmanFailed(int code, String error) {
    return 'pacman -U завершился с ошибкой (код $code): $error';
  }

  @override
  String get noOutput => 'нет вывода';

  @override
  String daemonNotRestarted(String error) {
    return 'Обновление установлено, но демон не перезапустился: $error';
  }

  @override
  String get serviceNotRunning =>
      'Обновление установлено, но служба adrop в systemctl --user не запущена: перезапустите демон сами (systemctl --user enable --now adrop).';

  @override
  String reopenWindow(String program, String error) {
    return 'Обновление установлено; откройте окно заново ($program: $error).';
  }
}
