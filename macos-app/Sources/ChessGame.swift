import Foundation

struct ChessGame: Codable, Equatable {
    private(set) var board: [[Piece?]]
    private(set) var turn: ChessColor
    private(set) var moveHistory: [MoveRecord]
    private(set) var capturedPieces: [ChessColor: [Piece]]
    private(set) var castlingRights: CastlingRights
    private(set) var enPassantTarget: Square?
    private(set) var halfMoveClock: Int
    private(set) var fullMoveNumber: Int
    private(set) var gameOver: Bool
    private(set) var result: GameResult?

    init() {
        self.board = ChessGame.initialBoard()
        self.turn = .white
        self.moveHistory = []
        self.capturedPieces = [.white: [], .black: []]
        self.castlingRights = CastlingRights(
            white: CastlingSideRights(kingSide: true, queenSide: true),
            black: CastlingSideRights(kingSide: true, queenSide: true)
        )
        self.enPassantTarget = nil
        self.halfMoveClock = 0
        self.fullMoveNumber = 1
        self.gameOver = false
        self.result = nil
    }

    mutating func reset() {
        self = ChessGame()
    }

    static func initialBoard() -> [[Piece?]] {
        let layout: [[Character?]] = [
            ["r", "n", "b", "q", "k", "b", "n", "r"],
            ["p", "p", "p", "p", "p", "p", "p", "p"],
            [nil, nil, nil, nil, nil, nil, nil, nil],
            [nil, nil, nil, nil, nil, nil, nil, nil],
            [nil, nil, nil, nil, nil, nil, nil, nil],
            [nil, nil, nil, nil, nil, nil, nil, nil],
            ["P", "P", "P", "P", "P", "P", "P", "P"],
            ["R", "N", "B", "Q", "K", "B", "N", "R"]
        ]
        return layout.map { row in
            row.map { char in
                guard let char else { return nil }
                return Piece(fen: char)
            }
        }
    }

    func pieceAt(row: Int, col: Int) -> Piece? {
        guard isValidSquare(row: row, col: col) else { return nil }
        return board[row][col]
    }

    func isValidSquare(row: Int, col: Int) -> Bool {
        row >= 0 && row < 8 && col >= 0 && col < 8
    }

    func coordsToAlgebraic(row: Int, col: Int) -> String {
        let colLetter = String(UnicodeScalar(Int(Character("a").unicodeScalars.first!.value) + col)!)
        let rowNumber = 8 - row
        return "\(colLetter)\(rowNumber)"
    }

    func algebraicToCoords(_ square: String) -> Square? {
        guard square.count >= 2 else { return nil }
        let chars = Array(square.lowercased())
        guard let colScalar = chars.first?.unicodeScalars.first else { return nil }
        let col = Int(colScalar.value - Character("a").unicodeScalars.first!.value)
        guard col >= 0 && col < 8 else { return nil }
        guard let rowNumber = Int(String(chars[1])) else { return nil }
        let row = 8 - rowNumber
        guard row >= 0 && row < 8 else { return nil }
        return Square(row: row, col: col)
    }

    func getLegalMoves(fromRow row: Int, col: Int) -> [MoveOption] {
        guard let piece = pieceAt(row: row, col: col) else { return [] }
        guard piece.color == turn else { return [] }
        let pseudo = getPseudoLegalMoves(fromRow: row, col: col, piece: piece)
        return pseudo.filter { move in
            !wouldBeInCheck(fromRow: row, fromCol: col, toRow: move.row, toCol: move.col, color: piece.color)
        }
    }

    func getPseudoLegalMoves(fromRow row: Int, col: Int, piece: Piece) -> [MoveOption] {
        switch piece.type {
        case .pawn:
            return getPawnMoves(fromRow: row, col: col, color: piece.color)
        case .knight:
            return getKnightMoves(fromRow: row, col: col, color: piece.color)
        case .bishop:
            return getBishopMoves(fromRow: row, col: col, color: piece.color)
        case .rook:
            return getRookMoves(fromRow: row, col: col, color: piece.color)
        case .queen:
            return getQueenMoves(fromRow: row, col: col, color: piece.color)
        case .king:
            return getKingMoves(fromRow: row, col: col, color: piece.color)
        }
    }

