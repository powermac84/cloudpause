import AppKit

enum CloudMark {
    case ready, paused, warning

    /// A template image keeps both the cloud and arrow legible on any desktop.
    func image(arrow: Bool = true) -> NSImage {
        let icon = NSImage(size: NSSize(width: arrow ? 34 : 22, height: 18), flipped: false) { _ in
            NSColor.black.set()
            let cloud = NSBezierPath()
            cloud.move(to: NSPoint(x: 5.2, y: 2.8))
            cloud.curve(to: NSPoint(x: 5.5, y: 11.4), controlPoint1: NSPoint(x: -0.5, y: 2.8), controlPoint2: NSPoint(x: -0.5, y: 11.3))
            cloud.curve(to: NSPoint(x: 16.9, y: 10.1), controlPoint1: NSPoint(x: 7.3, y: 18.1), controlPoint2: NSPoint(x: 16.2, y: 17.1))
            cloud.curve(to: NSPoint(x: 17.0, y: 2.8), controlPoint1: NSPoint(x: 22.1, y: 9.8), controlPoint2: NSPoint(x: 21.8, y: 2.8))
            cloud.close()
            cloud.lineWidth = 1.55
            cloud.lineJoinStyle = .round
            if self == .ready {
                cloud.stroke()
            } else {
                cloud.lineWidth = 1.2
                cloud.stroke()
                cloud.fill()
                let rects: [NSRect]
                if self == .paused {
                    rects = [NSRect(x: 8.2, y: 5, width: 1.9, height: 7.4), NSRect(x: 12, y: 5, width: 1.9, height: 7.4)]
                } else {
                    rects = [NSRect(x: 10, y: 7.3, width: 2, height: 5.9), NSRect(x: 10, y: 4.1, width: 2, height: 2)]
                }
                if let gc = NSGraphicsContext.current?.cgContext {
                    gc.saveGState()
                    gc.setBlendMode(.clear)
                    for r in rects {
                        gc.addPath(CGPath(roundedRect: r, cornerWidth: 0.75, cornerHeight: 0.75, transform: nil))
                        gc.fillPath()
                    }
                    gc.restoreGState()
                }
            }
            if arrow {
                let v = NSBezierPath()
                v.lineWidth = 1.55
                v.lineCapStyle = .round
                v.lineJoinStyle = .round
                v.move(to: NSPoint(x: 25.5, y: 10.5))
                v.line(to: NSPoint(x: 29, y: 7))
                v.line(to: NSPoint(x: 32.5, y: 10.5))
                v.stroke()
            }
            return true
        }
        icon.isTemplate = true
        return icon
    }
}

final class MenuHeader: NSView {
    private let title = NSTextField(labelWithString: "iCloud Drive")
    private let detail = NSTextField(labelWithString: "")
    private let badge = NSImageView()
    private let backdrop = NSView()
    private let bar = NSView()
    private let progress = NSView()
    private var ratio: Double?
    private var color = NSColor.controlAccentColor

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 280, height: 60))
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        detail.font = .systemFont(ofSize: 12)
        detail.textColor = .secondaryLabelColor
        detail.lineBreakMode = .byTruncatingTail
        backdrop.wantsLayer = true
        backdrop.layer?.cornerRadius = 9
        badge.imageScaling = .scaleProportionallyUpOrDown
        for line in [bar, progress] {
            line.wantsLayer = true
            line.layer?.cornerRadius = 1.5
        }
        [backdrop, badge, title, detail, bar, progress].forEach { addSubview($0) }
    }
    required init?(coder: NSCoder) { fatalError() }

    func display(mark: CloudMark, text: String, plan: Plan?) {
        color = mark == .ready ? .systemBlue : (mark == .paused ? .systemOrange : .systemRed)
        badge.image = mark.image(arrow: false)
        badge.contentTintColor = color
        detail.stringValue = text
        detail.toolTip = text
        ratio = nil
        if let plan, let end = plan.until, let mins = plan.duration.minutes {
            ratio = max(0, min(1, end.timeIntervalSinceNow / Double(mins * 60)))
        }
        needsLayout = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsLayout = true
    }
    override func layout() {
        super.layout()
        let top = bounds.height
        backdrop.frame = NSRect(x: 14, y: top-44, width: 36, height: 36)
        badge.frame = NSRect(x: 20, y: top-36, width: 24, height: 20)
        title.frame = NSRect(x: 61, y: top-26, width: bounds.width-68, height: 18)
        detail.frame = NSRect(x: 61, y: top-44, width: bounds.width-70, height: 17)
        backdrop.layer?.backgroundColor = color.withAlphaComponent(0.13).cgColor
        bar.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.12).cgColor
        progress.layer?.backgroundColor = color.cgColor
        bar.isHidden = ratio == nil
        progress.isHidden = ratio == nil
        let width = bounds.width-28
        bar.frame = NSRect(x: 14, y: 1, width: width, height: 3)
        progress.frame = NSRect(x: 14, y: 1, width: width * (ratio ?? 0), height: 3)
    }
}
