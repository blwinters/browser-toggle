import AppKit

@MainActor
enum StatusIcon {
    static func image(for handler: Handler?) -> NSImage? {
        guard let handler else {
            return NSImage(systemSymbolName: "globe", accessibilityDescription: "Browser Toggle")
        }
        switch handler.bundleID.flatMap(Browser.init(rawValue:)) {
        case .safari:
            return NSImage(systemSymbolName: "safari.fill", accessibilityDescription: "Safari")?
                .withSymbolConfiguration(.init(pointSize: 16, weight: .regular))
        case .chrome:
            return chrome
        case nil:
            let icon = NSWorkspace.shared.icon(forFile: handler.url.path)
            icon.size = NSSize(width: 18, height: 18)
            return icon
        }
    }

    private static let chrome: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { bounds in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.translateBy(x: bounds.midX, y: bounds.midY)
            context.setFillColor(NSColor.black.cgColor)
            context.fillEllipse(in: CGRect(x: -3, y: -3, width: 6, height: 6))

            // One curved segment, repeated three times. Leave the seams transparent.
            let outer: CGFloat = 8.5
            let inner: CGFloat = 4.2
            let gap: CGFloat = 1.2
            let turn = 2 * CGFloat.pi / 3
            let segment = CGMutablePath()
            segment.addArc(center: .zero, radius: outer, startAngle: asin(inner / outer),
                           endAngle: turn + asin((inner - gap) / outer), clockwise: false)
            segment.addArc(center: .zero, radius: inner, startAngle: turn + asin((inner - gap) / inner),
                           endAngle: .pi / 2, clockwise: true)
            segment.closeSubpath()
            for _ in 0..<3 {
                context.addPath(segment)
                context.fillPath()
                context.rotate(by: turn)
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Google Chrome"
        return image
    }()
}
