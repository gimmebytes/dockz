# Tasks: VM Smoke Test Harness

## Implementierungsplan

- [ ] 1. Harness-Grundgerüst und Konfigurationsschnittstelle anlegen
  - `scripts/vm-smoke-test.sh` mit Bash-3.2-kompatiblem `set -euo pipefail` erstellen.
  - Argumente `--build`, `--app`, `--keep-data` und `--keep-logs` sowie die dokumentierten `DOCKZ_SMOKE_*`-Variablen parsen.
  - Run-ID, Artefaktverzeichnis, Run-Label und Exit-Code-Klassen definieren.
  - Image-Override auf expliziten Nicht-`latest`-Tag oder Digest validieren.
  - _Requirements: R1, R4, R5_

- [ ] 2. Schrittausführung, Timeouts und Fehlerdiagnose implementieren
  - `run_step NAME LIMIT COMMAND ...` mit Hintergrundprozess, Watchdog, `TERM`/`KILL` und Erhalt des Exit-Status umsetzen.
  - Separaten Assertionspfad für erwartete Exit-Codes ungleich 0 vorsehen.
  - `summary.log`, Schritt-Logs, `FAILED_STEP`, Dauer und maschinenlesbare Abschlussmeldung erzeugen.
  - `DOCKZ_SMOKE_FAIL_AT` für die Abnahme des Fehlerpfads implementieren.
  - Timeout-Marker und label-basiertes Cleanup nach abgebrochenen Docker-Kommandos ergänzen.
  - _Requirements: R1, R4_

- [ ] 3. Preflight und Release-Build-Prüfung umsetzen
  - macOS 15+, Apple Silicon, Werkzeuge, freien Plattenplatz, Host-Port und Download-Erreichbarkeit prüfen.
  - Bereits laufende DockZ-Instanz erkennen und kontrolliert mit Umgebungsfehler abbrechen, ohne sie zu beenden.
  - `--build` über `scripts/build-and-bundle-app.sh` ausführen; `--app` und Standard-Buildpfad unterstützen.
  - Binary, Gast-Ressourcen, strikte Codesignatur und Virtualization-Entitlement validieren.
  - Umgebungs-, Build- und Produktfehler den definierten Exit-Code-Klassen zuordnen.
  - _Requirements: R1, R5_

- [ ] 4. Isolation und sicheren Cleanup-Rahmen implementieren
  - Kurzen Work-Root unter `/tmp` und Daten-Root vor jedem App-/CLI-Aufruf anlegen und verifizieren.
  - Temporäres `DOCKER_CONFIG` setzen und geerbte Docker-Zielvariablen für Kindprozesse entfernen.
  - Bind-Verzeichnis unter `$HOME` erzeugen.
  - Vorher-Zustand von `~/.dockz`, aktivem Docker-Context und Benutzer-Docker-Konfiguration ohne Inhaltskopien erfassen.
  - `EXIT`- und Signal-Traps, idempotenten Cleanup, PID-Verwaltung und validiertes Löschen ausschließlich eigener Pfade umsetzen.
  - _Requirements: R2, R4_

- [ ] 5. VM- und Docker-Bootstrap implementieren
  - `DockZ -dockz.storageRoot <data-root> build-image` mit eigenem Timeout ausführen und `disk.img` prüfen.
  - Docker-CLI in der produktiven Reihenfolge auflösen und bei Bedarf `install-docker-cli` im Test-Root ausführen.
  - App direkt über `Contents/MacOS/DockZ` mit isolierter Umgebung starten und nur die eigene PID speichern.
  - Früh verifizieren, dass Lock, Logs und Laufzeitdaten im temporären Root entstehen; Root-Fallback als Fehler behandeln.
  - Auf App-Prozess, Socket, Context und erfolgreiches `docker info` warten.
  - _Requirements: R2, R3_

- [ ] 6. Docker-Kernprüfungen implementieren
  - `docker version` und kompakte `docker info`-Nachweise über `--context dockz` ausführen.
  - Versioniertes ARM64-Image pullen und aufgelösten Digest protokollieren.
  - Container-Ausgabe und Exit-Code 0 prüfen.
  - Erwarteten Exit-Code ungleich 0 prüfen.
  - Bind Mount mit Host-Datei lesen und Gast-Datei auf dem Host gegenprüfen.
  - Eigenes Netzwerk und Volume erzeugen, einem Container zuordnen und Volume-Inhalt mit einem zweiten Container prüfen.
  - Webcontainer auf `127.0.0.1` veröffentlichen und HTTP-Erreichbarkeit mit Retry und Timeout prüfen.
  - _Requirements: R3_

