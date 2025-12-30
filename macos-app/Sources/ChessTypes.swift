import Foundation

enum ChessColor: String, CaseIterable, Codable {
    case white = "w"
    case black = "b"

    var opponent: ChessColor {
        self == .white ? .black : .white
    }
}

enum PieceType: String, CaseIterable, Codable {
    case king = "k"
    case queen = "q"
    case rook = "r"
    case bishop = "b"
    case knight = "n"
    case pawn = "p"
}

struct Piece: Equatable, Codable {
    let type: PieceType
    let color: ChessColor

    var fenChar: Character {
        let raw = type.rawValue
        return color == .white ? Character(raw.uppercased()) : Character(raw)
    }

    var symbol: String {
        switch (type, color) {
        case (.king, .white): return "♔"
        case (.queen, .white): return "♕"
        case (.rook, .white): return "♖"
        case (.bishop, .white): return "♗"
        case (.knight, .white): return "♘"
        case (.pawn, .white): return "♙"
        case (.king, .black): return "♚"
        case (.queen, .black): return "♛"
        case (.rook, .black): return "♜"
        case (.bishop, .black): return "♝"
        case (.knight, .black): return "♞"
        case (.pawn, .black): return "♟"
        }
    }

    init(type: PieceType, color: ChessColor) {
        self.type = type
        self.color = color
    }

    init?(fen: Character) {
        let isUpper = String(fen).uppercased() == String(fen)
        let lower = Character(String(fen).lowercased())
        guard let type = PieceType(rawValue: String(lower)) else {
            return nil
        }
        self.type = type
        self.color = isUpper ? .white : .black
    }
}

struct Square: Hashable, Codable {
    let row: Int
    let col: Int
}

enum MoveSpecial: String, Codable {
    case promotion
    case castleKing
    case castleQueen
    case enPassant
    case pawnDouble
}

struct MoveOption: Hashable {
    let row: Int
    let col: Int
    let special: MoveSpecial?
    let promoteTo: PieceType?
}

struct CastlingSideRights: Codable, Equatable {
    var kingSide: Bool
    var queenSide: Bool
}

struct CastlingRights: Codable, Equatable {
    var white: CastlingSideRights
    var black: CastlingSideRights
}

enum GameResult: String, Codable {
    case white
    case black
    case draw
}

struct MoveRecord: Codable, Equatable {
    let from: Square
    let to: Square
    let piece: Piece
    let captured: Piece?
    let special: MoveSpecial?
    let promoteTo: PieceType?
    let castlingRights: CastlingRights
    let enPassantTarget: Square?
    let halfMoveClock: Int
}
