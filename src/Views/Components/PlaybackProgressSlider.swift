import AppKit
import SwiftUI

struct PlaybackProgressSlider: View {
    @Binding var value: Double
    let duration: Double
    let enabled: Bool
    let tint: Color
    let onEditingChanged: (Bool) -> Void

    @State private var preview: Preview?

    private struct Preview: Equatable {
        let x: CGFloat
        let time: String
    }

    var body: some View {
        NativeSlider(value: $value, duration: duration, enabled: enabled, tint: tint,
                     onEditingChanged: onEditingChanged, onPreview: { next in
                         if preview != next { preview = next }
                     })
            .frame(minWidth: 20, maxWidth: .infinity)
            .frame(height: 20)
            .overlay {
                if enabled, duration > 0, let preview = preview {
                    GeometryReader { geometry in
                        let margin = min(36, geometry.size.width / 2)
                        Text(preview.time)
                            .font(.caption.monospacedDigit())
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
                            .fixedSize()
                            .position(x: min(max(preview.x, margin), geometry.size.width - margin), y: -12)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .onChange(of: duration) { _ in preview = nil }
            .onChange(of: enabled) { _ in preview = nil }
    }

    private struct NativeSlider: NSViewRepresentable {
        @Binding var value: Double
        let duration: Double
        let enabled: Bool
        let tint: Color
        let onEditingChanged: (Bool) -> Void
        let onPreview: (Preview?) -> Void

        func makeNSView(context: Context) -> SliderView {
            let slider = SliderView(frame: .zero)
            slider.isContinuous = true
            slider.target = slider
            slider.action = #selector(SliderView.valueChanged)
            slider.setAccessibilityLabel("Progreso de reproducción")
            return slider
        }

        func updateNSView(_ slider: SliderView, context: Context) {
            slider.isEnabled = enabled && duration.isFinite && duration > 0
            slider.trackFillColor = NSColor(tint)
            slider.onEditingChanged = onEditingChanged
            slider.onValue = { value = $0 }
            slider.onPreview = onPreview
            if !slider.tracking {
                slider.maxValue = slider.isEnabled ? duration : 1
                slider.doubleValue = min(max(0, value), slider.maxValue)
            }
        }
    }

    private final class SliderView: NSSlider {
        var onEditingChanged: ((Bool) -> Void)?
        var onValue: ((Double) -> Void)?
        var onPreview: ((Preview?) -> Void)?
        private(set) var tracking = false
        private var hoverArea: NSTrackingArea?

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let hoverArea = hoverArea { removeTrackingArea(hoverArea) }
            let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeInKeyWindow,
                                                            .mouseEnteredAndExited, .mouseMoved],
                                      owner: self, userInfo: nil)
            addTrackingArea(area)
            hoverArea = area
        }

        override func mouseEntered(with event: NSEvent) { updatePreview(at: event.locationInWindow) }
        override func mouseMoved(with event: NSEvent) { updatePreview(at: event.locationInWindow) }
        override func mouseExited(with event: NSEvent) { onPreview?(nil) }

        override func mouseDown(with event: NSEvent) {
            guard isEnabled else { return }
            tracking = true
            onEditingChanged?(true)
            updatePreview(at: event.locationInWindow)
            super.mouseDown(with: event)
            onValue?(doubleValue)
            tracking = false
            onEditingChanged?(false)
            if let location = window?.mouseLocationOutsideOfEventStream { updatePreview(at: location) }
        }

        @objc func valueChanged() {
            if !tracking { onEditingChanged?(true) }
            onValue?(doubleValue)
            if !tracking { onEditingChanged?(false) }
            if let location = window?.mouseLocationOutsideOfEventStream { updatePreview(at: location) }
        }

        private func updatePreview(at location: NSPoint) {
            let point = convert(location, from: nil)
            guard isEnabled, bounds.contains(point), let cell = cell as? NSSliderCell else {
                onPreview?(nil)
                return
            }
            let knobWidth = cell.knobRect(flipped: isFlipped).width
            let track = cell.trackRect.insetBy(dx: knobWidth / 2, dy: 0)
            guard track.width > 0 else { return }
            let fraction = min(1, max(0, (point.x - track.minX) / track.width))
            let progress = userInterfaceLayoutDirection == .rightToLeft ? 1 - fraction : fraction
            onPreview?(Preview(x: point.x.rounded(), time: fmt(tracking ? doubleValue : progress * maxValue)))
        }
    }
}
