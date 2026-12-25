import Darwin
import Foundation

public enum MemoryFootprint {
    public static func residentBytes() -> UInt64 {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return info.resident_size
    }

    public static func residentMegabytes() -> Double {
        Double(residentBytes()) / 1_048_576.0
    }

    public static func formattedResident() -> String {
        String(format: "%.1f MB", residentMegabytes())
    }
}
