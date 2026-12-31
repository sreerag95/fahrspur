import UIKit
import MetricKit

/// A diary of what the app did. It stays on this phone until the driver shares it.
final class Log: NSObject, MXMetricManagerSubscriber {
    static let shared = Log()
    private let q = DispatchQueue(label: "log", qos: .utility)
    private let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("log")
    private var now: URL { dir.appendingPathComponent("log.txt") }
    private var old: URL { dir.appendingPathComponent("log-old.txt") }
    private var crash: URL { dir.appendingPathComponent("crash.txt") }
    private var apple: URL { dir.appendingPathComponent("apple.txt") }
    private var h: FileHandle?
    private var size = 0
    private let time: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "MM-dd HH:mm:ss.SSS"; return f }()
    /// True when the app did not end properly last time.
    private(set) var stopped = false

    static func add(_ s: String) { shared.write(s) }

    func begin() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let d = UserDefaults.standard
        let before = (try? Data(contentsOf: crash).count) ?? 0
        stopped = d.bool(forKey: "running") || before > d.integer(forKey: "crashSeen")
        d.set(before, forKey: "crashSeen")
        FSWatchCrashes(crash.path)
        let i = Bundle.main.infoDictionary
        add("======== start, version \(i?["CFBundleShortVersionString"] ?? "?"), \(Self.machine), iOS \(UIDevice.current.systemVersion)\(stopped ? ", LAST TIME IT STOPPED BY ITSELF, state: \(d.string(forKey: "state") ?? "?")" : "")")
        d.set(true, forKey: "running")
        MXMetricManager.shared.add(self)
        let n = NotificationCenter.default
        n.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: nil) { _ in Log.add("MEMORY WARNING, using \(Log.memory) MB"); DispatchQueue.main.async { Log.onShort?() } }
        n.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: nil) { _ in Log.add("heat level \(ProcessInfo.processInfo.thermalState.rawValue) of 3") }
        n.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { _ in Log.add("in background"); d.set(false, forKey: "running") }
        n.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil) { _ in Log.add("in foreground"); d.set(true, forKey: "running") }
        n.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: nil) { _ in d.set(false, forKey: "running") }
        Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in
            let s = "memory \(Log.memory) MB, heat \(ProcessInfo.processInfo.thermalState.rawValue), battery \(Int(UIDevice.current.batteryLevel * 100))%"
            d.set(s, forKey: "state"); Log.add(s)
        }
        UIDevice.current.isBatteryMonitoringEnabled = true
    }
    private func add(_ s: String) { write(s) }
    /// The phone is short of memory: others give back what they do not need just now.
    static var onShort: (() -> Void)?
    /// The driver's own keys never leave the phone, not even inside an error message.
    static func clean(_ s: String) -> String { s.contains("ey=") ? s.replacingOccurrences(of: "([?&](?:key|apikey|token)=)[^&\\s]+", with: "$1...", options: [.regularExpression, .caseInsensitive]) : s }

    private func write(_ s: String) {
        let line = "\(time.string(from: Date())) \(Self.clean(s))\n"
        q.async {
            if self.h == nil {
                if !FileManager.default.fileExists(atPath: self.now.path) { FileManager.default.createFile(atPath: self.now.path, contents: nil) }
                self.h = try? FileHandle(forWritingTo: self.now)
                self.size = Int((try? self.h?.seekToEnd()) ?? 0)
            }
            let d = Data(line.utf8)
            try? self.h?.write(contentsOf: d)
            self.size += d.count
            if self.size > 700_000 {
                try? self.h?.close(); self.h = nil
                try? FileManager.default.removeItem(at: self.old)
                try? FileManager.default.moveItem(at: self.now, to: self.old)
            }
        }
    }

    /// One text file with everything: crashes first.
    func file() -> URL? {
        q.sync {
            try? h?.synchronize()
            let u = FileManager.default.temporaryDirectory.appendingPathComponent("Yatra-log.txt")
            var t = "Yatra log. It holds what was said to the assistant and names of roads and destinations.\n"
            for (n, f, m) in [("CRASHES", crash, 60_000), ("REPORTS FROM APPLE", apple, 400_000), ("OLDER", old, 700_000), ("LOG", now, 800_000)] {
                guard let d = try? Data(contentsOf: f), !d.isEmpty else { continue }
                t += "\n######## \(n)\n" + Self.clean(String(decoding: d.suffix(m), as: UTF8.self))
            }
            do { try t.write(to: u, atomically: true, encoding: .utf8); return u } catch { return nil }
        }
    }

    // Apple's own crash reports arrive at the next start.
    func didReceive(_ p: [MXDiagnosticPayload]) {
        for x in p {
            for c in x.crashDiagnostics ?? [] { keep("crash \(c.exceptionType ?? 0) \(c.signal ?? 0) \(c.terminationReason ?? "")", c.jsonRepresentation()) }
            for c in x.hangDiagnostics ?? [] { keep("hang \(c.hangDuration)", Data()) }
        }
    }
    func didReceive(_ p: [MXMetricPayload]) {
        for x in p { if let e = x.applicationExitMetrics { keep("exits", e.jsonRepresentation()) } }
    }
    private func keep(_ n: String, _ d: Data) {
        q.async {
            var a = (try? Data(contentsOf: self.apple)) ?? Data()
            a.append(Data("\n-- \(n)\n".utf8)); a.append(d.prefix(150_000))
            try? a.suffix(400_000).write(to: self.apple)
        }
    }

    static var memory: Int {
        var i = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let k = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
        return k == KERN_SUCCESS ? Int(i.phys_footprint / 1_048_576) : -1
    }
    static var machine: String {
        var u = utsname(); uname(&u)
        return withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
}
