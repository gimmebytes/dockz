# Requirements: Data Safety and Upgrades

> **Status: Stub — Reihenfolge 3.** Dieser Stub hält Ziel und Scope fest. Vor einer Implementierung werden messbare Akzeptanzkriterien sowie `design.md` und `tasks.md` ergänzt.

## Kontext

DockZ verwaltet mit `disk.img`, EFI-Daten, Machine-Identifier und Konfigurationsdateien persistente Benutzerdaten. Änderungen an diesem Format oder an Upgrade-Pfaden dürfen bestehende Container, Images und Volumes nicht still beschädigen.

## Ziel

Datenformate und Upgrades sind versioniert, prüfbar und soweit möglich atomar. Fehler führen zu einem eindeutigen Zustand mit dokumentierter Wiederherstellungs- oder Rollback-Möglichkeit.

## Vorläufiger Scope

- Versionierte Metadaten für Disk- und Datenlayout.
- Kompatibilitätsprüfung vor dem Start einer Migration.
- Atomare bzw. unterbrechungssichere Migrationen mit Vorher-/Nachher-Validierung.
- Rollback bei fehlgeschlagener Migration, ohne das Original vorzeitig zu zerstören.
- Verhalten bei vollem Datenträger, Schreibfehlern und abgebrochenen Upgrades.
- Upgrade-Pfade von unterstützten released Versionen auf die aktuelle Version.
- Klare Benutzer- und Log-Meldungen ohne sensible Inhalte.
- Backup- und Wiederherstellungsempfehlungen für nicht automatisch reparierbare Fälle.

## Abgrenzung

- Reine VM-Prozess-Recovery gehört zu `vm-lifecycle-recovery`.
- Signatur, Notarisierung und sichere Verteilung von App-Updates gehören zu `signed-distribution-and-updates`.
- Diagnose-Export und allgemeine Log-Rotation gehören zu `diagnostics-and-supportability`.

## Zu klärende Fragen

- Welche released Versionen müssen als Upgrade-Quelle unterstützt werden?
- Welche Metadaten werden neben `disk.img` versioniert?
- Wie viel zusätzlicher Platz darf eine Migration vorübergehend benötigen?
- Welche Fehler erlauben automatischen Rollback und welche erfordern manuelle Recovery?

## Nächster Schritt

Aktuelles Datenlayout, bestehende Settings-/Disk-Schreibpfade und Release-Historie erfassen; daraus ein versioniertes Zustandsmodell und testbare Upgrade-Fixtures ableiten.