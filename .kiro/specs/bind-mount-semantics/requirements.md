# Requirements: Bind Mount Semantics

> **Status: Stub — Reihenfolge 5.** Dieser Stub hält Ziel und Scope fest. Vor einer Implementierung werden messbare Akzeptanzkriterien sowie `design.md` und `tasks.md` ergänzt.

## Kontext

Entwickler erwarten, dass Quellcode aus dem macOS-Home-Verzeichnis im Container zuverlässig lesbar und beschreibbar ist. Editoren und Build-Tools verwenden dabei unterschiedliche Schreibmuster, unter anderem direktes Schreiben, Truncate und atomares Speichern über temporäre Dateien plus Rename.

## Ziel

Die unterstützten Bind-Mount-Semantiken sind dokumentiert und für die wichtigsten Editor-, Datei-Event- und Hot-Reload-Workflows verlässlich.

## Vorläufiger Scope

- Atomare Editor-Saves über Temp-Datei und Rename.
- Direktes Schreiben, Truncate, Append und Ersetzen bestehender Dateien.
- Datei-Events in beiden Richtungen und deren zeitliches Verhalten.
- Ownership, Gruppen, Modi und Verhalten bei `chmod`/`chown`.
- Neue, gelöschte, umbenannte und verschachtelt angelegte Dateien.
- Symlinks und deren Auflösung innerhalb bzw. außerhalb des Shares.
- Hot Reload eines Beispiel-Workflows mit nachvollziehbaren Grenzen.
- Gleichzeitige Zugriffe und Konfliktverhalten, soweit reproduzierbar testbar.

## Abgrenzung

- Der einfache Bind-Mount-Nachweis in beide Richtungen gehört zu `vm-smoke-test-harness`.
- Vollständige macOS-Dateisystem-Emulation ist nicht Ziel dieses Stubs.
- Netzwerk- und Portfragen gehören zu `network-and-port-forwarding`.

## Zu klärende Fragen

- Welche Editoren und Hot-Reload-Tools definieren die unterstützten Referenzfälle?
- Welche Ownership-Abbildung wird zwischen macOS-Benutzer und Linux-Container erwartet?
- Welche Event-Latenzen und welche Event-Verluste sind akzeptabel?
- Welche Fälle sind auf der aktuellen Share-Technologie grundsätzlich nicht abbildbar?

## Nächster Schritt

Aktuelle Home-Share-/fstab-/Guest-Setup-Pfade analysieren, reproduzierbare Dateisystem-Fixtures erstellen und unterstützte von bewusst nicht unterstützten Semantiken trennen.