    func getPawnMoves(fromRow row: Int, col: Int, color: ChessColor) -> [MoveOption] {
        var moves: [MoveOption] = []
        let direction = color == .white ? -1 : 1
        let startRow = color == .white ? 6 : 1
        let promotionRow = color == .white ? 0 : 7

        let oneStep = row + direction
        if isValidSquare(row: oneStep, col: col), pieceAt(row: oneStep, col: col) == nil {
            if oneStep == promotionRow {
                for promote in [PieceType.queen, .rook, .bishop, .knight] {
                    moves.append(MoveOption(row: oneStep, col: col, special: .promotion, promoteTo: promote))
                }
            } else {
                moves.append(MoveOption(row: oneStep, col: col, special: nil, promoteTo: nil))
            }

            let twoStep = row + 2 * direction
            if row == startRow && pieceAt(row: twoStep, col: col) == nil {
                moves.append(MoveOption(row: twoStep, col: col, special: .pawnDouble, promoteTo: nil))
            }
        }

        for dc in [-1, 1] {
            let newCol = col + dc
            if isValidSquare(row: oneStep, col: newCol) {
                if let target = pieceAt(row: oneStep, col: newCol), target.color != color {
                    if oneStep == promotionRow {
                        for promote in [PieceType.queen, .rook, .bishop, .knight] {
                            moves.append(MoveOption(row: oneStep, col: newCol, special: .promotion, promoteTo: promote))
                        }
                    } else {
                        moves.append(MoveOption(row: oneStep, col: newCol, special: nil, promoteTo: nil))
                    }
                }
                if let ep = enPassantTarget, ep.row == oneStep, ep.col == newCol {
                    moves.append(MoveOption(row: oneStep, col: newCol, special: .enPassant, promoteTo: nil))
                }
            }
        }

        return moves
    }

    func getKnightMoves(fromRow row: Int, col: Int, color: ChessColor) -> [MoveOption] {
        let offsets = [
            (-2, -1), (-2, 1), (-1, -2), (-1, 2),
            (1, -2), (1, 2), (2, -1), (2, 1)
        ]
        var moves: [MoveOption] = []
        for (dr, dc) in offsets {
            let newRow = row + dr
            let newCol = col + dc
            if isValidSquare(row: newRow, col: newCol) {
                if let target = pieceAt(row: newRow, col: newCol) {
                    if target.color != color {
                        moves.append(MoveOption(row: newRow, col: newCol, special: nil, promoteTo: nil))
                    }
                } else {
                    moves.append(MoveOption(row: newRow, col: newCol, special: nil, promoteTo: nil))
                }
            }
        }
        return moves
    }

    func getBishopMoves(fromRow row: Int, col: Int, color: ChessColor) -> [MoveOption] {
        getSlidingMoves(fromRow: row, col: col, color: color, directions: [(-1, -1), (-1, 1), (1, -1), (1, 1)])
    }

    func getRookMoves(fromRow row: Int, col: Int, color: ChessColor) -> [MoveOption] {
        getSlidingMoves(fromRow: row, col: col, color: color, directions: [(-1, 0), (1, 0), (0, -1), (0, 1)])
    }

    func getQueenMoves(fromRow row: Int, col: Int, color: ChessColor) -> [MoveOption] {
        getSlidingMoves(fromRow: row, col: col, color: color, directions: [
            (-1, -1), (-1, 0), (-1, 1),
            (0, -1), (0, 1),
            (1, -1), (1, 0), (1, 1)
        ])
    }

    func getSlidingMoves(fromRow row: Int, col: Int, color: ChessColor, directions: [(Int, Int)]) -> [MoveOption] {
        var moves: [MoveOption] = []
        for (dr, dc) in directions {
            var newRow = row + dr
            var newCol = col + dc
            while isValidSquare(row: newRow, col: newCol) {
                if let target = pieceAt(row: newRow, col: newCol) {
                    if target.color != color {
                        moves.append(MoveOption(row: newRow, col: newCol, special: nil, promoteTo: nil))
                    }
                    break
                } else {
                    moves.append(MoveOption(row: newRow, col: newCol, special: nil, promoteTo: nil))
                }
                newRow += dr
                newCol += dc
            }
        }
        return moves
    }

