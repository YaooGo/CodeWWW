import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject private var store: AppStore
    @State private var selection: Repository.ID?
    @State private var showingNewSession = false
    @State private var selectedSession: WorkSession?

    private var selectedRepository: Repository? {
        store.repositories.first { $0.id == selection }
    }

    var body: some View {
        ZStack {
            navigation
            sessionOverlay
        }
        .sheet(isPresented: $showingNewSession) {
            if let repository = selectedRepository {
                NewSessionSheet(repository: repository)
            }
        }
        .alert("CodeWWW", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
        .onChange(of: store.repositories.count) { _, count in
            if count == 1, selection == nil { selection = store.repositories.first?.id }
        }
        .onChange(of: selection) { _, _ in selectedSession = nil }
    }

    private var navigation: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("项目") {
                    ForEach(store.repositories.sorted { $0.lastOpenedAt > $1.lastOpenedAt }) { repository in
                        Label(repository.name, systemImage: "folder")
                            .tag(repository.id)
                    }
                    .onDelete(perform: deleteRepositories)
                }
            }
            .navigationTitle("CodeWWW")
            .toolbar {
                Button("添加项目", systemImage: "plus", action: chooseRepository)
                    .accessibilityLabel("添加代码项目")
            }
        } detail: {
            if let repository = selectedRepository {
                ProjectView(repository: repository, selectedSession: $selectedSession, showingNewSession: $showingNewSession)
            } else {
                WelcomeView(addProject: chooseRepository)
            }
        }
    }

    @ViewBuilder
    private var sessionOverlay: some View {
        if let session = selectedSession {
            HStack(spacing: 0) {
                Color.clear.frame(width: 250).allowsHitTesting(false)
                ZStack {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { selectedSession = nil }
                    SessionDetailView(session: session, dismiss: { selectedSession = nil })
                        .shadow(radius: 24)
                }
            }
        }
    }

    private func chooseRepository() {
        let panel = NSOpenPanel()
        panel.title = "选择代码库"
        panel.message = "选择要由 CodeWWW 管理的本地代码目录。"
        panel.prompt = "添加项目"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false

        guard panel.runModal() == .OK, let url = panel.url else { return }
        store.addRepository(at: url)
        selection = store.repositories.first(where: { $0.path == url.standardizedFileURL.path })?.id
    }

    private func deleteRepositories(at offsets: IndexSet) {
        let listed = store.repositories.sorted { $0.lastOpenedAt > $1.lastOpenedAt }
        for index in offsets { store.removeRepository(listed[index]) }
    }
}

private struct WelcomeView: View {
    let addProject: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("把 AI CLI 的工作留在本地", systemImage: "clock.arrow.circlepath")
        } description: {
            Text("从 CodeWWW 启动 Agent，会话摘要与 Git 证据会保存在这台 Mac 上。它不会读取其他终端。")
        } actions: {
            Button("选择代码库", action: addProject)
                .buttonStyle(.borderedProminent)
        }
    }
}

private struct ProjectView: View {
    @EnvironmentObject private var store: AppStore
    let repository: Repository
    @Binding var selectedSession: WorkSession?
    @Binding var showingNewSession: Bool

    var sessions: [WorkSession] { store.sessions(for: repository) }

    var body: some View {
        Group {
            if let terminal = store.activeTerminal,
               let session = sessions.first(where: { $0.id == terminal.sessionID }) {
                RunningSessionView(
                    session: session,
                    terminal: terminal,
                    showHistory: { selectedSession = session },
                    finish: {
                        if let finished = store.finishActiveTerminal() { selectedSession = finished }
                    }
                )
            } else {
                projectOverview
            }
        }
        .navigationTitle(repository.name)
    }

    private var projectOverview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(repository.name).font(.largeTitle.weight(.semibold))
                        Text(repository.path).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                        if let remote = repository.remoteURL {
                            Label(remote, systemImage: "arrow.triangle.branch")
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer()
                    Button("开始会话", systemImage: "play.fill") { showingNewSession = true }
                        .buttonStyle(.borderedProminent)
                }

                if let latest = sessions.first(where: { $0.status != .archived }) {
                    ContinueCard(session: latest) { selectedSession = latest }
                }

                GroupBox("会话") {
                    if sessions.isEmpty {
                        ContentUnavailableView("还没有会话", systemImage: "terminal", description: Text("从这里启动你的第一个 Agent 会话。"))
                            .frame(maxWidth: .infinity).padding(.vertical, 24)
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(sessions) { session in
                                Button { selectedSession = session } label: {
                                    SessionRow(session: session)
                                }
                                .buttonStyle(.plain)
                                if session.id != sessions.last?.id { Divider() }
                            }
                        }
                    }
                }
            }
            .padding(32)
        }
    }
}

