import Foundation
import SwiftUI

struct PromotionRequest: Equatable {
    let from: Square
    let to: Square
}

struct MoveHighlight: Equatable {
    let from: Square
    let to: Square
}

struct DragState: Equatable {
    let from: Square
    let piece: Piece
    let location: CGPoint
}

struct EngineEval: Equatable {
    let value: Double
    let scoreCp: Int?
    let scoreMate: Int?
}

enum AIAgentMode: String, CaseIterable, Identifiable {
    case policy
    case mcts

    var id: String { rawValue }

    var label: String {
        switch self {
        case .policy: return "Policy（快）"
        case .mcts: return "MCTS（强，慢）"
        }
    }
}

@MainActor
final class GameViewModel: ObservableObject {
    @Published var game = ChessGame()
    @Published var selectedSquare: Square?
    @Published var legalMoves: [MoveOption] = []
    @Published var isFlipped = false
    @Published var pendingPromotion: PromotionRequest?
    @Published var showGameOverDialog = false

    @Published var aiEnabled = false
    @Published var aiSelfplay = false
    @Published var aiSide: ChessColor = .black
    @Published var aiAgent: AIAgentMode = .policy
    @Published var aiSims = 80
    @Published var aiDelayMs = 200
    @Published var aiStatus = "AI 未启用：你可以手动点击“AI 走一步”。"
    @Published var aiThinking = false

    @Published var setupEnabled = false
    @Published var setupTurn: ChessColor = .white
    @Published var setupColor: ChessColor = .white
    @Published var setupSelectedType: PieceType? = .pawn
    @Published var setupStatus = "摆子模式已关闭。"

    @Published var moveEvalStatus = "提示：选中棋子后，将鼠标移到可走格子上查看下一步胜率。"
    @Published var recommendStatus = "提示：点击“推荐走子”后会高亮建议走法。"
    @Published var recommendedMove: MoveHighlight?
    @Published var dragState: DragState?

    @Published var lc0Backend = "metal"
    @Published var lc0Threads = 4
    @Published var lc0Preload = true
    @Published var lc0MsPerSim = 20
    @Published var lc0DefaultMovetimeMs = 1000

    private let engine = Lc0Engine()
    private var engineReady = false
    private var moveEvalTask: Task<Void, Never>?
    private var aiMoveTask: Task<Void, Never>?
    private var aiAutoplayTask: Task<Void, Never>?
    private var recommendTask: Task<Void, Never>?
    private var moveEvalCache: [String: EngineEval] = [:]

    func startEngineIfNeeded() {
        guard !engineReady else { return }
        Task {
            await startEngineAndUpdateStatus()
        }
    }

    func startEngineAndUpdateStatus() async {
        do {
            let info = try await engine.startIfNeeded(config: currentEngineConfig())
            engineReady = true
            let detail = "backend=\(info.backend) threads=\(lc0Threads)"
            let net = info.encoders != nil || info.embeddingSize != nil
            let netInfo = net ? " encoders=\(info.encoders ?? 0) embedding=\(info.embeddingSize ?? 0)" : ""
            aiStatus = "AI 后端已连接：\(detail)\(netInfo)"
        } catch {
            aiStatus = "AI 启动失败：\(error.localizedDescription)"
        }
    }

    func currentEngineConfig() -> EngineConfig {
        EngineConfig(
            backend: lc0Backend,
            threads: max(1, lc0Threads),
            preload: lc0Preload,
            msPerSim: max(1, lc0MsPerSim),
            defaultMoveTimeMs: max(1, lc0DefaultMovetimeMs)
        )
    }

    var gameStatusText: String {
        if game.gameOver {
            if game.result == .draw {
                return "和棋!"
            }
            return game.result == .white ? "白方获胜!" : "黑方获胜!"
        }
        if game.isInCheck() {
            return game.turn == .white ? "白方被将军!" : "黑方被将军!"
        }
        return game.turn == .white ? "白方回合" : "黑方回合"
    }

