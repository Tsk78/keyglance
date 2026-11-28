import Foundation

/// Startup timing, printed to stderr when KEYGLANCE_TRACE is set. Times are ms since the process
/// was created (so they include dyld / framework loading before main).
enum Trace {
    static let enabled = ProcessInfo.processInfo.environment["KEYGLANCE_TRACE"] != nil

    private static let processStart: Date = {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        sysctl(&mib, 4, &info, &size, nil, 0)
        let tv = info.kp_proc.p_starttime
        return Date(timeIntervalSince1970: Double(tv.tv_sec) + Double(tv.tv_usec) / 1_000_000)
    }()

    static func mark(_ label: String) {
        guard enabled else { return }
        let ms = Date().timeIntervalSince(processStart) * 1000
        FileHandle.standardError.write(String(format: "%7.1f ms  %@\n", ms, label).data(using: .utf8)!)
    }
}
