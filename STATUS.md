# adrop — действующие решения

Сводка решений, которые действуют сейчас, и почему. Поведение — `SPEC.md`,
очередь — `PLAN.md`, состояние — `STATE.json`, результат ворот — заметки
`refs/notes/gate`. Файл **правится, а не дописывается**: новое решение
вписывается в свой раздел, отменённое убирается, в том же коммите, что и
работа. Прежний журнал — `HANDOFF.md` в истории git.

## Протокол

- Кадр: 4 байта big-endian — длина JSON-заголовка, JSON, затем ровно
  `length` байт полезной нагрузки. Ключи в snake_case (`file_index`,
  `bytes_done`); нулевые значения опускаются (`omitempty`), Kotlin
  кодирует с `encodeDefaults = false, explicitNulls = false`.
- Fingerprint — SHA-256 от DER сертификата, 64 символа нижним регистром hex,
  без двоеточий.

## Идентичность и адреса

- Идентичность ПК — ECDSA P-256: Android BoringSSL не объявляет ed25519 среди
  алгоритмов подписи сертификата. Смена идентичности ломает все QR и пары.
- Адрес пира: порт из его Hello главный, хост — адрес источника соединения
  (телефон под VPN объявляет адрес `tun0`, а приходит с адреса в LAN); хост из
  Hello — только при источнике на loopback; без порта — `DefaultPort`
  (`resolvePeerAddr`). Адрес чинится при каждом входящем соединении.

## Ядро и приложение (шаги 1, 4, 5)

- Протокол один — Go. Телефон: Go-ядро (`core/`, gomobile, пакет
  `com.adrop.core`) внутри foreground-сервиса `AdropService`; Flutter зовёт
  его через `MainActivity` (канал `adrop/core`, события — `adrop/events`).
  ПК: окно `adrop-gui` — клиент демона по Unix-сокету, как CLI; `adrop` без
  аргументов запускает его. Старое окно на Fyne, Kotlin-приложение со своим
  протоколом и прототипная FFI-обёртка удалены после сверки действий.
- Телефон делает сам: NsdManager (анонс `_adrop._tcp` с TXT `fp`, поиск →
  `AddNearby`), буфер обмена, уведомления, перенос принятого в MediaStore
  `Download/` (со структурой папок), «Поделиться», выбор папки (SAF-дерево
  копируется в кэш), автозапуск после загрузки. Поделённое копируется в кэш,
  и `MainActivity` шлёт событие `shared` — так его забирает и уже открытое
  приложение (`onNewIntent`), а не только холодный старт или возврат.
- Кнопка отправки, пока отправка идёт, говорит, где она: второй строкой путь,
  который пробуется (`trying a direct channel`, `sending through reticulum
hubs`, `waking …` — из `progressFn`, переданного в контексте до
  `dialPeer`), у файлов — файл и процент с полосой; при нескольких файлах —
  `2/3 · файл · процент всей отправки` по байтам (строка демона
  `b.txt: 45% · 2/3 · 30%`, начало `имя: N%` прежнее — его читают CLI и
  тесты возобновления). Без этого текст на LTE «думал» до 7 с молча.
- Приложение — `com.adrop`, minSdk 29 (MediaStore Downloads без широких прав
  на хранилище). Старое приложение с тем же id подписано другим ключом —
  перед установкой его нужно удалить.
- Настройки телефона (по умолчанию выключены): приём при закрытом приложении
  (постоянный сервис, тип `specialUse`: у `dataSync` на Android 15 лимит
  6 ч в сутки), сопряжение по коду, Reticulum.
- Очередь исходящих на телефоне работает и без Reticulum
  (`QueueUnreachable`): отправка на недоступный ПК ждёт и уходит, когда
  NsdManager снова его видит. На ПК без Reticulum отправка по-прежнему
  сразу сообщает ошибку.
- LAN-адрес телефон набирает через интерфейс, чья подсеть содержит этот адрес
  (`SO_BINDTODEVICE`, `transport.BindLANDials`, только ядро телефона): при слабом
  Wi-Fi Android делает основной мобильную сеть, Wi-Fi остаётся подключён, и сокет
  приложения без привязки уходит в `rmnet` (2026-10-31: отправка висела почти
  минуту, с привязкой — 149 мс при том же маршруте).
