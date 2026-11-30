# Space Juggler (SpaceMouseKit) – Hinweise für Claude Code

Gemeinsame SpaceMouse-Unterstützung für Stagehand, Kugelblitz, Space Glider und Space Shuttle (öffentlich: github.com/metaebene/space-juggler, MIT):
Katalog und Dekodierung (`SpaceMouseKit`) und der Broker **Space Juggler** (Name ohne Zusätze, Entscheidung des Nutzers),
der jede SpaceMouse hält und an genau einen Client gibt. Schritte: `docs/plan.md`.
Sprache mit dem Nutzer: Deutsch. Code, Kommentare und Docs auf Englisch (CLAUDE.md deutsch). Swift 6, macOS 14+.

## Aufbau
- `Sources/SpaceMouseKit` – Modellkatalog (`SpaceMouseModel`: geprüft / veröffentlicht / geraten, ADR-0005),
  Report-Dekodierung, Report-Deskriptor-Parser (`HIDReportDescriptor`), rein. Was öffentliche Quellen über alle Modelle
  sagen: `docs/models.md`.
- `Sources/SpaceMouseKitUI` – SwiftUI-Zeichnung der SpaceMouse mit den zwölf Richtungen der Kappe (aus Stagehand).
- `Sources/SpaceJugglerProtocol` – Nachrichten (`Wire.swift`, eine JSON-Zeile je Nachricht über einen Unix-Socket),
  `BrokerPlace` (Sperre, Socket, Protokoll, `newest.json`), Socket-Hilfen.
- `Sources/SpaceJugglerCore` – der Broker: `Election`, `Devices` (IOKit), `Arbiter`, `Broker` (Server).
- `Sources/SpaceJugglerClient` – `SpaceJugglerConnection` für die Apps (verbinden, Broker starten, Anspruch, Ereignisse).
- `Sources/SpaceJuggler` – die App (Menüleiste); `Scripts/build-space-juggler.sh` baut und signiert `Space Juggler.app`.
- `Sources/space-juggler-cli` – Status, Test-Clients (`--raw`), `describe`, Broker ohne Oberfläche;
  `Scripts/spike-scenario.sh`, Läufe in `docs/spike.md`.
- `Sources/SpaceProbe` – Space Probe (ADR-0006; bis 2026-10-16 „SpaceMouse Probe“): fragt am Gerät Tasten, Achsen, LED und Etikett
  ab und schreibt einen Bericht fürs GitHub-Issue; `Scripts/build-space-probe.sh` (mit Space Juggler.app darin).
- Entscheidungen: `docs/adr/`. Hardware-Erkenntnisse stehen noch in Stagehand (`docs/spacemouse-findings.md`).

## Regeln (ADR-0001 … 0018)
- Nur Space Juggler öffnet eine SpaceMouse (seize); Clients nie. Läuft der 3Dconnexion-Helper, meldet sich Space
  Juggler als einziger manueller Treiber-Client an (`'++++'`, **immer mit Namen**, ohne stürzt Helper 1.4.4 ab),
  aktiviert ihn nur für einen Halter, bedient dann nur Ansprüche für die vordere App (ADR-0004). Scheitert die
  Anmeldung, räumt er sie ab (`CleanupConnexionHandlers`, sonst scheitert jeder weitere Versuch mit -188) und versucht es wieder, nur über `DriverRetry`: 2 s wachsend bis 30 min, früher, sobald eine App die
  SpaceMouse will (frühestens 10 s nach dem letzten Versuch); ins Log nur der erste, jeder neue Grund und dann der
  2., 4., 8. … Fehlschlag (ADR-0012).
- Warum der Treiber nichts weitergibt, entscheidet nur `DriverHealth` (Helper nach 30 s nicht fertig gestartet:
  `helperNotResponding`; drei Fehlschläge der Anmeldung in Folge: `driverNotAnswering`), gemeldet nur als
  `SpaceMouseDevice.driverProblem` der Geräte im Zustand „driver“; Clients lesen den `code`, nie `detail` (ADR-0013).
- Space Juggler ist ein `LSUIElement`-Bundle in jeder Client-App (`me.metaebene.SpaceJuggler`), gestartet nur über
  Launch Services, nie als Kindprozess (eigene TCC-Identität, ADR-0002); er liest nur, erzeugt nie Ereignisse.
  Sein Menüleisten-Symbol ist nur für Entwickler: nur mit `defaults write me.metaebene.SpaceJuggler
  showsMenuBarItem -bool YES`, auch im laufenden Betrieb (ADR-0011).