    func getKingMoves(fromRow row: Int, col: Int, color: ChessColor) -> [MoveOption] {
        let offsets = [
            (-1, -1), (-1, 0), (-1, 1),
            (0, -1), (0, 1),
            (1, -1), (1, 0), (1, 1)
        ]
        var moves: [MoveOption] = []
        for (dr, dc) in offsets {
            let newRow = row + dr
            let newCol = col + dc
            if isValidSquare(row: newRow, col: newCol) {
                if let target = pieceAt(row: newRow, col: newCol) {
                    if target.color != color {
                        moves.append(MoveOption(row: newRow, col: newCol, special: nil, promoteTo: nil))
                    }
                } else {
                    moves.append(MoveOption(row: newRow, col: newCol, special: nil, promoteTo: nil))
                }
            }
        }

        if !isInCheck(color: color) {
            let homeRow = color == .white ? 7 : 0
            if color == .white {
                if castlingRights.white.kingSide {
                    if pieceAt(row: homeRow, col: 5) == nil && pieceAt(row: homeRow, col: 6) == nil {
                        if !isSquareAttacked(row: homeRow, col: 5, byColor: color) &&
                            !isSquareAttacked(row: homeRow, col: 6, byColor: color) {
                            moves.append(MoveOption(row: homeRow, col: 6, special: .castleKing, promoteTo: nil))
                        }
                    }
                }
                if castlingRights.white.queenSide {
                    if pieceAt(row: homeRow, col: 1) == nil && pieceAt(row: homeRow, col: 2) == nil && pieceAt(row: homeRow, col: 3) == nil {
                        if !isSquareAttacked(row: homeRow, col: 2, byColor: color) &&
                            !isSquareAttacked(row: homeRow, col: 3, byColor: color) {
                            moves.append(MoveOption(row: homeRow, col: 2, special: .castleQueen, promoteTo: nil))
                        }
                    }
                }
            } else {
                if castlingRights.black.kingSide {
                    if pieceAt(row: homeRow, col: 5) == nil && pieceAt(row: homeRow, col: 6) == nil {
                        if !isSquareAttacked(row: homeRow, col: 5, byColor: color) &&
                            !isSquareAttacked(row: homeRow, col: 6, byColor: color) {
                            moves.append(MoveOption(row: homeRow, col: 6, special: .castleKing, promoteTo: nil))
                        }
                    }
                }
                if castlingRights.black.queenSide {
                    if pieceAt(row: homeRow, col: 1) == nil && pieceAt(row: homeRow, col: 2) == nil && pieceAt(row: homeRow, col: 3) == nil {
                        if !isSquareAttacked(row: homeRow, col: 2, byColor: color) &&
                            !isSquareAttacked(row: homeRow, col: 3, byColor: color) {
                            moves.append(MoveOption(row: homeRow, col: 2, special: .castleQueen, promoteTo: nil))
                        }
                    }
                }
            }
        }

        return moves
    }

    func isSquareAttacked(row: Int, col: Int, byColor color: ChessColor) -> Bool {
        let enemy = color.opponent
        for r in 0..<8 {
            for c in 0..<8 {
                if let piece = pieceAt(row: r, col: c), piece.color == enemy {
                    let attacks = getAttackMoves(fromRow: r, col: c, piece: piece)
                    if attacks.contains(where: { $0.row == row && $0.col == col }) {
                        return true
                    }
                }
            }
        }
        return false
    }

    func getAttackMoves(fromRow row: Int, col: Int, piece: Piece) -> [MoveOption] {
        switch piece.type {
        case .pawn:
            let direction = piece.color == .white ? -1 : 1
            var moves: [MoveOption] = []
            for dc in [-1, 1] {
                let newRow = row + direction
                let newCol = col + dc
                if isValidSquare(row: newRow, col: newCol) {
                    moves.append(MoveOption(row: newRow, col: newCol, special: nil, promoteTo: nil))
                }
            }
            return moves
        case .king:
            let offsets = [
                (-1, -1), (-1, 0), (-1, 1),
                (0, -1), (0, 1),
                (1, -1), (1, 0), (1, 1)
            ]
            var moves: [MoveOption] = []
            for (dr, dc) in offsets {
                let newRow = row + dr
                let newCol = col + dc
                if isValidSquare(row: newRow, col: newCol) {
                    moves.append(MoveOption(row: newRow, col: newCol, special: nil, promoteTo: nil))
                }
            }
            return moves
        default:
            return getPseudoLegalMoves(fromRow: row, col: col, piece: piece)
        }
    }

    func isInCheck(color: ChessColor? = nil) -> Bool {
        let checkColor = color ?? turn
        guard let kingPos = findKing(color: checkColor) else { return false }
        return isSquareAttacked(row: kingPos.row, col: kingPos.col, byColor: checkColor)
    }

    func findKing(color: ChessColor) -> Square? {
        let target: Piece = Piece(type: .king, color: color)
        for r in 0..<8 {
            for c in 0..<8 {
                if board[r][c] == target {
                    return Square(row: r, col: c)
                }
            }
        }
        return nil
    }

