# Requirements: Compose & Buildx E2E

> **Status: Stub — Reihenfolge 4.** Dieser Stub hält Ziel und Scope fest. Vor einer Implementierung werden messbare Akzeptanzkriterien sowie `design.md` und `tasks.md` ergänzt.

## Kontext

Neben einzelnen Containern sind Docker Compose und Image-Builds zentrale Workflows. Sie kombinieren Netzwerke, Volumes, Bind Mounts, Umgebungsvariablen, Build-Kontexte und Port-Weiterleitung und können deshalb Fehler zeigen, die der einfache Smoke-Test nicht abdeckt.

## Ziel

Die wichtigsten Compose- und Build-Workflows werden automatisiert gegen die echte DockZ-VM geprüft und liefern bei Fehlern verwertbare Diagnosen.

## Vorläufiger Scope

- Bereitstellung und Version der verwalteten Compose-CLI prüfen.
- `docker compose up`, Status, Logs, `down` und erneuter Start mit einem kleinen Mehr-Service-Projekt.
- Service-zu-Service-Kommunikation, veröffentlichte Ports, Volumes und Bind Mounts.
- Umgebungsvariablen und `.env`-Dateien ohne Protokollierung ihrer Werte.
- `docker build` mit kleinem, versioniertem Build-Kontext und reproduzierbarem Ergebnis.
- Buildx-Verfügbarkeit, Builder-Auswahl und `docker buildx build` für die unterstützte Zielplattform.
- Build-Cache-Verhalten und Cleanup ausschließlich testbezogener Ressourcen.
- Verständliche Trennung von Produktfehlern, Registry-/Netzwerkfehlern und fehlenden CLI-Plugins.

## Abgrenzung

- Der einzelne Container-, Bind- und Port-Happy-Path gehört zu `vm-smoke-test-harness`.
- Tiefe Bind-Mount-Semantik gehört zu `bind-mount-semantics`.
- Vollständige Docker-Kompatibilität und nicht unterstützte Buildx-Treiber sind nicht Ziel dieses Stubs.

## Zu klärende Fragen

- Welche Compose- und Buildx-Versionen werden unterstützt bzw. mit ausgeliefert?
- Welche Buildx-Treiber funktionieren mit der DockZ-VM und welcher ist der Standard?
- Welche Registry darf für reproduzierbare Tests verwendet werden?
- Welche Teile laufen lokal und welche auf dem self-hosted VM-Runner?

## Nächster Schritt

Vorhandene Compose-Plugin-Installation und Docker-CLI-Auflösung prüfen, einen minimalen Compose-/Build-Fixture-Satz definieren und die Wiederverwendung des Smoke-Harness-Fundaments festlegen.