    var gameStatusKind: StatusKind {
        if game.gameOver {
            return game.result == .draw ? .draw : .checkmate
        }
        if game.isInCheck() {
            return .check
        }
        return .normal
    }

    var whiteCapturedText: String {
        (game.capturedPieces[.white] ?? []).map { $0.symbol }.joined()
    }

    var blackCapturedText: String {
        (game.capturedPieces[.black] ?? []).map { $0.symbol }.joined()
    }

    var moveHistoryRows: [MoveHistoryRow] {
        var rows: [MoveHistoryRow] = []
        let moves = game.moveHistory
        var index = 0
        while index < moves.count {
            let number = index / 2 + 1
            let whiteMove = game.formatMove(moves[index])
            let blackMove = index + 1 < moves.count ? game.formatMove(moves[index + 1]) : ""
            rows.append(MoveHistoryRow(number: number, white: whiteMove, black: blackMove))
            index += 2
        }
        return rows
    }

    var legalTargets: Set<Square> {
        Set(legalMoves.map { Square(row: $0.row, col: $0.col) })
    }

    var lastMoveSquares: Set<Square> {
        guard let last = game.moveHistory.last else { return [] }
        return [last.from, last.to]
    }

    var checkSquare: Square? {
        guard game.isInCheck() else { return nil }
        return game.findKing(color: game.turn)
    }

    func boardSquare(displayRow: Int, displayCol: Int) -> Square {
        if isFlipped {
            return Square(row: 7 - displayRow, col: 7 - displayCol)
        }
        return Square(row: displayRow, col: displayCol)
    }

    func handleSquareClick(row: Int, col: Int) {
        if setupEnabled {
            placeSetupPiece(row: row, col: col)
            return
        }
        if game.gameOver { return }
        if !canHumanMove() { return }

        if let selected = selectedSquare {
            if let moveData = legalMoves.first(where: { $0.row == row && $0.col == col }) {
                if moveData.special == .promotion {
                    pendingPromotion = PromotionRequest(from: selected, to: Square(row: row, col: col))
                    return
                }
                _ = applyMove(from: selected, to: Square(row: row, col: col), promoteTo: nil)
                return
            }
        }

        if let piece = game.pieceAt(row: row, col: col), piece.color == game.turn {
            selectedSquare = Square(row: row, col: col)
            legalMoves = game.getLegalMoves(fromRow: row, col: col)
        } else {
            selectedSquare = nil
            legalMoves = []
            resetMoveEvalStatus()
        }
    }

    func handleSquareHover(row: Int, col: Int, isHovering: Bool) {
        guard isHovering else { return }
        if setupEnabled { return }
        guard let selected = selectedSquare else { return }
        guard let moveData = legalMoves.first(where: { $0.row == row && $0.col == col }) else { return }
        requestMoveEval(from: selected, moveData: moveData)
    }

    func selectPromotion(_ pieceType: PieceType) {
        guard let pending = pendingPromotion else { return }
        pendingPromotion = nil
        _ = applyMove(from: pending.from, to: pending.to, promoteTo: pieceType)
    }

    func undoMove() {
        _ = game.undo()
        selectedSquare = nil
        legalMoves = []
        clearRecommendedMove()
        resetMoveEvalStatus()
        dragState = nil
        showGameOverDialog = false
        maybeAIMove()
    }

    func resetGame() {
        game.reset()
        selectedSquare = nil
        legalMoves = []
        clearRecommendedMove()
        resetMoveEvalStatus()
        dragState = nil
        showGameOverDialog = false
        maybeAIMove()
    }

    func flipBoard() {
        isFlipped.toggle()
    }

    func onAISettingsChanged() {
        cancelAIMove()
        if aiSelfplay && !aiEnabled {
            aiEnabled = true
            return
        }
        if !aiEnabled {
            aiStatus = "AI 未启用：你可以手动点击“AI 走一步”。"
            return
        }
        if aiSelfplay {
            aiStatus = "AI 自动对弈已启用：双方都会自动走子。"
            scheduleAIMove()
            return
        }
        aiStatus = "AI 已启用：轮到 AI 方时会自动走子。"
        maybeAIMove()
    }

