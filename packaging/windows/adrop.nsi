; The adrop installer for Windows: per user, no administrator rights.
;
;   makensis -DVERSION=0.2.0 -DFILEVERSION=0.2.0.0 -DSTAGE=<dir> -DOUTFILE=<setup.exe> adrop.nsi
;
; Built on Linux by scripts/package-windows.sh, which fills STAGE with
; adrop.exe, adrop-daemon.exe, adrop.ico, window\ (the Flutter window bundle:
; adrop-gui.exe, its DLLs and data\) and the two lists of the bundle's
; top-level entries, bundle-install.nsh and bundle-uninstall.nsh.
;
; Installs into %LOCALAPPDATA%\Programs\adrop: the CLI, the daemon and the
; window side by side (a bare `adrop` opens adrop-gui.exe next to it). The
; keys and devices in %AppData%\adrop are never touched, also not on removal.
;
;   adrop-windows-setup.exe /S              silent install or update
;   adrop-windows-setup.exe /S /relaunch    the same, then open the window
;                                           (the in-app updater)
;   uninstall.exe /S                        silent removal

Unicode true
Target amd64-unicode
SetCompressor /SOLID lzma
RequestExecutionLevel user
ManifestDPIAware true

!ifndef VERSION
  !error "VERSION is required: makensis -DVERSION=X.Y.Z"
!endif
!ifndef STAGE
  !error "STAGE is required: the directory scripts/package-windows.sh prepares"
!endif
!ifndef FILEVERSION
  !define FILEVERSION "0.0.0.0"
!endif
!ifndef OUTFILE
  !define OUTFILE "adrop-windows-setup.exe"
!endif

!define PRODUCT "adrop"
!define UNINSTKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\adrop"
; The same key and value name as `adrop autostart on|off`
; (cmd/adrop/autostart_windows.go), so the CLI can still turn it off.
!define RUNKEY "Software\Microsoft\Windows\CurrentVersion\Run"
!define RUNVALUE "adrop"

Name "${PRODUCT}"
OutFile "${OUTFILE}"
InstallDir "$LOCALAPPDATA\Programs\adrop"
Icon "${STAGE}\adrop.ico"
UninstallIcon "${STAGE}\adrop.ico"
BrandingText "${PRODUCT} ${VERSION}"

!include "MUI2.nsh"
!include "FileFunc.nsh"
!include "LogicLib.nsh"

!define MUI_ICON "${STAGE}\adrop.ico"
!define MUI_UNICON "${STAGE}\adrop.ico"
!define MUI_FINISHPAGE_RUN "$INSTDIR\adrop-gui.exe"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

; The language follows Windows; no choice dialog.
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "Russian"

LangString FileBusy ${LANG_ENGLISH} "adrop is still running and its files cannot be replaced. Close adrop and run the installer again."
LangString FileBusy ${LANG_RUSSIAN} "adrop ещё работает, и его файлы нельзя заменить. Закройте adrop и запустите установщик снова."

; The Windows file version field takes four numbers: X.Y.Z and the commits
; after the tag (0 on the tag itself).
VIProductVersion "${FILEVERSION}"
VIAddVersionKey /LANG=${LANG_ENGLISH} "ProductName" "${PRODUCT}"
VIAddVersionKey /LANG=${LANG_ENGLISH} "FileDescription" "${PRODUCT} installer"
VIAddVersionKey /LANG=${LANG_ENGLISH} "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=${LANG_ENGLISH} "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=${LANG_ENGLISH} "LegalCopyright" "${PRODUCT}"

; StopAdrop: ends the window, the daemon and the CLI of THIS user before their
; files are replaced or removed (a running exe cannot be overwritten), and
; aborts with FileBusy if one of them is still locked. The USERNAME filter
; keeps other users' adrop on a shared machine alone. Wine's taskkill knows
; no /FI (it prints "Unknown or invalid command line option"), so while a
; file is still locked the kill is repeated without the filter; without
; administrator rights that reaches only this user's processes anyway.
; adrop.exe is in the list too: `adrop update install` may not have exited
; yet, and an `adrop daemon` started by hand holds adrop.exe.
!macro KillAdrop FILTER
  nsExec::ExecToLog 'taskkill.exe /F ${FILTER}/IM adrop-gui.exe'
  Pop $0
  nsExec::ExecToLog 'taskkill.exe /F ${FILTER}/IM adrop-daemon.exe'
  Pop $0
  nsExec::ExecToLog 'taskkill.exe /F ${FILTER}/IM adrop.exe'
  Pop $0
  ; The handles of a killed process close a moment after it is gone.
  Sleep 1000
!macroend

; IsLocked: $2 = 1 if a program file of $INSTDIR cannot be opened for writing.
!macro LockCheck FILE
  ${If} ${FileExists} "$INSTDIR\${FILE}"
    ClearErrors
    FileOpen $3 "$INSTDIR\${FILE}" a
    ${If} ${Errors}
      StrCpy $2 1
    ${Else}
      FileClose $3
    ${EndIf}
  ${EndIf}
