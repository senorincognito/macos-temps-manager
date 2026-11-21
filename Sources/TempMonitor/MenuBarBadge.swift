import AppKit

/// Colored pills for the menu bar. Menu bar text can't be tinted, so we draw an image.
enum MenuBarBadge {
    struct Pill { let text: String; let color: NSColor? }

    static func image(_ pills: [Pill]) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
        let strs = pills.map { NSAttributedString(string: $0.text, attributes: attrs) }
        let widths = strs.map { ceil($0.size().width) + 14 }
        let gap: CGFloat = 4
        let size = NSSize(width: widths.reduce(0, +) + gap * CGFloat(max(pills.count - 1, 0)), height: 18)
        let img = NSImage(size: size, flipped: false) { rect in
            var x: CGFloat = 0
            for (i, p) in pills.enumerated() {
                (p.color ?? .systemGray).setFill()
                NSBezierPath(roundedRect: NSRect(x: x, y: 0, width: widths[i], height: rect.height), xRadius: 5, yRadius: 5).fill()
                strs[i].draw(at: NSPoint(x: x + 7, y: (rect.height - strs[i].size().height) / 2))
                x += widths[i] + gap
            }
            return true
        }
        img.isTemplate = false
        return img
    }
}
