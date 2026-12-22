import AppKit
import CoreGraphics

/// Verwaltet Koordinaten-Umrechnungen zwischen AppKit (unten-links) und CoreGraphics/Quartz (oben-links)
/// sowie Display-Grenzen für Retina- und Multi-Monitor-Setups.
public enum CoordinateMapper {
    /// Liefert die aktuelle Mausposition direkt in Quartz-Global-Koordinaten (Ursprung oben-links am Hauptdisplay).
    public static func currentQuartzMouseLocation() -> CGPoint {
        if let event = CGEvent(source: nil) {
            return event.location
        }
        return cocoaToQuartz(NSEvent.mouseLocation)
    }

    /// Rechnet eine AppKit/Cocoa-Bildschirmkoordinate (Ursprung unten-links am Hauptdisplay)
    /// in eine Quartz-Koordinate (Ursprung oben-links am Hauptdisplay) um.
    public static func cocoaToQuartz(_ cocoaPoint: CGPoint, primaryScreenHeight: CGFloat? = nil) -> CGPoint {
        let height = primaryScreenHeight ?? primaryDisplayHeight()
        return CGPoint(x: cocoaPoint.x, y: height - cocoaPoint.y)
    }

    /// Rechnet eine Quartz-Koordinate (Ursprung oben-links am Hauptdisplay)
    /// in eine AppKit/Cocoa-Bildschirmkoordinate (Ursprung unten-links am Hauptdisplay) um.
    public static func quartzToCocoa(_ quartzPoint: CGPoint, primaryScreenHeight: CGFloat? = nil) -> CGPoint {
        let height = primaryScreenHeight ?? primaryDisplayHeight()
        return CGPoint(x: quartzPoint.x, y: height - quartzPoint.y)
    }

    /// Liefert die Höhe des primären Displays in Punkten.
    public static func primaryDisplayHeight() -> CGFloat {
        if let primary = NSScreen.screens.first(where: { $0.frame.origin == .zero }) ?? NSScreen.screens.first {
            return primary.frame.height
        }
        return CGDisplayBounds(CGMainDisplayID()).height
    }

    /// Liefert die Rechtecke aller aktiven Displays in Quartz-Koordinaten.
    public static func activeDisplayQuartzBounds() -> [CGRect] {
        var displayCount: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &displayCount) == .success, displayCount > 0 else {
            return [CGDisplayBounds(CGMainDisplayID())]
        }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        guard CGGetActiveDisplayList(displayCount, &displays, &displayCount) == .success else {
            return [CGDisplayBounds(CGMainDisplayID())]
        }
        return displays.prefix(Int(displayCount)).map { CGDisplayBounds($0) }
    }

    /// Begrenzt einen Zielpunkt auf die nächstgelegenen aktiven Display-Grenzen,
    /// damit Positions-Jitter niemals außerhalb sichtbarer Bildschirme landet.
    public static func clampToDisplayBounds(_ point: CGPoint, displayBounds: [CGRect]? = nil) -> CGPoint {
        let boundsList = displayBounds ?? activeDisplayQuartzBounds()
        guard !boundsList.isEmpty else { return point }

        if boundsList.contains(where: { $0.contains(point) }) {
            return point
        }

        // Nächstgelegenes Display-Rechteck wählen und Punkt hineinprojizieren
        var bestPoint = point
        var bestDistSq = CGFloat.greatestFiniteMagnitude

        for rect in boundsList {
            let clampedX = min(max(point.x, rect.minX), rect.maxX - 1)
            let clampedY = min(max(point.y, rect.minY), rect.maxY - 1)
            let dx = point.x - clampedX
            let dy = point.y - clampedY
            let distSq = dx * dx + dy * dy
            if distSq < bestDistSq {
                bestDistSq = distSq
                bestPoint = CGPoint(x: clampedX, y: clampedY)
            }
        }
        return bestPoint
    }
}