- VPN на телефоне: приложение, которое он держит, принимает входящие только с
  `tun` (`IIF_MATCH` в `dumpsys connectivity trafficcontroller`), и ПК не
  подключается по LAN — только в обход через ICE (11 с вместо 196 мс). Поэтому
  `com.adrop` исключён из Pulsar («Bypass VPN»), как Syncthing; это настройка
  телефона, в коде её нет. Хабы и STUN при этом идут мимо VPN.
- FCM: новое приложение токен не шлёт; `adrop-relay` на ПК остаётся до
  решения шага 4 (замер батареи).
- `.aar`: 20 МБ на arm64+amd64. `gomobile bind` нужен
  `-ldflags=-checklinkname=0` (pion/ice → `wlynxg/anet`, обход скрытых
  сетевых интерфейсов Android 11+).
- Android-сборки — через стенд `../pulsar/scripts/android/emu.sh flutter`:
  Gradle-кэши и `build/` там на `/mnt/hdd`, сборка с `~/Android/Sdk` и
  `~/.gradle` занимает на корневом SSD около 6 ГБ. `adb shell input text`
  ненадёжен (обрезает строки, клавиатура Samsung вставляет пробел после `?`).

## Сопряжение нажатием (шаг 2)

- Тот же порт, ALPN `adrop-pair/1`: TLS без пиннинга только для клиента,
  предложившего этот ALPN, и только при `ADROP_TAP_PAIR=1` (по умолчанию
  выключено). Обычный pinned-путь и старые клиенты не меняются.
- Код — 6 цифр из SHA-256(`adrop-pair-code` + отсортированная пара
  fingerprint). Обе стороны шлют `pair_request` (имя, адрес, ключ RNS), затем
  `pair_confirm{ok}`; устройство сохраняется, только когда оба ответа «да».
  MITM даёт разные коды (тест `TestTapPairingManInTheMiddleChangesCodes`).
- Остаток двух генералов: если связь рвётся между последними `pair_confirm`,
  одна сторона может сохранить пару, а другая нет; лечится повторным
  сопряжением.
- «Рядом» — все записи `_adrop._tcp` из avahi (`adrop nearby`), включая
  несопряжённые; на Android их передаёт ядру `AddNearby` (NsdManager).

## Связь вне LAN (шаг 3)

- Reticulum — upstream `git.quad4.io/Networks/Reticulum-Go` v0.9.5 (Apache-2.0),
  включается `ADROP_RNS=1`. Свой код — `internal/rns`. Identity —
  `<config>/rns/reticulum.id`, транспорт держит свою там же (иначе пишет в
  `~/.reticulum`).
- Обходы upstream: `identity.NewIdentity`, а не `New` (у `New` пустой хеш —
  соль ключей, пакеты не расшифровываются); свой TCP-интерфейс к хабу
  (`hubconn.go`), потому что у `TCPClientInterface` гонка данных в
  переподключении и он сам долбит мёртвый хаб.
- Штамп announce: хабы на `rns` 1.6 (`STAMPS_ENFORCED`, цена 23.5 бита)
  молча отбрасывают announce без proof-of-work, а Reticulum-Go v0.9.5 его не
  ставит. 2026-12-07: тест пинга с `rnsd` 1.0.0 проходит, с 1.6.2 — `no path`;
  у телефона announce доходил до ПК только через один старый хаб, и ПК терял
  путь, когда тот глох. `internal/rns/stamp.go` ставит штамп формата RNS 1.6
  (25 ведущих нулевых бит SHA-256 от хеша назначения, ключа и имени; хвост
  app data `0xC1 00 штамп 00 00`, цена link 0). Считается один раз в фоне
  (ПК 1,6 с, под `-race` 10–30 с и дольше — тесты ждут `Stamped()`),
  хранится в `<config>/rns/announce.stamp`; до готовности announce уходят без
  штампа.
