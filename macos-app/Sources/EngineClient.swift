import Foundation

struct EngineConfig: Equatable {
    var backend: String
    var threads: Int
    var preload: Bool
    var msPerSim: Int
    var defaultMoveTimeMs: Int
}

struct EngineInfo: Equatable {
    var backend: String
    var weightsPath: String
    var encoders: Int?
    var embeddingSize: Int?
    var minimalVersion: String?
}

struct EngineResult: Equatable {
    var move: String?
    var value: Double
    var scoreCp: Int?
    var scoreMate: Int?
    var movetimeMs: Int
}

enum EngineError: Error, LocalizedError {
    case missingResource(String)
    case failedToStart
    case notRunning
    case processExited(Int32)
    case timeout
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .missingResource(let msg):
            return "资源缺失：\(msg)"
        case .failedToStart:
            return "lc0 启动失败"
        case .notRunning:
            return "lc0 未运行"
        case .processExited(let code):
            return "lc0 已退出（code=\(code)）"
        case .timeout:
            return "lc0 响应超时"
        case .invalidResponse:
            return "lc0 返回格式异常"
        }
    }
}

actor LineQueue {
    struct Waiter {
        let id: UUID
        let continuation: CheckedContinuation<String?, Never>
    }

    private var lines: [String] = []
    private var waiters: [Waiter] = []

    func push(_ line: String) {
        if !waiters.isEmpty {
            let waiter = waiters.removeFirst()
            waiter.continuation.resume(returning: line)
        } else {
            lines.append(line)
        }
    }

    func popNowait() -> String? {
        if lines.isEmpty { return nil }
        return lines.removeFirst()
    }

    func pop(timeout: TimeInterval) async -> String? {
        if let line = popNowait() { return line }
        let id = UUID()
        return await withCheckedContinuation { continuation in
            waiters.append(Waiter(id: id, continuation: continuation))
            if timeout > 0 {
                Task.detached { [self] in
                    try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                    await self.timeoutWaiter(id: id)
                }
            }
        }
    }

    func drain() {
        lines.removeAll()
    }

    private func timeoutWaiter(id: UUID) {
        if let index = waiters.firstIndex(where: { $0.id == id }) {
            let waiter = waiters.remove(at: index)
            waiter.continuation.resume(returning: nil)
        }
    }
}

final class LineReader {
    private let queue: LineQueue
    private var buffer = Data()

    init(queue: LineQueue) {
        self.queue = queue
    }

    func handle(data: Data) {
        guard !data.isEmpty else { return }
        buffer.append(data)
        while let range = buffer.firstRange(of: Data([0x0A])) {
            let lineData = buffer.subdata(in: 0..<range.lowerBound)
            buffer.removeSubrange(0..<range.upperBound)
            if let line = String(data: lineData, encoding: .utf8) {
                let trimmed = line.trimmingCharacters(in: .newlines)
                Task { await queue.push(trimmed) }
            }
        }
    }
}

