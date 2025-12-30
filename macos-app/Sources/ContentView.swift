import SwiftUI

struct ContentView: View {
    @EnvironmentObject var vm: GameViewModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = Theme.palette(for: colorScheme)
        ZStack {
            LinearGradient(
                colors: [palette.appBackground, palette.appBackground2],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            GeometryReader { proxy in
                let isCompact = proxy.size.width < 980
                Group {
                    if isCompact {
                        compactLayout
                    } else {
                        splitLayout
                    }
                }
                .padding(20)
                .padding(.top, 28)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            }

            if let pending = vm.pendingPromotion {
                PromotionDialogView(pending: pending)
            }

            if vm.showGameOverDialog {
                GameOverDialogView()
            }
        }
        .environment(\.themePalette, palette)
        .onAppear {
            vm.startEngineIfNeeded()
        }
        .onChange(of: vm.aiEnabled) { _ in vm.onAISettingsChanged() }
        .onChange(of: vm.aiSelfplay) { _ in vm.onAISettingsChanged() }
        .onChange(of: vm.aiSide) { _ in vm.onAISettingsChanged() }
        .onChange(of: vm.aiAgent) { _ in vm.onAISettingsChanged() }
        .onChange(of: vm.aiSims) { _ in vm.onAISettingsChanged() }
        .onChange(of: vm.aiDelayMs) { _ in vm.onAISettingsChanged() }
        .onChange(of: vm.setupEnabled) { _ in vm.onSetupSettingsChanged() }
        .onChange(of: vm.setupTurn) { _ in vm.onSetupSettingsChanged() }
        .onChange(of: vm.setupColor) { _ in vm.onSetupSettingsChanged() }
    }
}

private extension ContentView {
    var compactLayout: some View {
        VStack(spacing: 12) {
            PlayerInfoView(
                color: .black,
                isActive: vm.game.turn == .black && !vm.game.gameOver,
                capturedText: vm.blackCapturedText
            )
            AIInlineControlsView()
            SetupInlineControlsView()
            BoardContainerView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .layoutPriority(1)
            MoveEvalInlineView()
            PlayerInfoView(
                color: .white,
                isActive: vm.game.turn == .white && !vm.game.gameOver,
                capturedText: vm.whiteCapturedText
            )
        }
    }

    var splitLayout: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 12) {
                PlayerInfoView(
                    color: .black,
                    isActive: vm.game.turn == .black && !vm.game.gameOver,
                    capturedText: vm.blackCapturedText
                )
                BoardContainerView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .layoutPriority(1)
                PlayerInfoView(
                    color: .white,
                    isActive: vm.game.turn == .white && !vm.game.gameOver,
                    capturedText: vm.whiteCapturedText
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            ScrollView {
                VStack(spacing: 12) {
                    AIInlineControlsView()
                    SetupInlineControlsView()
                    MoveEvalInlineView()
                }
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .frame(width: 320)
        }
    }
}

struct PlayerInfoView: View {
    let color: ChessColor
    let isActive: Bool
    let capturedText: String
    @Environment(\.themePalette) private var palette

    var body: some View {
        HStack(spacing: 12) {
            Text(color == .white ? "♔" : "♚")
                .font(.system(size: 24))
                .frame(width: 40, height: 40)
                .background(palette.surfaceElevated)
                .clipShape(Circle())
            Text(color == .white ? "白方" : "黑方")
                .foregroundColor(palette.textPrimary)
                .font(.system(size: 15, weight: .semibold))
            Spacer()
            Text(capturedText)
                .font(.system(size: 18))
                .foregroundColor(palette.textSecondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(isActive ? palette.accentSoft : palette.surfaceElevated)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(palette.border, lineWidth: 1)
        )
        .cornerRadius(10)
    }
}

struct SidePanelView: View {
    @EnvironmentObject var vm: GameViewModel
    @Environment(\.themePalette) private var palette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PanelSection(title: "游戏状态") {
                    StatusView(text: vm.gameStatusText, kind: vm.gameStatusKind)
                }

                PanelSection(title: "移动历史") {
                    MoveHistoryView(game: vm.game, aiThinking: vm.aiThinking)
                }

                PanelSection(title: "控制") {
                    HStack(spacing: 10) {
                        Button("悔棋") { vm.undoMove() }
                            .buttonStyle(SecondaryButton())
                        Button("重新开始") { vm.resetGame() }
                            .buttonStyle(DangerButton())
                        Button("翻转棋盘") { vm.flipBoard() }
                            .buttonStyle(PrimaryButton())
                    }
                }

