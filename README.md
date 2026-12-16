# Vault Bar · macOS 顶部菜单栏全能管家 & 3D 本地空间文件库

> **一个软件，双重体验 · 零第三方 npm 依赖 · 零外部 CDN · 100% 本地隐私优先**
> macOS 只需下载安装 **一个 `Vault Bar.app`**，即可同时拥有 **顶部菜单栏全能效率管家（系统监控 / 全部应用启动与编辑 / 剪贴板 / 离线 OCR / 屏幕取色 / 防休眠 / 端口速查 / 手机扫码快传）** 与 **完整 3D 磨砂玻璃本地文件库（3D 环形轮播、嵌套文件夹、双向实时同步、在线编辑）**；Windows 同步提供免安装独立便携包。

---

## 核心特性

- **开箱即用，macOS / Windows 双端适配**：纯 Node.js 内置模块 + 原生 HTML/CSS/JS，零第三方 npm 依赖，支持 macOS 独立 `.dmg` 与 Windows 独立便携 `.zip` 双端免安装直接运行。
- **桌面/本机应用程序管理与一键启动**：
  - **macOS**：支持拖入桌面或 `/Applications` 中的 `.app` 应用，或在「从桌面导入 → 本机应用程序」批量勾选，自动创建 **「应用程序」** 文件夹并提取原生 `.icns` 高清图标。
  - **Windows**：支持拖入或导入桌面与开始菜单中的 `.lnk` / `.exe` 应用，自动创建 **「应用程序」** 文件夹并提取原生图标，点击卡片即启动，支持星标收藏常用软件。
- **3D 光学磨砂玻璃文件夹与毛玻璃右键菜单**：支持文件与文件夹右键快捷操作（打开/启动、收藏、重命名、移动、上传、访达/资源管理器定位、删除），搭配圆角 L 形树状分级目录与吸顶侧边栏。
- **四大维度自动归类**：
  - **嵌套文件夹**：支持无限层级自建目录，直接拖入本地文件夹自动保留原始多级嵌套结构；导入应用时自动归入 **「应用程序」** 目录。
  - **文件类型分类**：自动按应用程序、文档、表格、演示、PDF、图片、视频、音频、压缩包、代码、字体等 12 大类归档。
  - **按后缀名分类**：实时识别库内所有扩展名（`.app`、`.exe`、`.lnk`、`.md`、`.docx`、`.xlsx`、`.csv`、`.png`、`.mp4` 等）自动生成后缀目录。
  - **测试专题分类**：自动识别测试计划 / 测试点 / 测试用例 / 测试报告，并支持同批次 4 阶段关联互跳。
- **沉浸式 3D 环形轮播舞台**：默认开启 **3D 轮播**，支持 **3D 轮播 / 卡片平铺 / 列表** 统一三视图切换、滚轮与拖拽旋转、自动公转与主色调环境弥散光。
- **全格式真实缩略图与在线编辑**：支持图片、视频首帧、PDF、Office 文档、大体积 HTML 报告、Markdown 与代码真实缩略图预览；支持在线编辑 Markdown/文本/代码（含历史版本回溯）及 `.xlsx` 单元格直接编辑（macOS / Windows 均支持）。
- **本地电脑双向实时同步**：支持关联本机原文件，无论在 Vault 内重命名/改内容，还是在电脑上修改原文件，均可自动双向实时同步。
- **全局模糊聚光搜索（`⌘K` / `Ctrl+K`）与双色主题**：全屏毛玻璃聚光灯检索文件、应用、分类、后缀与智能标签；支持深色 / 浅色模式一键切换与 72px 极简收缩侧边栏。

---

## 快速开始

### 方式一：macOS 下载二合一 `Vault Bar` `.dmg` 安装包（推荐，免装 Node.js）