actor Lc0Engine {
    private var process: Process?
    private var stdinHandle: FileHandle?
    private var lineQueue: LineQueue?
    private var lineReader: LineReader?
    private var info: EngineInfo?
    private var config: EngineConfig?

    func startIfNeeded(config: EngineConfig) async throws -> EngineInfo {
        if let process, process.isRunning {
            if let info { return info }
        }
        let resources = try ResourcePaths.prepare()
        let info = try await startProcess(
            lc0Path: resources.lc0Path,
            weightsPath: resources.weightsPath,
            config: config
        )
        self.config = config
        self.info = info
        return info
    }

    func stop() {
        guard let process else { return }
        if process.isRunning {
            process.terminate()
        }
        self.process = nil
        self.stdinHandle = nil
        self.lineQueue = nil
        self.lineReader = nil
        self.info = nil
    }

    func bestMove(fen: String, movetimeMs: Int) async throws -> EngineResult {
        try await ensureReady()
        return try await withTaskCancellationHandler {
            try await runSearch(fen: fen, movetimeMs: movetimeMs)
        } onCancel: {
            Task { [weak self] in
                await self?.sendStop()
            }
        }
    }

    func evaluate(fen: String, movetimeMs: Int) async throws -> EngineResult {
        try await bestMove(fen: fen, movetimeMs: movetimeMs)
    }

    private func sendStop() async {
        try? send("stop")
    }

    private func ensureReady() async throws {
        guard let process else { throw EngineError.notRunning }
        if !process.isRunning {
            throw EngineError.processExited(process.terminationStatus)
        }
    }

    private func startProcess(lc0Path: URL, weightsPath: URL, config: EngineConfig) async throws -> EngineInfo {
        let queue = LineQueue()
        let reader = LineReader(queue: queue)
        let stdoutPipe = Pipe()
        let stdinPipe = Pipe()

        let process = Process()
        process.executableURL = lc0Path
        process.arguments = [
            "--backend=\(config.backend)",
            "--weights=\(weightsPath.path)",
            "--threads=\(config.threads)"
        ] + (config.preload ? ["--preload"] : [])
        process.standardOutput = stdoutPipe
        process.standardError = stdoutPipe
        process.standardInput = stdinPipe

        stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { return }
            reader.handle(data: data)
        }

        do {
            try process.run()
        } catch {
            throw EngineError.failedToStart
        }

        self.process = process
        self.stdinHandle = stdinPipe.fileHandleForWriting
        self.lineQueue = queue
        self.lineReader = reader

        try send("uci")
        _ = try await waitFor({ $0.trimmingCharacters(in: .whitespacesAndNewlines) == "uciok" }, timeout: 30)
        try send("isready")
        _ = try await waitFor({ $0.trimmingCharacters(in: .whitespacesAndNewlines) == "readyok" }, timeout: 30)

        let netInfo = describeNet(lc0Path: lc0Path, weightsPath: weightsPath)
        return EngineInfo(
            backend: config.backend,
            weightsPath: weightsPath.path,
            encoders: netInfo.encoders,
            embeddingSize: netInfo.embeddingSize,
            minimalVersion: netInfo.minimalVersion
        )
    }

    private func send(_ cmd: String) throws {
        guard let process else { throw EngineError.notRunning }
        if !process.isRunning {
            throw EngineError.processExited(process.terminationStatus)
        }
        guard let stdinHandle else { throw EngineError.notRunning }
        guard let data = (cmd + "\n").data(using: .utf8) else { return }
        try stdinHandle.write(contentsOf: data)
    }

    private func waitFor(_ predicate: (String) -> Bool, timeout: TimeInterval) async throws -> [String] {
        guard let lineQueue else { throw EngineError.notRunning }
        let deadline = Date().addingTimeInterval(timeout)
        var out: [String] = []
        while Date() < deadline {
            let remaining = deadline.timeIntervalSinceNow
            guard let line = await lineQueue.pop(timeout: max(0.1, remaining)) else {
                throw EngineError.timeout
            }
            out.append(line)
            if predicate(line) { return out }
        }
        throw EngineError.timeout
    }

    private func runSearch(fen: String, movetimeMs: Int) async throws -> EngineResult {
        guard let lineQueue else { throw EngineError.notRunning }
        await lineQueue.drain()
        try send("position fen \(fen)")
        try send("go movetime \(max(1, movetimeMs))")

        var scoreCp: Int?
        var scoreMate: Int?
        var bestMove: String?
        let timeout = max(5.0, Double(movetimeMs) / 1000.0 + 10.0)
        let deadline = Date().addingTimeInterval(timeout)

        while Date() < deadline {
            let remaining = deadline.timeIntervalSinceNow
            guard let line = await lineQueue.pop(timeout: max(0.1, remaining)) else {
                throw EngineError.timeout
            }
            if line.hasPrefix("info ") {
                let parsed = parseScore(line: line)
                if let cp = parsed.cp { scoreCp = cp }
                if let mate = parsed.mate { scoreMate = mate }
            }
            if line.hasPrefix("bestmove ") {
                let parts = line.split(separator: " ")
                if parts.count >= 2 {
                    let moveStr = String(parts[1])
                    if moveStr != "(none)" { bestMove = moveStr }
                }
                break
            }
        }

        if bestMove == nil && scoreCp == nil && scoreMate == nil {
            throw EngineError.invalidResponse
        }

        let value: Double
        if let cp = scoreCp {
            value = Double(cp) / 100.0
        } else if let mate = scoreMate {
            value = mate > 0 ? 10000.0 : -10000.0
        } else {
            value = 0.0
        }

        return EngineResult(
            move: bestMove,
            value: value,
            scoreCp: scoreCp,
            scoreMate: scoreMate,
            movetimeMs: movetimeMs
        )
    }

    private func parseScore(line: String) -> (cp: Int?, mate: Int?) {
        let parts = line.split(separator: " ")
        guard let scoreIndex = parts.firstIndex(of: "score"), scoreIndex + 2 < parts.count else {
            return (nil, nil)
        }
        let kind = parts[scoreIndex + 1]
        let value = Int(parts[scoreIndex + 2])
        if kind == "cp" {
            return (value, nil)
        }
        if kind == "mate" {
            return (nil, value)
        }
        return (nil, nil)
    }

    private func describeNet(lc0Path: URL, weightsPath: URL) -> (encoders: Int?, embeddingSize: Int?, minimalVersion: String?) {
        let process = Process()
        process.executableURL = lc0Path
        process.arguments = ["describenet", "--weights=\(weightsPath.path)"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return (nil, nil, nil)
        }
        process.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8) ?? ""

        func captureInt(_ pattern: String) -> Int? {
            let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines])
            guard let match = regex?.firstMatch(in: output, range: NSRange(output.startIndex..., in: output)) else {
                return nil
            }
            guard match.numberOfRanges >= 2, let range = Range(match.range(at: 1), in: output) else {
                return nil
            }
            return Int(output[range])
        }

        func captureString(_ pattern: String) -> String? {
            let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines])
            guard let match = regex?.firstMatch(in: output, range: NSRange(output.startIndex..., in: output)) else {
                return nil
            }
            guard match.numberOfRanges >= 2, let range = Range(match.range(at: 1), in: output) else {
                return nil
            }
            return String(output[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let encoders = captureInt("^\\s*Encoders:\\s*(\\d+)\\s*$")
        let embedding = captureInt("^\\s*Embedding size:\\s*(\\d+)\\s*$")
        let minimal = captureString("^\\s*Minimal Lc0 version:\\s*(.+?)\\s*$")

        return (encoders, embedding, minimal)
    }
}

