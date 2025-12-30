# Lc0 原生 App（macOS）

本仓库已整理为以 **原生 SwiftUI macOS App** 为主的版本：
- 不使用 WebView / Python / 本地 HTTP
- App 内置 `lc0` 与权重（`BT4-332.pb`）

## 目录

- `macos-app/`：原生 App 源码与构建脚本
- `build/`：lc0 编译产物（请保留）
- `weights/`：权重文件（打包 App 时需要）
- `src/`、`libs/`、`subprojects/`：lc0 源码与依赖

## 构建原生 App

```bash
bash macos-app/build_app.sh
```

构建输出：

```text
macos-app/build/Lc0Chess.app
```

## 运行

双击 `.app` 启动即可。

## 说明

- 打包时默认使用 `build/release/lc0` 与 `weights/BT4-332.pb`。
- 若需要重新编译 `lc0`，请先构建生成 `build/release/lc0`。
