#Requires -Version 5.1
<#
.SYNOPSIS
    WinDebloat - Windows 10/11 entrümpeln: vorinstallierte Apps, Telemetrie, Werbung, KI-Funktionen.
.DESCRIPTION
    Grafisches Tool (WPF). Jede Registry-, Dienst- und Aufgabenänderung wird vor dem Anwenden in
    backup.json gesichert und kann über "Rückgängig" wiederhergestellt werden.
    Entfernte Apps lassen sich über den Microsoft Store neu installieren.
.PARAMETER SelfTest
    Startet ohne Adminrechte und ohne Fenster, simuliert die empfohlene Auswahl und gibt das Protokoll aus.
#>
[CmdletBinding()]
param([switch]$SelfTest)

# ---------------------------------------------------------------------------
# Start-Voraussetzungen: Windows PowerShell 5.1 (Appx-Modul), STA (WPF), Administrator
# ---------------------------------------------------------------------------
if (-not $SelfTest) {
    $isAdmin   = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
                    [Security.Principal.WindowsBuiltInRole]::Administrator)
    $isDesktop = $PSVersionTable.PSEdition -ne 'Core'
    $isSta     = [Threading.Thread]::CurrentThread.GetApartmentState() -eq 'STA'
    if (-not ($isAdmin -and $isDesktop -and $isSta)) {
        $psExe   = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $argList = "-NoProfile -ExecutionPolicy Bypass -STA -File `"$PSCommandPath`""
        try {
            if ($isAdmin) { Start-Process $psExe -ArgumentList $argList }
            else          { Start-Process $psExe -ArgumentList $argList -Verb RunAs }
        } catch {
            Write-Host 'WinDebloat benötigt Administratorrechte.' -ForegroundColor Red
        }
        exit
    }
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$script:ScriptDir  = $PSScriptRoot
$script:LogFile    = Join-Path $script:ScriptDir 'WinDebloat.log'
$script:BackupFile = Join-Path $script:ScriptDir 'backup.json'
$script:DryRun     = $false
$script:ErrorCount = 0
$script:Window     = $null
$script:LogBox     = $null
$script:Checks     = New-Object System.Collections.ArrayList

# ---------------------------------------------------------------------------
# Katalog: Einstellungen
# ---------------------------------------------------------------------------
function RegV([string]$Path, [string]$Name, $Value, [string]$Kind = 'DWord') {
    [pscustomobject]@{ Path = $Path; Name = $Name; Value = $Value; Kind = $Kind }
}
function T([string]$Category, [string]$Name, [string]$Desc, [bool]$Default, $Reg = @(), $Services = @(), $Tasks = @(), [switch]$Explorer) {
    [pscustomobject]@{
        Kind = 'Tweak'; Category = $Category; Name = $Name; Desc = $Desc; Default = $Default
        Reg = @($Reg); Services = @($Services); Tasks = @($Tasks); Explorer = [bool]$Explorer
    }
}

$CDM = 'HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
$ADV = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'

$Tweaks = @(
    # --- Datenschutz ---
    (T 'Datenschutz' 'Telemetrie auf Minimum' 'Diagnosedaten per Richtlinie auf das niedrigste Level (Pro: "Erforderlich", Enterprise: aus).' $true @(
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'AllowTelemetry' 0),
        (RegV 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection' 'AllowTelemetry' 0)))
    (T 'Datenschutz' 'Werbe-ID deaktivieren' 'Apps können keine personalisierte Werbung über deine Werbe-ID ausspielen.' $true @(
        (RegV 'HKCU\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 0),
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo' 'DisabledByGroupPolicy' 1)))
    (T 'Datenschutz' 'Maßgeschneiderte Erfahrungen aus' 'Microsoft nutzt Diagnosedaten nicht für personalisierte Tipps und Angebote.' $true @(
        (RegV 'HKCU\Software\Microsoft\Windows\CurrentVersion\Privacy' 'TailoredExperiencesWithDiagnosticDataEnabled' 0),
        (RegV 'HKCU\Software\Policies\Microsoft\Windows\CloudContent' 'DisableTailoredExperiencesWithDiagnosticData' 1)))
    (T 'Datenschutz' 'Aktivitätsverlauf aus' 'Windows sammelt und synchronisiert keinen Verlauf geöffneter Apps und Dateien.' $true @(
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Windows\System' 'EnableActivityFeed' 0),
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Windows\System' 'PublishUserActivities' 0),
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Windows\System' 'UploadUserActivities' 0)))
    (T 'Datenschutz' 'Feedback-Anfragen aus' 'Keine Pop-ups mehr, die nach Feedback zu Windows fragen.' $true @(
        (RegV 'HKCU\Software\Microsoft\Siuf\Rules' 'NumberOfSIUFInPeriod' 0),
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'DoNotShowFeedbackNotifications' 1)))
    (T 'Datenschutz' 'Online-Spracherkennung aus' 'Spracheingaben werden nicht zur Erkennung an Microsoft gesendet.' $true @(
        (RegV 'HKCU\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy' 'HasAccepted' 0)))
    (T 'Datenschutz' 'Sprachliste nicht an Websites senden' 'Websites erhalten deine Windows-Sprachliste nicht für lokale Inhalte.' $true @(
        (RegV 'HKCU\Control Panel\International\User Profile' 'HttpAcceptLanguageOptOut' 1)))
    (T 'Datenschutz' 'Eingabe-Personalisierung aus' 'Windows sammelt keine Tipp- und Freihanddaten (Wortschatz, Kontakte) zur "Verbesserung" der Eingabe.' $true @(
        (RegV 'HKCU\Software\Microsoft\InputPersonalization' 'RestrictImplicitInkCollection' 1),
        (RegV 'HKCU\Software\Microsoft\InputPersonalization' 'RestrictImplicitTextCollection' 1),
        (RegV 'HKCU\Software\Microsoft\InputPersonalization\TrainedDataStore' 'HarvestContacts' 0),
        (RegV 'HKCU\Software\Microsoft\Personalization\Settings' 'AcceptedPrivacyPolicy' 0)))
    (T 'Datenschutz' 'Standortdienste aus' 'Kein App-Zugriff auf deinen Standort. Nachteil: Wetter, Karten, "Mein Gerät suchen" und automatische Zeitzone gehen nicht mehr.' $false @(
        (RegV 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location' 'Value' 'Deny' 'String')))
    (T 'Datenschutz' 'App-Starts nicht protokollieren' 'Windows merkt sich nicht, welche Apps du startest (verbessert sonst Start/Suche).' $false @(
        (RegV $ADV 'Start_TrackProgs' 0)) -Explorer)

    # --- Werbung & Vorschläge ---
    (T 'Werbung & Vorschläge' 'Vorschläge im Startmenü und in den Einstellungen' 'Entfernt "empfohlene" Apps, Tipps und Werbung im Startmenü und in den Einstellungen.' $true @(
        (RegV $CDM 'SystemPaneSuggestionsEnabled' 0),
        (RegV $CDM 'SubscribedContent-338388Enabled' 0),
        (RegV $CDM 'SubscribedContent-338389Enabled' 0),
        (RegV $CDM 'SubscribedContent-338393Enabled' 0),
        (RegV $CDM 'SubscribedContent-353694Enabled' 0),
        (RegV $CDM 'SubscribedContent-353696Enabled' 0),
        (RegV $ADV 'Start_IrisRecommendations' 0)) -Explorer)
    (T 'Werbung & Vorschläge' 'Automatische Installation von Werbe-Apps verhindern' 'Stoppt das stille Nachinstallieren von Spielen und Partner-Apps (Candy Crush & Co.).' $true @(
        (RegV $CDM 'SilentInstalledAppsEnabled' 0),
        (RegV $CDM 'OemPreInstalledAppsEnabled' 0),
        (RegV $CDM 'PreInstalledAppsEnabled' 0),
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableWindowsConsumerFeatures' 1)))
    (T 'Werbung & Vorschläge' 'Tipps auf dem Sperrbildschirm aus' 'Keine "Wissenswertes"-Texte und Werbung auf dem Sperrbildschirm (Hintergrundbild bleibt).' $true @(
        (RegV $CDM 'RotatingLockScreenOverlayEnabled' 0),
        (RegV $CDM 'SubscribedContent-338387Enabled' 0)))
    (T 'Werbung & Vorschläge' 'Werbung im Explorer aus' 'Keine OneDrive-/Microsoft-365-Hinweise im Datei-Explorer.' $true @(
        (RegV $ADV 'ShowSyncProviderNotifications' 0)) -Explorer)
    (T 'Werbung & Vorschläge' '"Gerät fertig einrichten"-Bildschirm aus' 'Kein Vollbild-Assistent nach Updates, der Microsoft-Dienste bewirbt.' $true @(
        (RegV 'HKCU\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' 'ScoobeSystemSettingEnabled' 0),
        (RegV $CDM 'SubscribedContent-310093Enabled' 0)))
    (T 'Werbung & Vorschläge' 'Tipps-Benachrichtigungen aus' 'Keine Benachrichtigungen mit Tipps und Tricks zu Windows.' $true @(
        (RegV $CDM 'SoftLandingEnabled' 0)))
    (T 'Werbung & Vorschläge' 'Edge entschlacken' ('Edge ohne Shopping-Assistent, Einkaufs-/Inhaltsvorschläge, Ersteinrichtungs-Werbung und Copilot-Seitenleiste. ' +
        'Edge zeigt danach "Von Ihrer Organisation verwaltet".') $true @(
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Edge' 'EdgeShoppingAssistantEnabled' 0),
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Edge' 'ShowRecommendationsEnabled' 0),
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Edge' 'PersonalizationReportingEnabled' 0),
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Edge' 'HideFirstRunExperience' 1),
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Edge' 'HubsSidebarEnabled' 0)))
    (T 'Werbung & Vorschläge' 'Konto-Hinweise im Startmenü aus' 'Keine Aufforderungen zum Microsoft-Konto / Backup im Startmenü.' $true @(
        (RegV $ADV 'Start_AccountNotifications' 0)) -Explorer)

    # --- KI & Suche ---
    (T 'KI & Suche' 'Bing-Websuche im Startmenü aus' 'Die Startmenü-Suche durchsucht nur noch deinen PC, nicht das Web.' $true @(
        (RegV 'HKCU\Software\Policies\Microsoft\Windows\Explorer' 'DisableSearchBoxSuggestions' 1),
        (RegV 'HKCU\Software\Microsoft\Windows\CurrentVersion\Search' 'BingSearchEnabled' 0)) -Explorer)
    (T 'KI & Suche' 'Suchhighlights aus' 'Keine Tagesthemen, Bilder und Trends im Suchfeld.' $true @(
        (RegV 'HKCU\Software\Microsoft\Windows\CurrentVersion\SearchSettings' 'IsDynamicSearchBoxEnabled' 0),
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search' 'EnableDynamicContentInWSB' 0)) -Explorer)
    (T 'KI & Suche' 'Copilot deaktivieren' 'Schaltet Windows Copilot per Richtlinie ab und blendet den Button aus.' $true @(
        (RegV 'HKCU\Software\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1),
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1),
        (RegV $ADV 'ShowCopilotButton' 0)) -Explorer)
    (T 'KI & Suche' 'Recall deaktivieren' 'Verhindert, dass Windows Recall regelmäßig Bildschirmfotos speichert und analysiert.' $true @(
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis' 1),
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'AllowRecallEnablement' 0),
        (RegV 'HKCU\Software\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis' 1)))
    (T 'KI & Suche' '"Click to Do" deaktivieren' 'Schaltet die KI-Aktionen für Bildschirminhalte ab (Win+Klick / Win+Q auf Copilot+-PCs).' $true @(
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'DisableClickToDo' 1),
        (RegV 'HKCU\Software\Policies\Microsoft\Windows\WindowsAI' 'DisableClickToDo' 1)))
    (T 'KI & Suche' 'KI in Paint und Editor aus' 'Entfernt Cocreator, generatives Füllen und Bilderstellung aus Paint sowie Copilot-Funktionen aus dem Editor.' $false @(
        (RegV 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint' 'DisableCocreator' 1),
        (RegV 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint' 'DisableGenerativeFill' 1),
        (RegV 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint' 'DisableImageCreator' 1),
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\WindowsNotepad' 'DisableAIFeatures' 1)))
    (T 'KI & Suche' 'Widgets deaktivieren' 'Schaltet Widgets/Neuigkeiten per Richtlinie ab (Button verschwindet aus der Taskleiste).' $true @(
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests' 0)) -Explorer)

    # --- Oberfläche ---
    (T 'Oberfläche' 'Dateiendungen anzeigen' 'Zeigt z. B. ".exe" oder ".pdf" - hilft auch gegen getarnte Schadsoftware.' $true @(
        (RegV $ADV 'HideFileExt' 0)) -Explorer)
    (T 'Oberfläche' 'Versteckte Dateien anzeigen' 'Zeigt versteckte Dateien und Ordner im Explorer.' $false @(
        (RegV $ADV 'Hidden' 1)) -Explorer)
    (T 'Oberfläche' 'Klassisches Kontextmenü (Windows 11)' 'Rechtsklick zeigt sofort das vollständige Menü ohne "Weitere Optionen anzeigen".' $false @(
        (RegV 'HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32' '' '' 'String')) -Explorer)
    (T 'Oberfläche' 'Taskleiste linksbündig (Windows 11)' 'Startknopf und Apps wieder links wie bei Windows 10.' $false @(
        (RegV $ADV 'TaskbarAl' 0)) -Explorer)
    (T 'Oberfläche' 'Taskansicht-Button ausblenden' 'Entfernt den Button für virtuelle Desktops aus der Taskleiste (Win+Tab geht weiter).' $false @(
        (RegV $ADV 'ShowTaskViewButton' 0)) -Explorer)
    (T 'Oberfläche' 'Suche in der Taskleiste nur als Symbol' 'Ersetzt das breite Suchfeld durch ein Lupen-Symbol.' $false @(
        (RegV 'HKCU\Software\Microsoft\Windows\CurrentVersion\Search' 'SearchboxTaskbarMode' 1)) -Explorer)
    (T 'Oberfläche' '"Task beenden" im Taskleisten-Rechtsklick' 'Hängende Programme direkt über die Taskleiste beenden.' $false @(
        (RegV "$ADV\TaskbarDeveloperSettings" 'TaskbarEndTask' 1)) -Explorer)
    (T 'Oberfläche' 'Explorer öffnet "Dieser PC"' 'Explorer startet mit Laufwerken statt mit "Start"/Schnellzugriff.' $false @(
        (RegV $ADV 'LaunchTo' 1)) -Explorer)
    (T 'Oberfläche' 'Dunkler Modus' 'Schaltet Windows und Apps auf das dunkle Design um.' $false @(
        (RegV 'HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'AppsUseLightTheme' 0),
        (RegV 'HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'SystemUsesLightTheme' 0)) -Explorer)
    (T 'Oberfläche' 'Sekunden in der Taskleisten-Uhr' 'Zeigt die Uhrzeit mit Sekunden an.' $false @(
        (RegV $ADV 'ShowSecondsInSystemClock' 1)) -Explorer)
    (T 'Oberfläche' 'Alt+Tab ohne Edge-Tabs' 'Alt+Tab zeigt nur Fenster, nicht jeden einzelnen Edge-Tab.' $false @(
        (RegV $ADV 'MultiTaskingAltTabFilter' 3)) -Explorer)
    (T 'Oberfläche' '"Galerie" aus dem Explorer ausblenden' 'Entfernt den Eintrag "Galerie" aus der linken Explorer-Leiste.' $false @(
        (RegV 'HKCU\Software\Classes\CLSID\{e88865ea-0e1c-4e20-9aa6-edcd0212c87c}' 'System.IsPinnedToNameSpaceTree' 0)) -Explorer)
    (T 'Oberfläche' 'Einrastfunktion-Abfrage aus (5x Umschalt)' 'Kein Pop-up mehr, wenn du in Spielen mehrmals Umschalt drückst oder sie gedrückt hältst. Die Funktionen selbst bleiben in den Einstellungen verfügbar.' $true @(
        (RegV 'HKCU\Control Panel\Accessibility\StickyKeys' 'Flags' '506' 'String'),
        (RegV 'HKCU\Control Panel\Accessibility\Keyboard Response' 'Flags' '122' 'String')))
    (T 'Oberfläche' 'Mausbeschleunigung aus' '"Zeigerbeschleunigung verbessern" aus - Mausweg entspricht 1:1 der Handbewegung (beliebt bei Spielen). Wirkt nach Abmelden.' $false @(
        (RegV 'HKCU\Control Panel\Mouse' 'MouseSpeed' '0' 'String'),
        (RegV 'HKCU\Control Panel\Mouse' 'MouseThreshold1' '0' 'String'),
        (RegV 'HKCU\Control Panel\Mouse' 'MouseThreshold2' '0' 'String')))
    (T 'Oberfläche' 'Schnellere Menüs' 'Untermenüs klappen nach 100 statt 400 ms auf. Wirkt nach Abmelden.' $false @(
        (RegV 'HKCU\Control Panel\Desktop' 'MenuShowDelay' '100' 'String')))
    (T 'Oberfläche' 'Xbox Game DVR / Hintergrundaufnahme aus' 'Spart Leistung in Spielen. Nicht wählen, wenn du Spielszenen mit Win+G aufnimmst.' $false @(
        (RegV 'HKCU\System\GameConfigStore' 'GameDVR_Enabled' 0),
        (RegV 'HKCU\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' 0)))

    # --- Hintergrund ---
    (T 'Hintergrund' 'Edge nicht im Hintergrund vorladen' ('Schaltet "Startup-Boost" und "Im Hintergrund weiter ausführen" ab - Edge belegt dann nur RAM, ' +
        'wenn er offen ist. Edge zeigt danach den Hinweis "Von Ihrer Organisation verwaltet".') $true @(
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Edge' 'StartupBoostEnabled' 0),
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Edge' 'BackgroundModeEnabled' 0)))
    (T 'Hintergrund' 'Store-Apps nicht im Hintergrund laufen lassen' ('Apps aus dem Microsoft Store dürfen nur laufen, wenn sie geöffnet sind. ' +
        'Nachteil: Store-Apps wie WhatsApp oder Smartphone-Link zeigen geschlossen keine Benachrichtigungen mehr.') $false @(
        (RegV 'HKCU\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' 'GlobalUserDisabled' 1),
        (RegV 'HKCU\Software\Microsoft\Windows\CurrentVersion\Search' 'BackgroundAppGlobalToggle' 0)))
    (T 'Hintergrund' '"Geräteübergreifend fortsetzen" aus' 'Beendet CrossDeviceResume, das Apps vom Handy am PC fortsetzen lässt.' $false @(
        (RegV 'HKCU\Software\Microsoft\Windows\CurrentVersion\CrossDeviceResume\Configuration' 'IsResumeAllowed' 0)))
    (T 'Hintergrund' 'Druckwarteschlange deaktivieren' 'Nur wählen, wenn du keinen Drucker nutzt - auch "Microsoft Print to PDF" geht danach nicht mehr.' $false @() @('Spooler'))

    (T 'Hintergrund' 'Autostart-Verzögerung aus' 'Windows wartet nach der Anmeldung nicht mehr einige Sekunden, bevor Autostart-Programme starten.' $false @(
        (RegV 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize' 'StartupDelayInMSec' 0)))

    # --- System & Updates ---
    (T 'System & Updates' 'Kein automatischer Neustart bei angemeldetem Benutzer' 'Windows Update startet nicht von selbst neu, solange du angemeldet bist - laufende Arbeit/Spiele gehen nicht verloren.' $true @(
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' 'NoAutoRebootWithLoggedOnUsers' 1)))
    (T 'System & Updates' 'Updates nicht an fremde PCs im Internet verteilen' 'Übermittlungsoptimierung: Updates kommen nur von Microsoft, dein PC lädt keine Update-Teile für andere hoch.' $true @(
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization' 'DODownloadMode' 0)))
    (T 'System & Updates' 'Keine Treiber über Windows Update' ('Verhindert, dass Windows Update deine Grafik- oder andere Treiber durch ältere Versionen ersetzt. ' +
        'Treiber musst du dann selbst aktualisieren (z. B. AMD Software).') $false @(
        (RegV 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' 'ExcludeWUDriversInQualityUpdate' 1)))
    (T 'System & Updates' 'Schnellstart aus' ('"Herunterfahren" fährt den PC wirklich ganz herunter. Hilft bei Treiber-/Update-Problemen und Dual-Boot; ' +
        'der Kaltstart dauert ein paar Sekunden länger.') $false @(
        (RegV 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power' 'HiberbootEnabled' 0)))
    (T 'System & Updates' 'Lange Dateipfade erlauben' 'Hebt das 260-Zeichen-Limit für Pfade auf (praktisch für Entwicklung, node_modules, tiefe Ordner).' $false @(
        (RegV 'HKLM\SYSTEM\CurrentControlSet\Control\FileSystem' 'LongPathsEnabled' 1)))

    # --- Dienste & Aufgaben ---
    (T 'Dienste & Aufgaben' 'Telemetrie-Dienste deaktivieren' 'DiagTrack ("Benutzererfahrung und Telemetrie") und dmwappushservice.' $true @() @('DiagTrack', 'dmwappushservice'))
    (T 'Dienste & Aufgaben' 'Telemetrie-Aufgaben deaktivieren' 'Geplante Aufgaben für Kompatibilitäts-, CEIP- und Feedback-Daten.' $true @() @() @(
        '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser',
        '\Microsoft\Windows\Application Experience\ProgramDataUpdater',
        '\Microsoft\Windows\Application Experience\MareBackup',
        '\Microsoft\Windows\Autochk\Proxy',
        '\Microsoft\Windows\Customer Experience Improvement Program\Consolidator',
        '\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip',
        '\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector',
        '\Microsoft\Windows\Feedback\Siuf\DmClient',
        '\Microsoft\Windows\Feedback\Siuf\DmClientOnScenarioDownload'))
    (T 'Dienste & Aufgaben' 'Händler-Demo-Dienst deaktivieren' 'RetailDemo wird nur für Ausstellungsgeräte im Laden gebraucht.' $true @() @('RetailDemo'))
    (T 'Dienste & Aufgaben' 'Windows-Fehlerberichterstattung aus' 'Absturzberichte werden nicht mehr an Microsoft gesendet.' $false @(
        (RegV 'HKLM\SOFTWARE\Microsoft\Windows\Windows Error Reporting' 'Disabled' 1)) @('WerSvc'))
)

# ---------------------------------------------------------------------------
# Autostart: wird wie im Task-Manager über "StartupApproved" deaktiviert
# (Programm bleibt installiert, Eintrag bleibt erhalten, Rückgängig entfernt die Sperre wieder)
# ---------------------------------------------------------------------------
function Get-AutostartItems {
    $approved = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
    $disabledBytes = [byte[]](3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    $skip = @('SecurityHealth')   # Defender-Symbol - bleibt immer an
    $sources = @(
        @{ Run = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';             Approved = "HKCU\$approved\Run";   Scope = 'Benutzer' }
        @{ Run = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run';             Approved = "HKLM\$approved\Run";   Scope = 'Alle Benutzer' }
        @{ Run = 'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Approved = "HKLM\$approved\Run32"; Scope = 'Alle Benutzer' }
    )
    foreach ($src in $sources) {
        $r = Split-RegPath $src.Run
        $key = $r.Root.OpenSubKey($r.Sub, $false)
        if (-not $key) { continue }
        try {
            foreach ($name in $key.GetValueNames()) {
                if (-not $name -or $skip -contains $name) { continue }
                $cmd = [string]$key.GetValue($name)
                [pscustomobject]@{
                    Kind = 'Tweak'; Category = 'Autostart'; Name = $name; Desc = "$($src.Scope): $cmd"; Default = $false
                    Reg = @(RegV $src.Approved $name $disabledBytes 'Binary'); Services = @(); Tasks = @(); Explorer = $false; Autostart = $true
                }
            }
        } finally { $key.Close() }
    }
    $folders = @(
        @{ Dir = [Environment]::GetFolderPath('Startup');       Approved = "HKCU\$approved\StartupFolder"; Scope = 'Autostart-Ordner' }
        @{ Dir = [Environment]::GetFolderPath('CommonStartup'); Approved = "HKLM\$approved\StartupFolder"; Scope = 'Autostart-Ordner (alle)' }
    )
    foreach ($f in $folders) {
        if (-not $f.Dir -or -not (Test-Path $f.Dir)) { continue }
        foreach ($file in Get-ChildItem -Path $f.Dir -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'desktop.ini' }) {
            [pscustomobject]@{
                Kind = 'Tweak'; Category = 'Autostart'; Name = $file.BaseName; Desc = "$($f.Scope): $($file.FullName)"; Default = $false
                Reg = @(RegV $f.Approved $file.Name $disabledBytes 'Binary'); Services = @(); Tasks = @(); Explorer = $false; Autostart = $true
            }
        }
    }
}

# ---------------------------------------------------------------------------
# Katalog: Apps  (Patterns = Appx-Paketnamen, Platzhalter erlaubt)
# ---------------------------------------------------------------------------
function A([string]$Name, [string]$Desc, [bool]$Default, [string[]]$Patterns) {
    [pscustomobject]@{ Kind = 'App'; Name = $Name; Desc = $Desc; Default = $Default; Patterns = $Patterns; Packages = @(); Provisioned = @() }
}

$AppCatalog = @(
    (A 'Microsoft News'             'Nachrichten-App (Bing News)'                           $true  @('Microsoft.BingNews'))
    (A 'Wetter'                     'MSN Wetter'                                            $true  @('Microsoft.BingWeather'))
    (A 'Bing-Suche'                 'Bing-Integration'                                      $true  @('Microsoft.BingSearch'))
    (A 'Tipps'                      'Windows-Tipps-App'                                     $true  @('Microsoft.Getstarted'))
    (A 'Hilfe anfordern'            'Microsoft-Support-App'                                 $true  @('Microsoft.GetHelp'))
    (A 'Feedback-Hub'               'Feedback an Microsoft senden'                          $true  @('Microsoft.WindowsFeedbackHub'))
    (A 'Solitaire Collection'       'Kartenspiele mit Werbung'                              $true  @('Microsoft.MicrosoftSolitaireCollection'))
    (A 'Microsoft 365 (Office-Hub)' 'Werbe-App für Microsoft 365 - nicht Office selbst'     $true  @('Microsoft.MicrosoftOfficeHub'))
    (A 'Clipchamp'                  'Videoeditor'                                           $true  @('Clipchamp.Clipchamp'))
    (A 'Copilot-App'                'Microsoft Copilot'                                     $true  @('Microsoft.Copilot'))
    (A 'Cortana'                    'Alter Sprachassistent'                                 $true  @('Microsoft.549981C3F5F10'))
    (A 'Kontakte'                   'People-App'                                            $true  @('Microsoft.People'))
    (A 'Karten'                     'Windows-Karten (eingestellt)'                          $true  @('Microsoft.WindowsMaps'))
    (A 'Microsoft To Do'            'Aufgabenliste'                                         $true  @('Microsoft.Todos'))
    (A 'Power Automate'             'Automatisierungs-Tool'                                 $true  @('Microsoft.PowerAutomateDesktop'))
    (A 'Filme & TV'                 'Videoplayer/Shop'                                      $true  @('Microsoft.ZuneVideo'))
    (A 'Mail und Kalender (alt)'    'Eingestellt, ersetzt durch neues Outlook'              $true  @('microsoft.windowscommunicationsapps'))
    (A 'Skype'                      'Eingestellt'                                           $true  @('Microsoft.SkypeApp'))
    (A 'Microsoft Teams (privat)'   'Teams-App für private Nutzung'                         $true  @('MicrosoftTeams', 'MSTeams'))
    (A 'Microsoft Family'           'Jugendschutz-App'                                      $true  @('MicrosoftCorporationII.MicrosoftFamily'))
    (A 'Dev Home'                   'Entwickler-Dashboard (eingestellt)'                    $true  @('Microsoft.Windows.DevHome'))
    (A 'Mixed Reality-Portal'       'Für VR-Brillen'                                        $true  @('Microsoft.MixedReality.Portal'))
    (A '3D-Viewer / Paint 3D'       'Eingestellte 3D-Apps'                                  $true  @('Microsoft.Microsoft3DViewer', 'Microsoft.MSPaint'))
    (A 'Werbe-Spiele'               'Candy Crush & Co.'                                     $true  @('*CandyCrush*', 'king.com.*', '*BubbleWitch*', '*MarchofEmpires*'))
    (A 'Social-Media-Apps'          'TikTok, Instagram, Facebook, LinkedIn'                 $true  @('*TikTok*', '*Instagram*', 'Facebook.*', '*LinkedIn*'))
    (A 'Streaming-Apps'             'Spotify, Disney+, Netflix, Prime Video'                $true  @('SpotifyAB.SpotifyMusic', '*Disney*', '*Netflix*', 'AmazonVideo.PrimeVideo'))
    (A 'McAfee (vorinstalliert)'    'Testversion des Herstellers'                           $true  @('*McAfee*'))
    (A 'Neues Outlook'              'Outlook für Windows'                                   $false @('Microsoft.OutlookForWindows'))
    (A 'Smartphone-Link'            'Handy mit PC verbinden'                                $false @('Microsoft.YourPhone'))
    (A 'Schnellhilfe'               'Fernwartung (Quick Assist)'                            $false @('MicrosoftCorporationII.QuickAssist'))
    (A 'Medienwiedergabe'           'Windows Media Player (neu)'                            $false @('Microsoft.ZuneMusic'))
    (A 'OneNote (App)'              'Notizbuch-App'                                         $false @('Microsoft.Office.OneNote'))
    (A 'Kurznotizen'                'Sticky Notes'                                          $false @('Microsoft.MicrosoftStickyNotes'))
    (A 'Uhr'                        'Wecker, Timer, Stoppuhr'                               $false @('Microsoft.WindowsAlarms'))
    (A 'Audiorekorder'              'Sprachaufnahmen'                                       $false @('Microsoft.WindowsSoundRecorder'))
    (A 'Widgets-Plattform'          'Entfernt Widgets komplett (Richtlinie im Tab "KI & Suche" reicht meist)' $false @('MicrosoftWindows.Client.WebExperience'))
    (A 'Xbox-Apps'                  'ACHTUNG: Nötig für Game Pass, Xbox-Login und viele PC-Spiele' $false @(
        'Microsoft.GamingApp', 'Microsoft.XboxApp', 'Microsoft.XboxGamingOverlay', 'Microsoft.XboxGameOverlay',
        'Microsoft.Xbox.TCUI', 'Microsoft.XboxIdentityProvider', 'Microsoft.XboxSpeechToTextOverlay'))
)

# ---------------------------------------------------------------------------
# Protokoll und UI-Hilfen
# ---------------------------------------------------------------------------
function Update-UI {
    if ($script:Window -and -not $SelfTest) {
        $script:Window.Dispatcher.Invoke([Action] {}, [Windows.Threading.DispatcherPriority]::Background)
    }
}

function Write-Log {
    param([string]$Message, [ValidateSet('Info', 'OK', 'Warn', 'Error', 'Sim')][string]$Level = 'Info')
    $prefix = @{ Info = '     '; OK = '[OK] '; Warn = '[!]  '; Error = '[X]  '; Sim = '[SIM]' }[$Level]
    if ($Level -eq 'Error') { $script:ErrorCount++ }
    $line = '{0} {1} {2}' -f (Get-Date -Format 'HH:mm:ss'), $prefix, $Message
    try { Add-Content -Path $script:LogFile -Value $line -Encoding UTF8 } catch { }
    if ($SelfTest) { Write-Host $line }
    if ($script:LogBox) {
        $script:LogBox.AppendText($line + "`r`n")
        $script:LogBox.ScrollToEnd()
        Update-UI
    }
}

function Show-Question([string]$Text, [string]$Icon = 'Question') {
    if ($SelfTest) { return $true }
    return ([Windows.MessageBox]::Show($Text, 'WinDebloat', 'YesNo', $Icon) -eq 'Yes')
}

function Show-Info([string]$Text) {
    if ($SelfTest) { Write-Host $Text; return }
    [void][Windows.MessageBox]::Show($Text, 'WinDebloat', 'OK', 'Information')
}

# ---------------------------------------------------------------------------
# Registry (über .NET, damit auch Standardwerte und alle Typen sauber gehen)
# ---------------------------------------------------------------------------
function Split-RegPath([string]$Path) {
    $hive, $sub = $Path -split '\\', 2
    $root = switch ($hive) {
        'HKLM'  { [Microsoft.Win32.Registry]::LocalMachine }
        'HKCU'  { [Microsoft.Win32.Registry]::CurrentUser }
        default { throw "Unbekannter Registry-Zweig: $hive" }
    }
    [pscustomobject]@{ Root = $root; Sub = $sub }
}

function Format-RegName([string]$Path, [string]$Name) {
    if ($Name) { "$Path\$Name" } else { "$Path\(Standard)" }
}

function Test-RegKey([string]$Path) {
    $r = Split-RegPath $Path
    $key = $r.Root.OpenSubKey($r.Sub, $false)
    if ($key) { $key.Close(); return $true }
    return $false
}

function Get-RegState([string]$Path, [string]$Name) {
    $r = Split-RegPath $Path
    $key = $r.Root.OpenSubKey($r.Sub, $false)
    if (-not $key) { return [pscustomobject]@{ Exists = $false; Value = $null; Kind = $null } }
    try {
        if ($key.GetValueNames() -contains $Name) {
            return [pscustomobject]@{
                Exists = $true
                Value  = $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                Kind   = $key.GetValueKind($Name).ToString()
            }
        }
        return [pscustomobject]@{ Exists = $false; Value = $null; Kind = $null }
    } finally { $key.Close() }
}

function ConvertTo-RegData($Value, [string]$Kind) {
    switch ($Kind) {
        'DWord'       { [int]$Value }
        'QWord'       { [long]$Value }
        # Komma verhindert, dass PowerShell das Array bei der Rückgabe in object[] entpackt
        'MultiString' { , ([string[]]@($Value)) }
        'Binary'      { , ([byte[]]@($Value)) }
        default       { [string]$Value }
    }
}

function Set-RegValue([string]$Path, [string]$Name, $Value, [string]$Kind) {
    $r = Split-RegPath $Path
    $key = $r.Root.CreateSubKey($r.Sub)
    try { $key.SetValue($Name, (ConvertTo-RegData $Value $Kind), [Microsoft.Win32.RegistryValueKind]$Kind) }
    finally { $key.Close() }
}

function Remove-RegValue([string]$Path, [string]$Name) {
    $r = Split-RegPath $Path
    $key = $r.Root.OpenSubKey($r.Sub, $true)
    if ($key) { try { $key.DeleteValue($Name, $false) } finally { $key.Close() } }
}

# Erster Schlüssel im Pfad, den es noch nicht gibt (wird beim Rückgängigmachen wieder entfernt)
function Get-FirstMissingKey([string]$Path) {
    $parts = $Path -split '\\'
    $missing = $null
    for ($i = $parts.Count; $i -ge 2; $i--) {
        $p = $parts[0..($i - 1)] -join '\'
        if (Test-RegKey $p) { break }
        $missing = $p
    }
    return $missing
}

# Löscht leere Schlüssel von $Path aufwärts bis einschließlich $UpTo
function Remove-EmptyKeys([string]$Path, [string]$UpTo) {
    $current = $Path
    while ($current -and $current.Contains('\')) {
        $r = Split-RegPath $current
        $key = $r.Root.OpenSubKey($r.Sub, $false)
        if ($key) {
            $empty = ($key.ValueCount -eq 0 -and $key.SubKeyCount -eq 0)
            $key.Close()
            if (-not $empty) { break }
            $r.Root.DeleteSubKey($r.Sub, $false)
        }
        if ($current -ieq $UpTo) { break }
        $current = $current.Substring(0, $current.LastIndexOf('\'))
    }
}

# ---------------------------------------------------------------------------
# Sicherung (backup.json) - pro Wert wird nur der ursprüngliche Zustand gespeichert
# ---------------------------------------------------------------------------
function Import-Backup {
    $list = New-Object System.Collections.ArrayList
    if (Test-Path $script:BackupFile) {
        try {
            $data = Get-Content -Path $script:BackupFile -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($e in @($data)) { if ($e) { [void]$list.Add($e) } }
        } catch {
            Write-Log "Sicherungsdatei konnte nicht gelesen werden: $($_.Exception.Message)" Error
        }
    }
    $script:Backup = $list
}

function Export-Backup {
    if ($script:Backup.Count -eq 0) {
        if (Test-Path $script:BackupFile) { Remove-Item $script:BackupFile -Force }
        return
    }
    ConvertTo-Json -InputObject @($script:Backup) -Depth 6 | Set-Content -Path $script:BackupFile -Encoding UTF8
}

function Add-BackupEntry($Entry) {
    foreach ($e in $script:Backup) { if ($e.Id -eq $Entry.Id) { return } }
    [void]$script:Backup.Add($Entry)
    Export-Backup
}

# ---------------------------------------------------------------------------
# Aktionen
# ---------------------------------------------------------------------------
function Set-TrackedRegValue($R) {
    $shown = switch ($R.Kind) {
        'Binary' { 'hex:' + ((@($R.Value) | ForEach-Object { '{0:X2}' -f [int]$_ }) -join ' ') }
        default  { if ("$($R.Value)" -eq '') { '""' } else { "$($R.Value)" } }
    }
    $label = '{0} = {1}' -f (Format-RegName $R.Path $R.Name), $shown
    if ($script:DryRun) { Write-Log "Registry: $label" Sim; return }
    $state = Get-RegState $R.Path $R.Name
    Add-BackupEntry ([pscustomobject]@{
        Id = "Reg|$($R.Path)|$($R.Name)"; Kind = 'Reg'; Path = $R.Path; Name = $R.Name
        Existed = $state.Exists; Value = $state.Value; ValueKind = $state.Kind
        CreatedRoot = (Get-FirstMissingKey $R.Path)
    })
    Set-RegValue $R.Path $R.Name $R.Value $R.Kind
    Write-Log "Registry: $label" OK
}

function Disable-TrackedService([string]$Name) {
    $svc = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if (-not $svc) { Write-Log "Dienst $Name nicht vorhanden - übersprungen"; return }
    if ($svc.StartType -eq 'Disabled' -and $svc.Status -ne 'Running') { Write-Log "Dienst $Name ist bereits deaktiviert"; return }
    if ($script:DryRun) { Write-Log "Dienst $Name ($($svc.DisplayName)) würde deaktiviert" Sim; return }
    Add-BackupEntry ([pscustomobject]@{
        Id = "Svc|$Name"; Kind = 'Svc'; Name = $Name
        StartType = $svc.StartType.ToString(); WasRunning = ($svc.Status -eq 'Running')
    })
    try {
        Set-Service -Name $Name -StartupType Disabled -ErrorAction Stop
    } catch {
        # Manche Dienste lassen sich nur über die Registry umstellen
        Set-TrackedRegValue (RegV "HKLM\SYSTEM\CurrentControlSet\Services\$Name" 'Start' 4)
    }
    if ($svc.Status -eq 'Running') {
        try { Stop-Service -Name $Name -Force -ErrorAction Stop }
        catch { Write-Log "Dienst $Name läuft bis zum Neustart weiter" Warn }
    }
    Write-Log "Dienst $Name deaktiviert" OK
}

function Split-TaskPath([string]$FullPath) {
    $i = $FullPath.LastIndexOf('\')
    [pscustomobject]@{ Path = $FullPath.Substring(0, $i + 1); Name = $FullPath.Substring($i + 1) }
}

function Disable-TrackedTask([string]$FullPath) {
    $t = Split-TaskPath $FullPath
    $task = Get-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction SilentlyContinue
    if (-not $task) { Write-Log "Aufgabe '$($t.Name)' nicht vorhanden - übersprungen"; return }
    if ($task.State -eq 'Disabled') { Write-Log "Aufgabe '$($t.Name)' ist bereits deaktiviert"; return }
    if ($script:DryRun) { Write-Log "Aufgabe '$($t.Name)' würde deaktiviert" Sim; return }
    Add-BackupEntry ([pscustomobject]@{ Id = "Task|$FullPath"; Kind = 'Task'; TaskPath = $t.Path; TaskName = $t.Name })
    Disable-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction Stop | Out-Null
    Write-Log "Aufgabe '$($t.Name)' deaktiviert" OK
}

function Invoke-Tweak($Tweak) {
    Write-Log "-- $($Tweak.Name)"
    foreach ($r in $Tweak.Reg) {
        try { Set-TrackedRegValue $r }
        catch { Write-Log "$(Format-RegName $r.Path $r.Name): $($_.Exception.Message)" Error }
    }
    foreach ($s in $Tweak.Services) {
        try { Disable-TrackedService $s }
        catch { Write-Log "Dienst $s : $($_.Exception.Message)" Error }
    }
    foreach ($t in $Tweak.Tasks) {
        try { Disable-TrackedTask $t }
        catch { Write-Log "Aufgabe $t : $($_.Exception.Message)" Error }
    }
}

function Remove-DebloatApp($App) {
    Write-Log "-- App: $($App.Name)"
    $ok = $true
    foreach ($p in $App.Packages) {
        if ($script:DryRun) { Write-Log "Paket $($p.PackageFullName) würde entfernt" Sim; continue }
        try {
            try   { Remove-AppxPackage -Package $p.PackageFullName -AllUsers -ErrorAction Stop }
            catch { Remove-AppxPackage -Package $p.PackageFullName -ErrorAction Stop }
            Write-Log "Entfernt: $($p.Name) ($($p.Version))" OK
        } catch {
            $ok = $false
            Write-Log "$($p.Name): $($_.Exception.Message)" Error
        }
    }
    # Vorinstallation für neue Benutzerkonten verhindern
    foreach ($p in $App.Provisioned) {
        if ($script:DryRun) { Write-Log "Vorinstallation $($p.DisplayName) würde entfernt" Sim; continue }
        try {
            Remove-AppxProvisionedPackage -Online -PackageName $p.PackageName -ErrorAction Stop | Out-Null
            Write-Log "Vorinstallation entfernt: $($p.DisplayName)" OK
        } catch {
            Write-Log "Vorinstallation $($p.DisplayName): $($_.Exception.Message)" Warn
        }
    }
    return $ok
}

function New-RestorePoint {
    Write-Log 'Erstelle Wiederherstellungspunkt (das kann eine Minute dauern) ...'
    try {
        $warn = $null
        Checkpoint-Computer -Description 'WinDebloat' -RestorePointType MODIFY_SETTINGS `
            -ErrorAction Stop -WarningAction SilentlyContinue -WarningVariable warn
        if ($warn) {
            Write-Log "Kein neuer Wiederherstellungspunkt: $warn" Warn
            Write-Log 'Windows erlaubt standardmäßig nur einen Punkt pro 24 Stunden - der vorhandene bleibt nutzbar.'
        } else {
            Write-Log 'Wiederherstellungspunkt erstellt' OK
        }
        return $true
    } catch {
        Write-Log "Wiederherstellungspunkt fehlgeschlagen: $($_.Exception.Message)" Warn
        return (Show-Question ("Der Wiederherstellungspunkt konnte nicht erstellt werden " +
            "(ist der Computerschutz aktiviert?).`n`nTrotzdem fortfahren? Einstellungen lassen sich weiterhin " +
            "über 'Rückgängig' zurücksetzen.") 'Warning')
    }
}

