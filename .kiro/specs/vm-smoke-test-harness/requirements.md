# Requirements: VM Smoke Test Harness

## Kontext

DockZ besitzt bereits Unit-Tests für reine Geschäftslogik und eine CI, die die App baut. Die zentrale Funktion – eine echte Linux-VM mit `dockerd` zu starten und darüber Container auszuführen – wird dabei nicht automatisiert geprüft.

Diese Spec schafft einen reproduzierbaren, isolierten Smoke-Test für genau diesen Kernpfad. Er ist die Voraussetzung dafür, spätere Härtungsänderungen sicher und in kleinen PRs vorzunehmen.

## Ziel

Ein Entwickler kann mit einem dokumentierten Befehl einen Release-Build von DockZ starten, eine isolierte Docker-VM hochfahren, wenige kritische Docker-Workflows prüfen und die Umgebung wieder vollständig aufräumen.

## Nicht-Ziele

- Kein Ersatz für die vollständige Docker-Kompatibilitätsmatrix.
- Keine Tests für Sleep/Wake, Upgrades, Kubernetes oder Linux-Machines; diese erhalten eigene Specs.
- Keine Signierung, Notarisierung oder Veröffentlichung von Artefakten.
- Keine Performance-Benchmarks.
- Keine Änderung am produktiven Verhalten von DockZ, sofern sie nicht für die Isolation des Tests zwingend erforderlich ist.

## Anforderungen

### R1: Reproduzierbarer Einstieg

**User Story:** Als Maintainer möchte ich den Smoke-Test mit einem dokumentierten Befehl ausführen, damit ich ihn lokal und in CI gleich verwenden kann.

Akzeptanzkriterien:

- Der Einstiegspunkt prüft vor dem Start, ob macOS 15 oder neuer und Apple Silicon vorhanden sind.
- Der Einstiegspunkt prüft die benötigten Werkzeuge und meldet fehlende Voraussetzungen verständlich.
- Der Test kann einen vorhandenen Release-Build verwenden oder diesen über den dokumentierten Build-Prozess erzeugen.
- Der gesamte Lauf endet mit Exit-Code 0 bei Erfolg und einem von 0 verschiedenen Exit-Code bei einem Fehler.
- Jeder Prüfschritt hat ein explizites Timeout; ein hängender Schritt beendet den Lauf mit einer eindeutigen Fehlermeldung.

### R2: Vollständige Isolation

**User Story:** Als Entwickler möchte ich den Smoke-Test ausführen, ohne meine eigene DockZ-Installation, Docker-Konfiguration oder laufenden Container zu verändern.

Akzeptanzkriterien:

- Der Test verwendet ein neu angelegtes, temporäres Datenverzeichnis und den vorhandenen Mechanismus zur Wahl des DockZ-Storage-Roots.
- Der Docker-CLI-Kontext und die Docker-Konfiguration des Tests liegen in einem eigenen temporären `DOCKER_CONFIG`.
- Der Test liest und schreibt nicht in das Standardverzeichnis `~/.dockz`.
- Der Test verändert weder den aktuellen Docker-Context des Benutzers noch dessen vorhandene Docker-Contexts.
- Eine bereits laufende DockZ-Instanz wird weder beendet noch wiederverwendet; der Test bricht in diesem Fall kontrolliert ab oder verwendet eine nachweislich getrennte Instanz.
- Der Test löscht ausschließlich Ressourcen, die er selbst erzeugt hat.

### R3: VM- und Docker-Kernpfad

**User Story:** Als Maintainer möchte ich den tatsächlich ausgelieferten VM- und Docker-Pfad prüfen, damit ein erfolgreicher Test mehr aussagt als die Unit-Tests.

Akzeptanzkriterien:

- Der Test startet die gebaute DockZ-App und wartet, bis die VM und der Docker-Socket betriebsbereit sind.
- Der Test führt über den isolierten Docker-Context mindestens `docker version` und `docker info` erfolgreich aus.
- Der Test startet einen Container aus einem versionierten, nicht mit `latest` referenzierten Image und prüft dessen Ausgabe sowie Exit-Code.
- Der Test prüft einen Bind Mount mit einer temporären Datei in beide Richtungen.
- Der Test veröffentlicht einen TCP-Port eines Containers und prüft dessen Erreichbarkeit über die dokumentierte Loopback-Adresse.
- Der Test stoppt und entfernt die erzeugten Container, Netzwerke und Volumes.

### R4: Verlässliches Aufräumen und Diagnose

**User Story:** Als Maintainer möchte ich bei einem Fehlschlag genug Informationen zur Ursachensuche erhalten, ohne dass Testreste den nächsten Lauf beeinflussen.

Akzeptanzkriterien:

- Das Aufräumen läuft auch bei Fehlern und bei manueller Unterbrechung, soweit das Betriebssystem dies zulässt.
- Ein erfolgreicher Lauf hinterlässt keine Test-VM, Container, Volumes, Kontexte oder temporären Daten.
- Ein fehlgeschlagener Lauf bewahrt die relevanten Logs und den Namen des fehlgeschlagenen Schritts auf.
- Die Ausgabe nennt mindestens den aktuellen Schritt, dessen Ergebnis und den Ort der Diagnoseinformationen.
- Zugangsdaten, Tokens und Inhalte aus der Docker-Konfiguration werden nicht in Logs übernommen.

### R5: Wiederholbarkeit und CI-Eignung

**User Story:** Als Reviewer möchte ich den Smoke-Test als verlässliches Qualitätsgate verwenden, damit spätere Änderungen den Docker-Kernpfad nicht unbemerkt beschädigen.

Akzeptanzkriterien:

- Zwei aufeinanderfolgende Läufe auf demselben Rechner sind unabhängig voneinander und liefern dasselbe Ergebnis.
- Der Test ist für einen self-hosted macOS-15-Arm64-Runner dokumentiert; ein GitHub-hosted Runner wird nur verwendet, wenn die benötigte Virtualization.framework-Funktionalität dort nachweislich verfügbar ist.
- Die bestehende CI für Build und Unit-Tests bleibt unverändert lauffähig.
- Die Dokumentation beschreibt Voraussetzungen, Aufruf, Timeouts, Log-Orte und bekannte Grenzen.
- Ein Fehlschlag des Smoke-Tests ist von einem Fehler der Testumgebung unterscheidbar.

## Abnahmekriterien für die gesamte Spec

- Der Smoke-Test läuft zweimal hintereinander erfolgreich auf einem unterstützten Mac.
- Vor und nach dem Lauf sind das Standard-Datenverzeichnis von DockZ und der aktive Docker-Context des Benutzers unverändert.
- Ein absichtlich herbeigeführter Fehler in einem Prüfschritt erzeugt einen von 0 verschiedenen Exit-Code und erhält die zugehörigen Logs.
- Der Testumfang und die bewusst ausgelassenen Prüfungen sind dokumentiert.
