import AppKit
import QuartzCore

/// Every number the HUD is built from, in one place.
///
/// The proportions follow Apple's own volume/brightness OSD: a fixed-size
/// capsule with an icon on the leading side and a level bar that fills the
/// remaining width, with equal optical margins on both sides.
enum HUDMetrics {

    // Panel

    static let panelWidth: CGFloat = 300
    static let panelHeight: CGFloat = 64
    static var panelSize: NSSize {
        NSSize(width: panelWidth, height: panelHeight)
    }
    /// Half the height, so the panel is a full capsule like the system HUD.
    static let cornerRadius: CGFloat = 32

    // Horizontal rhythm

    /// Optical margin from the panel edge to the icon box and from the bar's
    /// trailing edge to the panel edge. Both are 14, so the content reads as
    /// centred inside the capsule.
    static let contentInset: CGFloat = 22
    /// Square box the level symbol is optically centred in. It is wider than
    /// the glyph on purpose: SF Symbols have uneven bounding boxes and the box
    /// keeps the speaker/sun from shifting toward the bar.
    static let iconBoxWidth: CGFloat = 36
    static let iconBoxHeight: CGFloat = 36
    /// Space between the icon box and the leading edge of the bar.
    static let gap: CGFloat = 12

    // Level bar

    static let barHeight: CGFloat = 4
    static let barCornerRadius: CGFloat = 1.5
    /// The bar is split into small pieces like the system volume HUD.
    static let segmentCount = 16
    static let segmentGap: CGFloat = 2
    /// A non-zero level always shows at least one fully rounded cap, so
    /// "almost silent" still reads as a bar rather than a speck.
    static let minimumVisibleLevel: Double = 0.002

    // Media glyph

    // Time label (edge seeking)

    static let timeLabelWidth: CGFloat = 84
    static let timeLabelHeight: CGFloat = 18
    static let timeGap: CGFloat = 10

    static let mediaIconWidth: CGFloat = 40
    static let mediaIconHeight: CGFloat = 30

    // Message (e.g. "Nothing playing")

    static let messageLabelHeight: CGFloat = 20
    static let messagePointSize: CGFloat = 15

    // Symbols

    static let levelSymbolPointSize: CGFloat = 28
    static let mediaSymbolPointSize: CGFloat = 22

    // Motion

    static let fillAnimationDuration: CFTimeInterval = 0.15

    /// Leading edge of the bar: icon box plus the gap.
    static var barOriginX: CGFloat {
        contentInset + iconBoxWidth + gap
    }
}

/// The pill the HUD draws itself into.
///
/// On macOS 26+ the background is a real `NSGlassEffectView` – the same liquid
/// glass capsule the system OSD uses – with the content view embedded in the
/// glass. On macOS 13–15 it falls back to `NSVisualEffectView(.hudWindow)`.
/// The overlay owns the symbol and the level bar so they always sit above the
/// background. Everything is created once: rapid calls to
/// `HUDController.show(...)` only move the fill layer and swap a couple of
/// colours.
final class HUDView: NSView {

    static let preferredSize = HUDMetrics.panelSize

    /// The material background: glass on macOS 26+, a visual effect view
    /// before that. Exposed for layout tests and snapshot rendering.
    let backgroundView: NSView
    let overlay = NSView()
    let trackLayer = CALayer()
    let fillLayer = CALayer()
    private let trackMask = CAShapeLayer()
    private let fillMask = CAShapeLayer()
    let iconView = NSImageView(frame: .zero)
    let timeLabel = NSTextField(labelWithString: "")
    let messageLabel = NSTextField(labelWithString: "")
    /// True while scrubbing: the bar gets shorter to make room for the time.
    private(set) var showsTime = false
    /// True while showing a short status message instead of a level/media HUD.
    private(set) var showsMessage = false

    private(set) var showsLevel = true
    private(set) var level: Double = 0
    private(set) var isMuted = false
    /// The SF Symbol currently installed, so tests can assert the state
    /// mapping without reaching into the image view.
    private(set) var iconSymbolName = ""

    private var iconKey = ""
    private var currentIconPointSize: CGFloat = 0
    private(set) var currentContentColor: NSColor?
    private var currentMuted = false

    // MARK: - Lifecycle

    override init(frame frameRect: NSRect) {
        backgroundView = HUDView.makeBackground()
        super.init(frame: frameRect)
        setUp()
    }

    /// Liquid Glass on macOS 26, frosted material everywhere else.
    ///
    /// `NSGlassEffectView` only exists in the macOS 26 SDK, so the typed code
    /// is compiled out when building with an older toolchain (CI, or anyone on
    /// Xcode 16). Such a build still works on every OS — it just uses the
    /// frosted fallback on macOS 26 as well.
    private static func makeBackground() -> NSView {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            // `NSGlassEffectView` exposes a plain `cornerRadius` (no
            // `cornerCurve`); the system glass is continuous by design.
            glass.cornerRadius = HUDMetrics.cornerRadius
            glass.style = .regular
            // No tint: the default glass is the system OSD look.
            return glass
        }
        #endif

