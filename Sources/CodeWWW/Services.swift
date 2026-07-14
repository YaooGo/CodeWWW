import Foundation

struct LocalStore {
    private var fileURL: URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CodeWWW", isDirectory: true)
        return root.appendingPathComponent("history.json")
    }

    func load() throws -> AppSnapshot {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return AppSnapshot() }
        return try JSONDecoder().decode(AppSnapshot.self, from: Data(contentsOf: fileURL))
    }

    func save(_ snapshot: AppSnapshot) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(snapshot).write(to: fileURL, options: .atomic)
    }
}

enum GitInspector {
    static func revision(in directory: URL) -> String? { run(["rev-parse", "HEAD"], in: directory) }
    static func remoteURL(in directory: URL) -> String? { run(["remote", "get-url", "origin"], in: directory) }
    static func changedFiles(in directory: URL) -> [String] {
        (run(["status", "--short"], in: directory) ?? "")
            .split(separator: "\n")
            .map { String($0.dropFirst(min(3, $0.count))).trimmingCharacters(in: .whitespaces) }
    }

    private static func run(_ arguments: [String], in directory: URL) -> String? {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git"] + arguments
        process.currentDirectoryURL = directory
        process.standardOutput = output
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            return String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } catch { return nil }
    }
}

enum AgentInspector {
    static func isAvailable(_ agent: AgentKind) -> Bool {
        guard agent != .shell else { return true }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-lic", "command -v \(agent.executable) >/dev/null"]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch { return false }
    }
}
