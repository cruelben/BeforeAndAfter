# Confronto stato sistema

- **Fotografia PRIMA**: 2026-12-29T14:57:33+01:00 (etichetta: istantanea) - `foto_20261229_145733_istantanea.json`
- **Fotografia DOPO**: 2026-12-29T19:10:35+01:00 (etichetta: istantanea) - `foto_20261229_191035_istantanea.json`
- **Intervallo tra le due fotografie**: 4 ore 13 minuti
- **Esecuzione come amministratore**: si

## In breve

| Sezione | Nuovi | Rimossi | Modificati |
|---|---:|---:|---:|
| Connessioni TCP esterne | 2 | 12 | 0 |
| Porte in ascolto (TCP e UDP) | 9 | 16 | 4 |
| Processi | 5 | 3 | 0 |
| Servizi di Windows | 24 | 24 | 5 |
| Attivita' pianificate | 0 | 0 | 0 |
| Avvio automatico | 0 | 0 | 0 |
| Registro di sistema (chiavi sorvegliate) | 0 | 0 | 0 |
| Regole del firewall (consentite, legate a un programma) | 0 | 0 | 0 |
| Estensioni del browser | 3 | 0 | 1 |
| Tracce di esecuzione | 6 | 0 | 34 |

## Da guardare per prime

Voci nuove, modificate o ancora presenti che meritano un controllo. L'ordine segue le sezioni del report.

- Nuovo - Estensioni del browser: Chrome Profile 49:  (ggaabchcecdbomdcnbahdfddfikjmphe)
- Nuovo - Estensioni del browser: Chrome Profile 49:  (ghbmnnjooekpmoecnnnilnnbdlolhkhi)
- Nuovo - Estensioni del browser: Chrome Profile 49:  (nmmhkkegccagdldgiimedpiccmgmieda)
- Modificato - Estensioni del browser: Chrome | Default | nmmicjeknamkfloonkhhcjmomieiodli - Percorso: 'C:\Users\Utente\AppData\Local\Google\Chrome\User Data\Default\Extensions\nmmicjeknamkfloonkhhcjmomieiodli\2.5.0_0' -> 'C:\Users\Utente\AppData\Local\Google\Chrome\User Data\Default\Extensions\nmmicjeknamkfloonkhhcjmomieiodli\2.7.0_0'

Legenda del verdetto: **OK** = firma digitale valida e publisher conosciuto; **DA VERIFICARE** = nessuna firma valida o file in cartelle poco sicure (Temp, Download, AppData) o file non trovato; **SOSPETTO** = nome noto di tool di attivazione, oppure nessuna firma valida in cartella poco sicura; **N/D** = non valutabile.

---

## Connessioni TCP esterne

### Nuovi (2)

| Processo | Indirizzo remoto | Porta remota | Porta locale | Percorso | Firma | Verdetto |
| --- | --- | --- | --- | --- | --- | --- |
| chrome.exe | 142.251.168.188 | 5228 | 23388 | C:\Program Files\Google\Chrome\Application\chrome.exe | Valid | OK |
| svchost.exe | 4.207.247.137 | 443 | 1547 | C:\WINDOWS\system32\svchost.exe | Valid | OK |

### Rimossi (12)

