# local-file-vault (Vault Bar) 工作区指引

> 本仓库为本地优先 3D 文件库与 macOS 顶部菜单栏 / 刘海屏全能管家（`Vault Bar.app`）。建议按**单个功能或页面模块**新开轻量 `[开发-Vault]` 对话推进，避免长对话反复压缩丢细节。

## 1. 核心定位与架构红线
1. **零第三方依赖 / 零外部 CDN**：Web 端为纯 Node.js 内置模块（`server.js`）+ 原生 HTML/CSS/JS（`index.html`、`app.js`、`styles.css`）；严禁引入重型 npm 包或外链 CDN。
2. **隐私与桌面保护红线**：自有文件库（`vault-store/`），**绝不能自动扫描、移动或删除用户 `~/Desktop` 下的任何原始文件**；仅对用户手动导入/显式开启双向同步的副本进行管理。
3. **测试归档接口兼容性**：`vault-import.js` 被全局规则 `vault-auto-archive` 调用（优先连 `http://127.0.0.1:7788` 在线入库，离线时原子写 `vault-store/`，支持 `--tag`、`--suite` 4 阶段追溯）；改动接口或数据结构时必须保持 `vault-import.js` 100% 兼容！

## 2. 目录结构与构建命令
- **Web / Node 核心**：`server.js`、`index.html`、`app.js`、`styles.css`、`vault-import.js`、`vault-store/`
- **macOS 原生菜单栏 + 刘海屏 + 桌面小组件**：`vault-bar/Sources/*.swift`（`DynamicNotchView.swift`、`DesktopWidgetViews.swift`、`AppleControlCenterPanels.swift`、`AudioBluetoothManager.swift`、`AppUpdaterManager.swift` 等）
- **构建脚本**：
  - 启动服务：`node server.js`
  - 打包 macOS App：`bash vault-bar/build.sh` 或 `bash macos-app/build-app.sh`

## 3. UI 视觉与交互统一规范
- **设计语言**：全站与弹窗/子页面/便签/设置页统一采用 **Apple 液态玻璃质感（Liquid Glass）**，兼顾 `NSGlassEffectView` 可用性与系统升级兜底；
- **可读性底线**：所有液态玻璃背景上的文字与图标必须具备清晰对比度，不得糊成一片或丢失层次；
- **原生控件禁用**：按钮、下拉框、右键菜单等统一采用自定义玻璃质感控件，不用简陋原生控件；菜单栏与刘海屏两种展示形态交互行为保持一致。
