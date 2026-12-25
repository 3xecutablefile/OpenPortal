import AppKit
import OpenPortalCore
import SwiftUI

@MainActor
final class IslandController {
    private weak var model: AppModel?
    private var panel: NSPanel?
    private var hosting: NSHostingView<IslandView>?
    private var expanded = false
    private var tracking: NSTrackingArea?

    init(model: AppModel) {
        self.model = model
    }

    func apply(settings: AppSettings, nowPlaying: NowPlayingState, battery: BatteryState, bluetoothName: String?) {
        guard settings.islandEnabled, let screen = NSScreen.main ?? NSScreen.screens.first else {
            tearDown()
            return
        }
        let safeTop = screen.safeAreaInsets.top
        let useNotch: Bool
        switch settings.islandAlignment {
        case .automatic:
            useNotch = NotchGeometry.hasNotch(safeAreaTop: safeTop)
        case .notch:
            useNotch = true
        case .pill:
            useNotch = false
        }
        let frame = NotchGeometry.islandFrame(
            screenFrame: screen.frame,
            safeAreaTop: useNotch ? max(safeTop, 32) : 0,
            expanded: expanded
        )
        if panel == nil {
            let panel = NSPanel(
                contentRect: frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.level = .statusBar
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            let view = IslandView(
                style: settings.islandStyle,
                expanded: expanded,
                nowPlaying: nowPlaying,
                battery: battery,
                bluetoothName: bluetoothName,
                settings: settings,
                onHover: { [weak self] hovering in
                    self?.setExpanded(hovering)
                },
                onPlayPause: { [weak self] in self?.model?.nowPlayingMonitorPlayPause() },
                onNext: { [weak self] in self?.model?.nowPlayingMonitorNext() },
                onPrevious: { [weak self] in self?.model?.nowPlayingMonitorPrevious() }
            )
            let hosting = NSHostingView(rootView: view)
            hosting.frame = CGRect(origin: .zero, size: frame.size)
            panel.contentView = hosting
            self.panel = panel
            self.hosting = hosting
        }
        panel?.setFrame(frame, display: true)
        hosting?.rootView = IslandView(
            style: settings.islandStyle,
            expanded: expanded,
            nowPlaying: nowPlaying,
            battery: battery,
            bluetoothName: bluetoothName,
            settings: settings,
            onHover: { [weak self] hovering in
                self?.setExpanded(hovering)
            },
            onPlayPause: { [weak self] in self?.model?.nowPlayingMonitorPlayPause() },
            onNext: { [weak self] in self?.model?.nowPlayingMonitorNext() },
            onPrevious: { [weak self] in self?.model?.nowPlayingMonitorPrevious() }
        )
        panel?.orderFrontRegardless()
    }

    func tearDown() {
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        hosting = nil
        expanded = false
    }

    private func setExpanded(_ value: Bool) {
        guard expanded != value else { return }
        expanded = value
        if let model {
            apply(
                settings: model.settings,
                nowPlaying: model.nowPlaying,
                battery: model.battery,
                bluetoothName: model.bluetoothDeviceName
            )
        }
        if value, model?.settings.hapticsEnabled == true {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }
}

struct IslandView: View {
    var style: IslandStyle
    var expanded: Bool
    var nowPlaying: NowPlayingState
    var battery: BatteryState
    var bluetoothName: String?
    var settings: AppSettings
    var onHover: (Bool) -> Void
    var onPlayPause: () -> Void
    var onNext: () -> Void
    var onPrevious: () -> Void

    var body: some View {
        ZStack {
            background
            content
                .padding(.horizontal, 12)
        }
        .clipShape(Capsule())
        .onHover(perform: onHover)
    }

    @ViewBuilder
    private var background: some View {
        switch style {
        case .liquidGlass:
            VisualEffectView(material: .hudWindow, blending: .behindWindow)
        case .dark:
            Color.black.opacity(0.92)
        case .light:
            Color.white.opacity(0.94)
        }
    }

    @ViewBuilder
    private var content: some View {
        if expanded {
            HStack(spacing: 10) {
                if settings.nowPlayingEnabled && nowPlaying.hasTrack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(nowPlaying.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                        Text(nowPlaying.artist).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Button(action: onPrevious) { Image(systemName: "backward.fill") }
                    Button(action: onPlayPause) { Image(systemName: nowPlaying.isPlaying ? "pause.fill" : "play.fill") }
                    Button(action: onNext) { Image(systemName: "forward.fill") }
                } else if settings.batteryEnabled && battery.hasBattery {
                    Image(systemName: battery.isCharging ? "battery.100.bolt" : "battery.100")
                    Text("\(battery.percent)%")
                } else if let bluetoothName {
                    Image(systemName: "airpods")
                    Text(bluetoothName).lineLimit(1)
                } else {
                    Text("OpenPortal").font(.system(size: 12, weight: .medium))
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(style == .light ? Color.black : Color.white)
        } else {
            HStack(spacing: 8) {
                if settings.nowPlayingEnabled && nowPlaying.hasTrack {
                    Image(systemName: nowPlaying.isPlaying ? "waveform" : "music.note")
                    Text(nowPlaying.title).lineLimit(1)
                } else if settings.batteryEnabled && battery.isCharging {
                    Image(systemName: "bolt.fill")
                    Text("\(battery.percent)%")
                } else if settings.batteryEnabled && battery.isLow {
                    Image(systemName: "battery.25")
                    Text("\(battery.percent)%")
                } else if let bluetoothName {
                    Image(systemName: "airpods")
                    Text(bluetoothName).lineLimit(1)
                } else {
                    Circle().fill(Color.green).frame(width: 7, height: 7)
                    Text("Portal").font(.system(size: 11, weight: .medium))
                }
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(style == .light ? Color.black : Color.white)
        }
    }
}

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blending: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blending
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blending
    }
}