- Gerätedaten (Modell, Seriennummer, Akku) und die LED gehen an alle Clients, Eingaben nur an den Halter (ADR-0003).
- Welche Apps einen eigenen Client haben (ein Client im Prozess der App, dessen Anspruch sie nennt: Kugelblitz,
  Space Shuttle in REAPER), entscheidet nur `Arbiter.appsWithOwnClient`; der Broker sagt es allen Clients nach dem
  `welcome` und bei jeder Änderung (`appsWithOwnClient`, im Client mit eigenem Callback statt neuem `Event`). Clients
  nutzen es nur für ihre Oberfläche (Space Glider graut solche Apps aus), nie, um ihren Anspruch zu ändern (ADR-0014).
- Eingaben einer ergriffenen SpaceMouse erreichen den Leerlauf-Zähler von macOS nicht: Space Juggler meldet sie nur
  über `UserActivity` (Achsen außerhalb von Null und Tasten, höchstens alle 10 s): als Aktivität des Nutzers
  (`IOPMAssertionDeclareUserActivity`) und mit einer `PreventUserIdleDisplaySleep`-Assertion, denn nur sie hält den
  Bildschirmschoner auf; frei nach der Leerlaufzeit des Nutzers, 1–10 min (`UserActivityPacing.hold`); nie ein
  Ereignis, Clients tun es nie selbst (ADR-0015, ADR-0016).
- Wer sie bekommt, entscheidet nur `Arbiter`: Anspruch auf die vordere App schlägt Hintergrund; im Hintergrund, wer sie
  zuletzt vorn hatte; niemand liest mit.
- Es läuft genau ein Broker (`flock` auf `broker.lock`); der neueste gewinnt (Übergabe nur an eine höhere Version).
- Modellwissen nur in `SpaceMouseKit`; Geräte über Seriennummer, Bluetooth-Adresse oder Modell + USB-Port (+ Slot am
  Universal Receiver), nie über Namen oder Reihenfolge.
- Erkannt wird jeder Multi-axis Controller (1/8 in `DeviceUsagePairs`) von 046D/256F; ein Modell, das nicht `checked`
  ist, gilt nie ohne diesen Zusatz als unterstützt (ADR-0005). An Geräte wird nur die LED geschrieben, Feature-Reports
  nur gelesen.
- Ergriffen wird eine SpaceMouse erst, wenn macOS die Kappe in Ruhe gesehen hat (ohne Treiber macht macOS sie zum
  Zeiger und wiederholt die letzte Auslenkung, bis Nullen kommen): erst ohne Ergreifen öffnen und Eingaben sofort an den
  Halter geben, ergreifen nur über `Devices.seize`, wenn `SeizeGate` es sagt: zuletzt Nullen (oder nichts), keine Taste
  gedrückt, 0,25 s still; oder die Kappe ruht nach `CapRest` neben der Mitte (1,5 s). Nie nach bloßer Frist; dieselben
  `Reports` über das erneute Öffnen hinweg (ADR-0017).
- Achsen eines ergriffenen Geräts gehen als Auslenkung von der Ruhelage der Kappe an den Halter, nur über `CapRest`:
  bleibt sie 1,5 s fast gleich und nahe der Mitte (ein Sechstel), oder 5 s bis zur halben Skala, ist das ihre
  Ruhelage, lauter Nullen setzen sie zurück; Rohes (`--raw`, Space Probe) bleibt roh, der Treiber-Weg unverändert
  (ADR-0010, ADR-0018).
- Nie einen anderen Prozess beenden, um an ein Gerät zu kommen; den 3Dconnexion-Helper nie.
- Öffentlich: Findings nur als beobachtetes Verhalten, nichts aus den vertraulichen Headern des Herstellers.

## Bauen und testen
- `swift build`, `swift test`; `Scripts/spike-scenario.sh` ergreift eine angeschlossene SpaceMouse für ~20 s.
- Version: `SpaceJuggler.version` in `Wire.swift` mit jedem Release erhöhen (der neueste Broker gewinnt). Release =
  SemVer-Tag (`git tag -a x.y.z`, pushen; nur den liest SwiftPM) **und** ein GitHub-Release zum Tag mit Release Notes
  für Menschen (`gh release create x.y.z --repo metaebene/space-juggler`). Die Apps ziehen mit
  `swift package update space-juggler` nach und committen ihr `Package.resolved`.
- Space Probe geht mit jedem Release als notarisiertes Disk-Image an den GitHub-Release:
  `Scripts/release-space-probe.sh x.y.z` (Developer ID, Profil `stagehand-notary`) → `dist/`, dann
  `gh release upload`.
