# Lc0Chess (原生 macOS App)

这是一个纯 SwiftUI 的原生 macOS App：
- 不使用 WebView / Python / HTTP 服务器
- App 内置 `lc0` 与权重 `BT4-332.pb`
- 与现有前端功能对齐（AI 对弈 / 自动对弈 / 推荐走子 / 走子评估 / 摆子模式 / 翻转棋盘 / 走子历史）

## 构建

在仓库根目录执行：

```bash
bash macos-app/build_app.sh
```

构建完成后：

```text
macos-app/build/Lc0Chess.app
```

## 运行

双击 `.app` 启动即可。

如果出现系统安全提示，可在“系统设置 → 隐私与安全性”中选择允许打开。

## 资源说明

构建时会从以下路径打包资源：

- `build/release/lc0`
- `weights/BT4-332.pb`

请确保这两个文件存在。