                PanelSection(title: "AI 对手") {
                    AIControlsView()
                }

                PanelSection(title: "摆子模式") {
                    SetupControlsView()
                }

                PanelSection(title: "走子评估") {
                    MoveEvalView()
                }
            }
            .padding(20)
        }
        .frame(width: 320)
        .background(palette.surface)
        .cornerRadius(15)
        .overlay(
            RoundedRectangle(cornerRadius: 15)
                .stroke(palette.border, lineWidth: 1)
        )
    }
}

struct BoardContainerView: View {
    var body: some View {
        GeometryReader { proxy in
            let labelSize: CGFloat = 20
            let spacing: CGFloat = 6
            let maxBoardWidth = max(0, proxy.size.width - labelSize - spacing)
            let maxBoardHeight = max(0, proxy.size.height - labelSize - spacing)
            let boardSize = max(0, min(maxBoardWidth, maxBoardHeight))
            let squareSize = max(1, floor(boardSize / 8.0))
            let finalBoardSize = squareSize * 8
            let totalWidth = finalBoardSize + labelSize + spacing
            let totalHeight = finalBoardSize + labelSize + spacing

            BoardView(squareSize: squareSize, labelSize: labelSize, spacing: spacing)
                .frame(width: totalWidth, height: totalHeight)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
    }
}

struct AIInlineControlsView: View {
    @EnvironmentObject var vm: GameViewModel
    @Environment(\.themePalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Toggle("AI 对手", isOn: $vm.aiEnabled)
                    .toggleStyle(.switch)
                    .tint(palette.accent)
                Toggle("自动对弈", isOn: $vm.aiSelfplay)
                    .toggleStyle(.switch)
                    .tint(palette.accent)
                Button("AI 走一步") { vm.requestAIMove(force: true) }
                    .buttonStyle(PrimaryButton())
                Button("推荐走子") { vm.requestRecommendMove() }
                    .buttonStyle(SecondaryButton())
                Spacer()
            }
            Text(vm.aiStatus)
                .font(.system(size: 12))
                .foregroundColor(palette.textMuted)
        }
        .padding(12)
        .background(palette.surfaceElevated)
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(palette.border, lineWidth: 1)
        )
    }
}

struct MoveEvalInlineView: View {
    @EnvironmentObject var vm: GameViewModel
    @Environment(\.themePalette) private var palette

    var body: some View {
        HStack(spacing: 8) {
            Text(vm.moveEvalStatus)
                .font(.system(size: 12))
                .foregroundColor(palette.textMuted)
                .lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(palette.surface)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(palette.border, lineWidth: 1)
        )
    }
}

struct SetupInlineControlsView: View {
    @EnvironmentObject var vm: GameViewModel
    @Environment(\.themePalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("摆子模式")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(palette.textSecondary)
                Spacer()
            }
            SetupControlsView()
        }
        .padding(12)
        .background(palette.surfaceElevated)
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(palette.border, lineWidth: 1)
        )
    }
}

struct PanelSection<Content: View>: View {
    let title: String
    let content: Content
    @Environment(\.themePalette) private var palette

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(palette.textSecondary)
                .padding(.bottom, 2)
            content
        }
    }
}

struct StatusView: View {
    let text: String
    let kind: StatusKind
    @Environment(\.themePalette) private var palette

    var body: some View {
        let background = statusBackground
        Text(text)
            .frame(maxWidth: .infinity)
            .padding(12)
            .background(background)
            .cornerRadius(10)
            .foregroundColor(palette.textPrimary)
    }

    private var statusBackground: Color {
        switch kind {
        case .normal:
            return palette.surfaceElevated
        case .check:
            return palette.warning
        case .checkmate:
            return palette.danger
        case .draw:
            return palette.accentSoft
        }
    }
}

struct MoveHistoryView: View {
    let game: ChessGame
    let aiThinking: Bool
    @Environment(\.themePalette) private var palette