    func wouldBeInCheck(fromRow: Int, fromCol: Int, toRow: Int, toCol: Int, color: ChessColor) -> Bool {
        var boardCopy = board
        let piece = boardCopy[fromRow][fromCol]
        boardCopy[toRow][toCol] = piece
        boardCopy[fromRow][fromCol] = nil

        if let piece = piece, piece.type == .pawn, let ep = enPassantTarget, ep.row == toRow, ep.col == toCol {
            let capturedRow = color == .white ? toRow + 1 : toRow - 1
            if capturedRow >= 0 && capturedRow < 8 {
                boardCopy[capturedRow][toCol] = nil
            }
        }

        var temp = self
        temp.board = boardCopy
        return temp.isInCheck(color: color)
    }

    mutating func move(fromRow: Int, fromCol: Int, toRow: Int, toCol: Int, promoteTo: PieceType? = .queen) -> Bool {
        guard !gameOver else { return false }
        guard let piece = pieceAt(row: fromRow, col: fromCol) else { return false }
        guard piece.color == turn else { return false }

        let legalMoves = getLegalMoves(fromRow: fromRow, col: fromCol)
        guard let moveData = legalMoves.first(where: { $0.row == toRow && $0.col == toCol }) else {
            return false
        }

        let captured = board[toRow][toCol]
        var record = MoveRecord(
            from: Square(row: fromRow, col: fromCol),
            to: Square(row: toRow, col: toCol),
            piece: piece,
            captured: captured,
            special: moveData.special,
            promoteTo: moveData.promoteTo,
            castlingRights: castlingRights,
            enPassantTarget: enPassantTarget,
            halfMoveClock: halfMoveClock
        )

        board[toRow][toCol] = piece
        board[fromRow][fromCol] = nil

        if moveData.special == .enPassant {
            let capturedRow = piece.color == .white ? toRow + 1 : toRow - 1
            record = MoveRecord(
                from: record.from,
                to: record.to,
                piece: record.piece,
                captured: board[capturedRow][toCol],
                special: record.special,
                promoteTo: record.promoteTo,
                castlingRights: record.castlingRights,
                enPassantTarget: record.enPassantTarget,
                halfMoveClock: record.halfMoveClock
            )
            board[capturedRow][toCol] = nil
        } else if moveData.special == .castleKing {
            let homeRow = piece.color == .white ? 7 : 0
            board[homeRow][5] = board[homeRow][7]
            board[homeRow][7] = nil
        } else if moveData.special == .castleQueen {
            let homeRow = piece.color == .white ? 7 : 0
            board[homeRow][3] = board[homeRow][0]
            board[homeRow][0] = nil
        } else if moveData.special == .promotion {
            let promote = promoteTo ?? moveData.promoteTo ?? .queen
            board[toRow][toCol] = Piece(type: promote, color: piece.color)
            record = MoveRecord(
                from: record.from,
                to: record.to,
                piece: record.piece,
                captured: record.captured,
                special: record.special,
                promoteTo: promote,
                castlingRights: record.castlingRights,
                enPassantTarget: record.enPassantTarget,
                halfMoveClock: record.halfMoveClock
            )
        }

        if let captured = record.captured {
            capturedPieces[turn, default: []].append(captured)
        }

        if moveData.special == .pawnDouble {
            enPassantTarget = Square(row: (fromRow + toRow) / 2, col: fromCol)
        } else {
            enPassantTarget = nil
        }

        updateCastlingRights(piece: piece, fromRow: fromRow, fromCol: fromCol, toRow: toRow, toCol: toCol)

        if piece.type == .pawn || captured != nil {
            halfMoveClock = 0
        } else {
            halfMoveClock += 1
        }

        if turn == .black {
            fullMoveNumber += 1
        }

        moveHistory.append(record)
        turn = turn == .white ? .black : .white

        checkGameOver()
        return true
    }

    mutating func moveAlgebraic(_ notation: String) -> Bool {
        guard notation.count >= 4 else { return false }
        let chars = Array(notation)
        let from = String(chars[0...1])
        let to = String(chars[2...3])
        let promote = chars.count > 4 ? String(chars[4]) : "q"
        guard let fromSq = algebraicToCoords(from), let toSq = algebraicToCoords(to) else { return false }
        let promoteType = PieceType(rawValue: promote.lowercased()) ?? .queen
        return move(fromRow: fromSq.row, fromCol: fromSq.col, toRow: toSq.row, toCol: toSq.col, promoteTo: promoteType)
    }

