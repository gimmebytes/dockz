# Requirements: Signed Distribution and Updates

> **Status: Stub — später.** Diese Spec wird bewusst nach den Betriebs- und Test-Specs ausgearbeitet. Vor einer Implementierung werden messbare Akzeptanzkriterien sowie `design.md` und `tasks.md` ergänzt.

## Kontext

Für eine verlässliche Verteilung außerhalb lokaler Entwicklungsbuilds müssen App-Signatur, Hardened Runtime, Notarisierung und Update-Integrität zusammenspielen. Fehler in diesem Bereich können Installation oder Updates für alle Benutzer blockieren.

## Ziel

Release-Artefakte sind nachvollziehbar mit Developer ID signiert, notarisiert und manipulationsgeschützt aktualisierbar; der Release-Prozess bleibt reproduzierbar und überprüfbar.

## Vorläufiger Scope

- Developer-ID-Signatur für App und eingebettete ausführbare Komponenten.
- Hardened Runtime und minimale, dokumentierte Entitlements.
- Notarisierung, Stapling und Verifikation des finalen DMG-/App-Artefakts.
- Trennung von Release-, Signing- und Veröffentlichungsschritten.
- Integritätsprüfung und Vertrauensmodell für Updates.
- Verhalten bei fehlgeschlagenem Download, ungültiger Signatur und unterbrochenem Update.
- Rollback- bzw. Wiederherstellungsstrategie für fehlerhafte Releases.
- Dokumentation für Zertifikatsrotation und Verlust von Signing-Credentials.
- Zusammenspiel mit dem Homebrew-Cask, ohne lokale Entwicklungsbuilds zu beeinträchtigen.

## Abgrenzung

- Diese Spec ändert nichts am aktuellen Entwicklungs- und Ad-hoc-Signing-Pfad, solange sie nicht ausgearbeitet ist.
- Datenmigrationen gehören zu `data-safety-and-upgrades`.
- Smoke- und E2E-Testinfrastruktur gehört zu den jeweiligen Test-Specs.

## Zu klärende Fragen

- Welcher Update-Mechanismus wird langfristig unterstützt?
- Welche Artefakte müssen einzeln signiert oder verifiziert werden?
- Wie werden Notarisierungsfehler und Apple-Dienst-Ausfälle behandelt?
- Welche Release-Nachweise werden dauerhaft aufbewahrt?

## Nächster Schritt

Bestehenden Release-Workflow, Build-Skript, Entitlements und Cask-Prozess prüfen und daraus eine signierte, überprüfbare Release-Kette mit Failure- und Recovery-Fällen spezifizieren.