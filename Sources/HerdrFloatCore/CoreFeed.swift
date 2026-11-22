import Foundation

/// 订阅 herdr-core 的 `hc events --json`，维护「地址 → 终端」字典。
/// 增量事件不拆字段：收到哪个终端的事件，就用 `hc get` 重新拉它的完整信息（100ms 内合并）。
/// 子进程退出就按 backoff 退避重启；stallTimeout 秒内一行都没收到（core 每 15 秒发心跳）也当卡死，杀掉重启。
@MainActor
public final class CoreFeed: ObservableObject {
    @Published public private(set) var terminals: [String: Terminal] = [:]
    @Published public private(set) var connected = false
    public var backoff: [TimeInterval] = [1, 2, 4, 8, 16, 30]
    public var stallTimeout: TimeInterval = 45

    private let hcOverride: String?
    private var process: Process?
    private var buffer = Data()
    private var attempt = 0
    /// 合并窗口里排队的刷新，removed 时要能取消
    private var pending: [String: DispatchWorkItem] = [:]
    private var stopped = false
    private var lastActivity = Date()
    private var watchdog: Timer?
    /// 每个终端的刷新代数：只采用最新一次 hc get 的结果，removed 和新快照会让在途结果作废
    private var generation: [String: Int] = [:]
    private var epoch = 0

    public init(hcPath: String? = nil) {
        hcOverride = hcPath
    }

    public func start() {
        stopped = false
        launch()
        watchdog?.invalidate()
        let interval = max(0.1, min(5, stallTimeout / 2))
        watchdog = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkStall() }
        }
    }

    public func stop() {
        stopped = true
        watchdog?.invalidate()
        watchdog = nil
        process?.terminationHandler = nil
        process?.terminate()
        process = nil
    }

    private func checkStall() {
        guard let process, Date().timeIntervalSince(lastActivity) > stallTimeout else { return }
        NSLog("HerdrFloat: hc events \(Int(stallTimeout)) 秒没有输出，重启订阅")
        process.terminate()  // terminationHandler 会走正常的退避重启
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
        lastActivity = Date()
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
        lastActivity = Date()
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
            epoch += 1
            terminals = list.reduce(into: [:]) { $0[$1.address] = $1 }
            connected = true
            attempt = 0
        case .heartbeat:
            connected = true
        case let .event(type, address, _):
            if type == "removed" {
                pending.removeValue(forKey: address)?.cancel()
                generation[address, default: 0] += 1
                terminals[address] = nil
            } else {
                refresh(address)
            }
        case .missed, .ignored:
            break
        }
    }

    private func refresh(_ address: String) {
        guard pending[address] == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pending[address] = nil
                self.fetch(address)
            }
        }
        pending[address] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: work)
    }

    private func fetch(_ address: String) {
        guard let hc = hcOverride ?? CoreFeed.resolveTool("hc") else { return }
        generation[address, default: 0] += 1
        let gen = generation[address] ?? 0
        let startEpoch = epoch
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
                    guard let self, self.generation[address] == gen, self.epoch == startEpoch else { return }
                    self.terminals[address] = terminal
                }
            }
        }
    }
}