    mutating func updateCastlingRights(piece: Piece, fromRow: Int, fromCol: Int, toRow: Int, toCol: Int) {
        if piece.type == .king {
            if piece.color == .white {
                castlingRights.white.kingSide = false
                castlingRights.white.queenSide = false
            } else {
                castlingRights.black.kingSide = false
                castlingRights.black.queenSide = false
            }
        }
        if piece.type == .rook {
            if piece.color == .white {
                if fromCol == 0 { castlingRights.white.queenSide = false }
                if fromCol == 7 { castlingRights.white.kingSide = false }
            } else {
                if fromCol == 0 { castlingRights.black.queenSide = false }
                if fromCol == 7 { castlingRights.black.kingSide = false }
            }
        }
        if toRow == 0 && toCol == 0 { castlingRights.black.queenSide = false }
        if toRow == 0 && toCol == 7 { castlingRights.black.kingSide = false }
        if toRow == 7 && toCol == 0 { castlingRights.white.queenSide = false }
        if toRow == 7 && toCol == 7 { castlingRights.white.kingSide = false }
    }

    mutating func undo() -> Bool {
        guard let lastMove = moveHistory.popLast() else { return false }
        board[lastMove.from.row][lastMove.from.col] = lastMove.piece

        if lastMove.special == .promotion {
            board[lastMove.to.row][lastMove.to.col] = lastMove.captured
        } else {
            board[lastMove.to.row][lastMove.to.col] = lastMove.captured
        }

        if lastMove.special == .enPassant {
            let color = lastMove.piece.color
            let capturedRow = color == .white ? lastMove.to.row + 1 : lastMove.to.row - 1
            board[capturedRow][lastMove.to.col] = lastMove.captured
            board[lastMove.to.row][lastMove.to.col] = nil
        } else if lastMove.special == .castleKing {
            let color = lastMove.piece.color
            let homeRow = color == .white ? 7 : 0
            board[homeRow][7] = board[homeRow][5]
            board[homeRow][5] = nil
        } else if lastMove.special == .castleQueen {
            let color = lastMove.piece.color
            let homeRow = color == .white ? 7 : 0
            board[homeRow][0] = board[homeRow][3]
            board[homeRow][3] = nil
        }

        castlingRights = lastMove.castlingRights
        enPassantTarget = lastMove.enPassantTarget
        halfMoveClock = lastMove.halfMoveClock

        if lastMove.captured != nil {
            capturedPieces[lastMove.piece.color, default: []].removeLast()
        }

        turn = turn == .white ? .black : .white
        if turn == .black {
            fullMoveNumber -= 1
        }

        gameOver = false
        result = nil

        return true
    }

    mutating func checkGameOver() {
        let allMoves = getAllLegalMoves()
        if allMoves.isEmpty {
            if isInCheck() {
                gameOver = true
                result = turn == .white ? .black : .white
            } else {
                gameOver = true
                result = .draw
            }
            return
        }
        if halfMoveClock >= 100 {
            gameOver = true
            result = .draw
            return
        }
        if isInsufficientMaterial() {
            gameOver = true
            result = .draw
        }
    }

    func getAllLegalMoves() -> [MoveOption] {
        var moves: [MoveOption] = []
        for r in 0..<8 {
            for c in 0..<8 {
                if let piece = pieceAt(row: r, col: c), piece.color == turn {
                    moves.append(contentsOf: getLegalMoves(fromRow: r, col: c))
                }
            }
        }
        return moves
    }

    func isInsufficientMaterial() -> Bool {
        var pieces: [ChessColor: [(PieceType, Square)]] = [.white: [], .black: []]
        for r in 0..<8 {
            for c in 0..<8 {
                if let piece = pieceAt(row: r, col: c), piece.type != .king {
                    pieces[piece.color, default: []].append((piece.type, Square(row: r, col: c)))
                }
            }
        }
        let w = pieces[.white] ?? []
        let b = pieces[.black] ?? []
        if w.isEmpty && b.isEmpty { return true }
        if w.isEmpty && b.count == 1 {
            let type = b[0].0
            if type == .bishop || type == .knight { return true }
        }
        if b.isEmpty && w.count == 1 {
            let type = w[0].0
            if type == .bishop || type == .knight { return true }
        }
        if w.count == 1 && b.count == 1 {
            if w[0].0 == .bishop && b[0].0 == .bishop {
                let ws = w[0].1
                let bs = b[0].1
                if (ws.row + ws.col) % 2 == (bs.row + bs.col) % 2 { return true }
            }
        }
        return false
    }