function Restart-Explorer {
    Write-Log 'Starte Explorer neu ...'
    Get-Process -Name explorer -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Seconds 2
    if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
}

function Test-TweakActive($Tweak) {
    if ($Tweak.Autostart) {
        # StartupApproved: erstes Byte ungerade (z. B. 03) = deaktiviert, egal ob von uns oder vom Task-Manager
        $r = $Tweak.Reg[0]
        $s = Get-RegState $r.Path $r.Name
        return ($s.Exists -and $s.Kind -eq 'Binary' -and @($s.Value).Count -gt 0 -and ($s.Value[0] -band 1))
    }
    $checked = 0
    foreach ($r in $Tweak.Reg) {
        $s = Get-RegState $r.Path $r.Name
        if (-not $s.Exists -or "$($s.Value)" -ne "$($r.Value)") { return $false }
        $checked++
    }
    foreach ($n in $Tweak.Services) {
        $svc = Get-Service -Name $n -ErrorAction SilentlyContinue
        if ($svc) { if ($svc.StartType -ne 'Disabled') { return $false }; $checked++ }
    }
    foreach ($tp in $Tweak.Tasks) {
        $t = Split-TaskPath $tp
        $task = Get-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction SilentlyContinue
        if ($task) { if ($task.State -ne 'Disabled') { return $false }; $checked++ }
    }
    return ($checked -gt 0)
}

