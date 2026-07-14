import Foundation
import Combine

@MainActor
final class AppStore: ObservableObject {
    @Published private(set) var repositories: [Repository] = []
    @Published private(set) var sessions: [WorkSession] = []
    @Published private(set) var availableAgents: Set<AgentKind> = []
    @Published private(set) var activeTerminal: EmbeddedTerminal?
    @Published var errorMessage: String?

    private let storage = LocalStore()

    init() {
        load()
        refreshAgentAvailability()
    }

    func addRepository(at url: URL) {
        let path = url.standardizedFileURL.path
        guard !repositories.contains(where: { $0.path == path }) else { return }
        let repository = Repository(
            name: url.lastPathComponent,
            path: path,
            remoteURL: GitInspector.remoteURL(in: url)
        )
        repositories.append(repository)
        save()
    }

    func removeRepository(_ repository: Repository) {
        repositories.removeAll { $0.id == repository.id }
        sessions.removeAll { $0.repositoryID == repository.id }
        save()
    }

    func sessions(for repository: Repository) -> [WorkSession] {
        sessions.filter { $0.repositoryID == repository.id }.sorted { $0.startedAt > $1.startedAt }
    }

    @discardableResult
    func startSession(repository: Repository, agent: AgentKind, title: String, goal: String) -> WorkSession {
        let path = URL(fileURLWithPath: repository.path)
        var session = WorkSession(
            repositoryID: repository.id,
            agent: agent,
            title: title.isEmpty ? "未命名工作" : title,
            goal: goal,
            gitBaseRevision: GitInspector.revision(in: path)
        )
        sessions.append(session)
        if let index = repositories.firstIndex(where: { $0.id == repository.id }) {
            repositories[index].lastOpenedAt = Date()
        }
        save()

        do {
            let terminal = EmbeddedTerminal(sessionID: session.id, agent: agent, directory: path)
            try terminal.start()
            activeTerminal = terminal
        } catch {
            errorMessage = "已创建会话，但无法启动应用内终端：\(error.localizedDescription)"
            session.status = .interrupted
            replace(session)
        }
        return session
    }

    func archive(_ session: WorkSession, summary: String, nextSteps: String) {
        var updated = session
        let path = repositories.first(where: { $0.id == session.repositoryID }).map { URL(fileURLWithPath: $0.path) }
        updated.summary = summary
        updated.nextSteps = nextSteps
        updated.endedAt = Date()
        updated.status = .archived
        if let path {
            updated.gitEndRevision = GitInspector.revision(in: path)
            updated.changedFiles = GitInspector.changedFiles(in: path)
        }
        replace(updated)
    }

    func deleteSession(_ session: WorkSession) {
        if activeTerminal?.sessionID == session.id {
            activeTerminal?.stop()
            activeTerminal = nil
        }
        sessions.removeAll { $0.id == session.id }
        save()
    }

    func continuationPrompt(for session: WorkSession) -> String {
        ContinuationPrompt.make(for: session)
    }

    func refreshAgentAvailability() {
        availableAgents = Set(AgentKind.allCases.filter(AgentInspector.isAvailable))
    }

    func finishActiveTerminal() -> WorkSession? {
        activeTerminal?.stop()
        defer { activeTerminal = nil }
        guard let id = activeTerminal?.sessionID else { return nil }
        return sessions.first { $0.id == id }
    }

    private func replace(_ session: WorkSession) {
        guard let index = sessions.firstIndex(where: { $0.id == session.id }) else { return }
        sessions[index] = session
        save()
    }

    private func load() {
        do {
            let snapshot = try storage.load()
            repositories = snapshot.repositories
            sessions = snapshot.sessions
        } catch {
            errorMessage = "无法读取本地历史：\(error.localizedDescription)"
        }
    }

    private func save() {
        do {
            try storage.save(AppSnapshot(repositories: repositories, sessions: sessions))
        } catch {
            errorMessage = "无法保存本地历史：\(error.localizedDescription)"
        }
    }
}
