import SwiftUI
import UniformTypeIdentifiers

struct BoardView: View {
    @EnvironmentObject var vm: GameViewModel
    let squareSize: CGFloat
    let labelSize: CGFloat
    let spacing: CGFloat

    var body: some View {
        VStack(spacing: spacing) {
            HStack(spacing: spacing) {
                RankLabelsView(labelSize: labelSize, squareSize: squareSize)
                BoardGridView(squareSize: squareSize)
            }
            FileLabelsView(labelSize: labelSize, squareSize: squareSize)
        }
    }
}

struct BoardGridView: View {
    @EnvironmentObject var vm: GameViewModel
    @Environment(\.themePalette) private var palette
    let squareSize: CGFloat

    var body: some View {
        let boardSize = max(1, squareSize) * 8
        let columns = Array(repeating: GridItem(.fixed(squareSize), spacing: 0), count: 8)
        ZStack {
            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(0..<64, id: \.self) { index in
                    let row = index / 8
                    let col = index % 8
                    let boardSquare = vm.boardSquare(displayRow: row, displayCol: col)
                    SquareView(
                        boardSquare: boardSquare,
                        displayRow: row,
                        displayCol: col,
                        boardSize: boardSize,
                        squareSize: squareSize
                    )
                        .frame(width: squareSize, height: squareSize)
                }
            }

            if let drag = vm.dragState {
                Text(drag.piece.symbol)
                    .font(.system(size: max(20, squareSize * 0.7)))
                    .position(drag.location)
                    .shadow(color: .black.opacity(0.2), radius: 2, x: 0, y: 1)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: boardSize, height: boardSize)
        .background(palette.boardFrame)
        .cornerRadius(4)
        .shadow(color: .black.opacity(0.5), radius: 20, x: 0, y: 8)
        .coordinateSpace(name: "board")
    }
}

struct SquareView: View {
    @EnvironmentObject var vm: GameViewModel
    @Environment(\.themePalette) private var palette

    let boardSquare: Square
    let displayRow: Int
    let displayCol: Int
    let boardSize: CGFloat
    let squareSize: CGFloat
    @State private var isDropTarget = false

    var body: some View {
        let isLight = (displayRow + displayCol) % 2 == 0
        let baseColor = isLight ? palette.boardLight : palette.boardDark
        let piece = vm.game.pieceAt(row: boardSquare.row, col: boardSquare.col)
        let isSelected = vm.selectedSquare == boardSquare
        let isLegal = vm.legalTargets.contains(boardSquare)
        let isCapture = isLegal && piece != nil
        let isLastMove = vm.lastMoveSquares.contains(boardSquare)
        let isCheck = vm.checkSquare == boardSquare
        let recommendFrom = vm.recommendedMove?.from == boardSquare
        let recommendTo = vm.recommendedMove?.to == boardSquare
        let isDraggingFrom = vm.dragState?.from == boardSquare

        ZStack {
            Rectangle().fill(baseColor)

            if isLastMove {
                Rectangle().fill(Color.yellow.opacity(0.4))
            }

            if isCheck {
                Rectangle().fill(Color.red.opacity(0.5))
            }

            if recommendTo {
                Rectangle().fill(palette.highlightBlue.opacity(0.35))
            }

            if isDropTarget && vm.setupEnabled {
                Rectangle().stroke(palette.highlightBlue.opacity(0.9), lineWidth: 3)
            }

            if isSelected {
                Rectangle().stroke(palette.highlightGreen, lineWidth: 3)
            }

            if recommendFrom {
                Rectangle().stroke(palette.highlightBlue.opacity(0.8), lineWidth: 3)
            }

            if isLegal {
                if isCapture {
                    Rectangle().stroke(Color.red.opacity(0.5), lineWidth: 4)
                } else {
                    Circle()
                        .fill(Color.black.opacity(0.2))
                        .frame(width: 20, height: 20)
                }
            }

            if let piece {
                Text(piece.symbol)
                    .font(.system(size: max(18, squareSize * 0.7)))
                    .allowsHitTesting(false)
                    .opacity(isDraggingFrom ? 0.0 : 1.0)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            vm.handleSquareClick(row: boardSquare.row, col: boardSquare.col)
        }
        .gesture(
            DragGesture(minimumDistance: 2, coordinateSpace: .named("board"))
                .onChanged { value in
                    if let piece {
                        vm.dragChanged(from: boardSquare, piece: piece, location: value.location, boardSize: boardSize)
                    }
                }
                .onEnded { value in
                    vm.dragEnded(location: value.location, boardSize: boardSize)
                }
        )
        .onDrop(of: [UTType.plainText], isTargeted: $isDropTarget) { providers in
            guard vm.setupEnabled else { return false }
            guard let provider = providers.first else { return false }
            provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
                var payload: String?
                if let data = item as? Data {
                    payload = String(data: data, encoding: .utf8)
                } else if let str = item as? String {
                    payload = str
                }
                DispatchQueue.main.async {
                    vm.applySetupDrop(payload, to: boardSquare)
                }
            }
            return true
        }
        .onHover { hovering in
            vm.handleSquareHover(row: boardSquare.row, col: boardSquare.col, isHovering: hovering)
        }
        .contextMenu {
            if vm.setupEnabled {
                Button("清除") {
                    vm.clearSetupSquare(row: boardSquare.row, col: boardSquare.col)
                }
            }
        }
    }
}

struct RankLabelsView: View {
    @EnvironmentObject var vm: GameViewModel
    @Environment(\.themePalette) private var palette
    let labelSize: CGFloat
    let squareSize: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<8, id: \.self) { idx in
                Text(rankLabel(for: idx))
                    .frame(width: labelSize, height: squareSize)
                    .foregroundColor(palette.textMuted)
                    .font(.system(size: max(10, squareSize * 0.2)))
            }
        }
        .frame(height: squareSize * 8)
    }

    private func rankLabel(for displayRow: Int) -> String {
        if vm.isFlipped {
            return String(displayRow + 1)
        }
        return String(8 - displayRow)
    }
}

struct FileLabelsView: View {
    @EnvironmentObject var vm: GameViewModel
    @Environment(\.themePalette) private var palette
    let labelSize: CGFloat
    let squareSize: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<8, id: \.self) { idx in
                Text(fileLabel(for: idx))
                    .frame(width: squareSize, height: labelSize)
                    .foregroundColor(palette.textMuted)
                    .font(.system(size: max(10, squareSize * 0.2)))
            }
        }
        .frame(width: squareSize * 8)
    }

    private func fileLabel(for displayCol: Int) -> String {
        let base = Int(Character("a").unicodeScalars.first!.value)
        let col = vm.isFlipped ? 7 - displayCol : displayCol
        let scalar = UnicodeScalar(base + col)!
        return String(scalar)
    }
}