# ---------------------------------------------------------------------------
# Anwenden / Rückgängig
# ---------------------------------------------------------------------------
function Set-Busy([bool]$Busy) {
    if ($SelfTest) { return }
    foreach ($n in 'BtnApply', 'BtnUndo', 'BtnRecommended', 'BtnNone', 'Tabs', 'ChkDryRun', 'ChkRestore', 'ChkExplorer') {
        $script:Window.FindName($n).IsEnabled = -not $Busy
    }
    $script:Window.Cursor = $(if ($Busy) { [Windows.Input.Cursors]::Wait } else { $null })
    if (-not $Busy) { Update-UndoButton }
    Update-UI
}

function Update-UndoButton {
    if ($SelfTest) { return }
    $btn = $script:Window.FindName('BtnUndo')
    $btn.IsEnabled = $script:Backup.Count -gt 0
    $btn.ToolTip = "$($script:Backup.Count) gesicherte Änderung(en) zurücksetzen"
}

function Invoke-Apply {
    $selected = @($script:Checks | Where-Object { $_.IsChecked -and $_.IsEnabled })
    if ($selected.Count -eq 0) { Show-Info 'Es ist nichts ausgewählt.'; return }

    $script:DryRun = [bool]$script:Window.FindName('ChkDryRun').IsChecked
    $appBoxes = @($selected | Where-Object { $_.Tag.Kind -eq 'App' })
    $tweaks   = @($selected | Where-Object { $_.Tag.Kind -eq 'Tweak' } | ForEach-Object { $_.Tag })

    if (-not $script:DryRun) {
        $text = "Es werden $($appBoxes.Count) App(s) entfernt und $($tweaks.Count) Einstellung(en) geändert.`n`n" +
                "Einstellungen lassen sich mit 'Rückgängig' zurücksetzen, entfernte Apps nur über den Microsoft Store.`n`nFortfahren?"
        if (-not (Show-Question $text 'Warning')) { return }
    }

    $script:ErrorCount = 0
    Set-Busy $true
    try {
        Write-Log ('=' * 60)
        Write-Log $(if ($script:DryRun) { 'SIMULATION - es wird nichts verändert' } else { 'Starte Änderungen' })

        if (-not $script:DryRun -and $script:Window.FindName('ChkRestore').IsChecked) {
            if (-not (New-RestorePoint)) { Write-Log 'Abgebrochen.' Warn; return }
        }

        foreach ($cb in $appBoxes) {
            if ((Remove-DebloatApp $cb.Tag) -and -not $script:DryRun) {
                $cb.IsChecked = $false
                $cb.IsEnabled = $false
            }
        }
        foreach ($t in $tweaks) { Invoke-Tweak $t }

        $needExplorer = @($tweaks | Where-Object { $_.Explorer }).Count -gt 0
        if (-not $script:DryRun -and $needExplorer -and $script:Window.FindName('ChkExplorer').IsChecked) { Restart-Explorer }

        Write-Log ('Fertig. {0} Fehler.' -f $script:ErrorCount) $(if ($script:ErrorCount) { 'Warn' } else { 'OK' })
        if (-not $script:DryRun) {
            Write-Log 'Einige Änderungen (Richtlinien, Dienste) wirken erst nach Abmelden oder Neustart.'
            Refresh-TweakStatus
        }
    } catch {
        Write-Log "Unerwarteter Fehler: $($_.Exception.Message)" Error
    } finally {
        Set-Busy $false
    }
}