| Processo | Percorso | Indirizzo remoto | Porta remota | Protocollo | Verdetto |
| --- | --- | --- | --- | --- | --- |
| bun.exe | C:\Users\Utente\AppData\Local\Programs\@codebufffreebuff-desktop\resources\bun\bun.exe | 104.21.72.155 | 443 | TCP | OK (whitelist) |
| bun.exe | C:\Users\Utente\AppData\Local\Programs\@codebufffreebuff-desktop\resources\bun\bun.exe | 172.67.152.114 | 443 | TCP | OK (whitelist) |
| bun.exe | C:\Users\Utente\AppData\Local\Programs\@codebufffreebuff-desktop\resources\bun\bun.exe | 188.114.96.7 | 443 | TCP | OK (whitelist) |
| chrome.exe | C:\Program Files\Google\Chrome\Application\chrome.exe | 142.250.110.188 | 5228 | TCP | OK |
| chrome.exe | C:\Program Files\Google\Chrome\Application\chrome.exe | 165.227.112.217 | 443 | TCP | OK |
| chrome.exe | C:\Program Files\Google\Chrome\Application\chrome.exe | 3.173.21.63 | 443 | TCP | OK |
| Freebuff.exe | C:\Users\Utente\AppData\Local\Programs\@codebufffreebuff-desktop\Freebuff.exe | 104.21.72.155 | 443 | TCP | OK (whitelist) |
| Freebuff.exe | C:\Users\Utente\AppData\Local\Programs\@codebufffreebuff-desktop\Freebuff.exe | 188.114.96.7 | 443 | TCP | OK (whitelist) |
| MpDefenderCoreService.exe | N/A | 52.182.143.212 | 443 | TCP | N/D |
| MsMpEng.exe | N/A | 48.209.109.37 | 443 | TCP | N/D |
| svchost.exe | C:\WINDOWS\system32\svchost.exe | 20.190.181.0 | 443 | TCP | OK |
| svchost.exe | C:\WINDOWS\system32\svchost.exe | 4.207.247.138 | 443 | TCP | OK |

## Porte in ascolto (TCP e UDP)

### Nuovi (9)

| Protocollo | Indirizzo | Porta | Processo | Percorso | Firma | Verdetto |
| --- | --- | --- | --- | --- | --- | --- |
| UDP | :: | 51323 | svchost.exe | C:\WINDOWS\system32\svchost.exe | Valid | OK |
| UDP | :: | 62153 | svchost.exe | C:\WINDOWS\system32\svchost.exe | Valid | OK |
| UDP | :: | 62560 | svchost.exe | C:\WINDOWS\system32\svchost.exe | Valid | OK |
| UDP | ::1 | 49528 | svchost.exe | C:\WINDOWS\system32\svchost.exe | Valid | OK |
| UDP | 0.0.0.0 | 57552 | DCGAME.EXE | C:\Users\Public\Daybreak Game Company\Installed Games\DC Universe Online\Unreal3\Binaries\Win64\DCGAME.EXE | Unsigned | OK (whitelist) |
| UDP | 0.0.0.0 | 62559 | svchost.exe | C:\WINDOWS\system32\svchost.exe | Valid | OK |
| UDP | 127.0.0.1 | 49530 | svchost.exe | C:\WINDOWS\system32\svchost.exe | Valid | OK |
| UDP | 192.168.1.146 | 49529 | svchost.exe | C:\WINDOWS\system32\svchost.exe | Valid | OK |
| UDP | fe80::3abc:e068:38b7:3084%10 | 49527 | svchost.exe | C:\WINDOWS\system32\svchost.exe | Valid | OK |

### Rimossi (16)

| Protocollo | Indirizzo | Porta | Verdetto |
| --- | --- | --- | --- |
| TCP | 127.0.0.1 | 4229 | OK (whitelist) |
| TCP | 127.0.0.1 | 18392 | OK (whitelist) |
| TCP | 127.0.0.1 | 18393 | OK (whitelist) |
| TCP | 127.0.0.1 | 18394 | OK (whitelist) |
| UDP | :: | 58343 | OK |
| UDP | :: | 59444 | OK |
| UDP | :: | 59446 | OK |
| UDP | ::1 | 63883 | OK |
| UDP | 0.0.0.0 | 51777 | OK |
| UDP | 0.0.0.0 | 51855 | OK |
| UDP | 0.0.0.0 | 59445 | OK |
| UDP | 0.0.0.0 | 64377 | OK |
| UDP | 0.0.0.0 | 64830 | OK |
| UDP | 127.0.0.1 | 63885 | OK |
| UDP | 192.168.1.146 | 63884 | OK |
| UDP | fe80::3abc:e068:38b7:3084%10 | 63882 | OK |

### Modificati (4)

