import Foundation

enum ClipboardLogger {
    private static let logQueue = DispatchQueue(label: "com.kevin.clipboard.logger", qos: .utility)
    private static var fileHandle: FileHandle?
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    private static let stderrLoggingEnabled =
        ProcessInfo.processInfo.environment["CLIPBOARD_DEV_LOG"] == "1"

    private static let devLogFileURL: URL? = {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--dev-log-file"),
              arguments.indices.contains(index + 1) else {
            return nil
        }

        return URL(fileURLWithPath: arguments[index + 1])
    }()

    static func log(_ message: String) {
        guard isDevLoggingEnabled else {
            NSLog("Clipboard: \(message)")
            return
        }

        let line = "[\(dateFormatter.string(from: Date()))] \(message)"
        logQueue.async {
            if let fileURL = devLogFileURL {
                write(line, to: fileURL)
            }

            if stderrLoggingEnabled,
               let data = "\(line)\n".data(using: .utf8) {
                FileHandle.standardError.write(data)
            }
        }
    }

    static var isDevLoggingEnabled: Bool {
        devLogFileURL != nil || stderrLoggingEnabled
    }

    private static func write(_ line: String, to fileURL: URL) {
        let fileManager = FileManager.default
        try? fileManager.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        if !fileManager.fileExists(atPath: fileURL.path) {
            fileManager.createFile(atPath: fileURL.path, contents: nil)
        }

        if fileHandle == nil {
            fileHandle = try? FileHandle(forWritingTo: fileURL)
            fileHandle?.seekToEndOfFile()
        }

        guard let fileHandle,
              let data = "\(line)\n".data(using: .utf8) else {
            return
        }

        fileHandle.write(data)
    }

    static func preview(_ text: String, maxLength: Int = 80) -> String {
        let flattened = text
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\t", with: "\\t")

        if flattened.count <= maxLength {
            return flattened
        }

        return "\(flattened.prefix(maxLength))..."
    }
}