function Invoke-Undo {
    if ($script:Backup.Count -eq 0) { Show-Info 'Es gibt keine gesicherten Änderungen.'; return }
    $script:DryRun = [bool]$script:Window.FindName('ChkDryRun').IsChecked
    if (-not $script:DryRun) {
        if (-not (Show-Question "$($script:Backup.Count) gesicherte Änderung(en) auf den ursprünglichen Zustand zurücksetzen?")) { return }
    }

    $script:ErrorCount = 0
    Set-Busy $true
    try {
        Write-Log ('=' * 60)
        Write-Log 'Setze Änderungen zurück'
        $entries = @($script:Backup)
        [array]::Reverse($entries)
        $hadReg = $false
        foreach ($e in $entries) {
            try {
                switch ($e.Kind) {
                    'Reg' {
                        $name = Format-RegName $e.Path $e.Name
                        $hadReg = $true
                        if ($script:DryRun) { Write-Log "Registry $name würde wiederhergestellt" Sim; continue }
                        if ($e.Existed) {
                            Set-RegValue $e.Path $e.Name $e.Value $e.ValueKind
                            Write-Log "Registry wiederhergestellt: $name" OK
                        } else {
                            Remove-RegValue $e.Path $e.Name
                            if ($e.CreatedRoot) { Remove-EmptyKeys $e.Path $e.CreatedRoot }
                            Write-Log "Registry entfernt: $name" OK
                        }
                    }
                    'Svc' {
                        if ($script:DryRun) { Write-Log "Dienst $($e.Name) würde auf '$($e.StartType)' gesetzt" Sim; continue }
                        Set-Service -Name $e.Name -StartupType $e.StartType -ErrorAction Stop
                        if ($e.WasRunning) { Start-Service -Name $e.Name -ErrorAction SilentlyContinue }
                        Write-Log "Dienst $($e.Name) wieder auf '$($e.StartType)'" OK
                    }
                    'Task' {
                        if ($script:DryRun) { Write-Log "Aufgabe '$($e.TaskName)' würde aktiviert" Sim; continue }
                        Enable-ScheduledTask -TaskPath $e.TaskPath -TaskName $e.TaskName -ErrorAction Stop | Out-Null
                        Write-Log "Aufgabe '$($e.TaskName)' wieder aktiviert" OK
                    }
                }
                if (-not $script:DryRun) { $script:Backup.Remove($e); Export-Backup }
            } catch {
                Write-Log "$($e.Id): $($_.Exception.Message)" Error
            }
        }
        if (-not $script:DryRun -and $hadReg -and $script:Window.FindName('ChkExplorer').IsChecked) { Restart-Explorer }
        Write-Log ('Rückgängig abgeschlossen. {0} Fehler.' -f $script:ErrorCount) $(if ($script:ErrorCount) { 'Warn' } else { 'OK' })
        if (-not $script:DryRun) { Refresh-TweakStatus }
    } finally {
        Set-Busy $false
    }
}