    func onSetupSettingsChanged() {
        if setupEnabled {
            aiEnabled = false
            aiSelfplay = false
            cancelAIMove()
            setupStatus = "摆子模式已启用：选择棋子后点击棋盘放置。"
        } else {
            setupStatus = "摆子模式已关闭。"
        }
        game.setTurn(setupTurn)
        game.applySetupState(isSetupMode: setupEnabled)
        selectedSquare = nil
        legalMoves = []
        clearRecommendedMove()
        resetMoveEvalStatus()
        dragState = nil
    }

    func setSetupPieceType(_ type: PieceType?) {
        setupSelectedType = type
    }

    func placeSetupPiece(row: Int, col: Int) {
        let piece = setupPieceForPlacement()
        game.setPiece(piece, row: row, col: col)
        game.applySetupState(isSetupMode: setupEnabled)
    }

    func clearSetupSquare(row: Int, col: Int) {
        game.setPiece(nil, row: row, col: col)
        game.applySetupState(isSetupMode: setupEnabled)
    }

    func clearSetupBoard() {
        game.clearBoard()
        game.setCastlingRights(
            CastlingRights(
                white: CastlingSideRights(kingSide: false, queenSide: false),
                black: CastlingSideRights(kingSide: false, queenSide: false)
            )
        )
        game.applySetupState(isSetupMode: setupEnabled)
    }

    func applySetupDrop(_ payload: String?, to square: Square) {
        guard setupEnabled else { return }
        guard let payload = payload?.trimmingCharacters(in: .whitespacesAndNewlines), !payload.isEmpty else { return }
        if payload == "empty" {
            game.setPiece(nil, row: square.row, col: square.col)
            game.applySetupState(isSetupMode: true)
            return
        }
        if let char = payload.first, let piece = Piece(fen: char) {
            game.setPiece(piece, row: square.row, col: square.col)
            game.applySetupState(isSetupMode: true)
        }
    }

    func requestAIMove(force: Bool) {
        guard !setupEnabled else { return }
        guard !aiThinking else { return }
        guard !game.gameOver else { return }

        if !force {
            if !aiEnabled { return }
            if !aiSelfplay && game.turn != aiSide { return }
        }

        aiMoveTask?.cancel()
        aiMoveTask = Task {
            aiThinking = true
            aiStatus = "AI 思考中…"
            defer { aiThinking = false }

            await startEngineAndUpdateStatus()
            if Task.isCancelled { return }
            let fen = game.getFEN()
            let movetime = resolveMoveTime()
            do {
                let result = try await engine.bestMove(fen: fen, movetimeMs: movetime)
                guard let move = result.move else {
                    aiStatus = "AI 无法给出走法（可能已终局）。"
                    return
                }
                let success = game.moveAlgebraic(move)
                if !success {
                    aiStatus = "AI 走法非法：\(move)"
                    return
                }
                selectedSquare = nil
                legalMoves = []
                clearRecommendedMove()
                resetMoveEvalStatus()
                dragState = nil
                if game.gameOver { showGameOverDialog = true }
                aiStatus = "AI：\(move)（value=\(String(format: "%.3f", result.value))）"
            } catch {
                aiStatus = "请求失败：\(error.localizedDescription)"
            }

            if aiSelfplay && aiEnabled && !game.gameOver {
                scheduleAIMove()
            }
        }
    }

    func pingEngine() {
        Task {
            await startEngineAndUpdateStatus()
        }
    }