    var body: some View {
        let messages = buildMessages()
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(messages) { message in
                        ChatBubble(message: message)
                            .id(message.id)
                    }
                    if aiThinking {
                        ChatTypingBubble()
                            .id("typing")
                    }
                }
                .padding(.vertical, 6)
            }
            .onChange(of: messages.count) { _ in
                scrollToBottom(proxy: proxy, messages: messages)
            }
            .onChange(of: aiThinking) { _ in
                scrollToBottom(proxy: proxy, messages: messages)
            }
            .onAppear {
                scrollToBottom(proxy: proxy, messages: messages)
            }
            .frame(maxHeight: 260)
            .background(palette.surfaceElevated)
            .cornerRadius(10)
        }
    }

    private func buildMessages() -> [ChatMessage] {
        var items: [ChatMessage] = []
        for (index, move) in game.moveHistory.enumerated() {
            let role: ChatRole = index % 2 == 0 ? .white : .black
            let text = game.formatMove(move)
            items.append(ChatMessage(id: index, role: role, text: text))
        }
        return items
    }

    private func scrollToBottom(proxy: ScrollViewProxy, messages: [ChatMessage]) {
        if let last = messages.last {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        } else if aiThinking {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo("typing", anchor: .bottom)
            }
        }
    }
}

enum ChatRole {
    case white
    case black
}

struct ChatMessage: Identifiable {
    let id: Int
    let role: ChatRole
    let text: String
}

struct ChatBubble: View {
    let message: ChatMessage
    @Environment(\.themePalette) private var palette

    var body: some View {
        HStack {
            if message.role == .black {
                bubble
                Spacer(minLength: 0)
            } else {
                Spacer(minLength: 0)
                bubble
            }
        }
        .padding(.horizontal, 6)
    }

    private var bubble: some View {
        Text(message.text)
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(palette.textPrimary)
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(message.role == .black ? palette.surfaceElevated : palette.accent)
            .cornerRadius(12)
    }
}

struct ChatTypingBubble: View {
    @Environment(\.themePalette) private var palette

    var body: some View {
        HStack {
            HStack(spacing: 6) {
                Circle().fill(palette.textMuted).frame(width: 6, height: 6)
                Circle().fill(palette.textMuted).frame(width: 6, height: 6)
                Circle().fill(palette.textMuted).frame(width: 6, height: 6)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .background(palette.surfaceElevated)
            .cornerRadius(12)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
    }
}

struct AIControlsView: View {
    @EnvironmentObject var vm: GameViewModel
    @Environment(\.themePalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("启用", isOn: $vm.aiEnabled)
                .toggleStyle(.switch)
                .foregroundColor(palette.textPrimary)
                .tint(palette.accent)
            Toggle("自动对弈", isOn: $vm.aiSelfplay)
                .toggleStyle(.switch)
                .foregroundColor(palette.textPrimary)
                .tint(palette.accent)
            Picker("AI 方", selection: $vm.aiSide) {
                Text("黑方").tag(ChessColor.black)
                Text("白方").tag(ChessColor.white)
            }
            .pickerStyle(.segmented)
            .disabled(vm.aiSelfplay)

            Picker("模式", selection: $vm.aiAgent) {
                ForEach(AIAgentMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.menu)

            Stepper(value: $vm.aiSims, in: 1...800, step: 1) {
                Text("仿真：\(vm.aiSims)")
                    .foregroundColor(palette.textSecondary)
            }

            Stepper(value: $vm.aiDelayMs, in: 0...5000, step: 50) {
                Text("间隔：\(vm.aiDelayMs)ms")
                    .foregroundColor(palette.textSecondary)
            }

            HStack(spacing: 10) {
                Button("AI 走一步") { vm.requestAIMove(force: true) }
                    .buttonStyle(PrimaryButton())
                Button("测试连接") { vm.pingEngine() }
                    .buttonStyle(SecondaryButton())
            }

            Text(vm.aiStatus)
                .font(.system(size: 12))
                .foregroundColor(palette.textMuted)
                .padding(.top, 4)
        }
    }
}

struct SetupControlsView: View {
    @EnvironmentObject var vm: GameViewModel
    @Environment(\.themePalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("启用", isOn: $vm.setupEnabled)
                .toggleStyle(.switch)
                .foregroundColor(palette.textPrimary)
                .tint(palette.accent)

            Picker("走子方", selection: $vm.setupTurn) {
                Text("黑方").tag(ChessColor.black)
                Text("白方").tag(ChessColor.white)
            }
            .pickerStyle(.segmented)

            Picker("摆子方", selection: $vm.setupColor) {
                Text("黑方").tag(ChessColor.black)
                Text("白方").tag(ChessColor.white)
            }
            .pickerStyle(.segmented)

            SetupPiecesView()

            HStack(spacing: 10) {
                Button("清空棋盘") { vm.clearSetupBoard() }
                    .buttonStyle(SecondaryButton())
                Button("起始局面") { vm.resetGame() }
                    .buttonStyle(PrimaryButton())
            }

            Text(vm.setupStatus)
                .font(.system(size: 12))
                .foregroundColor(palette.textMuted)
        }
    }
}

struct SetupPiecesView: View {
    @EnvironmentObject var vm: GameViewModel
    @Environment(\.themePalette) private var palette

