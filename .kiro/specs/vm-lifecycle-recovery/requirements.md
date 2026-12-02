# Requirements: VM Lifecycle Recovery

> **Status: Stub — Reihenfolge 2.** Dieser Stub hält Ziel und Scope fest. Vor einer Implementierung werden messbare Akzeptanzkriterien sowie `design.md` und `tasks.md` ergänzt.

## Kontext

Der VM-Smoke-Test prüft den erfolgreichen Start und den Kernpfad. Für den täglichen Betrieb müssen zusätzlich Zustandsübergänge und Fehlerfälle verlässlich sein: Start, Stopp, Neustart, Absturz, Sleep/Wake und die Uhr des Gasts.

## Ziel

Die Docker-VM verhält sich bei wiederholten und unterbrochenen Lifecycle-Operationen vorhersehbar, ohne doppelte VMs, veraltete Sperren oder unbemerkt verlorene Zustände.

## Vorläufiger Scope

- Eindeutige Zustände und erlaubte Übergänge für Start, Stopp und Restart.
- Idempotentes bzw. klar abgelehntes Verhalten bei doppelten oder konkurrierenden Befehlen.
- Recovery nach App-Absturz, VM-Absturz, stale PID-/Lock-Dateien und verwaisten Sockets.
- Kontrollierter Stopp mit Timeout und nachvollziehbarem erzwungenem Stopp.
- Sleep/Wake des Macs einschließlich Uhrzeitabgleich und Wiederherstellung der Docker-Bereitschaft.
- Konsistenz zwischen VM-Zustand, Docker-Socket, Context und UI.
- Diagnose der jeweiligen Zustandsübergänge ohne sensible Daten.

## Abgrenzung

- Der reproduzierbare Happy-Path-Aufbau gehört zu `vm-smoke-test-harness`.
- Datenmigrationen und Rollback von Disk-Metadaten gehören zu `data-safety-and-upgrades`.
- Compose-, Netzwerk- und Bind-Mount-Verhalten erhalten eigene Specs.

## Zu klärende Fragen

- Welche Zustände sind für UI und Automatisierung öffentlich sichtbar?
- Wann darf ein Neustart automatisch erfolgen und wann ist eine Benutzerentscheidung nötig?
- Wie wird ein absichtlich herbeigeführter Crash reproduzierbar getestet?
- Welche Sleep/Wake-Fälle lassen sich auf einem self-hosted Runner zuverlässig automatisieren?

## Nächster Schritt

Bestehende `VMController`-, Supervisor-, Lock-, Clock-Sync- und App-Termination-Pfade analysieren und daraus Anforderungen mit Failure-Injection-Szenarien ableiten.