- [ ] 7. Vollständiges Cleanup und Nachbedingungen verifizieren
  - Container, Netzwerk und Volume explizit sowie ausschließlich über das Run-Label entfernen.
  - Verbleibende Run-Ressourcen vor dem Stoppen der VM prüfen.
  - Eigene App-PID begrenzt mit `TERM`, danach gezielt mit `KILL` beenden und `wait` ausführen.
  - Temporären Context, Daten-Root, Work-Root und Bind-Verzeichnis entfernen.
  - Verschwinden der eigenen PID und temporären Pfade prüfen.
  - Benutzerzustand erneut erfassen und Abweichungen als Isolationsfehler melden.
  - Cleanup-Fehler auch nach erfolgreichen Prüfungen zu einem nonzero Gesamtergebnis machen.
  - _Requirements: R2, R4_

- [ ] 8. Diagnoseaufbereitung und Secret-Redaction ergänzen
  - Bei Fehler `host.log`, `console*.log`, `builder/build.log` und App-Ausgabe in das Artefaktverzeichnis übernehmen.
  - Docker-Konfiguration, Zertifikate und sensible Kontextdaten ausdrücklich von der Sammlung ausschließen.
  - Redaction für Token-, Passwort-, Authorization- und URL-Userinfo-Muster implementieren.
  - Redaction mit harmlosen Canary-Strings prüfen und sicherstellen, dass kein `set -x` oder `env`-Dump aktiv ist.
  - Erfolgs- und Fehlerausgabe um den Artefaktpfad ergänzen.
  - _Requirements: R4_

- [ ] 9. Dokumentation und self-hosted Workflow ergänzen
  - `docs/vm-smoke-test.md` mit Voraussetzungen, GUI-Sitzung, Aufruf, Timeouts, Exit-Codes, Log-Orten, Debug-Optionen und bekannten Grenzen schreiben.
  - In `.github/CONTRIBUTING.md` auf den Smoke-Test verweisen.
  - `.github/workflows/vm-smoke.yml` mit `workflow_dispatch`, optionalem Zeitplan, self-hosted macOS-15-ARM64-Labels, Concurrency und 60-Minuten-Timeout anlegen.
  - Fehlerartefakte mit begrenzter Aufbewahrung hochladen; keine ungeprüfte Fork-PR-Ausführung auf dem Runner erlauben.
  - Bestehende `.github/workflows/ci.yml` unverändert lassen.
  - _Requirements: R5_

- [ ] 10. Abnahme auf einem unterstützten Mac durchführen
  - `bash -n` und, falls verfügbar, `shellcheck` ausführen.
  - Zwei aufeinanderfolgende Standardläufe erfolgreich durchführen und deren Unabhängigkeit prüfen.
  - Vorher-/Nachher-Nachweis für `~/.dockz` und den aktiven Docker-Context erbringen.
  - Fehler per `DOCKZ_SMOKE_FAIL_AT` auslösen und nonzero Exit, erhaltene Logs sowie vollständiges Cleanup prüfen.
  - Mindestens einen Timeout-Pfad und einen manuellen Abbruch prüfen.
  - Ergebnisse, verwendete Docker-CLI, Image-Digest und etwaige Runner-Besonderheiten in der Dokumentation festhalten.
  - _Requirements: R1, R2, R3, R4, R5 und Gesamtabnahme_

## Definition of Done

- Alle Aufgaben sind umgesetzt und die Gesamtabnahme aus `requirements.md` ist erfüllt.
- Ein Standardlauf hinterlässt keine Test-VM, Container, Netzwerke, Volumes, Kontexte oder temporären Daten.
- Ein absichtlich ausgelöster Fehler erzeugt einen nonzero Exit-Code, erhält Diagnosedaten und räumt trotzdem auf.
- Produkt-, Umgebungs-, Build- und Timeout-Fehler sind unterscheidbar.
- Die bestehende Build- und Unit-Test-CI läuft unverändert.