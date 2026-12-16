# Vault · 3D 本地空间文件库 (Local File Vault)

> **零第三方 npm 依赖 · 零外部 CDN · 100% 本地隐私优先**
> 一款集 **3D 磨砂玻璃文件夹、3D 环形轮播检视台、多级目录拖拽、实时双向同步、在线预览编辑（Markdown / 代码 / HTML / XLSX）与 macOS 原生客户端** 于一体的轻量级本地文件管理系统。

---

## 核心特性

- **开箱即用，零依赖**：纯 Node.js 内置模块 + 原生 HTML/CSS/JS，无需 `npm install`，克隆后一条命令即可启动，支持 macOS / Linux / Windows。
- **3D 光学磨砂玻璃文件夹**：每个目录卡片自带实时 `backdrop-filter` 光学磨砂质感、陀螺仪 3D 倾角光影与内页扇开动效，按文件夹名称与格式自动匹配配色与专属图标。
- **四大维度自动归类**：
  - **嵌套文件夹**：支持无限层级自建目录，直接拖入本地文件夹自动保留原始多级嵌套结构。
  - **文件类型分类**：自动按文档、表格、演示、PDF、图片、视频、音频、压缩包、代码、字体等 11 大类归档。
  - **按后缀名分类**：实时识别库内所有扩展名（`.md`、`.docx`、`.xlsx`、`.csv`、`.png`、`.mp4`、`.mp3`、`.html` 等）自动生成后缀目录。
  - **测试专题分类**：自动识别测试计划 / 测试点 / 测试用例 / 测试报告，并支持同批次 4 阶段关联互跳。
- **沉浸式 3D 环形轮播舞台**：点击任意文件夹即可进入专属空间，支持 **3D 环形轮播 / 全部铺开 / 列表** 三视图切换、滚轮与拖拽旋转、自动公转与主色调环境弥散光。
- **全格式真实缩略图与在线编辑**：支持图片、视频首帧、PDF、Office 文档、大体积 HTML 报告、Markdown 与代码真实缩略图预览；支持在线编辑 Markdown/文本/代码（含历史版本回溯）及 `.xlsx` 单元格直接编辑。
- **本地电脑双向实时同步**：支持关联本机原文件，无论在 Vault 内重命名/改内容，还是在电脑上修改原文件，均可自动双向实时同步。
- **全局模糊聚光搜索（`⌘K`）与双色主题**：全屏毛玻璃聚光灯检索文件、分类、后缀与智能标签；支持深色 / 浅色模式一键切换与 72px 极简收缩侧边栏。
- **原生 macOS 桌面端（可选）**：附带纯 Swift `AppKit + WKWebView` 源码与一键打包脚本，带 Apple 质感液态玻璃图标与发布会级开屏动画。

---

## 快速开始

### 方式一：直接下载 macOS `.dmg` 独立安装包（推荐，零脚本、免装 Node.js）

1. 前往本仓库右侧 [**Releases**](https://github.com/liuchao1102/local-file-vault/releases) 页面下载最新的 `Vault-2.0.0-macOS-arm64.dmg`（适用于 Apple Silicon M1/M2/M3/M4 Mac，内置独立运行环境）。
2. 双击打开 `.dmg`，将 **「Vault 文件库.app」** 拖入 **Applications（应用程序）**。
3. 双击图标即可直接打开使用，把任意文件或整个文件夹拖进窗口自动归类（数据默认持久化保存在 `~/Library/Application Support/Vault 文件库/vault-store`）。
   > 若首次打开提示“无法验证开发者”（开源自签名软件），右键图标点击「打开」→「仍要打开」即可。

### 方式二：源码直接启动（macOS / Windows / Linux 通用，需 Node.js >= 16）

```bash
git clone https://github.com/liuchao1102/local-file-vault.git
cd local-file-vault
node server.js
```

启动后在浏览器访问 `http://127.0.0.1:7788` 即可使用（macOS 也可直接双击 `启动.command`）。

### 方式三：从源码自行打包 `.app` 与 `.dmg` 安装包（macOS）

```bash
bash macos-app/build-app.sh
```

脚本会自动编译原生 Swift 桌面端、内置当前机器的 `node` 运行时与前端服务资源，生成签名后的 `Vault 文件库.app` 以及可直接分发的 `dist/Vault-2.0.0-macOS-arm64.dmg`。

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