# ---------------------------------------------------------------------------
# Oberfläche
# ---------------------------------------------------------------------------
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="WinDebloat" Width="920" Height="760" MinWidth="740" MinHeight="580"
        WindowStartupLocation="CenterScreen" Background="#F3F3F3" FontFamily="Segoe UI" FontSize="13">
  <Window.Resources>
    <Style TargetType="Button">
      <Setter Property="Padding" Value="16,7"/>
      <Setter Property="Margin" Value="8,0,0,0"/>
      <Setter Property="MinWidth" Value="105"/>
    </Style>
    <Style TargetType="TabItem">
      <Setter Property="Padding" Value="12,6"/>
    </Style>
  </Window.Resources>
  <Grid Margin="16">
    <Grid.RowDefinitions>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="160"/>
    </Grid.RowDefinitions>
    <StackPanel Grid.Row="0" Margin="0,0,0,12">
      <TextBlock Text="WinDebloat" FontSize="24" FontWeight="SemiBold"/>
      <TextBlock x:Name="SubTitle" Foreground="#555" TextWrapping="Wrap" Margin="0,2,0,0"/>
    </StackPanel>
    <TabControl x:Name="Tabs" Grid.Row="1" Background="White"/>
    <DockPanel Grid.Row="2" Margin="0,12,0,12" LastChildFill="False">
      <StackPanel DockPanel.Dock="Left">
        <CheckBox x:Name="ChkRestore" Content="Vorher Wiederherstellungspunkt erstellen" IsChecked="True" Margin="0,2"/>
        <CheckBox x:Name="ChkDryRun" Content="Nur simulieren (nichts verändern)" Margin="0,2"/>
        <CheckBox x:Name="ChkExplorer" Content="Explorer danach neu starten" IsChecked="True" Margin="0,2"/>
      </StackPanel>
      <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Bottom">
        <Button x:Name="BtnRecommended" Content="Empfohlen"/>
        <Button x:Name="BtnNone" Content="Nichts"/>
        <Button x:Name="BtnUndo" Content="Rückgängig"/>
        <Button x:Name="BtnApply" Content="Anwenden" FontWeight="SemiBold" Background="#0067C0" Foreground="White" BorderBrush="#005A9E"/>
      </StackPanel>
    </DockPanel>
    <TextBox x:Name="LogBox" Grid.Row="3" IsReadOnly="True" FontFamily="Consolas" FontSize="12"
             VerticalScrollBarVisibility="Auto" TextWrapping="Wrap" Background="White" Padding="6"/>
  </Grid>
