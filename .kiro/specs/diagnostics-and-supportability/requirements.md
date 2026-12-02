# Requirements: Diagnostics and Supportability

> **Status: Stub — Reihenfolge 7.** Dieser Stub hält Ziel und Scope fest. Vor einer Implementierung werden messbare Akzeptanzkriterien sowie `design.md` und `tasks.md` ergänzt.

## Kontext

VM-, Docker- und Netzwerkfehler sind ohne brauchbare Diagnosen schwer zu unterstützen. Gleichzeitig können Logs und Support-Exporte Pfade, Tokens, Registry-Daten oder andere private Informationen enthalten.

## Ziel

DockZ stellt begrenzte, verständliche Diagnosedaten bereit und erzeugt einen redaktierbaren Support-Export, dessen Inhalt der Benutzer vor der Weitergabe prüfen kann.

## Vorläufiger Scope

- Rotierende und größenbegrenzte Host-, Konsolen-, Builder- und Testlogs.

- Konsistente Aufbewahrung über App-Neustarts und VM-Boots hinweg.
- Verständliche Fehler mit Schritt, Ursache, nächstem sinnvollen Handlungshinweis und Log-Verweis.
- Support-Export mit Manifest der enthaltenen Dateien und redaktierten Inhalten.
- Redaction für Tokens, Passwörter, Authorization-Header, URL-Userinfo und bekannte Secret-Felder.
- Vorschau bzw. dokumentierte Prüfung vor dem Teilen.
- Keine automatische Übertragung von Diagnosedaten.
- Diagnoseinformationen für fehlgeschlagene Smoke- und E2E-Läufe.

## Abgrenzung

- Fachliche Recovery-Maßnahmen gehören zu den jeweiligen Lifecycle-, Daten- und Netzwerk-Specs.
- Automatische Telemetrie oder ein Upload-Dienst sind nicht Ziel dieses Stubs.
- Notarisierung und Verteilung gehören zu `signed-distribution-and-updates`.

## Zu klärende Fragen

- Welche Logs und Metadaten sind für die häufigsten Supportfälle tatsächlich nötig?
- Welche Aufbewahrungsgrenzen sind sinnvoll?
- Wie wird Redaction getestet, ohne echte Secrets in Fixtures abzulegen?
- Welches Exportformat ist für Benutzer und Maintainer am einfachsten prüfbar?

## Nächster Schritt

Bestehende Log-Quellen, Rotationsmechanismen und Fehlerdarstellungen inventarisieren; danach ein datenschutzfreundliches Support-Bundle und eine Redaction-Teststrategie entwerfen.