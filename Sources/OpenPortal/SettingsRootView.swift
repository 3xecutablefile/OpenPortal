import AppKit
import OpenPortalCore
import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case general = "General"
    case portal = "Portal"
    case island = "Island"
    case modules = "Modules"
    case devices = "Devices"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .general: return "gearshape"
        case .portal: return "rectangle.portrait.and.arrow.right"
        case .island: return "capsule"
        case .modules: return "switch.2"
        case .devices: return "iphone"
        }
    }
}

struct SettingsRootView: View {
    @ObservedObject var model: AppModel
    @State private var pane: SettingsPane = .general

    var body: some View {
        NavigationSplitView {
            List(SettingsPane.allCases, selection: $pane) { item in
                Label(item.rawValue, systemImage: item.icon).tag(item)
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 180)
        } detail: {
            Group {
                switch pane {
                case .general: GeneralSettingsView(model: model)
                case .portal: PortalSettingsView(model: model)
                case .island: IslandSettingsView(model: model)
                case .modules: ModulesSettingsView(model: model)
                case .devices: DevicesSettingsView(model: model)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(minWidth: 720, minHeight: 480)
        .onAppear { model.refreshRAM() }
    }
}

struct GeneralSettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section("OpenPortal") {
                Toggle("Launch at login", isOn: binding(\.launchAtLogin))
                TextField("Mac name", text: binding(\.deviceName))
                Text(model.statusLine).foregroundStyle(.secondary)
            }
            Section("About") {
                Text("Clean-room, MIT-licensed, local-only iPhone to Mac portal. No cloud, no account.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in model.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

struct PortalSettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Toggle("Enable Portal", isOn: binding(\.portalEnabled))
            Text("Active edge").font(.headline)
            HStack(spacing: 16) {
                edgeCard(.left)
                edgeCard(.right)
            }
            Text("Portal effect").font(.headline)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(PortalEffect.allCases, id: \.self) { effect in
                    effectTile(effect)
                }
            }
            HStack {
                Button("Test Portal Transfer") { model.runDemoTransfer() }
                    .disabled(!model.settings.portalEnabled)
                Button("Choose File…") { pickFile() }
                    .disabled(!model.settings.portalEnabled)
                Spacer()
                Stepper("Stack cap: \(model.settings.stackCap)", value: binding(\.stackCap), in: 1...40)
            }
            Text("CLI: OpenPortalCLI demo   ·   OpenPortalCLI send /path/to/file")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func edgeCard(_ edge: PortalEdge) -> some View {
        Button {
            model.updateSettings { $0.portalEdge = edge }
        } label: {
            VStack {
                ZStack(alignment: edge == .left ? .leading : .trailing) {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(model.settings.portalEdge == edge ? Color.accentColor : Color.secondary.opacity(0.4), lineWidth: 2)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.08)))
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.accentColor)
                        .frame(width: 8)
                        .padding(6)
                }
                .frame(width: 140, height: 88)
                Text(edge == .left ? "Left" : "Right")
            }
        }
        .buttonStyle(.plain)
    }

    private func effectTile(_ effect: PortalEffect) -> some View {
        Button {
            model.updateSettings { $0.portalEffect = effect }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(tileColor(effect))
                    .frame(height: 72)
                    .overlay(Text(effect.title).font(.headline).foregroundStyle(.white))
                Text(effect.subtitle).font(.caption).foregroundStyle(.secondary)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(model.settings.portalEffect == effect ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }

    private func tileColor(_ effect: PortalEffect) -> Color {
        switch effect {
        case .rainbow: return Color.purple
        case .space: return Color.indigo
        case .retro: return Color.green
        case .volcano: return Color.orange
        }
    }

    private func pickFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            try? model.ingestLocalFile(url)
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in model.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

struct IslandSettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Toggle("Enable Dynamic Island", isOn: binding(\.islandEnabled))
            Picker("Style", selection: binding(\.islandStyle)) {
                ForEach(IslandStyle.allCases, id: \.self) { style in
                    Text(style.title).tag(style)
                }
            }
            Picker("Alignment", selection: binding(\.islandAlignment)) {
                Text("Automatic").tag(IslandAlignment.automatic)
                Text("Notch").tag(IslandAlignment.notch)
                Text("Top-center pill").tag(IslandAlignment.pill)
            }
        }
        .formStyle(.grouped)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in model.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

struct ModulesSettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Toggle("Now Playing", isOn: binding(\.nowPlayingEnabled))
            Toggle("Battery & Charging", isOn: binding(\.batteryEnabled))
            Toggle("Bluetooth / AirPods connect", isOn: binding(\.bluetoothEnabled))
            Toggle("Trackpad haptics", isOn: binding(\.hapticsEnabled))
            Toggle("Rounded bottom corners", isOn: binding(\.roundedCornersEnabled))
            LabeledContent("Live RAM footprint", value: model.ramReadout)
            Button("Refresh RAM") { model.refreshRAM() }
        }
        .formStyle(.grouped)
        .onAppear { model.refreshRAM() }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in model.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

struct DevicesSettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LabeledContent("Bonjour", value: model.settings.portalEnabled ? "_openportal._tcp" : "Off")
            LabeledContent("Listener port", value: model.listenerPort == 0 ? "Starting…" : "\(model.listenerPort)")
            LabeledContent("Connected peers", value: "\(model.connectedPeers)")
            if let pin = model.pairingPIN, let name = model.pairingDeviceName {
                GroupBox("Pairing request from \(name)") {
                    Text("PIN \(pin)").font(.largeTitle.monospaced())
                    HStack {
                        Button("Approve") { model.approvePairing() }
                        Button("Reject") { model.rejectPairing() }
                    }
                }
            }
            Text("Paired iPhones").font(.headline)
            if model.pairedDevices.isEmpty {
                Text("No devices paired yet.").foregroundStyle(.secondary)
            } else {
                List(model.pairedDevices) { device in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(device.name)
                            Text(device.platform).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Revoke") { model.revoke(device) }
                    }
                }
                .frame(minHeight: 140)
            }
        }
    }
}