</Window>
'@

function New-Thickness([double]$l, [double]$t, [double]$r, [double]$b) { New-Object Windows.Thickness($l, $t, $r, $b) }

function New-OptionCheckBox($Item, [string]$Extra) {
    $cb = New-Object Windows.Controls.CheckBox
    $cb.Margin = New-Thickness 6 7 6 7
    $cb.IsChecked = $Item.Default
    $cb.Tag = $Item
    $cb.VerticalContentAlignment = 'Top'

    $sp = New-Object Windows.Controls.StackPanel
    $title = New-Object Windows.Controls.TextBlock
    $title.Text = $Item.Name
    $title.FontWeight = [Windows.FontWeights]::SemiBold
    $desc = New-Object Windows.Controls.TextBlock
    $desc.Text = $Item.Desc
    $desc.Foreground = [Windows.Media.Brushes]::DimGray
    $desc.TextWrapping = 'Wrap'
    $status = New-Object Windows.Controls.TextBlock
    $status.Foreground = [Windows.Media.Brushes]::SeaGreen
    $status.FontSize = 12
    $status.Text = $Extra
    $status.Visibility = $(if ($Extra) { 'Visible' } else { 'Collapsed' })
    [void]$sp.Children.Add($title)
    [void]$sp.Children.Add($desc)
    [void]$sp.Children.Add($status)
    $cb.Content = $sp
    [void]$script:Checks.Add($cb)
    return $cb
}

