<img src="Docs/CloudPause.png" width="104" height="104" alt="CloudPause">

# CloudPause 1.0

Mit einem Klick auf die Wolke in der Mac-Menüleiste kannst du die lokalen Dienste von iCloud Drive pausieren. Wähle 30 Minuten, 60 Minuten oder eine Pause, die du selbst beendest. Ein weiterer Klick setzt die Dienste sofort fort.

**Apple Silicon · macOS 14 oder neuer · Deutsch · Swift und AppKit**

> [!IMPORTANT]
> CloudPause verwendet einen inoffiziellen Weg. macOS kann den Zugriff auf die Drive-Dienste verweigern. Bereits gestartete Übertragungen können weiterlaufen. Finder und andere Apps können beim Zugriff auf iCloud-Dateien bis zum Fortsetzen warten. Die Wirkung auf einen laufenden iCloud-Transfer ist noch unbestätigt.

## Installation

1. Lade das Mac-ZIP unter [Releases](https://github.com/powermac84/cloudpause/releases) herunter und entpacke es. Alternativ kannst du die App [selbst bauen](#selbst-bauen-und-testen).
2. Verschiebe `CloudPause.app` in den Ordner „Programme“ und öffne sie im Finder. Die App ist ad hoc signiert und nicht von Apple notarisiert. macOS kann deshalb den Start des Downloads blockieren.
3. Suche die Wolke in der Menüleiste. Die App hat kein Dock-Symbol. Wenn die Wolke fehlt, öffne die App erneut im Finder.

## Bedienung

| Aktion | Ergebnis |
| --- | --- |
| Auf die Wolke klicken | Startet die voreingestellte Pause von 30 Minuten oder beendet eine laufende Pause. |
| Auf den Pfeil klicken oder die Wolke rechts anklicken | Öffnet das Menü. Auch Ctrl-Klick funktioniert. |
| „30 Minuten“, „60 Minuten“ oder „Bis ich fortsetze“ wählen | Startet die Pause ab diesem Zeitpunkt neu. |
| „Klick auf die Wolke“ öffnen | Ändert die Voreinstellung für den nächsten Klick. |
| „Bei Anmeldung öffnen“ aktivieren | Startet CloudPause beim Anmelden. |
| „Fortsetzen und beenden“ wählen | Gibt die pausierten Dienste wieder frei und schließt die App. |

Die **gefüllte Wolke mit zwei Balken** zeigt an, dass CloudPause die lokalen Dienste angehalten hat. Bei einer **leeren Wolke** hält CloudPause keine Pause. Den tatsächlichen Übertragungsstand zeigt der Finder neben iCloud Drive an. Bei einem **Ausrufezeichen** findest du unter „Hinweis anzeigen …“ den Grund.

Nach dem Ruhezustand prüft CloudPause, ob die Pause bereits abgelaufen ist. Lass wichtige Änderungen vor dem Abmelden oder Ausschalten vollständig hochladen.

## So funktioniert die Pause

CloudPause hält die erkannten Drive-Prozesse des angemeldeten Benutzers mit `SIGSTOP` an und gibt sie mit `SIGCONT` wieder frei. Das betrifft `bird` und die persönliche iCloud-Drive-Erweiterung, soweit sie laufen. CloudPause liest keine Inhalte deiner iCloud-Dateien, ändert keine Netzwerkeinstellungen und meldet dich nicht von iCloud ab.

Fotos, andere Cloud-Anbieter und die gemeinsam genutzten Systemdienste `cloudd`, `fileproviderd` und `nsurlsessiond` bleiben aktiv. Eine vollständige Netzwerksperre ist damit nicht möglich. macOS-Updates können die Wirkung verändern.

### Wenn die Dienste nach einer Pause hängen

Klicke zum Fortsetzen auf die Wolke. Ist CloudPause abgestürzt, öffne die App erneut. Sollte das nicht helfen, startet ein Neustart des Mac auch die Dienste neu.

CloudPause prüft Benutzer-ID, Programmpfad, Prozess-ID und Startzeit. Vor dem Anhalten speichert sie die Prozesskennungen in `~/Library/Application Support/de.neuzeit.cloudpause/Pause.json`. Bei einem unerwarteten Ende versucht ein separater Hilfsprozess, die Dienste wieder freizugeben. Bleibt ein Eintrag zurück, versucht CloudPause die Freigabe beim nächsten Start erneut.

## Selbst bauen und testen

Öffne mit installiertem Xcode ein Terminal im Projektordner. Die Skripte benötigen keine zusätzlichen Pakete.

```sh
./test.sh
./build.sh
./CloudPause.app/Contents/MacOS/CloudPause --diagnose
```

Der Build erzeugt `CloudPause.app` im Projektordner. Die Diagnose prüft die Erkennung der Drive-Dienste, die Zugriffsrechte und den Hilfsprozess. Sie löst keine Pause aus. Meldet macOS „Zugriff verweigert“ oder Fehler 1, ist die Pause in dieser Umgebung nicht verfügbar.

Die Tests decken Zeitgrenzen, manuelle Freigabe, fehlgeschlagene Pausen, bereits gestoppte Prozesse, Prozesswechsel und die Wiederherstellung ab. Der Integrationstest hält ausschließlich zwei eigene Testprozesse an und simuliert den Zeitablauf sowie eine unterbrochene Verbindung zum Hilfsprozess.

Bei der Prüfung von Version 1.0 auf macOS 27.3 bestanden der Build, die Signaturprüfung und die automatisierten Tests. Die Diagnose erkannte zwei Dienste. In der eingeschränkten Testumgebung verweigerte macOS den Zugriff auf die Drive-Erweiterung.

[Apple-Dokumentation zur Dateipause](https://developer.apple.com/documentation/foundation/filemanager/pausesyncforubiquitousitem%28at%3Acompletionhandler%3A%29) · [Apple-Handbuch zum Finder-Status](https://support.apple.com/de-de/guide/mac-help/mchlc994344b/mac)