    private let options: [PieceType?] = [.king, .queen, .rook, .bishop, .knight, .pawn, nil]

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(options.indices, id: \.self) { idx in
                let type = options[idx]
                Button(action: { vm.setSetupPieceType(type) }) {
                    Text(pieceLabel(type))
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .background(isSelected(type) ? palette.accentSoft : palette.surfaceElevated)
                        .cornerRadius(6)
                        .foregroundColor(palette.textPrimary)
                }
                .buttonStyle(.plain)
                .disabled(!vm.setupEnabled)
                .onDrag {
                    let payload = dragPayload(type)
                    return NSItemProvider(object: payload as NSString)
                }
            }
        }
    }

    private func isSelected(_ type: PieceType?) -> Bool {
        vm.setupSelectedType == type
    }

    private func pieceLabel(_ type: PieceType?) -> String {
        guard let type else { return "空" }
        let piece = Piece(type: type, color: vm.setupColor)
        return piece.symbol
    }

    private func dragPayload(_ type: PieceType?) -> String {
        guard let type else { return "empty" }
        let piece = Piece(type: type, color: vm.setupColor)
        return String(piece.fenChar)
    }
}

struct MoveEvalView: View {
    @EnvironmentObject var vm: GameViewModel
    @Environment(\.themePalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(vm.moveEvalStatus)
                .font(.system(size: 12))
                .foregroundColor(palette.textMuted)
            Button("推荐走子") { vm.requestRecommendMove() }
                .buttonStyle(SecondaryButton())
            Text(vm.recommendStatus)
                .font(.system(size: 12))
                .foregroundColor(palette.textMuted)
        }
    }
}

struct PromotionDialogView: View {
    @EnvironmentObject var vm: GameViewModel
    @Environment(\.themePalette) private var palette
    let pending: PromotionRequest

    private let options: [PieceType] = [.queen, .rook, .bishop, .knight]

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    ForEach(options, id: \.self) { piece in
                        Button(action: { vm.selectPromotion(piece) }) {
                            Text(Piece(type: piece, color: vm.game.turn).symbol)
                                .font(.system(size: 48))
                                .frame(width: 60, height: 60)
                                .background(palette.surfaceElevated)
                                .cornerRadius(10)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(20)
            .background(palette.surface)
            .cornerRadius(12)
        }
    }
}

struct GameOverDialogView: View {
    @EnvironmentObject var vm: GameViewModel
    @Environment(\.themePalette) private var palette

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 16) {
                Text("游戏结束")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(palette.textPrimary)
                Text(vm.gameStatusText)
                    .foregroundColor(palette.textSecondary)
                Button("再来一局") {
                    vm.resetGame()
                    vm.showGameOverDialog = false
                }
                .buttonStyle(PrimaryButton())
            }
            .padding(24)
            .background(palette.surface)
            .cornerRadius(12)
        }
    }
}

struct PrimaryButton: ButtonStyle {
    @Environment(\.themePalette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(palette.accent)
            .foregroundColor(Color.white)
            .cornerRadius(6)
            .opacity(configuration.isPressed ? 0.8 : 1.0)
    }
}

struct SecondaryButton: ButtonStyle {
    @Environment(\.themePalette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(palette.surfaceElevated)
            .foregroundColor(palette.textPrimary)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(palette.border, lineWidth: 1)
            )
            .cornerRadius(6)
            .opacity(configuration.isPressed ? 0.8 : 1.0)
    }
}

struct DangerButton: ButtonStyle {
    @Environment(\.themePalette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(palette.danger)
            .foregroundColor(Color.white)
            .cornerRadius(6)
            .opacity(configuration.isPressed ? 0.8 : 1.0)
    }
}