    func requestRecommendMove() {
        guard !setupEnabled else {
            recommendStatus = "摆子模式下不推荐走子。"
            return
        }
        guard !aiThinking else { return }

        recommendTask?.cancel()
        recommendTask = Task {
            recommendStatus = "推荐计算中…"
            await startEngineAndUpdateStatus()
            if Task.isCancelled { return }
            let fen = game.getFEN()
            let movetime = resolveMoveTime()
            do {
                let result = try await engine.bestMove(fen: fen, movetimeMs: movetime)
                guard let move = result.move else {
                    recommendStatus = "推荐失败：无有效走法"
                    return
                }
                setRecommendedMove(action: move)
                let winrate = formatWinrate(value: result.value, scoreCp: result.scoreCp, invertForMover: false)
                let suffix = winrate != nil ? "胜率（当前方）≈ \(winrate!)" : "胜率未知"
                recommendStatus = "推荐：\(move)  \(suffix)"
            } catch {
                recommendStatus = "推荐失败：\(error.localizedDescription)"
            }
        }
    }

    func requestMoveEval(from: Square, moveData: MoveOption) {
        let action = buildAction(from: from, moveData: moveData)
        guard let action else { return }
        let clone = game.clone()
        var evalGame = clone
        if !evalGame.moveAlgebraic(action) { return }
        let fen = evalGame.getFEN()
        let key = "\(action)|\(fen)"

        if let cached = moveEvalCache[key] {
            let winrate = formatWinrate(value: cached.value, scoreCp: cached.scoreCp, invertForMover: true)
            let suffix = winrate != nil ? "胜率（执子方）≈ \(winrate!)" : "胜率未知"
            moveEvalStatus = "候选走法：\(action)  \(suffix)"
            return
        }

        moveEvalTask?.cancel()
        moveEvalTask = Task {
            try? await Task.sleep(nanoseconds: 150_000_000)
            if Task.isCancelled { return }
            moveEvalStatus = "评估中：\(action) ..."
            await startEngineAndUpdateStatus()
            let movetime = resolveMoveTime()
            do {
                let result = try await engine.evaluate(fen: fen, movetimeMs: movetime)
                moveEvalCache[key] = EngineEval(value: result.value, scoreCp: result.scoreCp, scoreMate: result.scoreMate)
                let winrate = formatWinrate(value: result.value, scoreCp: result.scoreCp, invertForMover: true)
                let suffix = winrate != nil ? "胜率（执子方）≈ \(winrate!)" : "胜率未知"
                moveEvalStatus = "候选走法：\(action)  \(suffix)"
            } catch {
                moveEvalStatus = "评估失败：\(error.localizedDescription)"
            }
        }
    }

    func maybeAIMove() {
        guard !setupEnabled else { return }
        guard aiEnabled else { return }
        guard !aiThinking else { return }
        guard !game.gameOver else { return }
        if !aiSelfplay && game.turn != aiSide { return }
        if aiSelfplay {
            scheduleAIMove()
        } else {
            requestAIMove(force: false)
        }
    }

    func scheduleAIMove() {
        cancelAIMove()
        let delayNs = UInt64(max(0, aiDelayMs)) * 1_000_000
        aiAutoplayTask = Task {
            try? await Task.sleep(nanoseconds: delayNs)
            requestAIMove(force: true)
        }
    }

    func cancelAIMove() {
        aiAutoplayTask?.cancel()
        aiAutoplayTask = nil
    }

    func clearRecommendedMove() {
        recommendedMove = nil
        recommendStatus = "提示：点击“推荐走子”后会高亮建议走法。"
    }

    func resetMoveEvalStatus() {
        moveEvalStatus = "提示：选中棋子后，将鼠标移到可走格子上查看下一步胜率。"
    }

    func setRecommendedMove(action: String) {
        guard action.count >= 4 else {
            recommendedMove = nil
            return
        }
        let chars = Array(action)
        let from = String(chars[0...1])
        let to = String(chars[2...3])
        guard let fromSq = game.algebraicToCoords(from), let toSq = game.algebraicToCoords(to) else {
            recommendedMove = nil
            return
        }
        recommendedMove = MoveHighlight(from: fromSq, to: toSq)
    }

    private func setupPieceForPlacement() -> Piece? {
        guard let type = setupSelectedType else { return nil }
        return Piece(type: type, color: setupColor)
    }