!macroend
!macro IsLocked
  StrCpy $2 0
  !insertmacro LockCheck adrop.exe
  !insertmacro LockCheck adrop-daemon.exe
  !insertmacro LockCheck adrop-gui.exe
!macroend

!macro StopAdrop
  ReadEnvStr $1 USERNAME
  !insertmacro KillAdrop '/FI "USERNAME eq $1" '
  !insertmacro IsLocked
  ${If} $2 == 1
    !insertmacro KillAdrop ''
    !insertmacro IsLocked
  ${EndIf}
  ${If} $2 == 1
    MessageBox MB_ICONSTOP|MB_OK "$(FileBusy)" /SD IDOK
    Abort
  ${EndIf}
!macroend

Section "adrop" SecInstall
  SectionIn RO
  SetShellVarContext current
  ; A file that is still locked fails here, not halfway through the copy.
  !insertmacro StopAdrop

  ; Fresh install, or an update over an existing one: an update keeps the
  ; user's choice of `adrop autostart off`.
  ClearErrors
  ReadRegStr $2 HKCU "${UNINSTKEY}" "DisplayVersion"
  ${If} ${Errors}
    StrCpy $3 "fresh"
  ${Else}
    StrCpy $3 "update"
  ${EndIf}

  SetOutPath "$INSTDIR"
  SetOverwrite on
  File "${STAGE}\adrop.exe"
  File "${STAGE}\adrop-daemon.exe"
  File "${STAGE}\adrop.ico"
  ; The window bundle: adrop-gui.exe, its DLLs and data\ (a directory of the
  ; previous build is removed first, so old assets do not mix with new ones).
  !include "${STAGE}\bundle-install.nsh"
  WriteUninstaller "$INSTDIR\uninstall.exe"

  CreateShortcut "$SMPROGRAMS\adrop.lnk" "$INSTDIR\adrop-gui.exe" "" "$INSTDIR\adrop.ico" 0 SW_SHOWNORMAL "" "${PRODUCT}"

  ${If} $3 == "fresh"
    WriteRegStr HKCU "${RUNKEY}" "${RUNVALUE}" '"$INSTDIR\adrop-daemon.exe" daemon'
  ${Else}
    ClearErrors
    ReadRegStr $4 HKCU "${RUNKEY}" "${RUNVALUE}"
    ${IfNot} ${Errors}
      WriteRegStr HKCU "${RUNKEY}" "${RUNVALUE}" '"$INSTDIR\adrop-daemon.exe" daemon'
    ${EndIf}
  ${EndIf}

  WriteRegStr HKCU "${UNINSTKEY}" "DisplayName" "${PRODUCT}"
  WriteRegStr HKCU "${UNINSTKEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINSTKEY}" "Publisher" "${PRODUCT}"
  WriteRegStr HKCU "${UNINSTKEY}" "DisplayIcon" "$INSTDIR\adrop.ico"
  WriteRegStr HKCU "${UNINSTKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTKEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegStr HKCU "${UNINSTKEY}" "QuietUninstallString" '"$INSTDIR\uninstall.exe" /S'
  WriteRegStr HKCU "${UNINSTKEY}" "URLInfoAbout" "https://github.com/shafed/adrop"
  WriteRegDWORD HKCU "${UNINSTKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTKEY}" "NoRepair" 1
  ${GetSize} "$INSTDIR" "/S=0K" $5 $6 $7
  IntFmt $5 "0x%08X" $5
  WriteRegDWORD HKCU "${UNINSTKEY}" "EstimatedSize" $5

  ; The daemon comes back at once, not at the next login: an update must not
  ; leave the PC unreachable. Started here and not from the finish page: a
  ; silent install has no pages.
  Exec '"$INSTDIR\adrop-daemon.exe" daemon'

  ; /relaunch (the updater): the window the update closed opens again.
  ${GetParameters} $R0
  ClearErrors
  ${GetOptions} $R0 "/relaunch" $R1
  ${IfNot} ${Errors}
    Exec '"$INSTDIR\adrop-gui.exe"'
  ${EndIf}
SectionEnd

; --- removal ------------------------------------------------------------------

Section "Uninstall"
  SetShellVarContext current
  !insertmacro StopAdrop

  DeleteRegValue HKCU "${RUNKEY}" "${RUNVALUE}"
  Delete "$SMPROGRAMS\adrop.lnk"
  DeleteRegKey HKCU "${UNINSTKEY}"

  Delete "$INSTDIR\adrop.exe"
  Delete "$INSTDIR\adrop-daemon.exe"
  Delete "$INSTDIR\adrop.ico"
  !include "${STAGE}\bundle-uninstall.nsh"
  Delete "$INSTDIR\uninstall.exe"
  ; Only an empty directory goes: anything the user put there stays.
  SetOutPath "$TEMP"
  RMDir "$INSTDIR"
SectionEnd