struct ResourcePaths: Equatable {
    let lc0Path: URL
    let weightsPath: URL

    static func prepare() throws -> ResourcePaths {
        let fm = FileManager.default
        guard let lc0URL = Bundle.main.url(forResource: "lc0", withExtension: nil) else {
            throw EngineError.missingResource("lc0")
        }
        guard let weightsURL = Bundle.main.url(forResource: "BT4-332", withExtension: "pb", subdirectory: "weights") else {
            throw EngineError.missingResource("weights/BT4-332.pb")
        }

        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let base = appSupport.appendingPathComponent("Lc0Chess", isDirectory: true)
        let weightsDir = base.appendingPathComponent("weights", isDirectory: true)
        try? fm.createDirectory(at: base, withIntermediateDirectories: true)
        try? fm.createDirectory(at: weightsDir, withIntermediateDirectories: true)

        let lc0Dest = base.appendingPathComponent("lc0", isDirectory: false)
        let weightsDest = weightsDir.appendingPathComponent("BT4-332.pb", isDirectory: false)

        try copyIfNeeded(src: lc0URL, dst: lc0Dest)
        try copyIfNeeded(src: weightsURL, dst: weightsDest)

        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: lc0Dest.path)

        return ResourcePaths(lc0Path: lc0Dest, weightsPath: weightsDest)
    }

    private static func copyIfNeeded(src: URL, dst: URL) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: dst.path) {
            let srcSize = (try? fm.attributesOfItem(atPath: src.path)[.size] as? NSNumber) ?? 0
            let dstSize = (try? fm.attributesOfItem(atPath: dst.path)[.size] as? NSNumber) ?? -1
            if srcSize == dstSize {
                return
            }
            try? fm.removeItem(at: dst)
        }
        try fm.copyItem(at: src, to: dst)
    }
}
