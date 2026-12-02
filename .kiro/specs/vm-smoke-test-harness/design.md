# Design: VM Smoke Test Harness

## 1. Entwurfsentscheidung

Der Smoke-Test wird als eigenständiges Bash-Harness unter `scripts/vm-smoke-test.sh` umgesetzt. Er startet die tatsächlich gebaute und signierte App `build/DockZ.app`, erzeugt in einem Wegwerf-Datenverzeichnis eine echte Docker-VM und prüft diese über die Docker-CLI.

Die produktive App bleibt unverändert. Die vorhandenen Oberflächen reichen aus:

- `-dockz.storageRoot <pfad>` für einen isolierten Daten-Root,
- `DockZ build-image` für ein eigenes VM-Image ohne GUI-Onboarding,
- `DockZ install-docker-cli`, falls keine System-Docker-CLI vorhanden ist,
- `build/DockZ.app/Contents/MacOS/DockZ` als startbarer Release-Build,
- der feste Docker-Context `dockz` innerhalb eines temporären `DOCKER_CONFIG`,
- `{daten-root}/docker.sock`, `host.log`, `console.log` und `builder/build.log`.

Der Harness wird bewusst nicht Teil von `DockzApp test`: Der In-process-Testrunner kann weder seinen eigenen App-Prozess noch Virtualization.framework, GUI-Lifecycle, Docker-Kontext und Prozess-Cleanup realistisch prüfen.

## 2. Betroffene Dateien

| Datei | Zweck |
|---|---|
| `scripts/vm-smoke-test.sh` | Einstiegspunkt, Isolation, Prüfschritte, Timeouts, Cleanup und Diagnose |
| `docs/vm-smoke-test.md` | Voraussetzungen, Aufruf, Timeouts, Exit-Codes, Log-Orte und bekannte Grenzen |
| `.github/workflows/vm-smoke.yml` | Separater, manuell bzw. zeitgesteuert laufender self-hosted Workflow |
| `.github/CONTRIBUTING.md` | Kurzer Verweis auf den neuen Test und seine Dokumentation |

`Package.swift`, die bestehende CI und produktiver Swift-Code werden nicht geändert.

## 3. Technische Randbedingungen

### 3.1 Storage-Root

`StorageLocation.currentRoot` fällt auf `~/.dockz` zurück, wenn der per `-dockz.storageRoot` übergebene Pfad noch nicht existiert. Deshalb muss der Harness jedes Datenverzeichnis **vor dem ersten App- oder CLI-Aufruf** selbst anlegen und dessen Existenz prüfen.

Das Arbeitsverzeichnis wird kurz gehalten, beispielsweise `/tmp/dz-smoke.XXXXXX`. Das vermeidet das 103-Byte-Limit für Unix-Socket-Pfade. Der Daten-Root liegt darunter, etwa `/tmp/dz-smoke.Ab3X9z/data`.

### 3.2 App- und Image-Start

Ein frischer Daten-Root ohne `disk.img` öffnet das GUI-Onboarding und startet keine Docker-VM. Der Harness erzeugt das Image deshalb zuerst über:

```text
DockZ -dockz.storageRoot <data-root> build-image
```

Anschließend wird geprüft, dass `disk.img` existiert. Erst danach startet die App normal. Das GUI-Onboarding und die damit verbundene Shell-Integration werden nicht ausgelöst.

Verwendet wird das App-Bundle, nicht nur `.build/release/DockzApp`, weil Bundle-Ressourcen und die Signatur mit `com.apple.security.virtualization` für den echten VM-Pfad erforderlich sind.

### 3.3 Docker-CLI und Context

Die CLI-Auflösung des Harness folgt `DockerCLI.resolve()`:

1. `/opt/homebrew/bin/docker`
2. `/usr/local/bin/docker`
3. `/usr/bin/docker`
4. `<data-root>/bin/docker`

Ist keine CLI vorhanden, installiert `DockZ install-docker-cli` die verwaltete CLI im Test-Root. Der Harness verwendet anschließend denselben expliziten CLI-Pfad wie die App-Auflösung.

Für alle Kindprozesse gilt:

- `DOCKER_CONFIG=<work-root>/docker-config`,
- `DOCKER_HOST`, `DOCKER_CONTEXT`, `DOCKER_TLS_VERIFY` und `DOCKER_CERT_PATH` werden entfernt,
- Docker-Aufrufe verwenden ausdrücklich `--context dockz`,
- es wird niemals `docker context use` gegen eine Benutzerkonfiguration ausgeführt.

