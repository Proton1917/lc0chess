import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var vm: GameViewModel
    @EnvironmentObject var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = Theme.palette(for: colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("设置")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(palette.textPrimary)

                SettingsCard(title: "外观") {
                    Picker("外观", selection: $settings.appearance) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                SettingsCard(title: "游戏状态") {
                    StatusView(text: vm.gameStatusText, kind: vm.gameStatusKind)
                }

                SettingsCard(title: "移动历史") {
                    MoveHistoryView(game: vm.game, aiThinking: vm.aiThinking)
                }

                SettingsCard(title: "控制") {
                    HStack(spacing: 10) {
                        Button("悔棋") { vm.undoMove() }
                            .buttonStyle(SecondaryButton())
                        Button("重新开始") { vm.resetGame() }
                            .buttonStyle(DangerButton())
                        Button("翻转棋盘") { vm.flipBoard() }
                            .buttonStyle(PrimaryButton())
                    }
                }

                SettingsCard(title: "AI 对手") {
                    AIControlsView()
                }

                SettingsCard(title: "走子评估") {
                    MoveEvalView()
                }
            }
            .padding(20)
        }
        .frame(minWidth: 560, minHeight: 740)
        .background(palette.appBackground)
        .environment(\.themePalette, palette)
    }
}

struct SettingsCard<Content: View>: View {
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
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(palette.border, lineWidth: 1)
        )
    }
}