- Хаб-на-Go не годится для тестов: его TCP-сервер — один интерфейс на всех
  клиентов, announce между ними не пересылается и идёт без transport ID.
  Тесты берут настоящий `rnsd` (`ADROP_RNSD` или `PATH`, `pip install rns`;
  проверено с 1.0.0 и 1.6.2),
  без него пропускаются.
- Сигнальное сообщение: публичный ключ (64) + время (8) + тело + подпись (64),
  шифруется Reticulum на identity получателя. Тело ≤ 247 байт
  (`EncryptedMDU` 383 − 136); длиннее пакет теряется по дороге, поэтому
  `Send` его не принимает. Старше 5 минут и от несопряжённых — отбрасываются.
- Ключ RNS приезжает в QR (компактная версия 3, URI 670 байт, QR версии 21),
  в `pair_request` и в Hello (поле `rns`) — уже сопряжённые устройства
  получают его при первом соединении в LAN.
- Хабы: встроенный список (замер 2026-10-25 из домашней сети) + каталог
  `directory.rns.recipes/api/directory/submitted` (кэш
  `<config>/rns/catalog.json`). Держится 3; хаб плохой, если соединение не
  держится 20 с или 90 с нет данных (рабочий хаб всегда шлёт поток announce);
  плохой не берётся 30 мин. Кандидаты берутся по порядку, а не случайно:
  иначе два устройства садились на разные хабы и путь между ними не находился.
- Announce — при подключении хаба и каждые 2 мин. Reticulum-Go v0.9.5 забывает
  путь через `PathRequestTTL` (5 мин) после последнего announce, а запрос пути
  его не возвращает: хаб отвечает тем же закэшированным announce, и транспорт
  час (`SeenAnnounceTTL`) отбрасывает его как дубликат. При прежних 10 мин
  устройство было недостижимо с 5-й по 10-ю минуту (2026-10-25: `adrop ping`
  в 13:29 — `no path to the peer`, в 13:32 — `pong`). `pulsar-direct` чинит
  это патчем транспорта (дубликат принимается, когда пути нет); здесь upstream
  не патчится.
- Запрос пути — свой, со штампом формата RNS 1.6 (тег 16 байт, `0xC1 00`,
  16 бит от хеша назначения и тега): хаб 1.6 отбрасывает запрос без штампа,
  какой шлёт Reticulum-Go. Без этого только что открытое приложение на
  телефоне не находило путь к ПК, пока тот не объявится сам (2026-12-07: пинг
  до телефона доходил, `pong` и `ice-answer` — нет, до 1,5 мин).
- Пакет уходит через хаб пути и копиями через остальные подключённые хабы
  (HEADER_2 на их transport ID, взятый из пересланных ими announce);
  приёмник отбрасывает повтор по подписи. Upstream шлёт только через хаб
  первого announce, и когда тот глох, устройство было недостижимо до
  следующего announce (2026-12-07, LTE + VPN: после этого 16 из 16 пингов).
- Из этой сети 2026-10-25: testnet Amsterdam/Dublin недоступны,
  BetweenTheBorders принимает и закрывает; 61 из 62 хабов каталога работают.
  Ping между двумя демонами через публичные хабы — около 0,5 с.
- Прямой канал (`internal/direct`): pion/ice (host + srflx, STUN Google,
  Cloudflare, Nextcloud) → QUIC (quic-go) поверх ICE → pinned TLS 1.3, ALPN
  `adrop/1`, один поток — обычная сессия. Кандидаты — сигналы `ice-offer`,
  `ice-answer`, `ice-cand`. Отправка пробует LAN (5 с, если есть запасной
  путь, затем mDNS); прямой канал стартует рядом с ним, как только LAN
  ошибся или промолчал 1 с (`directHeadStart`), — побеждает первое
  соединение; оба не вышли — FCM. Раньше прямой канал ждал конца LAN и mDNS:
  2026-12-07 с телефона на LTE 7,3 с до `ice-offer`, в тесте 7,3 с → 1,0 с.
- Без прямого канала: буфер обмена до 4 КиБ — через хабы кусками по 138 байт
  с `clip-ack`; файлы и длинный буфер — в очередь `<config>/queue.json` с
  причиной (`adrop queue`), повтор каждые 2 мин и при любом сигнале от
  устройства. В очередь попадает только «не достучались»; отказ получателя
  из очереди убирается.