Der Context-Name `dockz` ist unproblematisch, weil der gesamte Context-Store temporär ist.

### 3.4 Readiness

Die Existenz von `docker.sock` ist kein ausreichender Bereitschaftsnachweis: Die Socket-Bridge wird vor dem ersten erfolgreichen Docker-Ping geöffnet.

Der Harness wartet deshalb nacheinander auf:

1. eigener App-Prozess lebt,
2. `docker.sock` existiert,
3. Context `dockz` im temporären `DOCKER_CONFIG` existiert,
4. `docker --context dockz info` ist erfolgreich.

Erst danach laufen die fachlichen Prüfungen.

### 3.5 Bind Mounts

Der Gast mountet das Host-Home-Verzeichnis unter demselben absoluten Pfad. Ein Verzeichnis unter `/tmp` oder `$TMPDIR` ist aus Sicht der VM daher nicht als identischer Host-Pfad verfügbar.

Das Bind-Testverzeichnis wird mit `mktemp -d "$HOME/.dockz-smoke-bind.XXXXXX"` angelegt. Der Harness prüft darin:

- Host-Datei im Container lesen,
- Datei aus dem Container auf dem Host sehen,
- Inhalte in beide Richtungen vergleichen.

### 3.6 Port-Forwarding

Der Test veröffentlicht einen Container-Port ausdrücklich auf `127.0.0.1`, nicht auf `localhost`, damit kein zusätzliches IPv6-`::1`-Verhalten mitgeprüft wird. Der Host-Port ist konfigurierbar und standardmäßig ein freier, nicht privilegierter Port.

Da Gast-IP-Auflösung, Event-Verarbeitung und Port-Reconciliation asynchron sind, wird die HTTP-Erreichbarkeit mit Wiederholungen und eigenem Timeout geprüft.

### 3.7 Prozess- und Shell-Grenzen

- Zielplattform des Harness ist `/bin/bash` in der unter macOS ausgelieferten Bash-3.2-Version.
- Es werden keine assoziativen Arrays, `mapfile`, `wait -n` oder Bash-4-only-Features verwendet.
- macOS liefert kein verlässliches GNU-`timeout`; der Harness bringt einen eigenen Watchdog mit.
- Die App wird direkt über ihr Bundle-Binary gestartet. Nur die eigene `$!`-PID wird gespeichert und später beendet.
- `pkill`, `killall`, `docker system prune` und pauschales Löschen fremder Kontexte sind untersagt.

## 4. Aufruf und Konfiguration

### 4.1 CLI

```text
scripts/vm-smoke-test.sh [--build | --app <DockZ.app>] [--keep-data] [--keep-logs]
```

- Ohne Option wird ein vorhandener Build verwendet oder bei Bedarf der dokumentierte Build-Prozess gestartet.
- `--build` erzwingt `scripts/build-and-bundle-app.sh`.
- `--app` verwendet einen expliziten App-Bundle-Pfad.
- `--keep-data` ist eine Debug-Option und bewahrt den temporären Daten-Root; der Pfad wird ausgegeben.
- `--keep-logs` bewahrt auch bei Erfolg die vollständigen Schritt- und App-Logs.

Ein Standardlauf ohne Debug-Optionen räumt alle temporären Daten auf.

### 4.2 Umgebungsvariablen

| Variable | Standard | Bedeutung |
|---|---:|---|
| `DOCKZ_SMOKE_IMAGE` | `nginx:1.27.5-alpine` | Versioniertes ARM64-Testimage; `latest` wird abgelehnt |
| `DOCKZ_SMOKE_PORT` | automatisch | Fester Host-Port für den Port-Test |
| `DOCKZ_SMOKE_BUILD_TIMEOUT` | `900` | Release-Build in Sekunden |
| `DOCKZ_SMOKE_IMAGE_BUILD_TIMEOUT` | `2400` | VM-Image-Build in Sekunden |
| `DOCKZ_SMOKE_VM_TIMEOUT` | `300` | App-/VM-Start in Sekunden |
| `DOCKZ_SMOKE_DOCKER_TIMEOUT` | `180` | Docker- und Context-Bereitschaft in Sekunden |
| `DOCKZ_SMOKE_COMMAND_TIMEOUT` | `30` | Kurze Docker-Kommandos in Sekunden |
| `DOCKZ_SMOKE_PULL_TIMEOUT` | `600` | Image-Pull in Sekunden |
| `DOCKZ_SMOKE_CHECK_TIMEOUT` | `120` | Einzelne fachliche Prüfungen in Sekunden |
| `DOCKZ_SMOKE_PORT_TIMEOUT` | `120` | Port-Erreichbarkeit in Sekunden |
| `DOCKZ_SMOKE_CLEANUP_TIMEOUT` | `60` | Aufräumen in Sekunden |
| `DOCKZ_SMOKE_FAIL_AT` | leer | Nur für Abnahme: benannten Prüfschritt absichtlich fehlschlagen lassen |