| Identificativo | Campo | Prima | Dopo |
| --- | --- | --- | --- |
| UDP \| :: \| 5353 | Percorso | C:\Program Files\Google\Chrome\Application\chrome.exe | C:\WINDOWS\system32\svchost.exe |
| UDP \| :: \| 5353 | Processo | chrome.exe | svchost.exe |
| UDP \| 0.0.0.0 \| 5353 | Percorso | C:\Program Files\Google\Chrome\Application\chrome.exe | C:\WINDOWS\system32\svchost.exe |
| UDP \| 0.0.0.0 \| 5353 | Processo | chrome.exe | svchost.exe |

## Processi

### Nuovi (5)

| Nome | PID | Percorso | Firma | Publisher | Verdetto | Riga di comando |
| --- | --- | --- | --- | --- | --- | --- |
| Notepad.exe | 4960 | C:\Program Files\WindowsApps\Microsoft.WindowsNotepad_11.2609.11.0_x64__8wekyb3d8bbwe\Notepad\Notepad.exe | Valid | Microsoft Corporation | OK | "C:\Program Files\WindowsApps\Microsoft.WindowsNotepad_11.2609.11.0_x64__8wekyb3d8bbwe\Notepad\Notepad.exe" |
| CRASHPAD_HANDLER.EXE | 1244 | C:\Users\Public\Daybreak Game Company\Installed Games\DC Universe Online\Unreal3\Binaries\Win64\crashpad_handler.exe | Unsigned | N/A | OK (whitelist) | "C:\Users\Public\Daybreak Game Company\Installed Games\DC Universe Online\Unreal3\Binaries\Win64\crashpad_handler.exe" "--database=C:\Users\Public\Daybreak Game Company\Installed Games\DC Universe Online\Unreal3\Binaries\Win64\Crashpad\\" "--metrics-dir=C:\Users\Public\Daybreak Game Company\Installed Games\DC Universe Online\Unreal3\Binaries\Win64\Crashpad\\" --url=https://submit.backtrace.io/dbg/a8aae78ebe58233b4e4fc27cf92417e5777d6cf04912bbb76e2f86e072a600e8/minidump "--annotation=app.name=DCU... |
| DCGAME.EXE | 10736 | C:\Users\Public\Daybreak Game Company\Installed Games\DC Universe Online\Unreal3\Binaries\Win64\DCGAME.EXE | Unsigned | N/A | OK (whitelist) | DCGAME.EXE -installed -language=it_IT -sessiontype=31 -sessionid=S?04J8cgLImYedH8 -commerceSessionID=Sn0QGq?JHc8294Pm -recapserverip=recap.daybreakgames.com -loginserver=69.174.192.120:7775-7778,69.174.192.121:7775-7778,69.174.192.122:7775-7778,69.174.192.123:7775-7778,69.174.192.124:7775-7778,69.174.192.125:7775-7778,69.174.192.126:7775-7778,69.174.192.127:7775-7778,69.174.192.128:7775-7778,69.174.192.129:7775-7778 |
| ShellExperienceHost.exe | 10320 | C:\WINDOWS\SystemApps\ShellExperienceHost_cw5n1h2txyewy\ShellExperienceHost.exe | Valid | Microsoft Windows | OK | "C:\WINDOWS\SystemApps\ShellExperienceHost_cw5n1h2txyewy\ShellExperienceHost.exe" -ServerName:App.AppXtk181tbxbce2qsex02s8tw7hfxa9xb3t.mca |
| DefenderAiPlatformHost.exe | 8316 | N/A | N/A | N/A | N/D |  |

### Rimossi (3)

| Percorso | Nome | Verdetto |
| --- | --- | --- |
| C:\Users\Utente\AppData\Local\Programs\@codebufffreebuff-desktop\Freebuff.exe | Freebuff.exe | OK (whitelist) |
| C:\Users\Utente\AppData\Local\Programs\@codebufffreebuff-desktop\resources\bun\bun.exe | bun.exe | OK (whitelist) |
| N/A | sppsvc.exe | N/D |