## Windows (шаг 6)

- `make windows` → `dist/windows/adrop.exe` (CLI) и `adrop-daemon.exe`
  (без окна консоли, журнал — `%AppData%\adrop\daemon.log`). Конфиг —
  `%AppData%\adrop`. Окно — `flutter build windows` в `app/` на Windows
  (`adrop-gui.exe`); голый `adrop` его запускает.
- Буфер обмена — PowerShell `Get-Clipboard`/`Set-Clipboard`, только текст;
  уведомления — WinRT-тост через PowerShell под app id PowerShell;
  автозапуск — `adrop autostart on|off`, ключ `HKCU\…\Run`.
- mDNS без avahi — `grandcat/zeroconf` (чистый Go); на Linux остаётся
  avahi, zeroconf собирается тегом `zeroconf` для теста.
- IPC: Dart на Windows не умеет Unix-сокеты, поэтому демон слушает
  `127.0.0.1:<порт>` и пишет адрес и случайный токен в
  `%AppData%\adrop\ipc.json` (0600); первой строкой клиент шлёт токен, без
  него соединение закрывается. На Linux — прежний сокет. Логика проверяется
  на Linux тегом `ipctcp`.
- Проверено под wine (отдельный префикс): демон, IPC с токеном, `status`,
  сопряжение по коду с Linux-демоном, файлы в обе стороны, zeroconf видит
  Linux-демон и наоборот. Не проверено: буфер обмена, уведомления,
  автозапуск, окно Flutter под Windows (собирается только на Windows),
  настоящий Windows.