    func getFEN() -> String {
        var fen = ""
        for r in 0..<8 {
            var empty = 0
            for c in 0..<8 {
                if let piece = board[r][c] {
                    if empty > 0 {
                        fen += String(empty)
                        empty = 0
                    }
                    fen.append(piece.fenChar)
                } else {
                    empty += 1
                }
            }
            if empty > 0 { fen += String(empty) }
            if r < 7 { fen += "/" }
        }
        fen += " \(turn.rawValue)"
        var castling = ""
        if castlingRights.white.kingSide { castling += "K" }
        if castlingRights.white.queenSide { castling += "Q" }
        if castlingRights.black.kingSide { castling += "k" }
        if castlingRights.black.queenSide { castling += "q" }
        fen += " \(castling.isEmpty ? "-" : castling)"
        if let ep = enPassantTarget {
            fen += " \(coordsToAlgebraic(row: ep.row, col: ep.col))"
        } else {
            fen += " -"
        }
        fen += " \(halfMoveClock) \(fullMoveNumber)"
        return fen
    }

    mutating func loadFEN(_ fen: String) {
        let parts = fen.split(separator: " ")
        guard let boardPart = parts.first else { return }
        let rows = boardPart.split(separator: "/")
        var newBoard: [[Piece?]] = []
        for row in rows {
            var boardRow: [Piece?] = []
            for char in row {
                if let digit = Int(String(char)) {
                    for _ in 0..<digit { boardRow.append(nil) }
                } else if let piece = Piece(fen: char) {
                    boardRow.append(piece)
                }
            }
            newBoard.append(boardRow)
        }
        if newBoard.count == 8 {
            board = newBoard
        }
        if parts.count > 1 {
            turn = parts[1] == "b" ? .black : .white
        }
        let castlingStr = parts.count > 2 ? String(parts[2]) : "KQkq"
        castlingRights = CastlingRights(
            white: CastlingSideRights(
                kingSide: castlingStr.contains("K"),
                queenSide: castlingStr.contains("Q")
            ),
            black: CastlingSideRights(
                kingSide: castlingStr.contains("k"),
                queenSide: castlingStr.contains("q")
            )
        )
        if parts.count > 3, parts[3] != "-" {
            if let sq = algebraicToCoords(String(parts[3])) {
                enPassantTarget = sq
            } else {
                enPassantTarget = nil
            }
        } else {
            enPassantTarget = nil
        }
        halfMoveClock = parts.count > 4 ? Int(parts[4]) ?? 0 : 0
        fullMoveNumber = parts.count > 5 ? Int(parts[5]) ?? 1 : 1
        moveHistory = []
        capturedPieces = [.white: [], .black: []]
        gameOver = false
        result = nil
        checkGameOver()
    }

    mutating func setPiece(_ piece: Piece?, row: Int, col: Int) {
        guard isValidSquare(row: row, col: col) else { return }
        board[row][col] = piece
    }

    mutating func setTurn(_ color: ChessColor) {
        turn = color
    }

    mutating func setCastlingRights(_ rights: CastlingRights) {
        castlingRights = rights
    }

    mutating func clearBoard() {
        board = Array(repeating: Array(repeating: nil, count: 8), count: 8)
    }

    mutating func applySetupState(isSetupMode: Bool) {
        moveHistory = []
        capturedPieces = [.white: [], .black: []]
        enPassantTarget = nil
        halfMoveClock = 0
        fullMoveNumber = 1
        gameOver = false
        result = nil
        if !isSetupMode {
            checkGameOver()
        }
    }

    func formatMove(_ move: MoveRecord) -> String {
        let from = coordsToAlgebraic(row: move.from.row, col: move.from.col)
        let to = coordsToAlgebraic(row: move.to.row, col: move.to.col)
        let piece = move.piece.symbol
        if move.special == .castleKing { return "O-O" }
        if move.special == .castleQueen { return "O-O-O" }
        var notation = "\(piece)\(from)"
        notation += move.captured != nil ? "x" : "-"
        notation += to
        if let promote = move.promoteTo {
            let promoPiece = Piece(type: promote, color: move.piece.color)
            notation += "=\(promoPiece.symbol)"
        }
        return notation
    }

    func clone() -> ChessGame {
        self
    }
}