## Servizi di Windows

### Nuovi (24)

| Nome | Nome visualizzato | Stato | Avvio | Percorso | Firma | Verdetto |
| --- | --- | --- | --- | --- | --- | --- |
| AarSvc_7f863 | Agent Activation Runtime_7f863 | Stopped | Manual | C:\WINDOWS\system32\svchost.exe -k AarSvcGroup -p | Valid | OK |
| BcastDVRUserService_7f863 | Servizio utente Broadcast e Game DVR_7f863 | Stopped | Manual | C:\WINDOWS\system32\svchost.exe -k BcastDVRUserService | Valid | OK |
| BluetoothUserService_7f863 | Servizio di supporto utente Bluetooth_7f863 | Stopped | Manual | C:\WINDOWS\system32\svchost.exe -k BthAppGroup -p | Valid | OK |
| CaptureService_7f863 | CaptureService_7f863 | Stopped | Manual | C:\WINDOWS\system32\svchost.exe -k LocalService -p | Valid | OK |
| cbdhsvc_7f863 | Servizio utente degli Appunti_7f863 | Running | Auto | C:\WINDOWS\system32\svchost.exe -k ClipboardSvcGroup -p | Valid | OK |
| CDPUserSvc_7f863 | Servizio utente piattaforma dispositivi connessi_7f863 | Running | Auto | C:\WINDOWS\system32\svchost.exe -k UnistackSvcGroup | Valid | OK |
| CloudBackupRestoreSvc_7f863 | Servizio di backup e ripristino nel cloud_7f863 | Stopped | Manual | C:\WINDOWS\system32\svchost.exe -k UnistackSvcGroup | Valid | OK |
| ConsentUxUserSvc_7f863 | Servizi utente ConsentUX_7f863 | Stopped | Manual | C:\WINDOWS\system32\svchost.exe -k DevicesFlow | Valid | OK |
| CredentialEnrollmentManagerUserSvc_7f863 | CredentialEnrollmentManagerUserSvc_7f863 | Stopped | Manual | C:\WINDOWS\system32\CredentialEnrollmentManager.exe | Valid | OK |
| DeviceAssociationBrokerSvc_7f863 | DeviceAssociationBroker_7f863 | Stopped | Manual | C:\WINDOWS\system32\svchost.exe -k DevicesFlow -p | Valid | OK |
| DevicePickerUserSvc_7f863 | DevicePicker_7f863 | Stopped | Manual | C:\WINDOWS\system32\svchost.exe -k DevicesFlow | Valid | OK |
| DevicesFlowUserSvc_7f863 | DevicesFlow_7f863 | Running | Manual | C:\WINDOWS\system32\svchost.exe -k DevicesFlow | Valid | OK |
| MessagingService_7f863 | MessagingService_7f863 | Stopped | Manual | C:\WINDOWS\system32\svchost.exe -k UnistackSvcGroup | Valid | OK |
| NPSMSvc_7f863 | Riproduzione del servizio Gestione sessioni in corso_7f863 | Running | Manual | C:\WINDOWS\system32\svchost.exe -k LocalService -p | Valid | OK |
| OneSyncSvc_7f863 | Sincronizza host_7f863 | Stopped | Manual | C:\WINDOWS\system32\svchost.exe -k UnistackSvcGroup | Valid | OK |
| P9RdrService_7f863 | P9RdrService_7f863 | Stopped | Manual | C:\WINDOWS\system32\svchost.exe -k P9RdrService -p | Valid | OK |
| PenService_7f863 | PenService_7f863 | Stopped | Manual | C:\WINDOWS\system32\svchost.exe -k PenService | Valid | OK |
| PimIndexMaintenanceSvc_7f863 | Dati contatti_7f863 | Stopped | Manual | C:\WINDOWS\system32\svchost.exe -k UnistackSvcGroup | Valid | OK |
| PrintWorkflowUserSvc_7f863 | PrintWorkflow_7f863 | Stopped | Manual | C:\WINDOWS\system32\svchost.exe -k PrintWorkflow | Valid | OK |
| UdkUserSvc_7f863 | Servizio utente UDK_7f863 | Running | Manual | C:\WINDOWS\system32\svchost.exe -k UdkSvcGroup | Valid | OK |
| UnistoreSvc_7f863 | Archiviazione dati utente_7f863 | Stopped | Manual | C:\WINDOWS\System32\svchost.exe -k UnistackSvcGroup | Valid | OK |
| UserDataSvc_7f863 | Accesso dati utente_7f863 | Stopped | Manual | C:\WINDOWS\system32\svchost.exe -k UnistackSvcGroup | Valid | OK |
| webthreatdefusersvc_7f863 | Servizio utente di Web Threat Defense_7f863 | Running | Auto | C:\WINDOWS\system32\svchost.exe -k LocalSystemNetworkRestricted -p | Valid | OK |
| WpnUserService_7f863 | Servizio utente notifica Push Windows_7f863 | Running | Auto | C:\WINDOWS\system32\svchost.exe -k UnistackSvcGroup | Valid | OK |