- Установщик — `dist/adrop-windows-setup.exe` (NSIS 3, 64-битный Unicode,
  `packaging/windows/adrop.nsi`), собирает `scripts/package-windows.sh
<версия>` (`make windows-installer`) на Linux; окно берёт из
  `ADROP_WINDOW_WINDOWS` — сборки задачи `window-windows` в
  `.github/workflows/release.yml`. Ставит пользователю без прав
  администратора в `%LOCALAPPDATA%\Programs\adrop`: `adrop.exe`,
  `adrop-daemon.exe`, окно (`adrop-gui.exe`, DLL, `data\`) рядом. Перед
  заменой гасит `adrop-gui.exe`, `adrop-daemon.exe` и `adrop.exe` этого
  пользователя (`taskkill /FI "USERNAME eq …"`; taskkill из wine `/FI` не
  знает, поэтому при занятом файле — повтор без фильтра), после — запускает
  демон, с `/relaunch` ещё и окно. Автозапуск — то же значение `Run\adrop`,
  что у `adrop autostart`; при обновлении пишется, только если уже есть
  (выключенный автозапуск обновление не включает). Ярлык в «Пуске», запись
  в «Установленных приложениях» (`HKCU\…\Uninstall\adrop`). Удаление
  `%AppData%\adrop` не трогает. Список файлов окна для удаления скрипт
  генерирует из сборки, удаляется ровно поставленное.
- Скрипт сверяет установщик: `7z l` — все файлы на месте, `7z x` — каждый
  совпадает с собранным, подсистема PE демона — GUI, CLI — консоль.
- Проверено под wine (префикс во временном каталоге, Xvfb, окно — заглушка):
  `/S /relaunch` кладёт файлы, пишет `Run`, `Uninstall`, ярлык, запускает
  демон и окно; повторная установка поверх работающего демона его гасит и
  поднимает заново; после удаления значения `Run` обновление его не
  возвращает; `uninstall.exe /S` убирает файлы, ключи, ярлык и демон,
  `%AppData%\adrop` остаётся. Не проверено: настоящий Windows и настоящее
  окно Flutter в установщике.

## Выпуски

- Версия — от тега `vX.Y.Z` (`scripts/version.sh`): на теге `X.Y.Z`, после —
  `X.Y.Z.rN.gHASH`, без тега — `0.0.0-dev.gHASH`.
- Выпуск — GitHub Releases публичного `shafed/adrop`, имена постоянные:
  `adrop-windows-setup.exe`, `adrop-android-arm64.apk`,
  `adrop-arch-x86_64.pkg.tar.zst`, `adrop-linux-amd64.tar.gz` (только
  `adrop`), `latest.json` (версия, код, SHA-256 файлов Windows, Android и
  Arch).
- `release.yml` (только вручную, `gh workflow run release.yml -f ref=vX.Y.Z`)
  собирает окно Windows, установщик, пакет Arch и архив Linux и ничего не
  публикует. NSIS 3.13 собирается из исходников и кэшируется, как в pulsar:
  NSIS из Ubuntu без 64-битных заглушек. Пакет Arch — задача `arch` в
  контейнере `archlinux:base-devel`: makepkg не работает от root, поэтому
  `scripts/package-arch.sh <коммит тега>` идёт от пользователя `builder`,
  Flutter — версии `.flutter-version`; пакет попадает в общий артефакт
  `adrop-release` через задачу `package`.
- Пакет Arch (`packaging/arch/PKGBUILD`, как в pulsar) собирается из
  ЗАКОММИЧЕННОГО дерева (`git+file`, `ADROP_COMMIT`, `ADROP_REPO`), не из
  рабочего: `scripts/package-arch.sh [коммит]` копирует PKGBUILD во
  временный каталог (makepkg переписывает `pkgver`, в git остаётся
  заглушка `pkgver=0`), BUILDDIR/SRCDEST/PKGDEST там же, итог —
  `dist/adrop-arch-x86_64.pkg.tar.zst`. Версия — `scripts/version.sh`
  (`pkgver` — с `_` вместо `-`), в бинарник и окно — без изменений
  (`--build-name`/`--build-number`, как в Makefile). Ставит
  `/usr/bin/adrop`, `/usr/bin/adrop-daemon` (символьная ссылка на `adrop`:
  демон тоже разрешается в принадлежащий pacman файл), окно в
  `/usr/lib/adrop` и `/usr/bin/adrop-gui`, `/usr/lib/systemd/user/adrop.service`
  (`ExecStart=/usr/bin/adrop-daemon daemon`), `.desktop`, значки. У библиотек
  плагинов Flutter RUNPATH из дерева сборки (`/tmp/…/ephemeral`) заменяется
  на `$ORIGIN` (patchelf). Скрипт проверяет состав, ссылки, юнит, RUNPATH,
  версию пакета и `adrop version`; namcap — только заметки (зависимости
  через exec он не видит; лицензионного файла в репозитории нет — его
  единственная ошибка).
- Первая установка пакета — у владельца:
  `sudo pacman -U adrop-arch-x86_64.pkg.tar.zst`,
  `systemctl --user daemon-reload`,
  `systemctl --user enable --now adrop`. Прежняя установка `make install`/
  `make app-install` в `~/.local` заслоняет пакет (`~/.local/bin` раньше в
  `PATH`, юнит в `~/.config/systemd/user` перекрывает пакетный): сначала
  `make uninstall app-uninstall` (гасит демон, убирает `~/.local/bin/adrop*`,
  юнит из `~/.config/systemd/user`, окно); `~/.config/adrop` остаётся.
- `scripts/publish.sh` — на машине владельца: чистое дерево, HEAD ровно на
  теге; берёт артефакт успешного прогона на этом коммите (файл `BUILD` —
  версия и коммит), собирает APK (`make app-android` с `ADROP_VERSION`,
  `ADROP_BUILD_NAME`, `ADROP_BUILD_NUMBER`) и отказывается, если `aapt2` не
  видит в нём этих versionName и versionCode; пишет `latest.json`, создаёт
  черновик, сверяет файлы и только потом публикует. `--dry-run`
  (`make release-dry-run`) — всё, кроме вызовов `gh release`.

## Обновления

- Только по просьбе пользователя: сама программа за обновлениями в сеть не
  ходит. Выпуски — GitHub Releases публичного `shafed/adrop`; последний
  описывает `releases/latest/download/latest.json` (`version`, `code`,
  `date`, `files` с ключами `windows`, `android-arm64`, `arch`: имя файла и
  SHA-256). Имена файлов постоянные (`adrop-windows-setup.exe`,
  `adrop-android-arm64.apk`, `adrop-arch-x86_64.pkg.tar.zst`,
  `adrop-linux-amd64.tar.gz`), чтобы ссылки
  `releases/latest/download/<имя>` не устаревали.
- Платформа ПК — `update.Host.Platform()` (`internal/update/platform.go`):
  Windows → `windows`; Linux → `arch`, только если в `/etc/os-release` `ID`
  или `ID_LIKE` — `arch`, запущенный бинарник (`os.Executable` +
  `EvalSymlinks`) — ровно `/usr/bin/adrop`, есть `pkexec` и `pacman -Qo`
  знает файл (pacman спрашивается последним); иначе — имя ОС, только ссылка
  (установка `make install` в `~/.local` так и остаётся). Проверки
  подставляются в тестах.
- Версия — из тегов `vX.Y.Z`: `scripts/version.sh` печатает `X.Y.Z`, после
  тега — `X.Y.Z.rN.gHASH`, без тега — `0.0.0-dev.gHASH`. Сборки вписывают её
  в `internal/version.Version` через `-ldflags -X` (Makefile,
  `scripts/build-core.sh`, `ADROP_VERSION` переопределяет). Код версии —
  X·10⁷ + Y·10⁵ + Z·10³ + min(N, 999); непонятная версия (dev) — 0, любой
  выпуск новее. `adrop version`, `status` показывает версию демона.
- `internal/update`: проверка (новее ли выпуск, есть ли файл для этой
  платформы) и загрузка: имя и версия из latest.json — только
  `^[A-Za-z0-9][A-Za-z0-9._+-]*$` без `..`, SHA-256 — 64 hex нижним
  регистром, предел 512 МиБ; файл пишется в `<имя>.part` и получает своё имя
  только после совпадения суммы, при любой ошибке `.part` удаляется.
- ПК: IPC `update-check` (ответ `Update`: current, latest, newer,
  installable, page) и `update-download` (Windows и `arch`: путь к
  сверенному установщику или пакету в `Update.Path`, его SHA-256 из
  `latest.json` в `Update.SHA256`, кэш `adrop/update`).
  Ставит клиент, не демон: `adrop update install` на Windows стартует
  установщик отдельно от консоли с `/S /relaunch` и выходит; на `arch` —
  `pkexec /bin/sh -c <archScript> adrop-update <путь> <sha256>` (ввод и
  вывод — на терминал). Скрипт от root копирует пакет в свой `mktemp -d`,
  сверяет SHA-256 копии и ставит копию (`pacman -U`): пакет в кэше
  пользователя любой его процесс может подменить, пока спрашивается пароль;
  несовпадение — выход 65, «не установлено». Затем от пользователя, не от
  root, `systemctl --user try-restart adrop` и `is-active`: служба не
  запущена (демон стартовали иначе) — так и сказано, а не «перезапущен».
  Пакет из кэша удаляется. Код pkexec 126 — «отменено», 127 — «не
  разрешено» (или нет агента polkit), иной — ошибка pacman с последней
  строкой вывода. Окно делает то же (`app/lib/backend/arch_install.dart`,
  тот же текст скрипта — Go-тест сравнивает), затем запускает
  `/usr/bin/adrop-gui` отдельно от себя и закрывается. Клиент ставит, только
  если сам на платформе `arch` (CLI) / сам запущен как
  `/usr/lib/adrop/adrop-gui` (окно: окно из `make app-install` при демоне из
  пакета поставило бы пакет и осталось старым). Прочий Linux — ссылка на
  страницу выпуска.
- Клиент (CLI и окно) запускает установщик или пакет, только если тот
  лежит прямо в кэше обновлений (`%LOCALAPPDATA%\adrop\update`,
  `~/.cache/adrop/update`; на Linux пути сравниваются точно): ответ приходит по
  локальному порту, и чужой процесс на нём не выбирает, что запустить. Нет
  `latest.json` (404) — «выпусков ещё нет», а не голый HTTP 404. На Android
  вторая установка, пока идёт первая, отклоняется (`update-busy`).
- Проверено под wine (2026-12-07): установщик `/S` ставит файлы в
  `%LOCALAPPDATA%\Programs\adrop`, пишет `HKCU\…\Run` и запись удаления с
  версией; `adrop update` ходит в GitHub и получает 404 (выпусков нет).
  Демон без консоли теперь пишет причину остановки в `daemon.log`. Окно Linux
  на Xvfb: строка «Check for updates» в настройках, нажатие доходит до
  GitHub через демон.
- Телефон: `core.UpdateCheck()` (JSON) и `core.UpdateDownload(dir)` (путь к
  APK) с платформой `android-arm64`; версию ядру даёт `build-core.sh`, ту же,
  что APK. `make app-android`/`app-linux` передают Flutter `--build-name`
  (`scripts/version.sh`) и `--build-number` (код версии, не меньше 1:
  `internal/version/buildnumber`) — это `versionName`/`versionCode` APK.
- Android: `Updater.kt` — `updateCheck` и `updateInstall` канала
  `adrop/core`; APK из `UpdateDownload(cacheDir/update)` ставится сессией
  `PackageInstaller`, ответ системы приходит в `InstallReceiver`
  (подтверждение пользователя открывается из окна, отмена —
  `update-cancelled`). Без разрешения «установка неизвестных приложений»
  открывается его настройка и возвращается `install-permission`.
- Приложение: `Backend.updateCheck()`/`updateInstall()`. Окно ПК — через
  демон (`update-check`, `update-download`), установщик запускает само окно
  (`/S /relaunch`, отдельно от себя) и закрывается. `UpdateTile`
  (`app/lib/ui/update_tile.dart`): «Check for updates» → строка состояния;
  новее и есть установщик — «Install X»; новее без установщика (Linux) —
  страница выпуска через `xdg-open`, не открылась — адрес выделяемым
  текстом. Строка стоит первой в настройках, которые теперь открываются и
  на ПК (переключатели телефона — только на телефоне). Тесты: `app/test/` (разбор, IPC против поддельного демона на
  Unix-сокете, все состояния строки).
- Подпись: выпускной APK подписан ключом владельца (2026-12-06, RSA 4096,
  alias `adrop`, SHA-256 сертификата `a31f1941…0874a6`). `build.gradle.kts`
  берёт первый найденный файл свойств: `ADROP_ANDROID_SIGNING`,
  `app/android/key.properties`, `~/.local/share/adrop/android/signing.properties`
  (`storeFile` относительно файла, `storePassword`, `keyAlias`, `keyPassword`;
  не в git); без них — debug-ключ. Обновление ставится только поверх APK с
  той же подписью: приложение, подписанное debug-ключом, один раз удалить
  вручную. Потеря `release.jks` или пароля — конец обновлений.
- Проверено тестами с httptest (без сети). Не проверено: настоящий выпуск
  на GitHub, запуск установщика на Windows, установка APK на телефоне.
- Arch (2026-12-07): `scripts/package-arch.sh` собрал пакет на машине
  владельца, состав и RUNPATH проверены `bsdtar`/`readelf`, namcap прочитан;
  платформа, загрузка пакета демоном, установка через CLI и окно — тестами с
  подставными pkexec/systemctl. Не проверено: пакет не ставился
  (`pacman -U`), настоящий pkexec с агентом polkit, перезапуск демона и
  окна после обновления, задача `arch` в CI.

## Не проверено вживую

- Шаги 2–5 на реальных устройствах. Проверено: два демона на одной машине
  (сопряжение по коду, отправка, Reticulum через публичные хабы, прямой
  канал с host-кандидатами, очередь), окно на Xvfb (сопряжение по коду,
  Ctrl+V, текст, приём, QR, устройства), эмулятор Android против демона на
  хосте (NsdManager, сопряжение по коду, текст, файл в MediaStore,
  «Поделиться» текстом, папка через SAF).
- Не проверялось вообще: перетаскивание файлов в окно, выбор файлов и
  снимок камерой на телефоне, сканирование QR камерой, приём при закрытом
  приложении и расход батареи (шаг 4), NAT/мобильный интернет/symmetric NAT
  (шаг 3), два телефона.