1. 前往 [**Releases**](https://github.com/liuchao1102/local-file-vault/releases) 下载 **`Vault-Bar-2.0.0-macOS-arm64.dmg`**（适用于 Apple Silicon M1/M2/M3/M4 Mac，内置独立 Node 运行时与完整 3D Vault 文件库）。
2. 双击打开 `.dmg`，将 **「Vault Bar.app」** 拖入 **Applications（应用程序）**。
3. 双击启动后自动常驻 **macOS 顶部菜单栏**（不占 Dock、极低内存）：
   - 点击顶部 `V` 图标展开 **6 大控制中心面板**（总览监控 & 离线 OCR & 取色 & 防休眠 / 本机全部应用单击启动与右键编辑 / 剪贴板历史 / Vault 快捷入口 / 进程清理 / 端口与二维码快传）；
   - 点击右上角 **「打开 Vault」**（或直接把文件拖到顶部 `V` 图标上）即可随时呼出完整 3D Vault 文件库主窗口，关闭主窗口后自动释放渲染内存并保持菜单栏常驻；
   - 数据持久化保存在 `~/Library/Application Support/Vault 文件库/vault-store`。
   > 若首次打开提示“无法验证开发者”（开源自签名软件），右键图标点击「打开」→「仍要打开」即可。

### 方式二：Windows 下载 `.zip` 便携版安装包（推荐，免装 Node.js）

1. 前往 [**Releases**](https://github.com/liuchao1102/local-file-vault/releases) 下载 `Vault-2.0.0-Windows-x64.zip`（内置便携版 `node.exe` 运行时，无需安装任何环境）。
2. 解压到任意文件夹，双击 **`Start-Vault.vbs`**（或 `Start-Vault.bat`）即可无黑框以原生独立窗口（Edge / Chrome App 模式）直接打开使用（数据持久化保存在 `%APPDATA%\LocalFileVault\vault-store`）。
3. 如需在本地生成独立 `.exe` 图标启动器，可在 Windows PowerShell 中执行 `powershell -ExecutionPolicy Bypass -File windows-app\build-win.ps1`。

### 方式三：源码直接启动（macOS / Windows / Linux 通用，需 Node.js >= 16）

```bash
git clone https://github.com/liuchao1102/local-file-vault.git
cd local-file-vault
node server.js
```

启动后在浏览器访问 `http://127.0.0.1:7788` 即可使用（macOS 可双击 `启动.command`，Windows 可双击 `windows-app\Start-Vault.vbs`）。

### 方式四：从源码自行打包桌面端

- **macOS（二合一 Vault Bar + 完整 3D Vault）**：`bash vault-bar/build.sh` → 生成 `Vault Bar.app`
- **Windows**：`powershell -ExecutionPolicy Bypass -File windows-app\build-win.ps1` → 生成 `Vault 文件库.exe` 与 `dist/Vault-2.0.0-Windows-x64.zip`

---

## 命令行自动入库（可选）

内置 `vault-import.js` 支持从脚本或自动化任务将指定文件一键归档进 Vault：

```bash
node vault-import.js "/path/to/your-file.md" --tag 笔记 --note "自动归档说明"
```

---

## 可选环境变量

| 变量名 | 默认值 | 说明 |
| --- | --- | --- |
| `PORT` | `7788` | 本地 HTTP 服务监听端口 |
| `VAULT_STORE_DIR` | `./vault-store` | 自定义本地文件库存储目录（如指向外接硬盘或同步盘） |

示例：

```bash
PORT=8899 VAULT_STORE_DIR=~/Documents/my-vault node server.js
```

---

## 隐私与数据安全

- 所有文件、缩略图缓存与索引数据**100% 存储在你本机的 `vault-store/` 目录中**，仅监听本机回环地址 `127.0.0.1`，不上传任何云端服务器，无任何埋点统计。
- `vault-store/` 已默认加入 `.gitignore`，二次开发或同步代码仓库时不会泄露个人文件。

---

## 目录结构

```text
local-file-vault/
├── server.js            # 零依赖 Node.js 后端（文件存储、缩略图、双向同步、API）
├── index.html           # 单页空间 UI 骨架与开屏动画舞台
├── styles.css           # 3D 磨砂玻璃文件夹、环形轮播、深浅双主题样式
├── app.js               # 前端交互、3D 物理引擎、在线编辑器与搜索
├── vault-import.js      # 命令行自动归档工具
├── 启动.command          # macOS 一键启动脚本
└── macos-app/
    ├── VaultApp.swift   # macOS 原生 AppKit + WKWebView 桌面壳
    ├── render_icon.swift# 纯 Swift 光学磨砂应用图标生成器
    └── build-app.sh     # 一键编译签名打包脚本
```

---

## License

[MIT](./LICENSE)