### Rimossi (24)

| Nome | Verdetto |
| --- | --- |
| AarSvc_7f8f7 | OK |
| BcastDVRUserService_7f8f7 | OK |
| BluetoothUserService_7f8f7 | OK |
| CaptureService_7f8f7 | OK |
| cbdhsvc_7f8f7 | OK |
| CDPUserSvc_7f8f7 | OK |
| CloudBackupRestoreSvc_7f8f7 | OK |
| ConsentUxUserSvc_7f8f7 | OK |
| CredentialEnrollmentManagerUserSvc_7f8f7 | OK |
| DeviceAssociationBrokerSvc_7f8f7 | OK |
| DevicePickerUserSvc_7f8f7 | OK |
| DevicesFlowUserSvc_7f8f7 | OK |
| MessagingService_7f8f7 | OK |
| NPSMSvc_7f8f7 | OK |
| OneSyncSvc_7f8f7 | OK |
| P9RdrService_7f8f7 | OK |
| PenService_7f8f7 | OK |
| PimIndexMaintenanceSvc_7f8f7 | OK |
| PrintWorkflowUserSvc_7f8f7 | OK |
| UdkUserSvc_7f8f7 | OK |
| UnistoreSvc_7f8f7 | OK |
| UserDataSvc_7f8f7 | OK |
| webthreatdefusersvc_7f8f7 | OK |
| WpnUserService_7f8f7 | OK |

### Modificati (5)

| Identificativo | Campo | Prima | Dopo |
| --- | --- | --- | --- |
| InstallService | Stato | Stopped | Running |
| PushToInstall | Stato | Start Pending | Stopped |
| sppsvc | Stato | Running | Stopped |
| SstpSvc | Stato | Stopped | Running |
| wlidsvc | Stato | Running | Stopped |

## Estensioni del browser

### Nuovi (3)

| Browser | Profilo | Id | Nome | Percorso |
| --- | --- | --- | --- | --- |
| Chrome | Profile 49 | ggaabchcecdbomdcnbahdfddfikjmphe |  | C:\Users\Utente\AppData\Local\Google\Chrome\User Data\Profile 49\Extensions\ggaabchcecdbomdcnbahdfddfikjmphe\3.3.9_0 |
| Chrome | Profile 49 | ghbmnnjooekpmoecnnnilnnbdlolhkhi |  | C:\Users\Utente\AppData\Local\Google\Chrome\User Data\Profile 49\Extensions\ghbmnnjooekpmoecnnnilnnbdlolhkhi\1.113.1_0 |
| Chrome | Profile 49 | nmmhkkegccagdldgiimedpiccmgmieda |  | C:\Users\Utente\AppData\Local\Google\Chrome\User Data\Profile 49\Extensions\nmmhkkegccagdldgiimedpiccmgmieda\1.0.0.6_0 |

### Modificati (1)