Das Standardimage wird bei der Implementierung auf Existenz und `linux/arm64` geprüft. Der aufgelöste Image-Digest wird protokolliert, damit ein Lauf reproduzierbar zugeordnet werden kann. Ein Override muss ebenfalls einen expliziten Tag oder Digest enthalten.

## 5. Ablauf

### Phase A: Preflight und Build

1. Run-ID aus Zeitstempel und PID erzeugen, `umask 077` setzen.
2. macOS-Hauptversion mindestens 15 und `arm64` prüfen.
3. Benötigte Werkzeuge prüfen: unter anderem `curl`, `nc`, `mktemp`, `shasum`, `codesign`, `plutil`; `swift` nur beim Bauen.
4. Auf eine bereits laufende DockZ-Instanz prüfen. Falls vorhanden: kontrolliert mit Umgebungsfehler abbrechen, ohne sie zu beenden oder wiederzuverwenden.
5. Ausreichend freien Plattenplatz und einen freien Host-Port prüfen.
6. Netzwerkzugriff zu den benötigten Download-Quellen prüfen. Ein hier festgestellter Netzwerkausfall ist ein Umgebungsfehler.
7. App bauen oder vorhandenes Bundle prüfen:
   - Binary ist ausführbar,
   - Gast-Ressourcen sind vorhanden,
   - `codesign --verify --strict` ist erfolgreich,
   - Virtualization-Entitlement ist vorhanden.

### Phase B: Isolierte Umgebung

1. Work-Root und Daten-Root mit `mktemp` erzeugen; Daten-Root explizit anlegen und verifizieren.
2. Temporäres `DOCKER_CONFIG` anlegen und geerbte Docker-Zielvariablen entfernen.
3. Bind-Verzeichnis unter `$HOME` anlegen.
4. Vorher-Zustand des Benutzerkontexts erfassen:
   - Existenz und Datei-Metadaten von `~/.dockz`, ohne Inhalte zu kopieren,
   - aktiver Docker-Context als Name, sofern eine CLI verfügbar ist,
   - Metadaten der Benutzer-Docker-Konfiguration, ohne sie in Artefakte zu kopieren.
5. Eindeutiges Run-Label und Ressourcennamen festlegen: `com.dockz.smoke.run=<run-id>`.

### Phase C: Bootstrap

1. VM-Image mit `build-image` im Test-Root erzeugen und `disk.img` prüfen.
2. Docker-CLI auflösen oder verwaltet installieren.
3. App direkt mit bereinigter Umgebung starten:
   - `-dockz.storageRoot <data-root>`,
   - `DOCKER_CONFIG=<work-root>/docker-config`,
   - stdout/stderr in eigene Logdateien,
   - PID sofort speichern.
4. Früh prüfen, dass `host.log`, Lock-Datei und weitere Laufzeitdaten im Test-Root entstehen. Ein unerwarteter Root-Fallback bricht den Lauf sofort ab.

### Phase D: Docker-Kernpfad

1. Auf VM, Socket, Context und `docker info` warten.
2. `docker version` erfolgreich ausführen; kompakte Serverinformationen protokollieren.
3. Testimage mit explizitem Nicht-`latest`-Tag pullen.
4. Container-Ausgabe und Exit-Code 0 prüfen.
5. Erwarteten Exit-Code ungleich 0 prüfen, ohne ihn als Harness-Fehler zu behandeln.
6. Bind Mount in beide Richtungen prüfen.
7. Eigenes Netzwerk und Volume erzeugen, einem Container zuordnen und Volume-Inhalt mit einem zweiten Container gegenprüfen.
8. Webcontainer mit `-p 127.0.0.1:<host-port>:80` starten und HTTP-Antwort über `127.0.0.1` mit Retries prüfen.

