# WinDebloat

[Deutsch](#deutsch) · [English](#english)

<a id="deutsch"></a>

## Deutsch

Windows 10/11 entrümpeln – mit grafischer Oberfläche, Simulationsmodus und Rückgängig-Funktion.

### Starten

Doppelklick auf **`Start-WinDebloat.bat`**. Das Tool fragt per UAC nach Administratorrechten.

### Was es kann

| Tab | Inhalt |
|---|---|
| **Apps** | Entfernt vorinstallierte Apps (News, Wetter, Solitaire, Clipchamp, Copilot, Candy Crush, TikTok …) für alle Benutzer und verhindert die Vorinstallation für neue Konten. Angezeigt werden nur Apps, die wirklich installiert sind. |
| **Datenschutz** | Telemetrie minimieren, Werbe-ID, Aktivitätsverlauf, Feedback-Anfragen, Online-Spracherkennung |
| **Werbung & Vorschläge** | Startmenü-Vorschläge, stille Werbe-App-Installationen, Sperrbildschirm-Tipps, OneDrive-Werbung im Explorer, „Gerät fertig einrichten“-Bildschirm |
| **KI & Suche** | Bing-Websuche im Startmenü, Suchhighlights, Copilot, Recall, Widgets |
| **Oberfläche** | Dateiendungen, versteckte Dateien, klassisches Kontextmenü, Taskleiste links, „Task beenden“, dunkler Modus, Sekunden in der Uhr, Einrastfunktion-Abfrage, Mausbeschleunigung u. a. |
| **System & Updates** | Kein Auto-Neustart bei angemeldetem Benutzer, keine Update-Verteilung an fremde PCs, keine Treiber über Windows Update, Schnellstart aus, lange Dateipfade |
| **Hintergrund** | Edge nicht im Hintergrund vorladen, Store-Apps im Hintergrund, „Geräteübergreifend fortsetzen“, Druckwarteschlange, Autostart-Verzögerung |
| **Autostart** | Listet alle Programme, die beim Anmelden starten, und deaktiviert sie wie der Task-Manager (Programm bleibt installiert) |
| **Dienste & Aufgaben** | Telemetrie-Dienste (DiagTrack), geplante Telemetrie-Aufgaben, Demo-Dienst, Fehlerberichterstattung |

„**Empfohlen**“ wählt eine sichere Auswahl. Xbox-Apps, Smartphone-Link, Outlook usw. sind bewusst *nicht* vorausgewählt.
Ein grünes „✓ bereits aktiv“ zeigt Einstellungen, die schon gesetzt sind.

### Sicherheit

- **Nur simulieren**: protokolliert, was passieren würde, ohne etwas zu ändern.
- **Wiederherstellungspunkt** wird vor den Änderungen erstellt (Computerschutz muss aktiv sein; Windows erlaubt standardmäßig nur einen pro 24 h).
- **Rückgängig**: Jeder Registry-Wert, Dienst-Starttyp und jede Aufgabe wird vor der Änderung in `backup.json` gesichert und lässt sich wiederherstellen. Löschst du `backup.json`, geht diese Möglichkeit verloren.
- **Entfernte Apps** lassen sich nicht über „Rückgängig“ zurückholen, aber jederzeit im Microsoft Store neu installieren.
- Microsoft Store, Edge, Fotos, Rechner, Terminal usw. werden nie angefasst.

Protokoll: `WinDebloat.log` im selben Ordner.

### Test ohne Adminrechte

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\WinDebloat.ps1 -SelfTest
```

Simuliert die empfohlene Auswahl (ohne Fenster) und gibt das Protokoll in der Konsole aus.

### Lizenz

MIT – siehe [LICENSE](LICENSE).

---

<a id="english"></a>

## English

Declutter Windows 10/11 – with a graphical interface, a dry-run mode and undo.

### Getting started

Double-click **`Start-WinDebloat.bat`**. The tool asks for administrator rights via UAC.

### What it does

| Tab | Contents |
|---|---|
| **Apps** | Removes preinstalled apps (News, Weather, Solitaire, Clipchamp, Copilot, Candy Crush, TikTok …) for all users and prevents them from being preinstalled for new accounts. Only apps that are actually installed are shown. |
| **Privacy** | Minimize telemetry, advertising ID, activity history, feedback requests, online speech recognition |
| **Ads & suggestions** | Start menu suggestions, silent installs of promoted apps, lock screen tips, OneDrive ads in Explorer, the "Finish setting up your device" screen |
| **AI & search** | Bing web search in the Start menu, search highlights, Copilot, Recall, Widgets |
| **Interface** | File extensions, hidden files, classic context menu, left-aligned taskbar, "End task", dark mode, seconds in the clock, Sticky Keys prompt, mouse acceleration and more |
| **System & updates** | No automatic restart while a user is signed in, no update sharing with other PCs, no drivers via Windows Update, Fast Startup off, long file paths |
| **Background** | Don't preload Edge in the background, Store apps in the background, "Continue across devices", print spooler, startup delay |
| **Startup** | Lists every program that starts at sign-in and disables it the way Task Manager does (the program stays installed) |
| **Services & tasks** | Telemetry services (DiagTrack), scheduled telemetry tasks, retail demo service, error reporting |

"**Recommended**" picks a safe selection. Xbox apps, Phone Link, Outlook etc. are deliberately *not* preselected.
A green "✓ already active" marks settings that are already in place.

### Safety

- **Simulate only**: logs what would happen without changing anything.
- A **restore point** is created before any changes (System Protection must be enabled; by default Windows allows only one every 24 h).
- **Undo**: every registry value, service start type and scheduled task is saved to `backup.json` before it is changed and can be restored. If you delete `backup.json`, you lose this option.
- **Removed apps** can't be brought back with "Undo", but you can reinstall them from the Microsoft Store at any time.
- Microsoft Store, Edge, Photos, Calculator, Terminal etc. are never touched.

Log: `WinDebloat.log` in the same folder.

### Testing without admin rights

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\WinDebloat.ps1 -SelfTest
```

Simulates the recommended selection (without a window) and prints the log to the console.

> **Note:** the interface of the tool itself is in German.

### License

MIT – see [LICENSE](LICENSE).