| Identificativo | Campo | Prima | Dopo |
| --- | --- | --- | --- |
| Chrome \| Default \| nmmicjeknamkfloonkhhcjmomieiodli | Percorso | C:\Users\Utente\AppData\Local\Google\Chrome\User Data\Default\Extensions\nmmicjeknamkfloonkhhcjmomieiodli\2.5.0_0 | C:\Users\Utente\AppData\Local\Google\Chrome\User Data\Default\Extensions\nmmicjeknamkfloonkhhcjmomieiodli\2.7.0_0 |

## Tracce di esecuzione

### Nuovi (6)

| Tipo | Voce | Dettaglio | Quando | Verdetto |
| --- | --- | --- | --- | --- |
| UserAssist | {6D809377-6AF0-444B-8957-A3773F02200E}\PDF24\pdf24-Creator.exe | esecuzioni: 0 |  | N/D |
| UserAssist | {6D809377-6AF0-444B-8957-A3773F02200E}\PDF24\pdf24-Toolbox.exe | esecuzioni: 1 | 2026-12-29 15:56:34 | N/D |
| UserAssist | Ashampoo.DriverUpdater | esecuzioni: 1 | 2026-12-29 15:55:48 | N/D |
| UserAssist | C:\Users\Public\Desktop\Ashampoo Driver Updater.lnk | esecuzioni: 1 | 2026-12-29 15:55:48 | N/D |
| UserAssist | C:\Users\Public\Desktop\PDF24 Toolbox.lnk | esecuzioni: 1 | 2026-12-29 15:56:34 | N/D |
| UserAssist | Chrome.UserData.Profile49 | esecuzioni: 0 |  | N/D |

### Modificati (34)