    private func buildAction(from: Square, moveData: MoveOption) -> String? {
        let fromAlg = game.coordsToAlgebraic(row: from.row, col: from.col)
        let toAlg = game.coordsToAlgebraic(row: moveData.row, col: moveData.col)
        var action = fromAlg + toAlg
        if moveData.special == .promotion {
            let promote = moveData.promoteTo ?? .queen
            action += promote.rawValue
        }
        return action
    }

    private func applyMove(from: Square, to: Square, promoteTo: PieceType?) -> Bool {
        let success = game.move(fromRow: from.row, fromCol: from.col, toRow: to.row, toCol: to.col, promoteTo: promoteTo)
        if success {
            selectedSquare = nil
            legalMoves = []
            clearRecommendedMove()
            resetMoveEvalStatus()
            dragState = nil
            if game.gameOver {
                showGameOverDialog = true
            }
            maybeAIMove()
        }
        return success
    }

    func dragChanged(from: Square, piece: Piece, location: CGPoint, boardSize: CGFloat) {
        guard canStartDrag(from: from, piece: piece) else { return }
        if dragState == nil {
            selectedSquare = from
            if !setupEnabled {
                legalMoves = game.getLegalMoves(fromRow: from.row, col: from.col)
            }
        }
        dragState = DragState(from: from, piece: piece, location: location)
    }

    func dragEnded(location: CGPoint, boardSize: CGFloat) {
        guard let dragState else { return }
        defer {
            self.dragState = nil
            selectedSquare = nil
            legalMoves = []
        }
        guard let target = squareFromLocation(location, boardSize: boardSize) else { return }
        if setupEnabled {
            let movingPiece = dragState.piece
            game.setPiece(nil, row: dragState.from.row, col: dragState.from.col)
            game.setPiece(movingPiece, row: target.row, col: target.col)
            game.applySetupState(isSetupMode: true)
            return
        }
        guard let moveData = legalMoves.first(where: { $0.row == target.row && $0.col == target.col }) else { return }
        if moveData.special == .promotion {
            pendingPromotion = PromotionRequest(from: dragState.from, to: target)
            return
        }
        _ = applyMove(from: dragState.from, to: target, promoteTo: nil)
    }

    private func squareFromLocation(_ location: CGPoint, boardSize: CGFloat) -> Square? {
        guard boardSize > 0 else { return nil }
        if location.x < 0 || location.y < 0 || location.x > boardSize || location.y > boardSize { return nil }
        let squareSize = boardSize / 8.0
        let displayCol = min(7, max(0, Int(location.x / squareSize)))
        let displayRow = min(7, max(0, Int(location.y / squareSize)))
        return boardSquare(displayRow: displayRow, displayCol: displayCol)
    }

    private func canHumanMove() -> Bool {
        if setupEnabled { return false }
        if game.gameOver { return false }
        if aiThinking { return false }
        if aiEnabled && (aiSelfplay || game.turn == aiSide) { return false }
        return true
    }

    private func canStartDrag(from: Square, piece: Piece) -> Bool {
        if setupEnabled { return true }
        guard canHumanMove() else { return false }
        return piece.color == game.turn
    }

    private func resolveMoveTime() -> Int {
        let base = max(1, aiSims) * max(1, lc0MsPerSim)
        let scaled = aiAgent == .policy ? max(1, base / 2) : base
        return scaled > 0 ? scaled : max(1, lc0DefaultMovetimeMs)
    }

    private func formatWinrate(value: Double?, scoreCp: Int?, invertForMover: Bool) -> String? {
        var win: Double?
        if let cp = scoreCp {
            win = 1.0 / (1.0 + pow(10.0, -Double(cp) / 400.0))
        } else if let v = value, v.isFinite {
            win = (v + 1.0) / 2.0
        }
        guard var result = win else { return nil }
        if invertForMover {
            result = 1.0 - result
        }
        let pct = max(0.0, min(100.0, result * 100.0))
        return String(format: "%.1f%%", pct)
    }
}

struct MoveHistoryRow: Identifiable, Equatable {
    let id = UUID()
    let number: Int
    let white: String
    let black: String
}

enum StatusKind {
    case normal
    case check
    case checkmate
    case draw
}
