import Foundation
import Combine
import Darwin

@MainActor
final class EmbeddedTerminal: ObservableObject {
    let sessionID: UUID
    let agent: AgentKind
    let directory: URL

    @Published private(set) var output = ""
    @Published private(set) var isRunning = false
    @Published private(set) var exitStatus: Int32?

    private var process: Process?
    private var master: FileHandle?

    init(sessionID: UUID, agent: AgentKind, directory: URL) {
        self.sessionID = sessionID
        self.agent = agent
        self.directory = directory
    }

    func start() throws {
        var masterFD: Int32 = -1
        var slaveFD: Int32 = -1
        guard openpty(&masterFD, &slaveFD, nil, nil, nil) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }

        let masterHandle = FileHandle(fileDescriptor: masterFD, closeOnDealloc: true)
        let slaveHandle = FileHandle(fileDescriptor: slaveFD, closeOnDealloc: true)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = agent == .shell ? ["-li"] : ["-lic", "exec \(agent.executable)"]
        process.currentDirectoryURL = directory
        process.standardInput = slaveHandle
        process.standardOutput = slaveHandle
        process.standardError = slaveHandle
        process.terminationHandler = { [weak self] process in
            Task { @MainActor in
                self?.exitStatus = process.terminationStatus
                self?.isRunning = false
            }
        }
        masterHandle.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            let text = Self.cleanTerminalText(String(decoding: data, as: UTF8.self))
            guard !text.isEmpty else { return }
            Task { @MainActor in self?.append(text) }
        }

        do {
            try process.run()
            slaveHandle.closeFile()
            self.master = masterHandle
            self.process = process
            isRunning = true
        } catch {
            masterHandle.readabilityHandler = nil
            masterHandle.closeFile()
            slaveHandle.closeFile()
            throw error
        }
    }

    func sendLine(_ text: String) {
        send(text + "\n")
    }

    func stop() {
        process?.terminate()
    }

    func send(_ text: String) {
        guard let master, isRunning else { return }
        do {
            try master.write(contentsOf: Data(text.utf8))
        } catch {
            append("\n[无法发送输入：\(error.localizedDescription)]\n")
        }
    }

    private func append(_ text: String) {
        output += text
        if output.count > 120_000 { output.removeFirst(output.count - 120_000) }
    }

    nonisolated private static func cleanTerminalText(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\u{001B}\\[[0-?]*[ -/]*[@-~]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\r", with: "")
    }
}
