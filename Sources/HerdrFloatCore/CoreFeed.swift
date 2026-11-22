import Foundation

/// 订阅 herdr-core 的 `hc events --json`，维护「地址 → 终端」字典。
/// 增量事件不拆字段：收到哪个终端的事件，就用 `hc get` 重新拉它的完整信息（100ms 内合并）。
/// 子进程退出就按 backoff 退避重启。
@MainActor
public final class CoreFeed: ObservableObject {
    @Published public private(set) var terminals: [String: Terminal] = [:]
    @Published public private(set) var connected = false
    /// 每个终端进入当前状态（working / blocked / idle…）的时刻，状态变了才更新。
    /// 第一次见到的终端没法知道真实开始时间，只能先用 status_ms。
    @Published public private(set) var stateSince: [String: Date] = [:]
    public var backoff: [TimeInterval] = [1, 2, 4, 8, 16, 30]

    private let hcOverride: String?
    private var process: Process?
    private var buffer = Data()
    private var attempt = 0
    private var pending: Set<String> = []
    private var stopped = false

    public init(hcPath: String? = nil) {
        hcOverride = hcPath
    }

    public func start() {
        stopped = false
        launch()
    }

    public func stop() {
        stopped = true
        process?.terminationHandler = nil
        process?.terminate()
        process = nil
    }

    /// 先找 ~/.local/bin/<name>，再找 PATH 和 Homebrew 目录。从 Finder 或 launchd 启动时 PATH 很短，所以多补几个目录。
    public nonisolated static func resolveTool(_ name: String) -> String? {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        let dirs = ["\(home)/.local/bin"] + path.split(separator: ":").map(String.init) + ["/opt/homebrew/bin", "/usr/local/bin"]
        return dirs.lazy.map { "\($0)/\(name)" }.first { fm.isExecutableFile(atPath: $0) }
    }

    // MARK: - 订阅进程

    private func launch() {
        guard !stopped else { return }
        guard let hc = hcOverride ?? CoreFeed.resolveTool("hc") else {
            connected = false
            scheduleRestart()
            return
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: hc)
        p.arguments = ["events", "--json"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        buffer.removeAll()
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.receive(data) } }
        }
        p.terminationHandler = { [weak self] ended in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.handleExit(ended) } }
        }
        do {
            try p.run()
            process = p
        } catch {
            NSLog("HerdrFloat: 启动 hc events 失败：\(error)")
            connected = false
            scheduleRestart()
        }
    }

    private func handleExit(_ ended: Process) {
        guard ended === process else { return }
        process = nil
        connected = false
        scheduleRestart()
    }

    private func scheduleRestart() {
        guard !stopped, !backoff.isEmpty else { return }
        let delay = backoff[min(attempt, backoff.count - 1)]
        attempt += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated { self?.launch() }
        }
    }

    // MARK: - 解析

    private func receive(_ data: Data) {
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = String(decoding: buffer[buffer.startIndex..<newline], as: UTF8.self)
            buffer.removeSubrange(buffer.startIndex...newline)
            handle(parseFeedLine(line))
        }
    }

    private func handle(_ line: FeedLine) {
        switch line {
        case let .snapshot(_, list):
            let fresh = list.reduce(into: [String: Terminal]()) { $0[$1.address] = $1 }
            stateSince = stateSince.filter { fresh[$0.key] != nil }
            for terminal in list { track(terminal) }
            terminals = fresh
            connected = true
            attempt = 0
        case .heartbeat:
            connected = true
        case let .event(type, address, _):
            if type == "removed" {
                terminals[address] = nil
                stateSince[address] = nil
            } else {
                refresh(address)
            }
        case .missed, .ignored:
            break
        }
    }

    private func refresh(_ address: String) {
        guard !pending.contains(address) else { return }
        pending.insert(address)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pending.remove(address)
                self.fetch(address)
            }
        }
    }

    private func fetch(_ address: String) {
        guard let hc = hcOverride ?? CoreFeed.resolveTool("hc") else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: hc)
            p.arguments = ["get", address, "--json"]
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            guard p.terminationStatus == 0,
                  let terminal = try? JSONDecoder().decode(Terminal.self, from: data)
            else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.track(terminal)
                    self.terminals[address] = terminal
                }
            }
        }
    }

    /// 和旧数据比状态：变了记成现在，没见过就先用 status_ms，没变就不动。必须在写入 terminals 之前调用。
    private func track(_ new: Terminal) {
        guard let old = terminals[new.address] else {
            stateSince[new.address] = new.statusDate ?? Date()
            return
        }
        if old.status?.state != new.status?.state {
            stateSince[new.address] = Date()
        }
    }
}