Jeder Schritt hat einen stabilen Namen, ein Timeout und ein eigenes Log. `DOCKZ_SMOKE_FAIL_AT=<schritt>` löst nach der eigentlichen Prüfung einen kontrollierten Fehler aus, damit Fehlerpfad und Cleanup abgenommen werden können.

### Phase E: Cleanup und Nachbedingungen

Die Reihenfolge ist verbindlich:

1. Testcontainer über explizite Namen und Run-Label stoppen und entfernen.
2. Testnetzwerk und Testvolume entfernen.
3. Verbliebene Ressourcen mit dem Run-Label prüfen; nur diese dürfen eingesammelt werden.
4. Eigene App-PID mit `TERM` beenden, begrenzt warten, danach nur diese PID mit `KILL` beenden und `wait` ausführen.
5. Temporären Docker-Context durch Entfernen des temporären `DOCKER_CONFIG` beseitigen.
6. Daten-Root, Work-Root und Bind-Verzeichnis entfernen.
7. Prüfen, dass eigene PID und temporäre Pfade verschwunden sind.
8. Benutzerzustand erneut erfassen und mit dem Vorher-Zustand vergleichen.

Vor jedem rekursiven Löschen werden Pfad, erwartetes Präfix und Run-ID validiert. Ein leerer oder unerwarteter Pfad führt zum Abbruch statt zu `rm -rf`.

## 6. Schrittausführung, Fehler und Signale

### 6.1 `run_step`

Eine zentrale Funktion `run_step NAME LIMIT COMMAND ...` kapselt jeden Prüfschritt:

- Schrittbeginn und Limit ausgeben,
- Kommando im Hintergrund starten,
- Watchdog mit `TERM`, kurzer Nachlaufzeit und `KILL` verwenden,
- Exit-Status des Kommandos erhalten,
- Erfolg, Fehler oder Timeout mit Dauer protokollieren,
- bei Timeout einen eindeutigen Marker `STEP_TIMEOUT name=... limit=...` erzeugen.

Für erwartete Exit-Codes ungleich 0 gibt es eine separate Assertion-Funktion. Ein Timeout eines Docker-Kommandos löst zusätzlich label-basiertes Cleanup aus, weil ein beendeter CLI-Prozess einen Container zurücklassen kann.

### 6.2 Traps

- `set -euo pipefail`,
- `trap cleanup EXIT`,
- `INT`, `TERM` und `HUP` setzen einen Abbruchstatus und rufen `exit` auf, damit der `EXIT`-Trap genau einmal läuft,
- idempotenter Cleanup-Guard,
- aktuell laufender Kindprozess wird bei einem Signal beendet,
- ursprünglicher Exit-Code bleibt erhalten,
- schlägt Cleanup nach einem ansonsten erfolgreichen Lauf fehl, endet der Gesamtlauf trotzdem nonzero.

### 6.3 Exit-Codes

| Code | Klasse | Beispiele |
|---:|---|---|
| `0` | Erfolg | Alle Prüfungen und Cleanup erfolgreich |
| `1` | Produkt-/Assertion-Fehler | Ausgabe, Exit-Code, Bind Mount, HTTP oder Isolation falsch |
| `2` | Umgebungsfehler | Falsches macOS, Intel, fehlendes Werkzeug, laufende DockZ-Instanz, belegter Port, kein Netzwerk |
| `3` | Build-/Bootstrap-Fehler | Release-Build, Image-Build oder CLI-Installation fehlgeschlagen |
| `124` | Timeout | Benannter Schritt hat sein Limit überschritten |
| `130` / `143` | Abbruch | Manueller Interrupt bzw. Termination |

Die Abschlussmeldung enthält maschinenlesbar Schritt, Fehlerklasse und Log-Ort, beispielsweise:

```text
DOCKZ_SMOKE_FAILED step=port-forward kind=timeout logs=build/smoke-artifacts/<run-id>
```

## 7. Logs, Diagnose und Secrets

Artefakte liegen unter `build/smoke-artifacts/<run-id>/`:

