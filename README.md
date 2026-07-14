# CodeWWW

本地优先的 macOS Agent CLI 会话记忆工具。它从应用中启动 Claude Code 或 Codex CLI，在本机保存项目、会话目标、总结、待续事项和 Git 证据；Notion 同步尚未进入首版。

## 当前可用

- 添加本地代码库，并持久保存项目与会话历史。
- 在应用内打开位于所选项目目录的交互式 zsh 终端，无需打开系统 Terminal。
- 归档会话时记录总结、待续事项和 Git 状态。
- 从历史会话复制安全的续接包；它明确要求 Agent 先验证当前仓库状态。

## 运行

需要 macOS 14+ 与 Xcode Command Line Tools：

```sh
swift run
```

构建 `.app`：

```sh
./scripts/build_app.sh
open dist/CodeWWW.app
```

首次启动后选择一个代码目录，再用“开始会话”打开应用内终端。终端会启动在项目目录中；可自行运行 `omx`、`claude`、`codex` 或其他命令。图形应用的 PATH 与交互终端可能不同；如命令不可用，请确认它在你的 zsh 登录环境中可用。

应用内终端使用 PTY 启动交互 shell，支持直接键盘输入、Return、Tab、Esc、方向键和退格。复杂的全屏 ANSI/TUI 排版仍在后续版本增强。