        let effect = NSVisualEffectView()
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.isEmphasized = true
        effect.wantsLayer = true
        effect.layer?.cornerRadius = HUDMetrics.cornerRadius
        effect.layer?.cornerCurve = .continuous
        effect.layer?.masksToBounds = true
        return effect
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("HUDView is created in code only")
    }

    override var isOpaque: Bool { false }

    private func setUp() {
        addSubview(backgroundView)

        overlay.wantsLayer = true

        var contentLivesInBackground = false
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), let glass = backgroundView as? NSGlassEffectView {
            // The content lives *inside* the glass, so it picks up the
            // material's rendering rather than floating above it.
            glass.contentView = overlay
            contentLivesInBackground = true
        }
        #endif
        if !contentLivesInBackground {
            addSubview(overlay)
        }

        // No corner radius here: the segment masks give the shape.
        trackLayer.mask = trackMask
        overlay.layer?.addSublayer(trackLayer)

        fillLayer.anchorPoint = CGPoint(x: 0, y: 0.5)
        fillLayer.mask = fillMask
        overlay.layer?.addSublayer(fillLayer)

        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.imageAlignment = .alignCenter
        iconView.imageFrameStyle = .none
        iconView.setAccessibilityElement(false)
        overlay.addSubview(iconView)

        timeLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        timeLabel.alignment = .right
        timeLabel.isHidden = true
        timeLabel.setAccessibilityElement(false)
        overlay.addSubview(timeLabel)

        messageLabel.font = .systemFont(ofSize: HUDMetrics.messagePointSize, weight: .semibold)
        messageLabel.alignment = .center
        messageLabel.lineBreakMode = .byTruncatingTail
        messageLabel.isHidden = true
        messageLabel.setAccessibilityElement(false)
        overlay.addSubview(messageLabel)

        setAccessibilityElement(false)
        updateContentsScale()
    }

    // MARK: - Configuration

    func configure(edge: EdgeAction, level: Double, muted: Bool, animated: Bool) {
        showsLevel = true
        showsTime = false
        showsMessage = false
        messageLabel.isHidden = true
        iconView.isHidden = false
        self.level = level
        isMuted = muted

        let color = resolvedContentColor()
        applyColors(color: color)
        applyIcon(
            name: muted ? "speaker.slash.fill" : levelSymbolName(edge: edge, level: level),
            pointSize: HUDMetrics.levelSymbolPointSize,
            color: color
        )

        withoutAnimations {
            trackLayer.isHidden = false
            fillLayer.isHidden = false
        }

        applyFill(animated: animated)
        needsLayout = true
    }

    func configure(media symbol: MediaSymbol) {
        showsLevel = false
        showsTime = false
        showsMessage = false
        messageLabel.isHidden = true
        iconView.isHidden = false

        let color = resolvedContentColor()
        applyColors(color: color)
        applyIcon(
            name: symbol.hudSymbolName,
            pointSize: HUDMetrics.mediaSymbolPointSize,
            color: color
        )

        withoutAnimations {
            trackLayer.isHidden = true
            fillLayer.isHidden = true
        }

        needsLayout = true
    }

    /// Edge seeking: forward/back icon, the position as a bar, and the time.
    func configure(scrubPosition: Double, duration: Double, forward: Bool, animated: Bool) {
        showsLevel = true
        showsTime = true
        showsMessage = false
        messageLabel.isHidden = true
        iconView.isHidden = false
        level = duration > 0 ? scrubPosition / duration : 0
        isMuted = false

        let color = resolvedContentColor()
        applyColors(color: color)
        applyIcon(
            name: forward ? "forward.fill" : "backward.fill",
            pointSize: HUDMetrics.levelSymbolPointSize - 4,
            color: color
        )

        timeLabel.stringValue = "\(Self.clock(scrubPosition)) / \(Self.clock(duration))"
        timeLabel.textColor = color

        withoutAnimations {
            trackLayer.isHidden = false
            fillLayer.isHidden = false
        }

        applyFill(animated: animated)
        needsLayout = true
    }

    /// A short status message, e.g. "Nothing playing" when a seek
    /// has no media to control.
    func configure(message: String) {
        showsLevel = false
        showsTime = false
        showsMessage = true
        level = 0
        isMuted = false

        let color = resolvedContentColor()
        applyColors(color: color)
        messageLabel.stringValue = message
        messageLabel.textColor = color
        iconView.isHidden = true

        withoutAnimations {
            trackLayer.isHidden = true
            fillLayer.isHidden = true
        }

        needsLayout = true
    }

    /// 83 -> "1:23", 3725 -> "1:02:05"
    static func clock(_ seconds: Double) -> String {
        let total = Int(max(0, seconds.isFinite ? seconds : 0))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    // MARK: - Layout

    /// Level bar in view coordinates: 70 ... 278 at the default 300 pt width,
    /// vertically centred in the 64 pt pill.
    var barRect: CGRect {
        let x = HUDMetrics.barOriginX
        var width = max(0, bounds.width - x - HUDMetrics.contentInset)
        if showsTime {
            width = max(0, width - HUDMetrics.timeLabelWidth - HUDMetrics.timeGap)
        }
        return CGRect(
            x: x,
            y: (bounds.height - HUDMetrics.barHeight) / 2,
            width: width,
            height: HUDMetrics.barHeight
        )
    }

    /// Level HUD: the square icon box on the leading edge.
    /// Media HUD: the wide glyph box, centred in the pill.
    var iconFrame: CGRect {
        if showsLevel {
            return CGRect(
                x: HUDMetrics.contentInset,
                y: (bounds.height - HUDMetrics.iconBoxHeight) / 2,
                width: HUDMetrics.iconBoxWidth,
                height: HUDMetrics.iconBoxHeight
            )
        }
        let width = HUDMetrics.mediaIconWidth
        let height = HUDMetrics.mediaIconHeight
        return CGRect(
            x: (bounds.width - width) / 2,
            y: (bounds.height - height) / 2,
            width: width,
            height: height
        )
    }

    override func layout() {
        super.layout()

        backgroundView.frame = bounds
        overlay.frame = bounds

        withoutAnimations {
            let bar = barRect
            trackLayer.frame = bar
            fillLayer.position = CGPoint(x: bar.minX, y: bar.midY)
            fillLayer.bounds = CGRect(x: 0, y: 0, width: fillWidth, height: HUDMetrics.barHeight)

            // Same segment shape on both layers. The fill grows smoothly
            // underneath its mask, so a half step shows a half segment.
            let segments = segmentPath(width: bar.width)
            trackMask.frame = CGRect(x: 0, y: 0, width: bar.width, height: HUDMetrics.barHeight)
            trackMask.path = segments
            fillMask.frame = trackMask.frame
            fillMask.path = segments
            // A zero-width rounded layer still paints an anti-aliased bowtie,
            // so hide it outright instead.
            fillLayer.isHidden = !showsLevel || fillWidth <= 0

            iconView.frame = iconFrame

            timeLabel.isHidden = !showsTime
            timeLabel.frame = CGRect(
                x: bounds.width - HUDMetrics.contentInset - HUDMetrics.timeLabelWidth,
                y: (bounds.height - HUDMetrics.timeLabelHeight) / 2,
                width: HUDMetrics.timeLabelWidth,
                height: HUDMetrics.timeLabelHeight
            )

            messageLabel.isHidden = !showsMessage
            messageLabel.frame = CGRect(
                x: HUDMetrics.contentInset,
                y: (bounds.height - HUDMetrics.messageLabelHeight) / 2,
                width: bounds.width - HUDMetrics.contentInset * 2,
                height: HUDMetrics.messageLabelHeight
            )
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateContentsScale()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateContentsScale()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshContentForAppearance()
    }

    private func updateContentsScale() {
        let scale = window?.backingScaleFactor ?? 2
        trackLayer.contentsScale = scale
        fillLayer.contentsScale = scale
        trackMask.contentsScale = scale
        fillMask.contentsScale = scale
    }

    // MARK: - Level bar

    /// Width of the fill in points. Zero at 0 %, the full bar at 100 %, and
    /// never thinner than one rounded cap once the level is visible.
    var fillWidth: CGFloat {
        guard showsLevel else { return 0 }
        let clamped = level.isFinite ? min(max(level, 0), 1) : 0
        guard clamped > HUDMetrics.minimumVisibleLevel else { return 0 }
        let width = barRect.width * clamped
        guard width > 0 else { return 0 }
        return width
    }

    /// 16 small rounded rectangles side by side, filling `width`.
    private func segmentPath(width: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let count = CGFloat(HUDMetrics.segmentCount)
        let gap = HUDMetrics.segmentGap
        let segmentWidth = (width - gap * (count - 1)) / count
        guard segmentWidth > 0 else { return path }

        for i in 0..<HUDMetrics.segmentCount {
            let x = CGFloat(i) * (segmentWidth + gap)
            let rect = CGRect(x: x, y: 0, width: segmentWidth, height: HUDMetrics.barHeight)
            path.addRoundedRect(
                in: rect,
                cornerWidth: HUDMetrics.barCornerRadius,
                cornerHeight: HUDMetrics.barCornerRadius
            )
        }
        return path
    }

    private func applyFill(animated: Bool) {
        guard showsLevel else { return }

        let target = fillWidth
        let newBounds = CGRect(x: 0, y: 0, width: target, height: HUDMetrics.barHeight)
        let current = fillLayer.presentation()?.bounds.size.width ?? fillLayer.bounds.size.width

        fillLayer.removeAnimation(forKey: "fillWidth")
        withoutAnimations {
            fillLayer.bounds = newBounds
        }

        guard animated,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              abs(current - target) > 0.5
        else { return }

        let animation = CABasicAnimation(keyPath: "bounds")
        animation.fromValue = NSValue(rect: CGRect(x: 0, y: 0, width: current, height: HUDMetrics.barHeight))
        animation.toValue = NSValue(rect: newBounds)
        animation.duration = HUDMetrics.fillAnimationDuration
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        animation.isRemovedOnCompletion = true
        fillLayer.add(animation, forKey: "fillWidth")
    }

    // MARK: - Icon

    /// The speaker gets more sound waves as the volume goes up, like macOS.
    func levelSymbolName(edge: EdgeAction, level: Double) -> String {
        guard edge == .volume else { return edge.symbolName }
        if level <= 0 { return "speaker.fill" }
        if level < 0.34 { return "speaker.wave.1.fill" }
        if level < 0.67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    private func applyIcon(name: String, pointSize: CGFloat, color: NSColor) {
        iconSymbolName = name
        currentIconPointSize = pointSize

        let key = "\(name)|\(pointSize)|\(color.description)"
        guard key != iconKey else { return }
        iconKey = key

        iconView.contentTintColor = color

        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil) else {
            iconView.image = nil
            return
        }

        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        iconView.image = base.withSymbolConfiguration(configuration) ?? base
    }

    // MARK: - Colours

    /// `labelColor` resolved against the HUD's effective appearance, so the
    /// content is white on the dark HUD and near-black on the light one.
    ///
    /// The colour is materialised to a `CGColor` *inside* the appearance so it
    /// stops being a dynamic colour: otherwise a later `.cgColor` lookup would
    /// resolve it against the app's appearance instead of the HUD's.
    private func resolvedContentColor() -> NSColor {
        var resolved = NSColor.labelColor
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let cgColor = NSColor.labelColor.cgColor
            resolved = NSColor(cgColor: cgColor) ?? NSColor.labelColor
        }
        // Fully opaque, so the icon and bar are bright white like the system HUD.
        return resolved.withAlphaComponent(1)
    }

    /// Re-resolves every colour that was materialised when the HUD was last
    /// configured, so a live system appearance change updates a visible HUD
    /// immediately. Material backgrounds (glass/visual effect) inherit the
    /// new appearance from the panel on their own.
    private func refreshContentForAppearance() {
        guard currentContentColor != nil else { return }

        let color = resolvedContentColor()
        applyColors(color: color)
        if !iconView.isHidden, !iconSymbolName.isEmpty, currentIconPointSize > 0 {
            applyIcon(name: iconSymbolName, pointSize: currentIconPointSize, color: color)
        }
        if showsTime {
            timeLabel.textColor = color
        }
        if showsMessage {
            messageLabel.textColor = color
        }
    }

    private func applyColors(color: NSColor) {
        guard color != currentContentColor || isMuted != currentMuted else { return }
        currentContentColor = color
        currentMuted = isMuted

        let track = color.withAlphaComponent(0.25)
        let fill = isMuted ? color.withAlphaComponent(0.40) : color

        withoutAnimations {
            trackLayer.backgroundColor = track.cgColor
            fillLayer.backgroundColor = fill.cgColor
        }
    }

    // MARK: - Snapshots

    /// Swaps the material for a flat opaque plate so a headless render shows
    /// the HUD's real content instead of an empty blur. Test support only.
    func replaceBackgroundForSnapshot(color: NSColor) {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), let glass = backgroundView as? NSGlassEffectView {
            glass.contentView = nil
        }
        #endif
        backgroundView.removeFromSuperview()

        if overlay.superview !== self {
            addSubview(overlay)
        }
        overlay.frame = bounds

        let plate = NSView(frame: bounds)
        plate.wantsLayer = true
        plate.layer?.backgroundColor = color.cgColor
        plate.layer?.cornerRadius = HUDMetrics.cornerRadius
        plate.layer?.cornerCurve = .continuous
        plate.layer?.masksToBounds = true
        addSubview(plate, positioned: .below, relativeTo: overlay)
    }

    // MARK: - Helpers

    private func withoutAnimations(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }
}

extension MediaSymbol {
    var hudSymbolName: String {
        switch self {
        case .playPause: return "playpause.fill"
        case .next: return "forward.fill"
        case .previous: return "backward.fill"
        }
    }
}