- `summary.log`: Run-ID, Schritt, Ergebnis, Dauer und Exit-Code,
- `FAILED_STEP`: Name des fehlgeschlagenen Schritts,
- ein Log je Prüfschritt,
- App-stdout und App-stderr,
- bei Fehler Kopien von `host.log`, `console*.log` und `builder/build.log`,
- kompakte Docker-Versions- und Serverinformationen.

Bei Erfolg bleiben standardmäßig nur kompakte Zusammenfassungen erhalten. Bei Fehler bleiben die Diagnosedaten erhalten und ihr Pfad wird ausgegeben. Die VM-Disk wird nicht als Artefakt gesammelt.

Schutzregeln:

- kein `set -x`,
- kein `env`-Dump,
- keine Registry-Logins,
- keine Docker-Konfiguration, Zertifikate oder Kontext-Metadaten in Artefakte kopieren,
- kein ungefiltertes `docker context inspect`,
- `umask 077` für Arbeits- und Logdateien,
- Textlogs vor dem Archivieren zusätzlich redigieren: `auth`, `identitytoken`, `password`, `token`, `secret`, `Authorization`, `Bearer` und URL-Userinfo maskieren.

Die Redaction wird mit harmlosen Canary-Strings geprüft. Sie ist die zweite Verteidigungslinie; primär werden sensible Daten gar nicht erst protokolliert.

## 8. CI-Integration

Der Workflow `.github/workflows/vm-smoke.yml` ist vom bestehenden PR-Build getrennt:

- `workflow_dispatch` und optional ein Zeitplan,
- self-hosted Runner mit macOS 15, ARM64 und angemeldeter GUI-Sitzung,
- Concurrency auf einen Smoke-Lauf pro Runner begrenzen,
- Job-Timeout von 60 Minuten,
- Diagnose-Artefakte nur bei Fehler und mit begrenzter Aufbewahrung,
- keine automatische Ausführung ungeprüften Fork-PR-Codes auf dem privilegierten Runner,
- kein GitHub-hosted Runner, solange Virtualization.framework und GUI-Betrieb dort nicht nachgewiesen sind.

Die bestehende `.github/workflows/ci.yml` bleibt unverändert.

## 9. Verifikationsstrategie

| Anforderung | Nachweis |
|---|---|
| R1 | Preflight-Negativfälle, `--build`/`--app`, Timeout eines benannten Schritts, Exit-Codes |
| R2 | Vorher-/Nachher-Vergleich von `~/.dockz` und Docker-Context; Prüfung, dass alle Laufzeitdaten im Test-Root entstehen |
| R3 | Zwei erfolgreiche End-to-end-Läufe mit Ausgabe, Exit-Code, Bind Mount, Volume, Netzwerk und Loopback-Port |
| R4 | `DOCKZ_SMOKE_FAIL_AT` in einem Prüfschritt: nonzero Exit, `FAILED_STEP`, erhaltene Logs und vollständiges Cleanup |
| R5 | Zwei aufeinanderfolgende unabhängige Läufe, dokumentierter self-hosted Workflow, unveränderte bestehende CI |

Zusätzlich werden `bash -n` und, falls auf dem Entwicklungssystem verfügbar, `shellcheck` ausgeführt. Die eigentliche VM-Abnahme erfordert einen unterstützten Apple-Silicon-Mac und kann nicht durch die Shell-Syntaxprüfung ersetzt werden.

## 10. Bewusste Grenzen und Risiken

- Der Harness prüft nicht den produktiven Graceful-Shutdown; dafür ist eine eigene Lifecycle-Spec vorgesehen.
- Eine GUI-Sitzung wird für `NSApplication` und Virtualization.framework zunächst vorausgesetzt und muss auf dem self-hosted Runner verifiziert werden.
- Docker-Hub-Verfügbarkeit und Rate-Limits bleiben externe Abhängigkeiten; sie werden als Umgebungsfehler klassifiziert, sofern der Preflight sie bereits erkennt.
- Eine systemweit installierte Docker-CLI wird wie im produktiven Auflösungspfad verwendet. Ihr Pfad und ihre Version werden protokolliert, damit Unterschiede zwischen Runnern erklärbar bleiben.
- Die optionale produktive Härtung von `StorageLocation` gegen den stillen Fallback ist nicht Teil dieser Spec. Das vorherige `mkdir` ist die verbindliche Gegenmaßnahme des Harness.