function Add-Tab([string]$Header, [string]$Intro, $CheckBoxes) {
    $tab = New-Object Windows.Controls.TabItem
    $tab.Header = $Header
    $sv = New-Object Windows.Controls.ScrollViewer
    $sv.VerticalScrollBarVisibility = 'Auto'
    $sp = New-Object Windows.Controls.StackPanel
    $sp.Margin = New-Thickness 10 10 10 10
    if ($Intro) {
        $tb = New-Object Windows.Controls.TextBlock
        $tb.Text = $Intro
        $tb.TextWrapping = 'Wrap'
        $tb.FontStyle = 'Italic'
        $tb.Foreground = [Windows.Media.Brushes]::Gray
        $tb.Margin = New-Thickness 6 0 6 8
        [void]$sp.Children.Add($tb)
    }
    foreach ($cb in $CheckBoxes) { [void]$sp.Children.Add($cb) }
    $sv.Content = $sp
    $tab.Content = $sv
    [void]$script:Window.FindName('Tabs').Items.Add($tab)
}

function Set-StatusText($CheckBox, [string]$Text) {
    $status = $CheckBox.Content.Children[2]
    $status.Text = $Text
    $status.Visibility = $(if ($Text) { 'Visible' } else { 'Collapsed' })
}

function Refresh-TweakStatus {
    foreach ($cb in $script:Checks) {
        if ($cb.Tag.Kind -ne 'Tweak') { continue }
        $active = $false
        try { $active = Test-TweakActive $cb.Tag } catch { }
        $label = $(if ($cb.Tag.Autostart) { ' bereits deaktiviert' } else { ' bereits aktiv' })
        Set-StatusText $cb $(if ($active) { [char]0x2713 + $label } else { '' })
    }
}

