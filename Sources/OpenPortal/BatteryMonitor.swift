import Foundation
import IOKit.ps

struct BatteryState: Equatable {
    var percent: Int = 0
    var isCharging: Bool = false
    var isLow: Bool = false
    var hasBattery: Bool = false
}

final class BatteryMonitor {
    var onChange: ((BatteryState) -> Void)?
    private var source: CFRunLoopSource?
    private var last = BatteryState()

    func start() {
        stop()
        publish()
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let unmanaged = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(context).takeUnretainedValue()
            monitor.publish()
        }, context) else { return }
        let source = unmanaged.takeRetainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        self.source = source
    }

    func stop() {
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode)
        }
        source = nil
    }

    private func publish() {
        let state = Self.read()
        if state != last {
            last = state
            onChange?(state)
        }
    }

    static func read() -> BatteryState {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            return BatteryState()
        }
        for source in list {
            guard let description = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            let type = description[kIOPSTypeKey] as? String
            guard type == kIOPSInternalBatteryType else { continue }
            let percent = description[kIOPSCurrentCapacityKey] as? Int ?? 0
            let charging = description[kIOPSIsChargingKey] as? Bool ?? false
            return BatteryState(percent: percent, isCharging: charging, isLow: percent <= 20 && !charging, hasBattery: true)
        }
        return BatteryState()
    }
}
