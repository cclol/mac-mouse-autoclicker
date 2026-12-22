# CursorPulse

Eine native macOS-Menüleisten-App (Swift / SwiftUI, Apple Silicon `arm64`) für konfigurierbare, natürlich wirkende Maus-Automatisierung und Anti-AFK mit mehreren Bildschirmpositionen.

## Funktionen

- **Menüleisten-App ohne Dock-Icon** (`LSUIElement = true`) mit minimaler CPU-Last im Hintergrund.
- **Mehrere Positionen & Profile:**
  - Beliebig viele Zielpositionen in sequenzieller oder zufälliger Reihenfolge (ohne direkte Wiederholung) sowie Fallback auf die aktuelle Mausposition.
  - **Interaktiver Positions-Picker** (Fadenkreuz-Overlay, Klick wird nicht an darunterliegende Apps/Spiele durchgereicht) + **Sofort-Hotkey `⌥⌘P`** zum Speichern der aktuellen Cursor-Position.
  - Pro Position einstellbar: Linksklick, Doppelklick, Rechtsklick, Mittelklick oder **Nur bewegen (Anti-AFK)**, eigener Streuungs-Radius und optionales eigenes Intervall.
  - Mehrere Profile lokal gespeichert (`~/Library/Application Support/CursorPulse/profiles.json`).
- **Natürlich wirkendes Verhalten (Humanisierung):**
  - Gauß-verteilter Intervall-Jitter (Box-Muller) + optionale gelegentliche längere Pausen.
  - Zufällige Klick-Haltedauer (`mouseDown` → `mouseUp`).
  - Normalverteilter Pixel-Jitter rund um jede Zielposition (mit Multi-Monitor- & Retina-Clamping).
  - Sanfte kubische Bézier-Mausbewegung mit Ease-In/Ease-Out.
- **Sicherheit (Fail-Safes):**
  - Globaler Start/Stopp-Hotkey **`⌥⌘K`**.
  - Automatischer Stopp bei manueller Mausbewegung (**Motion Fail-Safe**).
  - Optionaler **ESC-Not-Aus**, Aktionslimit und Zeitlimit.

## Bauen & Starten (Mac Apple Silicon)

```bash
chmod +x scripts/build-app.sh
./scripts/build-app.sh
open dist/CursorPulse.app
```

Tests ausführen:

```bash
swift test
```

## Erste Einrichtung (macOS Berechtigung)

Damit macOS Maus-Events an andere Programme senden darf, benötigt `CursorPulse.app` einmalig die Berechtigung **Bedienungshilfen**:

1. `CursorPulse.app` starten → das Icon erscheint oben in der Menüleiste.
2. Im Popover auf **Öffnen** im orangefarbenen Hinweisbanner klicken (oder manuell: *Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen*).
3. `CursorPulse` aktivieren (falls die App nach einem Rebuild aktualisiert wurde, den Schalter einmal aus- und wieder einschalten).

## Globale Tastenkürzel

| Tastenkürzel | Funktion |
| :--- | :--- |
| `⌥⌘K` | Automatisierung starten / stoppen |
| `⌥⌘P` | Aktuelle Mausposition als neuen Punkt zur Liste hinzufügen |
| `ESC` | Sofortiger Stopp (wenn im Tab „Sicherheit“ aktiviert) |

## Hinweis zu Spielen & Nutzungsbedingungen

CursorPulse nutzt ausschließlich offizielle macOS-APIs (`CoreGraphics` / `CGEvent`). Spiele mit striktem Anti-Cheat können synthetische Eingaben dennoch erkennen. Bitte beachte stets die Nutzungsbedingungen der jeweiligen Anwendung bzw. des jeweiligen Spiels.
