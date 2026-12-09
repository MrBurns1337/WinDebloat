# WinDebloat

Windows 10/11 entrümpeln – mit grafischer Oberfläche, Simulationsmodus und Rückgängig-Funktion.

## Starten

Doppelklick auf **`Start-WinDebloat.bat`**. Das Tool fragt per UAC nach Administratorrechten.

## Was es kann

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

## Sicherheit

- **Nur simulieren**: protokolliert, was passieren würde, ohne etwas zu ändern.
- **Wiederherstellungspunkt** wird vor den Änderungen erstellt (Computerschutz muss aktiv sein; Windows erlaubt standardmäßig nur einen pro 24 h).
- **Rückgängig**: Jeder Registry-Wert, Dienst-Starttyp und jede Aufgabe wird vor der Änderung in `backup.json` gesichert und lässt sich wiederherstellen. Löschst du `backup.json`, geht diese Möglichkeit verloren.
- **Entfernte Apps** lassen sich nicht über „Rückgängig“ zurückholen, aber jederzeit im Microsoft Store neu installieren.
- Microsoft Store, Edge, Fotos, Rechner, Terminal usw. werden nie angefasst.

Protokoll: `WinDebloat.log` im selben Ordner.

## Test ohne Adminrechte

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\WinDebloat.ps1 -SelfTest
```

Simuliert die empfohlene Auswahl (ohne Fenster) und gibt das Protokoll in der Konsole aus.