# --- Installierte Apps ermitteln ---
if (-not $SelfTest) { Write-Host 'WinDebloat: lese installierte Apps ...' }
try {
    $installed = if ($SelfTest) { @(Get-AppxPackage -ErrorAction Stop) } else { @(Get-AppxPackage -AllUsers -ErrorAction Stop) }
} catch {
    $installed = @(Get-AppxPackage -ErrorAction SilentlyContinue)
}
try { $provisioned = @(Get-AppxProvisionedPackage -Online -ErrorAction Stop) } catch { $provisioned = @() }

$foundApps = foreach ($app in $AppCatalog) {
    $pk = @($installed | Where-Object {
            $n = $_.Name; -not $_.NonRemovable -and @($app.Patterns | Where-Object { $n -like $_ }).Count -gt 0
        } | Sort-Object PackageFullName -Unique)
    $pv = @($provisioned | Where-Object {
            $n = $_.DisplayName; @($app.Patterns | Where-Object { $n -like $_ }).Count -gt 0
        })
    if ($pk.Count -or $pv.Count) {
        $app.Packages = $pk
        $app.Provisioned = $pv
        $app
    }
}

$autostartItems = @(Get-AutostartItems)
$Tweaks += $autostartItems

# --- Fenster aufbauen ---
$reader = New-Object System.Xml.XmlNodeReader $xaml
$script:Window = [Windows.Markup.XamlReader]::Load($reader)
$script:LogBox = $script:Window.FindName('LogBox')
Import-Backup

$os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
$script:Window.FindName('SubTitle').Text =
    "$($os.Caption) (Build $($os.BuildNumber))  -  Häkchen setzen, 'Anwenden' klicken. " +
    "Unsicher? Erst mit 'Nur simulieren' testen."

$appBoxes = @($foundApps | ForEach-Object {
        $names = ($_.Packages | ForEach-Object { $_.Name } | Select-Object -Unique) -join ', '
        if (-not $names) { $names = 'nur als Vorinstallation für neue Konten vorhanden' }
        New-OptionCheckBox $_ $names
    })
Add-Tab 'Apps' ('Es werden nur Apps angezeigt, die auf diesem PC installiert sind. Entfernte Apps kannst du jederzeit ' +
    'über den Microsoft Store neu installieren (nicht über "Rückgängig").') $appBoxes

foreach ($cat in ($Tweaks | ForEach-Object { $_.Category } | Select-Object -Unique)) {
    $boxes = @($Tweaks | Where-Object { $_.Category -eq $cat } | ForEach-Object { New-OptionCheckBox $_ '' })
    $intro = switch ($cat) {
        'Datenschutz'        { 'Reduziert die Daten, die Windows an Microsoft sendet.' }
        'Werbung & Vorschläge' { 'Entfernt Werbung, "Vorschläge" und ungefragte App-Installationen.' }
        'KI & Suche'         { 'Schaltet KI-Funktionen und die Bing-Websuche ab.' }
        'Oberfläche'         { 'Geschmackssache - standardmäßig nur Dateiendungen ausgewählt.' }
        'Dienste & Aufgaben' { 'Deaktiviert Hintergrunddienste und geplante Aufgaben zur Datensammlung.' }
        'System & Updates'   { 'Windows Update und Systemverhalten - mehr Kontrolle, keine ungeplanten Neustarts.' }
        'Hintergrund'        { 'Weniger Prozesse im Leerlauf. Windows selbst ist meist schon sparsam - den größten Effekt hat oft der Tab "Autostart".' }
        'Autostart'          { ('Programme, die beim Anmelden automatisch starten. Deaktivieren wirkt wie im Task-Manager: ' +
                                'das Programm bleibt installiert und lässt sich weiter normal starten. Nichts ist vorausgewählt; wirkt ab der nächsten Anmeldung.') }
    }
    Add-Tab $cat $intro $boxes
}
Refresh-TweakStatus

$script:Window.FindName('BtnApply').Add_Click({ Invoke-Apply })
$script:Window.FindName('BtnUndo').Add_Click({ Invoke-Undo })
$script:Window.FindName('BtnRecommended').Add_Click({
        foreach ($cb in $script:Checks) { if ($cb.IsEnabled) { $cb.IsChecked = [bool]$cb.Tag.Default } }
    })
$script:Window.FindName('BtnNone').Add_Click({
        foreach ($cb in $script:Checks) { $cb.IsChecked = $false }
    })

Update-UndoButton
Write-Log ("Bereit. {0} entfernbare Apps, {1} Autostart-Einträge, {2} gesicherte Änderung(en)." -f @($foundApps).Count, $autostartItems.Count, $script:Backup.Count)
if ($SelfTest) { $autostartItems | ForEach-Object { Write-Log "Autostart: $($_.Name) [$(if (Test-TweakActive $_) {'aus'} else {'an'})] - $($_.Desc)" } }

if ($SelfTest) {
    $script:Window.FindName('ChkDryRun').IsChecked = $true
    Invoke-Apply
    exit ([int]($script:ErrorCount -gt 0))
}

[void]$script:Window.ShowDialog()
