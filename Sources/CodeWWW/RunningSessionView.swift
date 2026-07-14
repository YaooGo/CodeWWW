import SwiftUI
import AppKit

struct RunningSessionView: View {
    let session: WorkSession
    @ObservedObject var terminal: EmbeddedTerminal
    let showHistory: () -> Void
    let finish: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "terminal")
                    .foregroundStyle(terminal.isRunning ? .green : .secondary)
                Text(session.title)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Spacer()
                Button(action: finish) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("结束会话并归档")
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(.bar)
            .contextMenu {
                Button("查看会话记录", systemImage: "clock.arrow.circlepath", action: showHistory)
                Divider()
                Button("结束并归档", systemImage: "xmark", role: .destructive, action: finish)
            }

            NativeTerminalView(output: terminal.output, send: terminal.send)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .disabled(!terminal.isRunning)
        }
        .background(Color.black)
    }
}

private struct NativeTerminalView: NSViewRepresentable {
    let output: String
    let send: (String) -> Void

    func makeNSView(context: Context) -> TerminalScrollView {
        let scrollView = TerminalScrollView()
        scrollView.terminalView.send = send
        return scrollView
    }

    func updateNSView(_ scrollView: TerminalScrollView, context: Context) {
        scrollView.terminalView.send = send
        scrollView.terminalView.updateOutput(output)
    }
}

private final class TerminalScrollView: NSScrollView {
    let terminalView = TerminalTextView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        drawsBackground = true
        backgroundColor = .black
        hasVerticalScroller = true
        documentView = terminalView
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

private final class TerminalTextView: NSTextView {
    var send: (String) -> Void = { _ in }
    private var lastOutput = ""

    init() {
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 10_000, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layout.addTextContainer(container)
        super.init(frame: .zero, textContainer: container)
        isEditable = false
        isSelectable = true
        allowsUndo = false
        drawsBackground = true
        backgroundColor = .black
        textColor = .white
        insertionPointColor = .white
        font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        textContainerInset = NSSize(width: 12, height: 12)
        minSize = NSSize(width: 0, height: 0)
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        isVerticallyResizable = true
        isHorizontallyResizable = false
        autoresizingMask = .width
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
    }

    override func keyDown(with event: NSEvent) {
        if let sequence = escapeSequence(for: event) {
            send(sequence)
        } else if let characters = event.characters {
            send(characters)
        }
    }

    func updateOutput(_ output: String) {
        guard output != lastOutput else { return }
        lastOutput = output
        textStorage?.setAttributedString(NSAttributedString(
            string: output,
            attributes: [.font: font as Any, .foregroundColor: NSColor.white]
        ))
        scrollRangeToVisible(NSRange(location: (output as NSString).length, length: 0))
    }

    private func escapeSequence(for event: NSEvent) -> String? {
        switch event.keyCode {
        case 36: "\n"
        case 48: "\t"
        case 51: "\u{7f}"
        case 53: "\u{1b}"
        case 123: "\u{1b}[D"
        case 124: "\u{1b}[C"
        case 125: "\u{1b}[B"
        case 126: "\u{1b}[A"
        default: nil
        }
    }
}
