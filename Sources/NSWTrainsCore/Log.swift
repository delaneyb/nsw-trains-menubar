import Foundation

public enum AppLog {
    private static let logPath = "/tmp/nsw-trains-menubar-app.log"
    private static let lock = NSLock()

    public static func write(_ scope: String, _ message: String) {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let line = "\(timestamp) [\(scope)] \(message)\n"
        print(line, terminator: "")

        lock.lock()
        defer { lock.unlock() }

        let data = Data(line.utf8)
        let fm = FileManager.default
        if !fm.fileExists(atPath: logPath) {
            fm.createFile(atPath: logPath, contents: nil)
        }
        guard let handle = FileHandle(forWritingAtPath: logPath) else { return }
        defer { try? handle.close() }
        do {
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } catch {
            // Best-effort logging only.
        }
    }
}
