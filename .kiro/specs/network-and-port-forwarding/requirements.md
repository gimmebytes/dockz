# Requirements: Network and Port Forwarding

> **Status: Stub — Reihenfolge 6.** Dieser Stub hält Ziel und Scope fest. Vor einer Implementierung werden messbare Akzeptanzkriterien sowie `design.md` und `tasks.md` ergänzt.

## Kontext

Veröffentlichte Container-Ports müssen auf dem Mac erreichbar sein, ohne die Netzwerkumgebung des Benutzers unnötig zu verändern. VPNs, belegte Ports, unterschiedliche IP-Familien und DNS können das Verhalten deutlich beeinflussen.

## Ziel

TCP-/UDP-Weiterleitung, Adressbindung, Portkonflikte und Namensauflösung haben ein dokumentiertes, getestetes Verhalten einschließlich verständlicher Fehlerfälle.

## Vorläufiger Scope

- TCP- und UDP-Port-Weiterleitung für veröffentlichte Container-Ports.
- IPv4- und IPv6-Erwartungen für `localhost`, explizite Loopback-Adressen und Wildcard-Bindungen.
- Belegte Host-Ports, privilegiert wirkende Ports und Konflikte mit anderen Anwendungen.
- Dynamische Aktualisierung bei Container-Start, -Stopp und VM-Neustart.
- Verhalten bei VPNs, wechselnden Netzwerken und Sleep/Wake.
- DNS-Auflösung aus Containern und Zugriff auf Host-Dienste, soweit unterstützt.
- Aufräumen verwaister Listener und nachvollziehbare Diagnose bei Bind-Fehlern.

## Abgrenzung

- Der einfache TCP-Loopback-Nachweis gehört zu `vm-smoke-test-harness`.
- Vollständige Netzwerk-Kompatibilität mit Docker Desktop oder allen VPN-Produkten ist nicht Ziel dieses Stubs.
- Reine VM-Zustandsübergänge gehören zu `vm-lifecycle-recovery`.

## Zu klärende Fragen

- Welche IPv6-Semantik soll tatsächlich unterstützt werden und welche Abbildung ist beabsichtigt?
- Welche VPN-Konfigurationen sind reproduzierbar testbar?
- Wie werden Portkonflikte in UI und Logs gemeldet?
- Welche Host-Namensauflösung wird offiziell unterstützt?

## Nächster Schritt

Bestehende `PortForwarder`-, Docker-API- und Gastnetzwerk-Pfade analysieren und eine Matrix aus Protokoll, Adresse, Portzustand und Netzwerkumgebung erstellen.