| Identificativo | Campo | Prima | Dopo |
| --- | --- | --- | --- |
| UserAssist \| {6D809377-6AF0-444B-8957-A3773F02200E}\WindowsApps\Microsoft.WindowsNotepad_11.2609.11.0_x64__8wekyb3d8bbwe\Notepad\Notepad.exe | Dettaglio | esecuzioni: 4 | esecuzioni: 6 |
| UserAssist \| {6D809377-6AF0-444B-8957-A3773F02200E}\WindowsApps\Microsoft.WindowsNotepad_11.2609.11.0_x64__8wekyb3d8bbwe\Notepad\Notepad.exe | Quando | 2026-12-29 13:51:31 | 2026-12-29 18:52:05 |
| UserAssist \| {7C5A40EF-A0FB-4BFC-874A-C0F2E0B9FA8E}\FastStone Capture\FSCapture.exe | Dettaglio | esecuzioni: 19 | esecuzioni: 22 |
| UserAssist \| {7C5A40EF-A0FB-4BFC-874A-C0F2E0B9FA8E}\FastStone Capture\FSCapture.exe | Quando | 2026-12-29 14:34:25 | 2026-12-29 18:21:36 |
| UserAssist \| {9E3995AB-1F9C-4F13-B827-48B24B6C7174}\TaskBar\FastStone Capture.lnk | Dettaglio | esecuzioni: 19 | esecuzioni: 22 |
| UserAssist \| {9E3995AB-1F9C-4F13-B827-48B24B6C7174}\TaskBar\FastStone Capture.lnk | Quando | 2026-12-29 14:34:25 | 2026-12-29 18:21:36 |
| UserAssist \| {9E3995AB-1F9C-4F13-B827-48B24B6C7174}\TaskBar\Google Chrome.lnk | Dettaglio | esecuzioni: 27 | esecuzioni: 36 |
| UserAssist \| {9E3995AB-1F9C-4F13-B827-48B24B6C7174}\TaskBar\Google Chrome.lnk | Quando | 2026-12-29 14:28:38 | 2026-12-29 18:49:30 |
| UserAssist \| C:\Users\Public\Daybreak Game Company\Installed Games\DC Universe Online\LaunchPad.exe | Dettaglio | esecuzioni: 3 | esecuzioni: 5 |
| UserAssist \| C:\Users\Public\Daybreak Game Company\Installed Games\DC Universe Online\LaunchPad.exe | Quando | 2026-12-28 15:40:01 | 2026-12-29 18:32:03 |
| UserAssist \| C:\Users\Utente\Desktop\Antigravity.lnk | Dettaglio | esecuzioni: 9 | esecuzioni: 11 |
| UserAssist \| C:\Users\Utente\Desktop\Antigravity.lnk | Quando | 2026-12-29 13:22:12 | 2026-12-29 18:49:10 |
| UserAssist \| C:\Users\Utente\Desktop\DC Universe Online.lnk | Dettaglio | esecuzioni: 3 | esecuzioni: 5 |
| UserAssist \| C:\Users\Utente\Desktop\DC Universe Online.lnk | Quando | 2026-12-28 15:40:01 | 2026-12-29 18:32:03 |
| UserAssist \| C:\Users\Utente\Desktop\Freebuff.lnk | Dettaglio | esecuzioni: 10 | esecuzioni: 12 |
| UserAssist \| C:\Users\Utente\Desktop\Freebuff.lnk | Quando | 2026-12-29 14:34:40 | 2026-12-29 18:45:19 |
| UserAssist \| C:\Users\Utente\Desktop\Veezie.st.lnk | Dettaglio | esecuzioni: 2 | esecuzioni: 3 |
| UserAssist \| C:\Users\Utente\Desktop\Veezie.st.lnk | Quando | 2026-12-28 23:30:39 | 2026-12-29 15:57:42 |
| UserAssist \| Chrome | Dettaglio | esecuzioni: 31 | esecuzioni: 40 |
| UserAssist \| Chrome | Quando | 2026-12-29 14:28:38 | 2026-12-29 18:49:30 |
| UserAssist \| com.freebuff.desktop | Dettaglio | esecuzioni: 10 | esecuzioni: 12 |
| UserAssist \| com.freebuff.desktop | Quando | 2026-12-29 14:34:40 | 2026-12-29 18:45:19 |
| UserAssist \| com.google.antigravity | Dettaglio | esecuzioni: 9 | esecuzioni: 11 |
| UserAssist \| com.google.antigravity | Quando | 2026-12-29 13:22:12 | 2026-12-29 18:49:10 |
| UserAssist \| D:\lab_codes\varie\avvia.bat | Dettaglio | esecuzioni: 30 | esecuzioni: 37 |
| UserAssist \| D:\lab_codes\varie\avvia.bat | Quando | 2026-12-29 14:55:02 | 2026-12-29 19:10:25 |
| UserAssist \| D:\u    - Copia - Copia - Copia.bat | Dettaglio | esecuzioni: 3 | esecuzioni: 4 |
| UserAssist \| D:\u    - Copia - Copia - Copia.bat | Quando | 2026-12-29 00:04:50 | 2026-12-29 16:09:05 |
| UserAssist \| Microsoft.WindowsNotepad_8wekyb3d8bbwe!App | Dettaglio | esecuzioni: 76 | esecuzioni: 92 |
| UserAssist \| Microsoft.WindowsNotepad_8wekyb3d8bbwe!App | Quando | 2026-12-29 14:26:53 | 2026-12-29 18:52:05 |
| UserAssist \| st.veezie.desktop | Dettaglio | esecuzioni: 2 | esecuzioni: 3 |
| UserAssist \| st.veezie.desktop | Quando | 2026-12-28 23:30:39 | 2026-12-29 15:57:42 |
| UserAssist \| U:\p\scarica_video.bat | Dettaglio | esecuzioni: 4 | esecuzioni: 5 |
| UserAssist \| U:\p\scarica_video.bat | Quando | 2026-12-29 00:05:30 | 2026-12-29 16:09:25 |

---

_Confronto generato da stato-sistema.ps1. Una fotografia mostra solo il momento in cui e' stata scattata: connessioni molto brevi possono non comparire in nessuna delle due. Il report e' un aiuto per l'analisi, non un antivirus._