private struct ContinueCard: View {
    let session: WorkSession
    let open: () -> Void

    var body: some View {
        GroupBox {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Label("继续上次工作", systemImage: "arrowshape.turn.up.right.fill")
                        .font(.headline)
                    Text(session.title).font(.subheadline.weight(.medium))
                    Text(session.goal.isEmpty ? "尚未填写目标" : session.goal).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                Button("查看会话", action: open).buttonStyle(.bordered)
            }
            .padding(6)
        }
    }
}

private struct SessionRow: View {
    let session: WorkSession

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: session.status == .archived ? "checkmark.circle.fill" : "circle.inset.filled")
                .foregroundStyle(session.status == .archived ? .green : .orange)
            VStack(alignment: .leading, spacing: 4) {
                Text(session.title).fontWeight(.medium)
                Text(session.goal.isEmpty ? "未填写目标" : session.goal).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(session.agent.rawValue).font(.caption).foregroundStyle(.secondary)
                Text(session.startedAt, style: .relative).font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}

private struct NewSessionSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let repository: Repository
    @State private var title = ""
    @State private var goal = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("开始 Agent 会话").font(.title2.weight(.semibold))
            Text(repository.path).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            TextField("会话名称", text: $title, prompt: Text("例如：梳理支付重试逻辑"))
            TextField("这次要完成什么？", text: $goal, prompt: Text("可选，但有助于之后续接"), axis: .vertical)
                .lineLimit(3...6)
            Text("会在 CodeWWW 内启动位于此项目目录的 zsh。你可以自行运行 omx、claude、codex 或其他命令。")
                .font(.footnote).foregroundStyle(.secondary)
            HStack { Spacer()
                Button("取消", role: .cancel) { dismiss() }
                Button("启动", systemImage: "play.fill") {
                    _ = store.startSession(repository: repository, agent: .shell, title: title, goal: goal)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28).frame(width: 520)
    }
}

private struct SessionDetailView: View {
    @EnvironmentObject private var store: AppStore
    let session: WorkSession
    let dismiss: () -> Void
    @State private var summary: String
    @State private var nextSteps: String
    @State private var copied = false
    @State private var confirmingDeletion = false

    init(session: WorkSession, dismiss: @escaping () -> Void) {
        self.session = session
        self.dismiss = dismiss
        _summary = State(initialValue: session.summary)
        _nextSteps = State(initialValue: session.nextSteps)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.title).font(.title2.weight(.semibold))
                    Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                StatusLabel(status: session.status)
                Button(action: dismiss) {
                    Image(systemName: "xmark.circle.fill").font(.title3)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("关闭会话详情")
            }
            .padding(.horizontal, 28).padding(.vertical, 20)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    LabeledContent("会话环境", value: session.agent.rawValue)
                    DetailSection("目标") {
                        Text(session.goal.isEmpty ? "未填写" : session.goal)
                    }
                    DetailSection("完成内容") {
                        TextEditor(text: $summary).font(.body).frame(height: 110)
                    }
                    DetailSection("待续事项") {
                        TextEditor(text: $nextSteps).font(.body).frame(height: 95)
                    }
                    DetailSection("Git 证据") {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("基线：\(session.gitBaseRevision ?? "未采集")")
                            Text("结束版本：\(session.gitEndRevision ?? "尚未归档")")
                            Text("变更文件：\(session.changedFiles.isEmpty ? "尚未采集" : session.changedFiles.joined(separator: ", "))")
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(28)
            }

            Divider()
            HStack {
                Button("删除会话", systemImage: "trash", role: .destructive) { confirmingDeletion = true }
                Spacer()
                Button(copied ? "已复制续接包" : "复制续接包") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(store.continuationPrompt(for: session), forType: .string)
                    copied = true
                }
                Button("保存并归档") { store.archive(session, summary: summary, nextSteps: nextSteps); dismiss() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 28).padding(.vertical, 18)
        }
        .frame(width: 640, height: 620)
        .background(.background, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.quaternary))
        .alert("删除这条会话？", isPresented: $confirmingDeletion) {
            Button("删除", role: .destructive) {
                store.deleteSession(session)
                dismiss()
            }
            Button("取消", role: .cancel) { }
        } message: {
            Text("会话摘要、待续事项和 Git 记录将从本机删除，无法恢复。")
        }
    }
}

private struct DetailSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct StatusLabel: View {
    let status: SessionStatus
    var body: some View {
        Text(status == .archived ? "已归档" : status == .active ? "进行中" : "已中断")
            .font(.caption.weight(.medium)).padding(.horizontal, 8).padding(.vertical, 4)
            .background(status == .archived ? .green.opacity(0.15) : .orange.opacity(0.15), in: Capsule())
    }
}
