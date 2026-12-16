'use strict';

const http = require('http');
const fs = require('fs');
const path = require('path');
const os = require('os');
const crypto = require('crypto');
const { execFile, spawn } = require('child_process');

// ==================== 配置常量 ====================
const IS_MAC = process.platform === 'darwin';
const IS_WIN = process.platform === 'win32';
const HOST = '127.0.0.1';
const PORT = Number(process.env.PORT) || 7788;
const APP_DIR = __dirname;
const STORE_DIR = process.env.VAULT_STORE_DIR
  ? path.resolve(process.env.VAULT_STORE_DIR)
  : path.join(APP_DIR, 'vault-store');
const FILES_DIR = path.join(STORE_DIR, 'files');
const THUMBS_DIR = path.join(STORE_DIR, '.thumbs');
const INDEX_PATH = path.join(STORE_DIR, 'index.json');
function resolveDesktopDir() {
  const std = path.join(os.homedir(), 'Desktop');
  if (!IS_WIN) return std;
  const oneDrive = path.join(os.homedir(), 'OneDrive', 'Desktop');
  if (fs.existsSync(std)) {
    try {
      if (fs.readdirSync(std).length > 0 || !fs.existsSync(oneDrive)) return std;
    } catch (_) {
      return std;
    }
  }
  if (fs.existsSync(oneDrive)) return oneDrive;
  return std;
}
const DESKTOP_DIR = resolveDesktopDir();

const MAX_UPLOAD_BYTES = 2 * 1024 * 1024 * 1024; // 2GB
const MAX_EDIT_BYTES = 4 * 1024 * 1024;          // 4MB
const MAX_JSON_BYTES = 8 * 1024 * 1024;          // 8MB (covers 4MB text + JSON overhead)
const MAX_VERSIONS = 30;
const INDEX_DEBOUNCE_MS = 100;

// ==================== 扩展名、分类、可编辑与智能标签 ====================
const CATEGORIES = [
  '应用程序', '文档', '表格', '演示', 'PDF', '图片', '视频', '音频', '压缩包', '代码', '字体', '其他'
];

const CATEGORY_EXT_MAP = {
  '应用程序': new Set(['app', 'exe', 'lnk', 'url', 'msi']),
  '文档': new Set(['doc', 'docx', 'rtf', 'odt', 'pages', 'txt', 'md', 'markdown', 'tex', 'epub', 'mobi', 'log', 'rst']),
  '表格': new Set(['xls', 'xlsx', 'xlsm', 'csv', 'tsv', 'ods', 'numbers']),
  '演示': new Set(['ppt', 'pptx', 'key', 'odp']),
  'PDF': new Set(['pdf']),
  '图片': new Set(['jpg', 'jpeg', 'png', 'gif', 'webp', 'svg', 'bmp', 'ico', 'tiff', 'tif', 'heic', 'heif', 'avif', 'psd', 'ai', 'raw']),
  '视频': new Set(['mp4', 'mov', 'mkv', 'avi', 'webm', 'm4v', 'flv', 'wmv', 'mpg', 'mpeg', 'ts']),
  '音频': new Set(['mp3', 'wav', 'flac', 'aac', 'ogg', 'm4a', 'wma', 'aiff', 'opus']),
  '压缩包': new Set(['zip', 'rar', '7z', 'tar', 'gz', 'tgz', 'bz2', 'xz', 'dmg', 'iso', 'pkg']),
  '代码': new Set([
    'js', 'jsx', 'mjs', 'cjs', 'ts', 'tsx', 'py', 'java', 'c', 'cpp', 'cc', 'h', 'hpp',
    'cs', 'go', 'rs', 'rb', 'php', 'swift', 'kt', 'kts', 'html', 'htm', 'css', 'scss',
    'sass', 'less', 'vue', 'svelte', 'json', 'jsonc', 'yaml', 'yml', 'toml', 'xml',
    'sql', 'sh', 'bash', 'zsh', 'fish', 'ps1', 'bat', 'dockerfile', 'makefile', 'ini',
    'conf', 'cfg', 'env', 'properties', 'graphql', 'proto', 'lua', 'r', 'dart', 'scala', 'zig'
  ]),
  '字体': new Set(['ttf', 'otf', 'woff', 'woff2', 'eot'])
};

// 约 45+ 种文本/代码扩展名，实时推导，不落盘
const EDITABLE_EXTS = new Set([
  'txt', 'md', 'markdown', 'csv', 'tsv', 'json', 'jsonc',
  'js', 'jsx', 'mjs', 'cjs', 'ts', 'tsx', 'py', 'sql',
  'html', 'htm', 'css', 'scss', 'sass', 'less', 'xml', 'svg',
  'yaml', 'yml', 'toml', 'ini', 'conf', 'cfg', 'env',
  'sh', 'bash', 'zsh', 'fish', 'java', 'c', 'cpp', 'h', 'hpp',
  'go', 'rs', 'rb', 'php', 'swift', 'kt', 'vue', 'svelte',
  'log', 'rst', 'properties', 'graphql', 'proto', 'dockerfile', 'makefile'
]);

const THUMB_SIPS_EXTS = new Set([
  'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'tiff', 'tif', 'heic', 'heif', 'ico', 'psd'
]);

const THUMB_AUDIO_EXTS = new Set([
  'mp3', 'wav', 'flac', 'aac', 'ogg', 'm4a', 'wma', 'aiff', 'opus'
]);

const THUMB_QL_EXTS = new Set([
  // 视频
  'mp4', 'mov', 'm4v', 'webm', 'mkv', 'avi', 'flv', 'wmv', 'mpg', 'mpeg', 'ts',
  // PDF 与 Office
  'pdf', 'xlsx', 'xls', 'xlsm', 'ods', 'numbers', 'csv', 'tsv',
  'docx', 'doc', 'rtf', 'odt', 'pages',
  'pptx', 'ppt', 'odp', 'key',
  // 网页、文档、代码、字体
  'html', 'htm', 'md', 'markdown', 'txt', 'log', 'rst', 'tex',
  'json', 'jsonc', 'js', 'jsx', 'ts', 'tsx', 'py', 'sql', 'css', 'scss', 'less',
  'xml', 'yaml', 'yml', 'toml', 'ini', 'conf', 'sh', 'bash', 'zsh',
  'java', 'c', 'cpp', 'h', 'go', 'rs', 'rb', 'php', 'swift', 'kt', 'vue',
  'ttf', 'otf', 'woff', 'woff2'
]);

// 28 条智能标签规则
const SMART_TAG_RULES = [
  { tag: '部署', re: /部署|deploy|release|上线|发布/i },
  { tag: '运维', re: /运维|ops|devops|监控|告警|nginx|docker|k8s|server|服务器|日志/i },
  { tag: '凭据', re: /凭据|密码|secret|token|key|cert|证书|账号|credential|\.env/i },
  { tag: '测试计划', re: /测试计划|复测计划|验收计划|排期计划|测试方案|test[\s_-]*plan/i },
  { tag: '测试点', re: /测试点|测试大纲|测试清单|验收清单|检查点|复测清单|待测项|test[\s_-]*point|checklist/i },
  { tag: '测试用例', re: /测试用例|复测用例|用例集|用例表|待复测项|test[\s_-]*case/i },
  { tag: '测试报告', re: /测试报告|验收报告|复测报告|回归报告|巡检报告|验证报告|评估报告|测试总结|质量报告|压测报告|缺陷报告|test[\s_-]*report/i },
  { tag: '测试', re: /测试|test|qa|压测|用例|bug|回归|验收/i },
  { tag: '备份', re: /备份|backup|bak|归档|archive|快照|snapshot/i },
  { tag: '合同', re: /合同|协议|contract|agreement|签署|法务/i },
  { tag: '发票', re: /发票|invoice|报销|收据|receipt|账单|bill/i },
  { tag: '会议', re: /会议|纪要|meeting|minutes|周会|例会|复盘/i },
  { tag: '预算', re: /预算|budget|报价|quote|费用|成本|财务|finance/i },
  { tag: '需求', re: /需求|prd|spec|规格|功能清单|requirement/i },
  { tag: '设计', re: /设计|design|ui|ux|原型|figma|视觉|规范|logo/i },
  { tag: '方案', re: /方案|提案|proposal|架构|arch|规划|plan|路线图|roadmap/i },
  { tag: '报告', re: /报告|report|周报|月报|年报|总结|summary|分析|analysis/i },
  { tag: '简历', re: /简历|resume|cv|面试|interview|候选人|招聘/i },
  { tag: '培训', re: /培训|教程|guide|manual|手册|指南|onboarding|入职|教学/i },
  { tag: '数据', re: /数据|data|统计|报表|指标|dataset|export|导出/i },
  { tag: '接口', re: /接口|api|swagger|openapi|sdk|webhook/i },
  { tag: '脚本', re: /脚本|script|工具|tool|cli|自动化|auto/i },
  { tag: '配置', re: /配置|config|settings|setup|偏好/i },
  { tag: '客户', re: /客户|client|customer|crm|销售|sales|商务/i },
  { tag: '项目', re: /项目|project|里程碑|milestone|排期|schedule/i },
  { tag: '素材', re: /素材|asset|资源|banner|封面|图标|icon|海报/i },
  { tag: '产品', re: /产品|product|版本|changelog|迭代|sprint/i },
  { tag: '安全', re: /安全|security|审计|audit|漏洞|权限|风控/i },
  { tag: '模板', re: /模板|template|范本|样例|sample|demo/i },
  { tag: '笔记', re: /笔记|note|备忘|memo|想法|idea|草稿|draft/i },
  { tag: '清单', re: /清单|list|checklist|目录|索引|盘点|台账/i },
  { tag: '科研', re: /论文|paper|文献|研究|research|实验|专利/i }
];

const MIME_MAP = {
  html: 'text/html; charset=utf-8',
  htm: 'text/html; charset=utf-8',
  css: 'text/css; charset=utf-8',
  js: 'application/javascript; charset=utf-8',
  mjs: 'application/javascript; charset=utf-8',
  json: 'application/json; charset=utf-8',
  txt: 'text/plain; charset=utf-8',
  md: 'text/markdown; charset=utf-8',
  markdown: 'text/markdown; charset=utf-8',
  csv: 'text/csv; charset=utf-8',
  xml: 'application/xml; charset=utf-8',
  svg: 'image/svg+xml',
  png: 'image/png',
  jpg: 'image/jpeg',
  jpeg: 'image/jpeg',
  gif: 'image/gif',
  webp: 'image/webp',
  bmp: 'image/bmp',
  ico: 'image/x-icon',
  avif: 'image/avif',
  heic: 'image/heic',
  pdf: 'application/pdf',
  mp4: 'video/mp4',
  m4v: 'video/mp4',
  mov: 'video/quicktime',
  webm: 'video/webm',
  mkv: 'video/x-matroska',
  avi: 'video/x-msvideo',
  mp3: 'audio/mpeg',
  wav: 'audio/wav',
  ogg: 'audio/ogg',
  m4a: 'audio/mp4',
  flac: 'audio/flac',
  aac: 'audio/aac',
  opus: 'audio/opus',
  zip: 'application/zip',
  gz: 'application/gzip',
  woff: 'font/woff',
  woff2: 'font/woff2',
  ttf: 'font/ttf',
  otf: 'font/otf'
};

// ==================== 安全与工具函数 ====================
class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function ensureStoreDirs() {
  fs.mkdirSync(STORE_DIR, { recursive: true });
  fs.mkdirSync(FILES_DIR, { recursive: true });
  fs.mkdirSync(THUMBS_DIR, { recursive: true });
}

function resolveInside(baseDir, ...segments) {
  const baseResolved = path.resolve(baseDir);
  const target = path.resolve(baseResolved, ...segments);
  if (target !== baseResolved && !target.startsWith(baseResolved + path.sep)) {
    throw new HttpError(403, '非法路径访问');
  }
  return target;
}

function assertSafeId(id) {
  if (typeof id !== 'string' || !/^[a-zA-Z0-9_-]{4,64}$/.test(id)) {
    throw new HttpError(403, '非法文件 ID');
  }
  return id;
}

function sanitizeFilename(rawName) {
  let name = String(rawName || '').trim();
  // 取最后一段，剥离任何路径分隔符
  name = name.replace(/\\/g, '/').split('/').pop() || '';
  // 去掉控制字符
  name = name.replace(/[\x00-\x1f\x7f]/g, '').trim();
  if (!name || name === '.' || name === '..') {
    name = `unnamed_${Date.now()}`;
  }
  return name;
}

function getExt(filename) {
  const base = path.basename(filename);
  const lower = base.toLowerCase();
  if (lower === 'dockerfile' || lower === 'makefile') return lower;
  const idx = base.lastIndexOf('.');
  if (idx <= 0 || idx === base.length - 1) return '';
  return base.slice(idx + 1).toLowerCase();
}

function getCategory(ext) {
  const e = (ext || '').toLowerCase();
  for (const cat of CATEGORIES) {
    const set = CATEGORY_EXT_MAP[cat];
    if (set && set.has(e)) return cat;
  }
  return '其他';
}

function isEditableExt(ext) {
  return EDITABLE_EXTS.has((ext || '').toLowerCase());
}

function getMime(filename) {
  const ext = getExt(filename);
  if (MIME_MAP[ext]) return MIME_MAP[ext];
  if (isEditableExt(ext)) return 'text/plain; charset=utf-8';
  return 'application/octet-stream';
}

function inferSmartTags(filename) {
  const tags = new Set();
  const base = path.basename(filename);
  for (const rule of SMART_TAG_RULES) {
    if (rule.re.test(base)) {
      tags.add(rule.tag);
    }
  }
  // 识别日期前缀或日期段：20261027_xxx / 2026-10-27 / 2026_10_27
  const compactDate = base.match(/(?:^|[_\-\s])(20\d{2})(0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])?(?=[_\-\s.]|$)/);
  if (compactDate) {
    tags.add(`${compactDate[1]}年${parseInt(compactDate[2], 10)}月`);
  } else {
    const sepDate = base.match(/(?:^|[_\-\s])(20\d{2})[-_.](0[1-9]|1[0-2])(?:[-_.](?:0[1-9]|[12]\d|3[01]))?(?=[_\-\s.]|$)/);
    if (sepDate) {
      tags.add(`${sepDate[1]}年${parseInt(sepDate[2], 10)}月`);
    }
  }
  return Array.from(tags);
}

function generateId() {
  return crypto.randomBytes(8).toString('hex');
}

function formatVersionFile(v) {
  return 'v' + String(v).padStart(4, '0');
}

function getItemDir(id) {
  assertSafeId(id);
  return resolveInside(FILES_DIR, id);
}

function getItemFilePath(item) {
  const dir = getItemDir(item.id);
  const safeName = sanitizeFilename(item.name);
  return resolveInside(dir, safeName);
}

function getVersionsDir(id) {
  const dir = getItemDir(id);
  return resolveInside(dir, '.versions');
}

function getVersionPath(id, v) {
  const num = Number(v);
  if (!Number.isInteger(num) || num < 1 || num > 999999) {
    throw new HttpError(400, '无效的版本号');
  }
  const vDir = getVersionsDir(id);
  return resolveInside(vDir, formatVersionFile(num));
}

function hashBuffer(buf) {
  return crypto.createHash('sha256').update(buf).digest('hex');
}

function hashFileSync(filePath) {
  const hash = crypto.createHash('sha256');
  const fd = fs.openSync(filePath, 'r');
  try {
    const buf = Buffer.allocUnsafe(64 * 1024);
    let bytesRead;
    while ((bytesRead = fs.readSync(fd, buf, 0, buf.length, null)) > 0) {
      hash.update(buf.subarray(0, bytesRead));
    }
  } finally {
    fs.closeSync(fd);
  }
  return hash.digest('hex');
}

function writeFileAtomicSync(targetPath, data) {
  const dir = path.dirname(targetPath);
  fs.mkdirSync(dir, { recursive: true });
  const tmpPath = `${targetPath}.tmp.${process.pid}.${Date.now()}.${Math.random().toString(36).slice(2, 8)}`;
  fs.writeFileSync(tmpPath, data);
  fs.renameSync(tmpPath, targetPath);
}

function formatDateCompact(date = new Date()) {
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, '0');
  const d = String(date.getDate()).padStart(2, '0');
  return `${y}${m}${d}`;
}

// ==================== 索引与嵌套虚拟文件夹树管理（原子写入 + 100ms 防抖） ====================
const FOLDERS_PATH = path.join(STORE_DIR, 'folders.json');
const FOLDER_PALETTE = [
  '#818cf8', '#38bdf8', '#10b981', '#f59e0b',
  '#f43f5e', '#a855f7', '#ec4899', '#06b6d4',
  '#3b82f6', '#fb923c', '#14b8a6', '#84cc16'
];
let libraryItems = [];
let libraryFolders = [];
let saveTimer = null;
let indexDirty = false;
let foldersDirty = false;
let twoWaySyncEnabled = true;
let syncRevision = 1;
function copyFileSmart(src, dest) {
  try {
    fs.copyFileSync(src, dest, fs.constants.COPYFILE_FICLONE);
  } catch (_) {
    fs.copyFileSync(src, dest);
  }
}

let cachedThumbCount = 0;
let cachedThumbCountAt = 0;
function getCachedThumbCount(forceRefresh) {
  const now = Date.now();
  if (!forceRefresh && now - cachedThumbCountAt < 30000) return cachedThumbCount;
  try {
    cachedThumbCount = fs.existsSync(THUMBS_DIR) ? fs.readdirSync(THUMBS_DIR).length : 0;
  } catch (_) {
    cachedThumbCount = 0;
  }
  cachedThumbCountAt = now;
  return cachedThumbCount;
}

function pruneThumbCacheBudget() {
  try {
    if (!fs.existsSync(THUMBS_DIR)) return;
    const MAX_CACHE_BYTES = 64 * 1024 * 1024;
    const MAX_AGE_MS = 14 * 24 * 3600 * 1000;
    const now = Date.now();
    const entries = [];
    let totalBytes = 0;
    for (const name of fs.readdirSync(THUMBS_DIR)) {
      const full = resolveInside(THUMBS_DIR, name);
      try {
        const st = fs.statSync(full);
        if (st.isFile()) {
          entries.push({ full, size: st.size, mtimeMs: st.mtimeMs });
          totalBytes += st.size;
        } else if (st.isDirectory() && name === 'qlpreview') {
          for (const sub of fs.readdirSync(full)) {
            const subPath = resolveInside(full, sub);
            const sst = fs.statSync(subPath);
            if (now - sst.mtimeMs > MAX_AGE_MS) {
              fs.rmSync(subPath, { recursive: true, force: true });
            }
          }
        }
      } catch (_) {}
    }
    entries.sort((a, b) => a.mtimeMs - b.mtimeMs);
    for (const ent of entries) {
      if (now - ent.mtimeMs > MAX_AGE_MS || totalBytes > MAX_CACHE_BYTES) {
        try {
          fs.rmSync(ent.full, { force: true });
          totalBytes -= ent.size;
        } catch (_) {}
      }
    }
    cachedThumbCountAt = 0;
  } catch (_) {}
}

let syncEventSeq = 0;
const recentSyncEvents = []; // 最新 30 条电脑端 -> Vault 实时同步事件
const selfSyncWriteAt = new Map(); // id -> timestamp，避免写入电脑原文件后触发自身回环
const HOME_DIR = path.resolve(os.homedir());

function pushSyncEvent(ev) {
  recentSyncEvents.push({
    seq: ++syncEventSeq,
    at: Date.now(),
    ...ev
  });
  if (recentSyncEvents.length > 30) {
    recentSyncEvents.splice(0, recentSyncEvents.length - 30);
  }
}

function isSafeLocalUserPath(p) {
  if (!p || typeof p !== 'string') return false;
  const resolved = path.resolve(p);
  if (resolved !== HOME_DIR && !resolved.startsWith(HOME_DIR + path.sep)) return false;
  if (resolved === STORE_DIR || resolved.startsWith(STORE_DIR + path.sep)) return false;
  const norm = resolved.replace(/\\/g, '/');
  if (/\/(\.Trash|node_modules|\.git|Library|\.gemini)\//.test(norm)) return false;
  return true;
}

function formatLocalDisplayPath(fullPath) {
  if (!fullPath) return '';
  const resolved = path.resolve(fullPath);
  if (resolved.startsWith(HOME_DIR + path.sep)) {
    return '~/' + path.relative(HOME_DIR, resolved).replace(/\\/g, '/');
  }
  return resolved;
}

function collectCandidatePathsSync(fileName, relHint) {
  const candidates = [];
  const seen = new Set();
  function addCand(p) {
    if (!p) return;
    const r = path.resolve(p);
    if (seen.has(r) || !isSafeLocalUserPath(r)) return;
    seen.add(r);
    candidates.push(r);
  }

  const cleanRel = String(relHint || '').replace(/\\/g, '/').replace(/^\/+/, '');
  const roots = [DESKTOP_DIR, path.join(HOME_DIR, 'Documents'), path.join(HOME_DIR, 'Downloads')];
  for (const root of roots) {
    if (cleanRel) {
      addCand(path.join(root, cleanRel));
      if (!cleanRel.endsWith('/' + fileName) && cleanRel !== fileName) {
        addCand(path.join(root, cleanRel, fileName));
      }
    }
    addCand(path.join(root, fileName));
  }

  try {
    const escaped = String(fileName || '').replace(/\\/g, '\\\\').replace(/"/g, '\\"');
    const out = execFileSync('mdfind', ['-onlyin', HOME_DIR, `kMDItemFSName == "${escaped}"`], {
      encoding: 'utf8',
      timeout: 2200,
      maxBuffer: 2 * 1024 * 1024
    });
    for (const line of out.split('\n')) {
      const trimmed = line.trim();
      if (trimmed) addCand(trimmed);
    }
  } catch (_) {}

  return candidates;
}

function pickBestMatchingLocalFile(candidates, expectedSize, expectedHash, relHint) {
  const cleanRel = String(relHint || '').replace(/\\/g, '/').replace(/^\/+/, '').toLowerCase();
  const scored = [];
  for (const fullPath of candidates) {
    try {
      if (!fs.existsSync(fullPath)) continue;
      const lst = fs.lstatSync(fullPath);
      if (lst.isSymbolicLink() || !lst.isFile()) continue;
      if (Number.isFinite(expectedSize) && lst.size !== expectedSize) continue;
      let score = 0;
      const norm = fullPath.replace(/\\/g, '/').toLowerCase();
      if (cleanRel && norm.endsWith('/' + cleanRel)) score += 120;
      else if (cleanRel && norm.includes('/' + cleanRel + '/')) score += 80;
      if (fullPath.startsWith(DESKTOP_DIR + path.sep)) score += 30;
      else if (fullPath.startsWith(path.join(HOME_DIR, 'Documents') + path.sep)) score += 20;
      else if (fullPath.startsWith(path.join(HOME_DIR, 'Downloads') + path.sep)) score += 15;
      scored.push({ fullPath, lst, score });
    } catch (_) {}
  }
  scored.sort((a, b) => b.score - a.score);

  for (const cand of scored.slice(0, 12)) {
    try {
      if (!expectedHash || hashFileSync(cand.fullPath) === expectedHash) {
        return {
          fullPath: cand.fullPath,
          ino: cand.lst.ino,
          mtimeMs: cand.lst.mtimeMs,
          displayPath: formatLocalDisplayPath(cand.fullPath)
        };
      }
    } catch (_) {}
  }
  return null;
}

function locateLocalSourceFileSync(fileName, expectedSize, expectedHash, relHint) {
  if (!fileName) return null;
  const cands = collectCandidatePathsSync(fileName, relHint);
  return pickBestMatchingLocalFile(cands, expectedSize, expectedHash, relHint);
}

async function locateLocalSourceFileAsync(fileName, expectedSize, expectedHash, relHint) {
  if (!fileName) return null;
  const candidates = [];
  const seen = new Set();
  function addCand(p) {
    if (!p) return;
    const r = path.resolve(p);
    if (seen.has(r) || !isSafeLocalUserPath(r)) return;
    seen.add(r);
    candidates.push(r);
  }
  const cleanRel = String(relHint || '').replace(/\\/g, '/').replace(/^\/+/, '');
  const roots = [DESKTOP_DIR, path.join(HOME_DIR, 'Documents'), path.join(HOME_DIR, 'Downloads')];
  for (const root of roots) {
    if (cleanRel) {
      addCand(path.join(root, cleanRel));
      if (!cleanRel.endsWith('/' + fileName) && cleanRel !== fileName) {
        addCand(path.join(root, cleanRel, fileName));
      }
    }
    addCand(path.join(root, fileName));
  }
  const quickHit = pickBestMatchingLocalFile(candidates, expectedSize, expectedHash, relHint);
  if (quickHit) return quickHit;

  try {
    const escaped = String(fileName || '').replace(/\\/g, '\\\\').replace(/"/g, '\\"');
    const { stdout } = await execFileAsync('mdfind', ['-onlyin', HOME_DIR, `kMDItemFSName == "${escaped}"`], {
      encoding: 'utf8',
      timeout: 1800,
      maxBuffer: 2 * 1024 * 1024
    });
    for (const line of String(stdout || '').split('\n')) {
      const trimmed = line.trim();
      if (trimmed) addCand(trimmed);
    }
  } catch (_) {}

  return pickBestMatchingLocalFile(candidates, expectedSize, expectedHash, relHint);
}

function getLinkedDesktopRel(item) {
  if (!item || item.trashed) return '';
  if (item.localPath && isSafeLocalUserPath(item.localPath)) return formatLocalDisplayPath(item.localPath);
  if (item.from === 'desktop' && item.srcPath) return String(item.srcPath).replace(/\\/g, '/').replace(/^\/+/, '');
  if (item.syncedTo) return String(item.syncedTo).replace(/\\/g, '/').replace(/^\/+/, '');
  return '';
}

function resolveLinkedDesktopPath(item) {
  if (!item || item.trashed) return null;
  if (item.localPath && isSafeLocalUserPath(item.localPath)) {
    const fullPath = path.resolve(item.localPath);
    return {
      rel: formatLocalDisplayPath(fullPath),
      displayPath: formatLocalDisplayPath(fullPath),
      fullPath
    };
  }
  const rel = item.from === 'desktop' && item.srcPath
    ? String(item.srcPath).replace(/\\/g, '/').replace(/^\/+/, '')
    : (item.syncedTo ? String(item.syncedTo).replace(/\\/g, '/').replace(/^\/+/, '') : '');
  if (!rel) return null;
  try {
    const fullPath = resolveInside(DESKTOP_DIR, rel);
    return { rel, displayPath: formatLocalDisplayPath(fullPath), fullPath };
  } catch (_) {
    return null;
  }
}

// Vault -> Computer：保存/还原内容后自动回写关联的电脑原文件
function syncContentToDesktop(item, buf, prevHash, prevSize) {
  if (!twoWaySyncEnabled) return { synced: false, displayPath: '' };
  let target = resolveLinkedDesktopPath(item);
  if (!target && prevHash) {
    const found = locateLocalSourceFileSync(item.name, prevSize, prevHash, item.srcPath || '');
    if (found) {
      item.localPath = found.fullPath;
      item.desktopIno = found.ino;
      item.desktopMtime = found.mtimeMs;
      target = resolveLinkedDesktopPath(item);
    }
  }
  if (!target) return { synced: false, displayPath: '' };
  try {
    if (!fs.existsSync(target.fullPath)) return { synced: false, displayPath: '' };
    const lstat = fs.lstatSync(target.fullPath);
    if (lstat.isSymbolicLink() || !lstat.isFile()) return { synced: false, displayPath: '' };
    selfSyncWriteAt.set(item.id, Date.now());
    writeFileAtomicSync(target.fullPath, buf);
    const st = fs.statSync(target.fullPath);
    item.localPath = target.fullPath;
    item.desktopIno = st.ino;
    item.desktopMtime = st.mtimeMs;
    item.syncedAt = Date.now();
    return { synced: true, displayPath: target.displayPath };
  } catch (err) {
    console.error('[Vault TwoWaySync] 回写电脑原文件内容失败:', target.displayPath, err.message);
    return { synced: false, displayPath: '' };
  }
}

// Vault -> Computer：重命名后自动同步重命名关联的电脑原文件（目标已存在时绝不覆盖他人文件）
function syncRenameToDesktop(item, newName) {
  if (!twoWaySyncEnabled) return { synced: false, displayPath: '' };
  let target = resolveLinkedDesktopPath(item);
  if (!target) {
    const found = locateLocalSourceFileSync(item.name, item.size, item.hash, item.srcPath || '');
    if (found) {
      item.localPath = found.fullPath;
      item.desktopIno = found.ino;
      item.desktopMtime = found.mtimeMs;
      target = resolveLinkedDesktopPath(item);
    }
  }
  if (!target) return { synced: false, displayPath: '' };
  try {
    if (!fs.existsSync(target.fullPath)) return { synced: false, displayPath: '' };
    const lstat = fs.lstatSync(target.fullPath);
    if (lstat.isSymbolicLink() || !lstat.isFile()) return { synced: false, displayPath: '' };
    const dir = path.dirname(target.fullPath);
    const nextFullPath = path.resolve(dir, sanitizeFilename(newName));
    if (!isSafeLocalUserPath(nextFullPath)) return { synced: false, displayPath: '' };
    if (nextFullPath === target.fullPath) return { synced: false, displayPath: '' };
    if (fs.existsSync(nextFullPath)) {
      console.warn('[Vault TwoWaySync] 电脑端目标同名文件已存在，跳过覆盖:', nextFullPath);
      return { synced: false, displayPath: '' };
    }
    selfSyncWriteAt.set(item.id, Date.now());
    fs.renameSync(target.fullPath, nextFullPath);
    item.localPath = nextFullPath;
    if (nextFullPath.startsWith(DESKTOP_DIR + path.sep)) {
      const nextRel = path.relative(DESKTOP_DIR, nextFullPath).replace(/\\/g, '/');
      if (item.from === 'desktop') item.srcPath = nextRel;
      if (item.syncedTo) item.syncedTo = nextRel;
    }
    const st = fs.statSync(nextFullPath);
    item.desktopIno = st.ino;
    item.desktopMtime = st.mtimeMs;
    item.syncedAt = Date.now();
    return { synced: true, displayPath: formatLocalDisplayPath(nextFullPath) };
  } catch (err) {
    console.error('[Vault TwoWaySync] 同步重命名电脑端文件失败:', target.displayPath, err.message);
    return { synced: false, displayPath: '' };
  }
}

// Computer -> Vault：定时轮询已关联的电脑端原文件（实时检测内容变更与同目录重命名，推送同步事件通知前端，绝不删除电脑原文件）
function runDesktopToVaultSyncPass() {
  if (!twoWaySyncEnabled) return;
  let changedAny = false;
  const now = Date.now();

  if (selfSyncWriteAt.size > 32) {
    for (const [k, ts] of selfSyncWriteAt.entries()) {
      if (now - ts > 60000) selfSyncWriteAt.delete(k);
    }
  }
  for (const item of libraryItems) {
    if (item.trashed) continue;
    const lastSelf = selfSyncWriteAt.get(item.id) || 0;
    if (now - lastSelf < 2200) continue;

    const target = resolveLinkedDesktopPath(item);
    if (!target) continue;

    try {
      if (fs.existsSync(target.fullPath)) {
        const lstat = fs.lstatSync(target.fullPath);
        if (lstat.isSymbolicLink() || !lstat.isFile()) continue;

        if (!item.desktopIno) item.desktopIno = lstat.ino;
        if (item.desktopMtime === lstat.mtimeMs && lstat.size === item.size) continue;

        const newHash = hashFileSync(target.fullPath);
        item.desktopMtime = lstat.mtimeMs;
        item.desktopIno = lstat.ino;
        if (newHash === item.hash) continue;

        // 电脑端内容发生真实改动：先保留当前 Vault 版本快照，再拉取最新内容
        const vaultPath = getItemFilePath(item);
        ensureInitialSnapshot(item, vaultPath);
        fs.mkdirSync(path.dirname(vaultPath), { recursive: true });
        copyFileSmart(target.fullPath, vaultPath);

        const nextV = (Number(item.versions) || 1) + 1;
        const ext = (item.ext || getExt(item.name)).toLowerCase();
        if ((isEditableExt(ext) && lstat.size <= MAX_EDIT_BYTES) || (isXlsxEditable(ext) && lstat.size <= MAX_XLSX_EDIT_BYTES)) {
          fs.mkdirSync(getVersionsDir(item.id), { recursive: true });
          copyFileSmart(vaultPath, getVersionPath(item.id, nextV));
        }

        item.size = lstat.size;
        item.hash = newHash;
        item.updatedAt = now;
        item.syncedAt = now;
        item.versions = nextV;
        item.history = Array.isArray(item.history) ? item.history : [];
        item.history.push({ v: nextV, size: lstat.size, hash: newHash, at: now, fromDesktopSync: true });
        pruneOldVersions(item);
        removeThumbForId(item.id);
        pushSyncEvent({
          type: 'content',
          id: item.id,
          name: item.name,
          path: target.displayPath,
          versions: nextV
        });
        changedAny = true;
      } else if (item.desktopIno) {
        // 原路径不存在：在同级目录按 APFS inode 识别是否被用户在 Finder / 编辑器中重命名
        const parentDir = path.dirname(target.fullPath);
        if (!fs.existsSync(parentDir)) continue;
        const siblings = fs.readdirSync(parentDir, { withFileTypes: true });
        for (const ent of siblings) {
          if (ent.name.startsWith('.') || ent.isSymbolicLink() || !ent.isFile()) continue;
          const candPath = path.join(parentDir, ent.name);
          let cst;
          try { cst = fs.statSync(candPath); } catch (_) { continue; }
          if (cst.ino === item.desktopIno) {
            const oldName = item.name;
            const nextName = sanitizeFilename(ent.name);
            if (!nextName || nextName === item.name) break;
            const oldVaultPath = getItemFilePath(item);
            const newVaultPath = resolveInside(getItemDir(item.id), nextName);
            if (fs.existsSync(oldVaultPath)) {
              fs.renameSync(oldVaultPath, newVaultPath);
            }
            item.name = nextName;
            item.ext = getExt(nextName);
            item.localPath = candPath;
            if (candPath.startsWith(DESKTOP_DIR + path.sep)) {
              const nextRel = path.relative(DESKTOP_DIR, candPath).replace(/\\/g, '/');
              if (item.from === 'desktop') item.srcPath = nextRel;
              if (item.syncedTo) item.syncedTo = nextRel;
            }
            item.updatedAt = now;
            item.syncedAt = now;
            item.desktopMtime = cst.mtimeMs;
            const mergedTags = new Set(Array.isArray(item.tags) ? item.tags : []);
            for (const t of inferSmartTags(nextName)) mergedTags.add(t);
            item.tags = Array.from(mergedTags);
            removeThumbForId(item.id);
            pushSyncEvent({
              type: 'rename',
              id: item.id,
              oldName,
              name: nextName,
              path: formatLocalDisplayPath(candPath)
            });
            changedAny = true;
            break;
          }
        }
      }
    } catch (_) {}
  }

  if (changedAny) {
    syncRevision++;
    scheduleSaveIndex();
  }
}

function loadIndex() {
  ensureStoreDirs();
  if (!fs.existsSync(INDEX_PATH)) {
    libraryItems = [];
  } else {
    try {
      const raw = fs.readFileSync(INDEX_PATH, 'utf8');
      const parsed = JSON.parse(raw);
      if (Array.isArray(parsed)) {
        libraryItems = parsed;
      } else if (parsed && Array.isArray(parsed.items)) {
        libraryItems = parsed.items;
      } else {
        libraryItems = [];
      }
      // 自动修复历史落盘缺失 kind / appPath 的应用程序条目
      let healedApps = false;
      for (const it of libraryItems) {
        if (!it || typeof it !== 'object') continue;
        const looksApp = it.kind === 'app' || it.from === 'app' || it.ext === 'app' || it.ext === 'lnk';
        if (looksApp) {
          if (it.kind !== 'app') {
            it.kind = 'app';
            healedApps = true;
          }
          if (!it.appPath && it.srcPath) {
            it.appPath = it.srcPath;
            healedApps = true;
          }
        }
      }
      if (healedApps) {
        indexDirty = true;
      }
    } catch (err) {
      console.error('[Vault] 读取 index.json 失败，已回退为空索引:', err.message);
      libraryItems = [];
    }
  }

  if (!fs.existsSync(FOLDERS_PATH)) {
    libraryFolders = [];
  } else {
    try {
      const rawF = fs.readFileSync(FOLDERS_PATH, 'utf8');
      const parsedF = JSON.parse(rawF);
      libraryFolders = Array.isArray(parsedF) ? parsedF : [];
    } catch (err) {
      console.error('[Vault] 读取 folders.json 失败，已回退为空目录树:', err.message);
      libraryFolders = [];
    }
  }
}

function flushIndexSync() {
  if (saveTimer) {
    clearTimeout(saveTimer);
    saveTimer = null;
  }
  if (indexDirty || !fs.existsSync(INDEX_PATH)) {
    try {
      // 持久化前剥离运行期派生字段，确保 editable 不落盘，同时保留应用程序核心字段
      const clean = libraryItems.map((it) => ({
        id: it.id,
        ...(it.kind ? { kind: it.kind } : {}),
        name: it.name,
        ext: it.ext,
        ...(it.appPath ? { appPath: it.appPath } : {}),
        ...(it.appVersion ? { appVersion: it.appVersion } : {}),
        ...(it.bundleId ? { bundleId: it.bundleId } : {}),
        size: it.size,
        hash: it.hash,
        createdAt: it.createdAt,
        updatedAt: it.updatedAt,
        starred: Boolean(it.starred),
        trashed: Boolean(it.trashed),
        trashedAt: it.trashedAt || null,
        from: it.from || 'upload',
        srcPath: it.srcPath || '',
        localPath: it.localPath || '',
        folderId: it.folderId || null,
        desktopIno: it.desktopIno || null,
        desktopMtime: it.desktopMtime || null,
        suiteKey: it.suiteKey || '',
        links: Array.isArray(it.links) ? it.links : [],
        note: it.note || '',
        tags: Array.isArray(it.tags) ? it.tags : [],
        versions: Number(it.versions) || 1,
        history: Array.isArray(it.history) ? it.history : [],
        syncedAt: it.syncedAt || null,
        syncedTo: it.syncedTo || ''
      }));
      writeFileAtomicSync(INDEX_PATH, JSON.stringify(clean, null, 2));
      indexDirty = false;
    } catch (err) {
      console.error('[Vault] 写入 index.json 失败:', err);
    }
  }
  if (foldersDirty) {
    try {
      const cleanF = libraryFolders.map((f) => ({
        id: f.id,
        name: f.name,
        parentId: f.parentId || null,
        color: f.color || '#818cf8',
        createdAt: f.createdAt || Date.now()
      }));
      writeFileAtomicSync(FOLDERS_PATH, JSON.stringify(cleanF, null, 2));
      foldersDirty = false;
    } catch (err) {
      console.error('[Vault] 写入 folders.json 失败:', err);
    }
  }
}

function scheduleSaveIndex() {
  indexDirty = true;
  if (saveTimer) clearTimeout(saveTimer);
  saveTimer = setTimeout(() => {
    saveTimer = null;
    flushIndexSync();
  }, INDEX_DEBOUNCE_MS);
}

function scheduleSaveFolders() {
  foldersDirty = true;
  if (saveTimer) clearTimeout(saveTimer);
  saveTimer = setTimeout(() => {
    saveTimer = null;
    flushIndexSync();
  }, INDEX_DEBOUNCE_MS);
}

function sanitizeFolderName(raw) {
  const cleaned = String(raw || '')
    .replace(/[\r\n\t\0\/\\]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
  if (!cleaned || cleaned === '.' || cleaned === '..') return '';
  return cleaned.slice(0, 80);
}

function findFolderById(id) {
  if (!id) return null;
  return libraryFolders.find((f) => f.id === id) || null;
}

function isDescendantFolder(candidateParentId, folderId) {
  let cur = candidateParentId;
  const seen = new Set();
  while (cur) {
    if (cur === folderId) return true;
    if (seen.has(cur)) return true;
    seen.add(cur);
    const f = findFolderById(cur);
    cur = f ? f.parentId : null;
  }
  return false;
}

function inferFolderColorByName(name) {
  const s = String(name || '').trim();
  if (!s) return '#818cf8';
  if (/应用|软件|程序|(?:^|[^a-z])apps?(?:[^a-z]|$)/i.test(s)) return '#6366f1';
  if (/女声|女性|(?:^|[^a-z])female(?:[^a-z]|$)/i.test(s)) return '#ec4899';
  if (/男声|男性|(?:^|[^a-z])male(?:[^a-z]|$)/i.test(s)) return '#3b82f6';
  if (/视频|影片|录屏|剪辑|video|mp4|mov|mkv|avi|webm/i.test(s)) return '#f43f5e';
  if (/音频|音色|语音|声音|配音|播客|audio|voice|mp3|wav|m4a|flac|aac|ogg/i.test(s)) return '#06b6d4';
  if (/图片|图像|人像|形象|海报|照片|视觉|设计|figma|image|img|photo|jpg|jpeg|png|webp|svg/i.test(s)) return '#8b5cf6';
  if (/文本|文案|文档|笔记|需求|方案|合同|协议|prd|doc|txt|md/i.test(s)) return '#10b981';
  if (/表格|数据|统计|报表|预算|财务|excel|xls|csv|tsv/i.test(s)) return '#22c55e';
  if (/密码|口令|隐私|保密|password|passwd|secret/i.test(s)) return '#f59e0b';
  if (/api[\s_-]*key|apikey|密钥|凭据|token|cert|证书|(?:^|[^a-z])key(?:[^a-z]|$)/i.test(s)) return '#a855f7';
  if (/服务器|主机|集群|节点|运维|server|vps|host|infra|ops/i.test(s)) return '#0ea5e9';
  if (/代码|接口|脚本|前端|后端|工程|api|code|dev|sql|json/i.test(s)) return '#6366f1';
  if (/测试|用例|计划|报告|质检|边界|压测|批测|验收|qa|test/i.test(s)) return '#14b8a6';
  if (/压缩|备份|归档|安装包|zip|rar|7z|dmg|backup/i.test(s)) return '#94a3b8';
  if (/pdf|演示|ppt|幻灯片/i.test(s)) return '#fb923c';
  // 任意自定义名称：稳定哈希映射至高质感暗色点缀色盘
  let hash = 0;
  for (let i = 0; i < s.length; i++) hash = ((hash << 5) - hash + s.charCodeAt(i)) | 0;
  return FOLDER_PALETTE[Math.abs(hash) % FOLDER_PALETTE.length];
}

// 按路径片段逐级查找或创建嵌套虚拟文件夹（仅数据层记录，绝不在磁盘建分类目录）
function ensureFolderPath(relPath, baseParentId) {
  const parts = String(relPath || '')
    .replace(/\\/g, '/')
    .split('/')
    .map((seg) => sanitizeFolderName(seg))
    .filter(Boolean);
  let parentId = baseParentId && findFolderById(baseParentId) ? baseParentId : null;
  let lastFolder = parentId ? findFolderById(parentId) : null;
  let createdAny = false;

  for (const seg of parts) {
    let existing = libraryFolders.find(
      (f) => (f.parentId || null) === parentId && f.name.toLowerCase() === seg.toLowerCase()
    );
    if (!existing) {
      const color = inferFolderColorByName(seg);
      existing = {
        id: 'fld_' + crypto.randomBytes(6).toString('hex'),
        name: seg,
        parentId,
        color,
        createdAt: Date.now()
      };
      libraryFolders.push(existing);
      createdAny = true;
    }
    parentId = existing.id;
    lastFolder = existing;
  }

  if (createdAny) {
    scheduleSaveFolders();
  }
  return lastFolder;
}

function isXlsxEditable(ext) {
  const e = String(ext || '').toLowerCase();
  return e === 'xlsx' || e === 'xlsm';
}
const MAX_XLSX_EDIT_BYTES = 20 * 1024 * 1024;

// 与 Vault Bar 共享应用分类规则与自定义元信息（~/Library/Application Support/VaultBar/apps-meta.json）
const VAULTBAR_APPS_META_FILE = IS_WIN
  ? path.join(process.env.APPDATA || os.homedir(), 'VaultBar', 'apps-meta.json')
  : path.join(os.homedir(), 'Library', 'Application Support', 'VaultBar', 'apps-meta.json');
let cachedVaultBarMeta = {};
let cachedVaultBarMetaAt = 0;

function readVaultBarAppsMeta() {
  const now = Date.now();
  if (now - cachedVaultBarMetaAt < 4000) return cachedVaultBarMeta;
  cachedVaultBarMetaAt = now;
  try {
    if (fs.existsSync(VAULTBAR_APPS_META_FILE)) {
      cachedVaultBarMeta = JSON.parse(fs.readFileSync(VAULTBAR_APPS_META_FILE, 'utf8')) || {};
      return cachedVaultBarMeta;
    }
  } catch (_) {}
  cachedVaultBarMeta = {};
  return cachedVaultBarMeta;
}

function inferAppGroup(name, appPath) {
  const stdPath = appPath ? path.resolve(appPath) : '';
  const sharedMeta = readVaultBarAppsMeta();
  const custom = (stdPath && sharedMeta[stdPath]) || null;
  if (custom && typeof custom.category === 'string' && custom.category.trim()) {
    return custom.category.trim();
  }
  const hay = `${name || ''} ${path.basename(stdPath || '')}`.toLowerCase();
  const lowerPath = stdPath.toLowerCase();

  if (/(xcode|visual studio|vscode|cursor|antigravity|pycharm|intellij|idea|webstorm|goland|datagrip|clion|rider|apifox|postman|terminal|iterm|warp|windterm|docker|github|sourcetree|charles|wireshark|proxyman|navicat|dbeaver|tableplus|android studio|simulator|devtools|wechatwebdevtools|hbuilder|sublime|neovim|alacritty|kitty|orbstack|redis|mongodb|mysql|switchhosts)/.test(hay)) {
    return '开发';
  }
  if (/(figma|sketch|photoshop|illustrator|premiere|after effects|indesign|lightroom|blender|cinema 4d|canva|pixelmator|affinity|keynote|剪映|capcut|final cut|mastergo|即时设计|jsdesign|eagle|xmind|mindnode|procreate|davinci|screenflow)/.test(hay)) {
    return '设计';
  }
  if (/(music|音乐|netease|网易云|spotify|qqmusic|酷狗|酷我|抖音|douyin|tiktok|bilibili|哔哩|爱奇艺|优酷|腾讯视频|vlc|iina|quicktime|podcast|播客|photos|照片|obs|garageband|logic pro|infuse|steam|epic|game)/.test(hay)) {
    return '影音';
  }
  if (/(wechat|微信|dingtalk|钉钉|feishu|飞书|lark|qq|telegram|whatsapp|slack|discord|zoom|腾讯会议|teams|chrome|safari|arc|edge|firefox|brave|opera|浏览器|豆包|doubao|workbuddy|罗根|clash|shadowrocket|surge|v2ray|mihomo|flclash|mail|邮件|messages|信息|facetime|chatgpt|claude|kimi|deepseek)/.test(hay)) {
    return '常用';
  }
  if (/(notion|obsidian|typora|bear|logseq|notes|备忘录|calendar|日历|reminders|提醒|excel|word|powerpoint|wps|office|numbers|pages|onenote|todesk|sunlogin|向日葵|uuremote|teamviewer|anydesk|raycast|alfred|vault|pdf|snipaste|pixpin|shottr|cleanmymac|keka|unarchiver|baidu|网盘|阿里云盘|夸克|迅雷|motrix|downie|1password|bitwarden|bob|沉浸式|翻译|dictionary|词典)/.test(hay)) {
    return '效率';
  }
  if (lowerPath.startsWith('/system/applications')) {
    return '系统';
  }
  return '效率';
}

function enrichItem(item) {
  const isApp = item.kind === 'app';
  const ext = isApp ? (item.ext || (IS_WIN ? 'exe' : 'app')) : (item.ext || getExt(item.name));
  const linked = isApp ? null : resolveLinkedDesktopPath(item);
  const appGroup = isApp ? inferAppGroup(item.name, item.appPath || '') : '';
  return {
    ...item,
    ext,
    isApp,
    appPath: item.appPath || '',
    appVersion: item.appVersion || '',
    bundleId: item.bundleId || '',
    appGroup,
    category: isApp ? '应用程序' : getCategory(ext),
    testStage: isApp ? '' : detectTestStage(item),
    suiteKey: item.suiteKey || '',
    links: Array.isArray(item.links) ? item.links : [],
    localLinked: isApp ? Boolean(item.appPath && fs.existsSync(item.appPath)) : Boolean(linked),
    localDisplayPath: isApp ? (item.appPath || '') : (linked ? linked.displayPath : ''),
    editable: isApp ? false : isEditableExt(ext),
    xlsxEditable: isApp ? false : isXlsxEditable(ext)
  };
}

// ==================== 测试文档链路映射引擎（测试计划 ↔ 测试点 ↔ 测试用例 ↔ 测试报告） ====================
const TEST_STAGE_DEFS = [
  { name: '测试计划', re: /测试计划|复测计划|验收计划|排期计划|测试方案|test[\s_-]*plan/i },
  { name: '测试点', re: /测试点|测试大纲|测试清单|验收清单|检查点|复测清单|待测项|test[\s_-]*point|checklist/i },
  { name: '测试用例', re: /测试用例|复测用例|用例集|用例表|待复测项|test[\s_-]*case/i },
  { name: '测试报告', re: /测试报告|验收报告|复测报告|回归报告|巡检报告|验证报告|评估报告|测试总结|质量报告|压测报告|缺陷报告|test[\s_-]*report/i }
];

function detectTestStage(item) {
  const tags = Array.isArray(item.tags) ? item.tags : [];
  for (const st of TEST_STAGE_DEFS) {
    if (tags.includes(st.name)) return st.name;
  }
  const text = `${item.name || ''} ${item.note || ''} ${tags.join(' ')}`;
  for (const st of TEST_STAGE_DEFS) {
    if (st.re.test(text)) return st.name;
  }
  return '';
}

const TRACE_STOP_WORDS = new Set([
  '测试', '测试计划', '测试点', '测试用例', '测试报告', '验收报告', '复测报告', '测试总结', '质量报告',
  '验收', '功能', '性能', '测试服', '真机', '服务端', '客户端', '文档', '报告', '清单', '模板', '数据',
  'html', 'md', 'txt', 'xlsx', 'csv', 'pdf', 'json', 'zip', 'doc', 'docx', 'test', 'report', 'case', 'plan', 'point'
]);

function extractTraceSignals(item) {
  const raw = `${item.name || ''} ${item.note || ''} ${(item.tags || []).join(' ')}`;
  // 1. 识别工单号（如 LUOGEN-247、PROJ-12）
  const tickets = new Set();
  const ticketMatches = raw.match(/[A-Z]{2,12}-\d{1,6}/g) || [];
  for (const t of ticketMatches) tickets.add(t.toUpperCase());

  // 2. 识别产品/模块/版本特征词（英文+数字词组 & 常见中文业务词块）
  const tokens = new Set();
  const stripped = raw
    .replace(/\.[a-z0-9]{1,6}\b/gi, ' ')
    .replace(/20\d{2}[-_.]?(0[1-9]|1[0-2])[-_.]?(0[1-9]|[12]\d|3[01])?/g, ' ')
    .replace(/(测试报告|验收报告|复测报告|测试计划|测试点|测试用例|测试总结|功能与性能|安装包)/g, ' ');

  // 英文/版本号特征（如 IndexTTS2.5, PC, Mac, test90, test9.0, LUOGEN）
  const enMatches = stripped.match(/[A-Za-z][A-Za-z0-9.+-]{1,24}/g) || [];
  for (const m of enMatches) {
    const low = m.toLowerCase().replace(/test[\s-]*9\.?0/i, 'test90');
    if (low.length >= 2 && !TRACE_STOP_WORDS.has(low)) tokens.add(low);
  }
  // 中文业务特征片段（2~6 字核心主题词 + 阶段词）
  const zhKeywords = [
    '升级管理', '升级一期', '升级二期', '客户端升级', '一期', '二期', '小程序',
    '管理后台', '子任务', '复测', '数字人', '特效包装', '音色', '语音', '登录', '支付', '订单', '权限'
  ];
  for (const kw of zhKeywords) {
    if (raw.includes(kw)) tokens.add(kw);
  }
  const zhChunks = stripped.match(/[\u4e00-\u9fa5]{2,8}/g) || [];
  for (const ch of zhChunks) {
    if (!TRACE_STOP_WORDS.has(ch) && ch.length >= 2) {
      tokens.add(ch);
      if (ch.length >= 4) {
        tokens.add(ch.slice(0, 4));
      }
    }
  }
  return { tickets, tokens };
}

function inferSuiteKeyForItem(item) {
  if (item.suiteKey) return item.suiteKey;
  const name = String(item.name || '').replace(/\.[^.]+$/, '');
  const cleaned = name
    .replace(/^(测试计划|测试点|测试用例|测试报告|测试包|测试数据|测试模板)[_\-\s]+/, '')
    .replace(/[_\-\s]*(功能与性能|Mac真机)?(验收报告|复测报告|测试报告|测试用例|测试计划|测试点)[_\-\s]*/g, ' ')
    .replace(/[_\-\s]*20\d{2}[-_.]?\d{2}[-_.]?\d{2}/g, '')
    .replace(/\s+/g, ' ')
    .trim();
  return cleaned.slice(0, 28) || '';
}

function computeItemRelations(item) {
  const stage = detectTestStage(item);
  const myManual = new Set(Array.isArray(item.links) ? item.links : []);
  const mySuite = (item.suiteKey || '').trim().toLowerCase();
  const mySig = extractTraceSignals(item);
  const myTime = item.createdAt || item.updatedAt || 0;

  const chain = {
    '测试计划': [],
    '测试点': [],
    '测试用例': [],
    '测试报告': [],
    '相关文件': []
  };

  let totalLinked = 0;
  for (const other of libraryItems) {
    if (other.trashed || other.id === item.id) continue;
    const otherStage = detectTestStage(other);
    const otherManual = Array.isArray(other.links) && other.links.includes(item.id);
    const isManual = myManual.has(other.id) || otherManual;
    const otherSuite = (other.suiteKey || '').trim().toLowerCase();
    const isSameSuite = Boolean(mySuite && otherSuite && mySuite === otherSuite);

    let score = 0;
    let relationType = '';
    const reasons = [];

    if (isManual) {
      score += 120;
      relationType = 'manual';
      reasons.push('手动关联');
    }
    if (isSameSuite) {
      score += 100;
      if (!relationType) relationType = 'suite';
      reasons.push(`同批次「${item.suiteKey}」`);
    }

    // 仅对测试文档或已关联/同批次对象做自动特征映射，避免普通图片/音频误关联
    const bothTestOrDoc = Boolean(stage && (otherStage || /测试包|测试数据|测试模板/.test(other.name || '')));
    if (bothTestOrDoc) {
      const oSig = extractTraceSignals(other);
      const sharedTickets = [];
      for (const tk of mySig.tickets) {
        if (oSig.tickets.has(tk)) sharedTickets.push(tk);
      }
      if (sharedTickets.length > 0) {
        score += 85;
        reasons.push(`同单号 ${sharedTickets.slice(0, 2).join('/')}`);
      }

      const sharedTokens = [];
      for (const tok of mySig.tokens) {
        if (oSig.tokens.has(tok)) sharedTokens.push(tok);
      }
      if (sharedTokens.length > 0) {
        score += Math.min(72, sharedTokens.length * 24);
        reasons.push(`关联主题：${sharedTokens.slice(0, 3).join(' / ')}`);
      }

      // 同一批次时间窗加权（24小时内且已有至少1个特征重合）
      const oTime = other.createdAt || other.updatedAt || 0;
      if (sharedTokens.length > 0 && myTime && oTime && Math.abs(myTime - oTime) <= 36 * 3600 * 1000) {
        score += 14;
      }
      if (!relationType && score >= 36) relationType = 'auto';
    }

    if (!isManual && !isSameSuite && score < 36) continue;

    const bucket = otherStage && chain[otherStage] ? otherStage : '相关文件';
    chain[bucket].push({
      id: other.id,
      name: other.name,
      ext: other.ext || getExt(other.name),
      size: other.size || 0,
      updatedAt: other.updatedAt || other.createdAt || 0,
      stage: otherStage || other.category || '相关文件',
      suiteKey: other.suiteKey || '',
      relationType: relationType || 'auto',
      isManual,
      score,
      reason: reasons.join(' · ') || '智能匹配'
    });
    totalLinked++;
  }

  for (const key of Object.keys(chain)) {
    chain[key].sort((a, b) => b.score - a.score || b.updatedAt - a.updatedAt);
  }

  const suiteSet = new Set();
  for (const it of libraryItems) {
    if (!it.trashed && it.suiteKey) suiteSet.add(it.suiteKey);
  }

  return {
    id: item.id,
    name: item.name,
    stage,
    suiteKey: item.suiteKey || '',
    inferredSuiteKey: inferSuiteKeyForItem(item),
    totalLinked,
    chain,
    existingSuites: Array.from(suiteSet).sort((a, b) => a.localeCompare(b, 'zh-CN'))
  };
}

function findItemOrThrow(id) {
  assertSafeId(id);
  const item = libraryItems.find((x) => x.id === id);
  if (!item) {
    throw new HttpError(404, '文件不存在');
  }
  return item;
}

function isDuplicateActive(name, size) {
  return libraryItems.find((it) => !it.trashed && it.name === name && it.size === size);
}

// ==================== HTTP 辅助函数 ====================
function sendJson(res, status, payload) {
  if (res.headersSent) return;
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    'Cache-Control': 'no-store'
  });
  res.end(body);
}

function readJsonBody(req, maxBytes = MAX_JSON_BYTES) {
  return new Promise((resolve, reject) => {
    let total = 0;
    const chunks = [];
    req.on('data', (chunk) => {
      total += chunk.length;
      if (total > maxBytes) {
        req.destroy();
        reject(new HttpError(413, '请求体过大'));
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      if (chunks.length === 0) {
        resolve({});
        return;
      }
      try {
        const str = Buffer.concat(chunks).toString('utf8');
        resolve(str ? JSON.parse(str) : {});
      } catch (err) {
        reject(new HttpError(400, '无效的 JSON 请求体'));
      }
    });
    req.on('error', (err) => reject(err));
  });
}

function execFileAsync(cmd, args, opts = {}) {
  return new Promise((resolve, reject) => {
    execFile(cmd, args, { timeout: 15000, maxBuffer: 32 * 1024 * 1024, ...opts }, (err, stdout, stderr) => {
      if (err) {
        err.stderr = stderr;
        reject(err);
      } else {
        resolve({ stdout, stderr });
      }
    });
  });
}

// ==================== Office 文档零依赖内联解析（xlsx/docx/pptx/doc/rtf） ====================
function decodeXmlEntities(str) {
  return String(str || '')
    .replace(/&#x([0-9a-fA-F]+);/g, (_, hex) => {
      const code = parseInt(hex, 16);
      return Number.isFinite(code) ? String.fromCodePoint(code) : '';
    })
    .replace(/&#(\d+);/g, (_, dec) => {
      const code = parseInt(dec, 10);
      return Number.isFinite(code) ? String.fromCodePoint(code) : '';
    })
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&amp;/g, '&');
}

function getXmlAttr(tag, attrName) {
  const re = new RegExp(`(?:^|\\s)${attrName}\\s*=\\s*"([^"]*)"`, 'i');
  const m = re.exec(tag);
  return m ? decodeXmlEntities(m[1]) : '';
}

function colLettersToIndex(letters) {
  let idx = 0;
  const s = String(letters || '').toUpperCase();
  for (let i = 0; i < s.length; i++) {
    idx = idx * 26 + (s.charCodeAt(i) - 64);
  }
  return Math.max(0, idx - 1);
}

async function unzipList(filePath) {
  const { stdout } = await execFileAsync('unzip', ['-Z1', filePath]);
  return stdout.split(/\r?\n/).map((s) => s.trim()).filter(Boolean);
}

async function unzipReadEntry(filePath, entry) {
  try {
    const { stdout } = await execFileAsync('unzip', ['-p', filePath, entry]);
    return stdout;
  } catch (_) {
    return '';
  }
}

async function parseXlsxFile(filePath) {
  const entries = await unzipList(filePath);
  const entrySet = new Set(entries);

  // 1. 解析共享字符串表 xl/sharedStrings.xml
  const sharedStrings = [];
  if (entrySet.has('xl/sharedStrings.xml')) {
    const ssXml = await unzipReadEntry(filePath, 'xl/sharedStrings.xml');
    const siRe = /<si\b[^>]*>([\s\S]*?)<\/si>/g;
    let siMatch;
    while ((siMatch = siRe.exec(ssXml)) !== null) {
      // 去除日文/中文注音 <rPh> 节点避免重复文字
      const body = siMatch[1].replace(/<rPh\b[^>]*>[\s\S]*?<\/rPh>/g, '');
      let text = '';
      const tRe = /<t\b[^>]*>([\s\S]*?)<\/t>/g;
      let tm;
      while ((tm = tRe.exec(body)) !== null) {
        text += decodeXmlEntities(tm[1]);
      }
      sharedStrings.push(text);
    }
  }

  // 2. 解析工作表名称与对应路径
  const relMap = new Map();
  if (entrySet.has('xl/_rels/workbook.xml.rels')) {
    const relXml = await unzipReadEntry(filePath, 'xl/_rels/workbook.xml.rels');
    const relRe = /<Relationship\b[^>]*>/g;
    let rm;
    while ((rm = relRe.exec(relXml)) !== null) {
      const id = getXmlAttr(rm[0], 'Id');
      let target = getXmlAttr(rm[0], 'Target');
      if (id && target) {
        target = target.replace(/^\/+/, '');
        if (!target.startsWith('xl/')) target = 'xl/' + target.replace(/^\.\//, '');
        relMap.set(id, target);
      }
    }
  }

  const sheetDefs = [];
  if (entrySet.has('xl/workbook.xml')) {
    const wbXml = await unzipReadEntry(filePath, 'xl/workbook.xml');
    const shRe = /<sheet\b[^>]*>/g;
    let sm;
    while ((sm = shRe.exec(wbXml)) !== null) {
      const name = getXmlAttr(sm[0], 'name') || `Sheet${sheetDefs.length + 1}`;
      const rId = getXmlAttr(sm[0], 'r:id') || getXmlAttr(sm[0], 'id');
      const target = relMap.get(rId);
      if (target && entrySet.has(target)) {
        sheetDefs.push({ name, target });
      }
    }
  }

  // 兜底直接匹配 xl/worksheets/sheet*.xml
  if (sheetDefs.length === 0) {
    const fallbackSheets = entries
      .filter((e) => /^xl\/worksheets\/sheet\d+\.xml$/i.test(e))
      .sort((a, b) => a.localeCompare(b, undefined, { numeric: true }));
    fallbackSheets.forEach((target, idx) => {
      sheetDefs.push({ name: `Sheet${idx + 1}`, target });
    });
  }

  const MAX_ROWS = 500;
  const MAX_COLS = 60;
  const sheets = [];

  for (const def of sheetDefs.slice(0, 20)) {
    const xml = await unzipReadEntry(filePath, def.target);
    const rows = [];
    const rowNums = [];
    let totalRows = 0;
    let maxCol = 0;
    let lastRowNum = 0;

    const rowRe = /<row\b([^>]*)>([\s\S]*?)<\/row>/g;
    let rowMatch;
    while ((rowMatch = rowRe.exec(xml)) !== null) {
      totalRows++;
      const rowAttrs = rowMatch[1] || '';
      const rAttr = parseInt(getXmlAttr(rowAttrs, 'r'), 10);
      const curRowNum = Number.isInteger(rAttr) && rAttr > 0 ? rAttr : (lastRowNum + 1);
      lastRowNum = curRowNum;
      if (rows.length >= MAX_ROWS) continue;

      const rowContent = rowMatch[2];
      const cells = [];
      let autoCol = 0;
      const cellRe = /<c\b([^>]*?)(?:\/>|>([\s\S]*?)<\/c>)/g;
      let cellMatch;
      while ((cellMatch = cellRe.exec(rowContent)) !== null) {
        const attrs = cellMatch[1] || '';
        const inner = cellMatch[2] || '';
        const ref = getXmlAttr(attrs, 'r');
        const colMatch = /^([A-Za-z]+)/.exec(ref);
        const colIdx = colMatch ? colLettersToIndex(colMatch[1]) : autoCol;
        autoCol = colIdx + 1;
        if (colIdx >= MAX_COLS) continue;

        const type = getXmlAttr(attrs, 't');
        let value = '';
        if (type === 'inlineStr') {
          const tRe = /<t\b[^>]*>([\s\S]*?)<\/t>/g;
          let tm;
          while ((tm = tRe.exec(inner)) !== null) {
            value += decodeXmlEntities(tm[1]);
          }
        } else {
          const vMatch = /<v\b[^>]*>([\s\S]*?)<\/v>/.exec(inner);
          const rawV = vMatch ? decodeXmlEntities(vMatch[1]) : '';
          if (type === 's') {
            const siIdx = parseInt(rawV, 10);
            value = Number.isInteger(siIdx) && sharedStrings[siIdx] !== undefined ? sharedStrings[siIdx] : rawV;
          } else if (type === 'b') {
            value = rawV === '1' ? 'TRUE' : 'FALSE';
          } else {
            value = rawV;
          }
        }

        cells[colIdx] = value;
        if (value !== '' && colIdx + 1 > maxCol) {
          maxCol = colIdx + 1;
        }
      }

      if (cells.length > 0) {
        rows.push(cells);
        rowNums.push(curRowNum);
      }
    }

    // 去除末尾全空行并补齐列数
    while (rows.length > 0 && rows[rows.length - 1].every((v) => !v)) {
      rows.pop();
      rowNums.pop();
    }
    const colCount = Math.max(1, maxCol);
    const normalized = rows.map((r) => {
      const out = new Array(colCount);
      for (let c = 0; c < colCount; c++) out[c] = r[c] == null ? '' : String(r[c]);
      return out;
    });

    sheets.push({
      name: def.name,
      target: def.target,
      rows: normalized,
      rowNums,
      colCount,
      totalRows,
      truncated: totalRows > MAX_ROWS
    });
  }

  return { kind: 'xlsx', sheets };
}

function escapeXmlText(str) {
  return String(str == null ? '' : str)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;')
    .replace(/[\x00-\x08\x0B\x0C\x0E-\x1F]/g, '');
}

function indexToExcelColServer(idx) {
  let n = idx + 1;
  let out = '';
  while (n > 0) {
    const rem = (n - 1) % 26;
    out = String.fromCharCode(65 + rem) + out;
    n = Math.floor((n - 1) / 26);
  }
  return out;
}

function buildOoxmlCellXml(ref, styleAttr, rawVal) {
  const sPart = styleAttr ? ` s="${styleAttr}"` : '';
  const val = rawVal == null ? '' : String(rawVal);
  if (val === '') {
    return `<c r="${ref}"${sPart}/>`;
  }
  // 仅对安全短数字（不含前导 0、长度 <= 15）按数值存，手机号/设备码/IP 等保持纯文本防科学计数法
  if (/^-?(?:0|[1-9]\d*)(?:\.\d+)?$/.test(val) && val.replace('-', '').replace('.', '').length <= 15) {
    return `<c r="${ref}"${sPart}><v>${val}</v></c>`;
  }
  return `<c r="${ref}"${sPart} t="inlineStr"><is><t xml:space="preserve">${escapeXmlText(val)}</t></is></c>`;
}

function patchRowXmlCells(rowInner, rowNum, colEditsMap) {
  const cellNodes = [];
  const cellRe = /<c\b([^>]*?)(?:\/>|>([\s\S]*?)<\/c>)/g;
  let cm;
  let autoCol = 0;
  const seenCols = new Set();

  while ((cm = cellRe.exec(rowInner)) !== null) {
    const fullMatch = cm[0];
    const attrs = cm[1] || '';
    const ref = getXmlAttr(attrs, 'r');
    const colM = /^([A-Za-z]+)/.exec(ref);
    const colIdx = colM ? colLettersToIndex(colM[1]) : autoCol;
    autoCol = colIdx + 1;
    seenCols.add(colIdx);

    if (colEditsMap.has(colIdx)) {
      const styleAttr = getXmlAttr(attrs, 's');
      const cellRef = `${indexToExcelColServer(colIdx)}${rowNum}`;
      cellNodes.push({ colIdx, xml: buildOoxmlCellXml(cellRef, styleAttr, colEditsMap.get(colIdx)) });
    } else {
      cellNodes.push({ colIdx, xml: fullMatch });
    }
  }

  for (const [colIdx, val] of colEditsMap.entries()) {
    if (!seenCols.has(colIdx)) {
      const cellRef = `${indexToExcelColServer(colIdx)}${rowNum}`;
      cellNodes.push({ colIdx, xml: buildOoxmlCellXml(cellRef, '', val) });
    }
  }

  cellNodes.sort((a, b) => a.colIdx - b.colIdx);
  return cellNodes.map((n) => n.xml).join('');
}

function patchXlsxSheetXml(xml, editsForSheet) {
  const byRow = new Map();
  for (const ed of editsForSheet) {
    const r = Number(ed.rowNum);
    const c = Number(ed.colIdx);
    if (!Number.isInteger(r) || r < 1 || !Number.isInteger(c) || c < 0 || c > 200) continue;
    if (!byRow.has(r)) byRow.set(r, new Map());
    byRow.get(r).set(c, ed.value == null ? '' : String(ed.value));
  }
  if (byRow.size === 0) return xml;

  const handledRows = new Set();
  let lastRowNum = 0;
  let patched = xml.replace(/<row\b([^>]*?)(?:\/>|>([\s\S]*?)<\/row>)/g, (full, attrs, inner) => {
    const rAttr = parseInt(getXmlAttr(attrs || '', 'r'), 10);
    const rowNum = Number.isInteger(rAttr) && rAttr > 0 ? rAttr : (lastRowNum + 1);
    lastRowNum = rowNum;
    if (!byRow.has(rowNum)) return full;
    handledRows.add(rowNum);
    const nextInner = patchRowXmlCells(inner || '', rowNum, byRow.get(rowNum));
    return `<row${attrs}>${nextInner}</row>`;
  });

  // 补充全新追加的行（按行号升序插入 </sheetData> 之前）
  const extraRows = Array.from(byRow.keys()).filter((r) => !handledRows.has(r)).sort((a, b) => a - b);
  if (extraRows.length > 0) {
    const extraXml = extraRows.map((rowNum) => {
      const inner = patchRowXmlCells('', rowNum, byRow.get(rowNum));
      return `<row r="${rowNum}">${inner}</row>`;
    }).join('');
    if (/<\/sheetData>/.test(patched)) {
      patched = patched.replace(/<\/sheetData>/, `${extraXml}</sheetData>`);
    } else if (/<sheetData\s*\/>/.test(patched)) {
      patched = patched.replace(/<sheetData\s*\/>/, `<sheetData>${extraXml}</sheetData>`);
    }
  }
  return patched;
}

function extractDocxParagraphText(pXml) {
  const cleaned = pXml
    .replace(/<w:tab\b[^>]*\/>/g, '  ')
    .replace(/<w:br\b[^>]*\/>/g, '\n');
  let out = '';
  const tRe = /<w:t\b[^>]*>([\s\S]*?)<\/w:t>/g;
  let tm;
  while ((tm = tRe.exec(cleaned)) !== null) {
    out += decodeXmlEntities(tm[1]);
  }
  return out;
}

async function parseDocxFile(filePath) {
  const xml = await unzipReadEntry(filePath, 'word/document.xml');
  if (!xml) throw new HttpError(422, '无法读取 docx 文档正文');

  const bodyMatch = /<w:body\b[^>]*>([\s\S]*?)<\/w:body>/.exec(xml);
  const body = bodyMatch ? bodyMatch[1] : xml;

  const blocks = [];
  const tokenRe = /<w:tbl\b[^>]*>[\s\S]*?<\/w:tbl>|<w:p\b[^>]*>[\s\S]*?<\/w:p>/g;
  let m;
  while ((m = tokenRe.exec(body)) !== null) {
    const chunk = m[0];
    if (chunk.startsWith('<w:tbl')) {
      const rows = [];
      const trRe = /<w:tr\b[^>]*>([\s\S]*?)<\/w:tr>/g;
      let trm;
      while ((trm = trRe.exec(chunk)) !== null) {
        const row = [];
        const tcRe = /<w:tc\b[^>]*>([\s\S]*?)<\/w:tc>/g;
        let tcm;
        while ((tcm = tcRe.exec(trm[1])) !== null) {
          const pTexts = [];
          const pRe = /<w:p\b[^>]*>([\s\S]*?)<\/w:p>/g;
          let pm;
          while ((pm = pRe.exec(tcm[1])) !== null) {
            const pt = extractDocxParagraphText(pm[1]).trim();
            if (pt) pTexts.push(pt);
          }
          row.push(pTexts.join('\n'));
        }
        if (row.length > 0) rows.push(row);
      }
      if (rows.length > 0) blocks.push({ type: 'table', rows });
    } else {
      const text = extractDocxParagraphText(chunk).trim();
      if (!text) continue;
      const styleMatch = /<w:pStyle\b[^>]*w:val="([^"]+)"/i.exec(chunk);
      const styleVal = styleMatch ? styleMatch[1] : '';
      let headingLevel = 0;
      const hm = /^(?:Heading|标题)(\d)/i.exec(styleVal);
      if (hm) headingLevel = Math.min(4, Math.max(1, parseInt(hm[1], 10)));
      else if (/^Title$/i.test(styleVal)) headingLevel = 1;
      blocks.push({ type: headingLevel ? 'heading' : 'paragraph', level: headingLevel, text });
    }
    if (blocks.length >= 1200) break;
  }

  return { kind: 'docx', blocks };
}

async function parsePptxFile(filePath) {
  const entries = await unzipList(filePath);
  const slideEntries = entries
    .filter((e) => /^ppt\/slides\/slide\d+\.xml$/i.test(e))
    .sort((a, b) => a.localeCompare(b, undefined, { numeric: true }));

  const slides = [];
  for (let i = 0; i < slideEntries.length && i < 120; i++) {
    const xml = await unzipReadEntry(filePath, slideEntries[i]);
    const paras = [];
    const pRe = /<a:p\b[^>]*>([\s\S]*?)<\/a:p>/g;
    let pm;
    while ((pm = pRe.exec(xml)) !== null) {
      let line = '';
      const tRe = /<a:t\b[^>]*>([\s\S]*?)<\/a:t>/g;
      let tm;
      while ((tm = tRe.exec(pm[1])) !== null) {
        line += decodeXmlEntities(tm[1]);
      }
      const trimmed = line.trim();
      if (trimmed) paras.push(trimmed);
    }
    slides.push({
      index: i + 1,
      title: paras[0] || `第 ${i + 1} 页`,
      lines: paras.slice(1)
    });
  }
  return { kind: 'pptx', slides };
}

// 生成类似 WPS 表格的纯白网格独立 HTML（用于 CSV/TSV 及 QuickLook 兜底）
function buildWpsSpreadsheetHtml(title, sheets) {
  const esc = (s) => String(s == null ? '' : s)
    .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const colLetter = (idx) => {
    let n = idx + 1;
    let out = '';
    while (n > 0) {
      const rem = (n - 1) % 26;
      out = String.fromCharCode(65 + rem) + out;
      n = Math.floor((n - 1) / 26);
    }
    return out;
  };
  const safeSheets = (sheets && sheets.length) ? sheets : [{ name: 'Sheet1', rows: [['（空表）']], colCount: 1 }];
  const sheetsJson = JSON.stringify(safeSheets).replace(/</g, '\\u003c');
  return `<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8" />
<title>${esc(title)} - WPS 原样式预览</title>
<style>
  * { box-sizing: border-box; margin: 0; padding: 0; }
  html, body { height: 100%; font-family: -apple-system, BlinkMacSystemFont, "PingFang SC", "Helvetica Neue", sans-serif; background: #f3f5f8; color: #1f2329; overflow: hidden; display: flex; flex-direction: column; }
  .wps-fx { height: 34px; background: #ffffff; border-bottom: 1px solid #d8dee6; display: flex; align-items: center; padding: 0 12px; gap: 10px; flex-shrink: 0; font-size: 12.5px; }
  .wps-coord { min-width: 58px; height: 22px; padding: 0 8px; border: 1px solid #d0d7de; border-radius: 4px; background: #f8fafc; color: #334155; font-family: ui-monospace, Menlo, monospace; font-size: 11.5px; display: inline-flex; align-items: center; justify-content: center; font-weight: 600; }
  .wps-fx-badge { color: #107c41; font-style: italic; font-weight: 700; font-family: Georgia, serif; font-size: 13px; padding: 0 4px; }
  .wps-fx-val { flex: 1; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; color: #1f2329; font-size: 12.5px; }
  .wps-grid-wrap { flex: 1; overflow: auto; background: #ffffff; }
  table { border-collapse: separate; border-spacing: 0; width: max-content; min-width: 100%; font-size: 13px; font-variant-numeric: tabular-nums; }
  th, td { border-right: 1px solid #e1e5ec; border-bottom: 1px solid #e1e5ec; padding: 6px 11px; text-align: left; vertical-align: middle; max-width: 380px; white-space: pre-wrap; word-break: break-word; }
  thead th { position: sticky; top: 0; z-index: 4; background: #f4f6f9; color: #475569; font-weight: 600; font-size: 11.5px; text-align: center; border-bottom: 1px solid #cbd5e1; height: 28px; user-select: none; }
  .rn { position: sticky; left: 0; z-index: 3; width: 46px; min-width: 46px; text-align: center; background: #f4f6f9; color: #64748b; font-family: ui-monospace, Menlo, monospace; font-size: 11.5px; border-right: 1px solid #cbd5e1; user-select: none; }
  thead th.rn { z-index: 6; background: #edf0f5; }
  tbody tr:first-child td:not(.rn) { background: #f8fafc; font-weight: 600; color: #0f172a; }
  tbody tr:hover td:not(.rn) { background: #f5f9ff; }
  td.sel { outline: 2px solid #107c41; outline-offset: -2px; background: #edf9f2 !important; }
  .wps-bar { height: 34px; background: #eef1f5; border-top: 1px solid #d5dbe3; display: flex; align-items: center; justify-content: space-between; padding: 0 12px; gap: 12px; flex-shrink: 0; }
  .wps-tabs { display: flex; align-items: center; gap: 4px; overflow-x: auto; height: 100%; }
  .wps-tab { border: none; background: transparent; color: #475569; font-size: 12px; padding: 0 14px; height: 27px; margin-top: 4px; border-radius: 6px 6px 0 0; cursor: pointer; font-weight: 500; }
  .wps-tab.active { background: #ffffff; color: #107c41; font-weight: 600; border: 1px solid #d5dbe3; border-bottom: 2px solid #107c41; }
  .wps-stat { font-size: 11.5px; color: #64748b; font-family: ui-monospace, Menlo, monospace; white-space: nowrap; }
</style>
</head>
<body>
  <div class="wps-fx">
    <span id="coord" class="wps-coord">A1</span>
    <span class="wps-fx-badge">fx</span>
    <span id="fxval" class="wps-fx-val"></span>
  </div>
  <div class="wps-grid-wrap" id="wrap"></div>
  <div class="wps-bar">
    <div class="wps-tabs" id="tabs"></div>
    <div class="wps-stat" id="stat"></div>
  </div>
<script>
  var SHEETS = ${sheetsJson};
  var active = 0;
  function colName(i){var n=i+1,s='';while(n>0){var r=(n-1)%26;s=String.fromCharCode(65+r)+s;n=Math.floor((n-1)/26);}return s;}
  function esc(s){return String(s==null?'':s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');}
  function render(){
    var sh = SHEETS[active] || SHEETS[0];
    var rows = sh.rows || [];
    var cols = sh.colCount || (rows[0] ? rows[0].length : 1);
    document.getElementById('tabs').innerHTML = SHEETS.map(function(s, i){
      return '<button class="wps-tab'+(i===active?' active':'')+'" data-i="'+i+'">'+esc(s.name)+'</button>';
    }).join('');
    var h = '<table><thead><tr><th class="rn"></th>';
    for(var c=0;c<cols;c++) h += '<th>'+colName(c)+'</th>';
    h += '</tr></thead><tbody>';
    for(var r=0;r<rows.length;r++){
      h += '<tr><td class="rn">'+(r+1)+'</td>';
      for(var c2=0;c2<cols;c2++){
        var v = rows[r][c2] == null ? '' : rows[r][c2];
        h += '<td data-r="'+(r+1)+'" data-c="'+colName(c2)+'">'+esc(v)+'</td>';
      }
      h += '</tr>';
    }
    h += '</tbody></table>';
    document.getElementById('wrap').innerHTML = h;
    document.getElementById('stat').textContent = '共 '+rows.length+' 行 × '+cols+' 列';
    var first = document.querySelector('tbody td:not(.rn)');
    if(first){ first.classList.add('sel'); document.getElementById('coord').textContent='A1'; document.getElementById('fxval').textContent=first.textContent; }
  }
  document.getElementById('tabs').addEventListener('click', function(e){
    var b = e.target.closest('.wps-tab');
    if(!b) return;
    active = Number(b.getAttribute('data-i')) || 0;
    render();
  });
  document.getElementById('wrap').addEventListener('click', function(e){
    var td = e.target.closest('td:not(.rn)');
    if(!td) return;
    document.querySelectorAll('td.sel').forEach(function(x){ x.classList.remove('sel'); });
    td.classList.add('sel');
    document.getElementById('coord').textContent = td.getAttribute('data-c') + td.getAttribute('data-r');
    document.getElementById('fxval').textContent = td.textContent;
  });
  render();
</script>
</body>
</html>`;
}

function parseCsvRowsServer(text, delimiter) {
  const rows = [];
  let row = [];
  let cell = '';
  let inQuotes = false;
  const str = String(text || '').replace(/^\uFEFF/, '');
  for (let i = 0; i < str.length; i++) {
    const ch = str[i];
    if (inQuotes) {
      if (ch === '"' && str[i + 1] === '"') { cell += '"'; i++; }
      else if (ch === '"') inQuotes = false;
      else cell += ch;
    } else if (ch === '"') {
      inQuotes = true;
    } else if (ch === delimiter) {
      row.push(cell); cell = '';
    } else if (ch === '\r') {
      if (str[i + 1] === '\n') i++;
      row.push(cell); rows.push(row); row = []; cell = '';
      if (rows.length >= 1000) break;
    } else if (ch === '\n') {
      row.push(cell); rows.push(row); row = []; cell = '';
      if (rows.length >= 1000) break;
    } else {
      cell += ch;
    }
  }
  if (cell.length > 0 || row.length > 0) { row.push(cell); rows.push(row); }
  let maxCols = 1;
  for (const r of rows) if (r.length > maxCols) maxCols = r.length;
  if (maxCols > 80) maxCols = 80;
  const norm = rows.map((r) => Array.from({ length: maxCols }, (_, i) => (r[i] == null ? '' : r[i])));
  return [{ name: 'Sheet1', rows: norm, colCount: maxCols }];
}

// ==================== 原生 QuickLook / WPS 原样式 HTML 预览（Excel/Word/PPT/CSV 完整保留原排版） ====================
const qlPreviewJobs = new Map();
const QL_PREVIEW_ROOT = path.join(THUMBS_DIR, 'qlpreview');

async function ensureQlPreviewDir(item) {
  const srcPath = getItemFilePath(item);
  if (!fs.existsSync(srcPath)) throw new HttpError(404, '文件不存在');
  const ext = (item.ext || getExt(item.name)).toLowerCase();
  const hashPart = (item.hash || '').slice(0, 10) || '0';
  const cacheKey = `v2_${item.id}_${hashPart}`;
  const targetDir = resolveInside(QL_PREVIEW_ROOT, cacheKey);

  if (fs.existsSync(path.join(targetDir, 'Preview.html'))) {
    return targetDir;
  }

  if (qlPreviewJobs.has(cacheKey)) {
    return qlPreviewJobs.get(cacheKey);
  }

  const job = (async () => {
    const tmpDir = resolveInside(QL_PREVIEW_ROOT, `.tmp_${cacheKey}_${process.pid}_${Date.now()}`);
    try {
      fs.mkdirSync(QL_PREVIEW_ROOT, { recursive: true });
      fs.mkdirSync(tmpDir, { recursive: true });

      // CSV / TSV 直接生成高还原 WPS 表格原样式 HTML（QuickLook 不为 CSV 生成 HTML 预览包）
      if (ext === 'csv' || ext === 'tsv') {
        const text = fs.readFileSync(srcPath, 'utf8');
        const sheets = parseCsvRowsServer(text, ext === 'tsv' ? '\t' : ',');
        fs.mkdirSync(targetDir, { recursive: true });
        writeFileAtomicSync(path.join(targetDir, 'Preview.html'), buildWpsSpreadsheetHtml(item.name, sheets));
        return targetDir;
      }

      // Office 文档优先用 macOS QuickLook 保留 100% 原始底色/合并单元格/工作表标签
      if (IS_MAC) {
        try {
          await execFileAsync('/usr/bin/qlmanage', ['-p', '-o', tmpDir, srcPath], { timeout: 25000 });
          const entries = fs.readdirSync(tmpDir);
          const bundle = entries.find((e) => e.endsWith('.qlpreview'));
          if (bundle && fs.existsSync(path.join(tmpDir, bundle, 'Preview.html'))) {
            if (fs.existsSync(targetDir)) fs.rmSync(targetDir, { recursive: true, force: true });
            fs.renameSync(path.join(tmpDir, bundle), targetDir);
            return targetDir;
          }
        } catch (_) {}
      }

      // 若 QuickLook 不可用，对 xlsx/xlsm 自动兜底生成 WPS 表格原样式 HTML
      if (ext === 'xlsx' || ext === 'xlsm') {
        const parsed = await parseXlsxFile(srcPath);
        fs.mkdirSync(targetDir, { recursive: true });
        writeFileAtomicSync(path.join(targetDir, 'Preview.html'), buildWpsSpreadsheetHtml(item.name, parsed.sheets));
        return targetDir;
      }

      throw new HttpError(422, '系统 QuickLook 未生成 HTML 预览');
    } finally {
      qlPreviewJobs.delete(cacheKey);
      try { fs.rmSync(tmpDir, { recursive: true, force: true }); } catch (_) {}
    }
  })();

  qlPreviewJobs.set(cacheKey, job);
  return job;
}

async function handleQlPreview(req, res, pathname) {
  // 匹配 /api/ql-preview/<id>/<asset...>
  const rest = pathname.slice('/api/ql-preview/'.length);
  const slashIdx = rest.indexOf('/');
  const id = slashIdx === -1 ? rest : rest.slice(0, slashIdx);
  const rawAsset = slashIdx === -1 ? 'Preview.html' : (rest.slice(slashIdx + 1) || 'Preview.html');
  let asset;
  try {
    asset = decodeURIComponent(rawAsset);
  } catch (_) {
    asset = rawAsset;
  }

  const item = findItemOrThrow(id);
  const previewDir = await ensureQlPreviewDir(item);
  const filePath = resolveInside(previewDir, asset);

  if (!fs.existsSync(filePath) || !fs.statSync(filePath).isFile()) {
    throw new HttpError(404, '预览资源不存在');
  }

  const stat = fs.statSync(filePath);
  res.writeHead(200, {
    'Content-Type': getMime(filePath),
    'Content-Length': stat.size,
    'Cache-Control': 'no-cache'
  });
  fs.createReadStream(filePath).pipe(res);
}

async function handleOfficePreview(req, res, urlObj) {
  const id = urlObj.searchParams.get('id') || '';
  const item = findItemOrThrow(id);
  const filePath = getItemFilePath(item);
  if (!fs.existsSync(filePath)) {
    throw new HttpError(404, '文件不存在');
  }
  const ext = (item.ext || getExt(item.name)).toLowerCase();

  if (ext === 'xlsx' || ext === 'xlsm') {
    const data = await parseXlsxFile(filePath);
    sendJson(res, 200, { ok: true, id: item.id, name: item.name, ...data });
    return;
  }

  if (ext === 'docx') {
    const data = await parseDocxFile(filePath);
    sendJson(res, 200, { ok: true, id: item.id, name: item.name, ...data });
    return;
  }

  if (ext === 'pptx') {
    const data = await parsePptxFile(filePath);
    sendJson(res, 200, { ok: true, id: item.id, name: item.name, ...data });
    return;
  }

  if (ext === 'doc' || ext === 'rtf' || ext === 'odt') {
    const { stdout } = await execFileAsync('textutil', ['-convert', 'txt', '-stdout', filePath]);
    const blocks = stdout
      .split(/\r?\n/)
      .map((s) => s.trim())
      .filter(Boolean)
      .slice(0, 1200)
      .map((text) => ({ type: 'paragraph', text }));
    sendJson(res, 200, { ok: true, id: item.id, name: item.name, kind: 'docx', blocks });
    return;
  }

  throw new HttpError(415, `暂不支持直接解析 .${ext} 格式`);
}

// ==================== 版本快照辅助 ====================
function ensureInitialSnapshot(item, filePath) {
  const vDir = getVersionsDir(item.id);
  fs.mkdirSync(vDir, { recursive: true });
  if (!Array.isArray(item.history) || item.history.length === 0) {
    item.versions = 1;
    item.history = [{ v: 1, size: item.size, hash: item.hash, at: item.createdAt || Date.now() }];
  }
  const latest = item.history[item.history.length - 1];
  const latestPath = getVersionPath(item.id, latest.v);
  if (!fs.existsSync(latestPath) && fs.existsSync(filePath)) {
    copyFileSmart(filePath, latestPath);
  }
}

function pruneOldVersions(item) {
  if (!Array.isArray(item.history)) return;
  while (item.history.length > MAX_VERSIONS) {
    const removed = item.history.shift();
    if (removed && removed.v) {
      try {
        const vp = getVersionPath(item.id, removed.v);
        if (fs.existsSync(vp)) fs.unlinkSync(vp);
      } catch (_) {}
    }
  }
}

function removeThumbForId(id) {
  try {
    assertSafeId(id);
    const entries = fs.existsSync(THUMBS_DIR) ? fs.readdirSync(THUMBS_DIR) : [];
    for (const f of entries) {
      if (f === `${id}.jpg` || f.startsWith(`${id}_`) || f.includes(`_${id}_`)) {
        const tp = resolveInside(THUMBS_DIR, f);
        fs.rmSync(tp, { recursive: true, force: true });
      }
    }
    const qlRoot = resolveInside(THUMBS_DIR, 'qlpreview');
    if (fs.existsSync(qlRoot)) {
      for (const f of fs.readdirSync(qlRoot)) {
        if (f.startsWith(`${id}_`)) {
          fs.rmSync(resolveInside(qlRoot, f), { recursive: true, force: true });
        }
      }
    }
  } catch (_) {}
}

// ==================== 全类型真实缩略图生成（图片 sips + 视频/PDF/Office/HTML/文档/代码 qlmanage + 音频真实波形 SVG） ====================
const thumbJobs = new Map();
const MAX_THUMB_CONCURRENCY = 4;
let activeThumbWorkers = 0;
const thumbQueue = [];

function runThumbTask(fn) {
  return new Promise((resolve) => {
    const start = () => {
      activeThumbWorkers++;
      Promise.resolve()
        .then(fn)
        .then(resolve, () => resolve(null))
        .finally(() => {
          activeThumbWorkers--;
          if (thumbQueue.length > 0) {
            const next = thumbQueue.shift();
            next();
          }
        });
    };
    if (activeThumbWorkers < MAX_THUMB_CONCURRENCY) {
      start();
    } else {
      thumbQueue.push(start);
    }
  });
}

function escapeSvgText(str) {
  return String(str || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

// 从真实音频文件采样能量轮廓，生成每个音频独一无二的暗黑声波缩略图
function generateAudioWaveformSvg(item, srcPath, destPath) {
  try {
    const stat = fs.statSync(srcPath);
    const totalSize = stat.size;
    const barCount = 44;
    const bars = new Array(barCount).fill(0.18);

    if (totalSize > 128) {
      const fd = fs.openSync(srcPath, 'r');
      try {
        const startOffset = Math.min(256, Math.floor(totalSize * 0.05));
        const span = Math.max(1, totalSize - startOffset);
        const sampleBuf = Buffer.allocUnsafe(512);
        let maxEnergy = 0.001;
        const energies = [];

        for (let i = 0; i < barCount; i++) {
          const pos = startOffset + Math.floor((i / barCount) * span);
          const n = fs.readSync(fd, sampleBuf, 0, Math.min(512, totalSize - pos), pos);
          if (n <= 1) {
            energies.push(0.15);
            continue;
          }
          // 计算帧内能量方差（对 WAV PCM 与压缩音频均有效，能区分静音段与人声/强音段）
          let sum = 0;
          let sumSq = 0;
          for (let j = 0; j < n; j++) {
            const v = sampleBuf[j] - 128;
            sum += Math.abs(v);
            sumSq += v * v;
          }
          const rms = Math.sqrt(sumSq / n);
          const mad = sum / n;
          const energy = rms * 0.65 + mad * 0.35;
          energies.push(energy);
          if (energy > maxEnergy) maxEnergy = energy;
        }

        const minE = Math.min(...energies);
        const range = Math.max(1, maxEnergy - minE);
        for (let i = 0; i < barCount; i++) {
          const norm = (energies[i] - minE) / range;
          // 柔和包络避免边缘断崖
          const env = 0.45 + 0.55 * Math.sin(((i + 1) / (barCount + 1)) * Math.PI);
          bars[i] = Math.max(0.12, Math.min(1, (0.2 + 0.8 * Math.pow(norm, 0.72)) * env));
        }
      } finally {
        fs.closeSync(fd);
      }
    }

    const w = 360;
    const h = 480;
    const midY = 240;
    const barCountUse = 34;
    const gap = 8.4;
    const startX = (w - (barCountUse - 1) * gap) / 2;
    let rects = '';
    for (let i = 0; i < barCountUse; i++) {
      const srcIdx = Math.min(barCount - 1, Math.floor((i / barCountUse) * barCount));
      const val = bars[srcIdx];
      const bh = Math.round(20 + val * 188);
      const x = (startX + i * gap - 2.3).toFixed(1);
      const y = (midY - bh / 2).toFixed(1);
      const op = (0.48 + val * 0.52).toFixed(2);
      rects += `<rect x="${x}" y="${y}" width="4.6" height="${bh}" rx="2.3" fill="url(#wg)" opacity="${op}"/>`;
    }

    const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${w} ${h}">
  <defs>
    <radialGradient id="bg" cx="50%" cy="48%" r="64%">
      <stop offset="0%" stop-color="#143542"/>
      <stop offset="56%" stop-color="#101820"/>
      <stop offset="100%" stop-color="#0b0d11"/>
    </radialGradient>
    <linearGradient id="wg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#7dd3fc"/>
      <stop offset="50%" stop-color="#22d3ee"/>
      <stop offset="100%" stop-color="#0284c7"/>
    </linearGradient>
  </defs>
  <rect width="${w}" height="${h}" fill="url(#bg)"/>
  <line x1="36" y1="${midY}" x2="${w - 36}" y2="${midY}" stroke="rgba(103,232,249,0.16)" stroke-width="1"/>
  ${rects}
</svg>`;
    writeFileAtomicSync(destPath, svg);
    return { path: destPath, mime: 'image/svg+xml' };
  } catch (_) {
    return null;
  }
}

// 像素级字符宽估算（PingFang SC / SF Pro / SF Mono 实测比例），保证自动换行绝不越界裁切
function charVisualPx(ch, fontSize, isMono) {
  const code = ch.codePointAt(0);
  if (code > 0x2e7f) return fontSize * (isMono ? 1.08 : 1.05);
  if (isMono) return fontSize * 0.64;
  if (/[WMmw@%&]/.test(ch)) return fontSize * 0.84;
  if (/[ilI1.,:;'!|/()[\]\s-]/.test(ch)) return fontSize * 0.38;
  if (/[A-Z]/.test(ch)) return fontSize * 0.68;
  return fontSize * 0.58;
}

function truncateByPx(str, maxPx, fontSize, isMono) {
  let px = 0;
  let out = '';
  const ellPx = fontSize * 0.9;
  for (const ch of String(str || '')) {
    const w = charVisualPx(ch, fontSize, isMono);
    if (px + w > maxPx - ellPx) {
      return out.replace(/\s+$/, '') + '…';
    }
    px += w;
    out += ch;
  }
  return out;
}

function wrapLinesByPx(str, maxPx, fontSize, isMono, maxLines) {
  const s = String(str || '');
  if (!s) return [''];
  const lines = [];
  let cur = '';
  let px = 0;
  for (const ch of s) {
    const w = charVisualPx(ch, fontSize, isMono);
    if (cur && px + w > maxPx) {
      lines.push(cur);
      if (lines.length >= maxLines) {
        const last = lines[lines.length - 1];
        lines[lines.length - 1] = truncateByPx(last + ch, maxPx, fontSize, isMono);
        return lines;
      }
      cur = ch === ' ' ? '' : ch;
      px = ch === ' ' ? 0 : w;
    } else {
      cur += ch;
      px += w;
    }
  }
  if (cur) lines.push(cur);
  return lines;
}

// 为 Markdown / TXT / 代码生成严格 3:4（360×480）自动换行暗黑实景缩略图，完整呈现内容零水平截断
function generateTextPreviewSvg(item, srcPath, destPath) {
  try {
    const fd = fs.openSync(srcPath, 'r');
    let raw = '';
    try {
      const buf = Buffer.allocUnsafe(16384);
      const n = fs.readSync(fd, buf, 0, buf.length, 0);
      raw = buf.subarray(0, n).toString('utf8');
    } finally {
      fs.closeSync(fd);
    }

    const ext = (item.ext || 'TXT').toLowerCase();
    const isMd = ext === 'md' || ext === 'markdown';
    const rawLines = raw.replace(/^\uFEFF/, '').replace(/\r\n/g, '\n').split('\n');

    const blocks = [];
    let prevBlank = false;
    for (const rawLine of rawLines) {
      const trimmed = rawLine.trim();
      if (!trimmed) {
        if (!prevBlank && blocks.length > 0) {
          blocks.push({ kind: 'blank', text: '' });
          prevBlank = true;
        }
        continue;
      }
      prevBlank = false;
      if (isMd && /^#{1,3}\s+/.test(trimmed)) {
        const lv = trimmed.match(/^(#+)/)[1].length;
        const clean = trimmed.replace(/^#+\s+/, '').replace(/\*\*/g, '').replace(/`/g, '');
        blocks.push({ kind: lv === 1 ? 'h1' : 'h2', text: clean });
      } else if (isMd && /^[-*+]\s+/.test(trimmed)) {
        const clean = trimmed.replace(/^[-*+]\s+/, '').replace(/\*\*/g, '').replace(/`/g, '');
        blocks.push({ kind: 'bullet', text: clean });
      } else if (isMd && /^\|/.test(trimmed) && !/^\|[\s:-]+\|/.test(trimmed)) {
        const clean = trimmed.replace(/^\||\|$/g, '').split('|').map((s) => s.trim()).join(' · ');
        blocks.push({ kind: 'table', text: clean });
      } else if (!isMd && /^(import|export|const|let|var|function|class|def|from|SELECT|CREATE|async|return)\b/.test(trimmed)) {
        blocks.push({ kind: 'code-kw', text: rawLine.replace(/\t/g, '  ') });
      } else {
        const clean = isMd ? trimmed.replace(/\*\*/g, '').replace(/`/g, '') : rawLine.replace(/\t/g, '  ');
        blocks.push({ kind: 'body', text: clean });
      }
      if (blocks.length >= 28) break;
    }

    const W = 360;
    const H = 480;
    const padX = 20;
    const contentW = W - padX * 2; // 320px 安全内容宽
    const maxY = H - 24;
    let y = 62;
    let bodySvg = '';

    for (const row of blocks) {
      if (y > maxY) break;
      if (row.kind === 'blank') {
        y += 6;
        continue;
      }
      if (row.kind === 'h1') {
        const wrapped = wrapLinesByPx(row.text, contentW, 13.5, false, 3);
        for (const wl of wrapped) {
          if (y > maxY) break;
          bodySvg += `<text x="${padX}" y="${y}" fill="#f8fafc" font-size="13.5" font-weight="700" font-family="SF Pro Display,PingFang SC,-apple-system,sans-serif">${escapeSvgText(wl)}</text>`;
          y += 19;
        }
        if (y <= maxY) {
          bodySvg += `<line x1="${padX}" y1="${y - 9}" x2="${W - padX}" y2="${y - 9}" stroke="rgba(148,163,184,0.2)" stroke-width="1"/>`;
          y += 4;
        }
      } else if (row.kind === 'h2') {
        const wrapped = wrapLinesByPx(row.text, contentW, 11.8, false, 2);
        for (const wl of wrapped) {
          if (y > maxY) break;
          bodySvg += `<text x="${padX}" y="${y}" fill="#93c5fd" font-size="11.8" font-weight="600" font-family="SF Pro Display,PingFang SC,-apple-system,sans-serif">${escapeSvgText(wl)}</text>`;
          y += 17;
        }
        y += 2;
      } else if (row.kind === 'bullet') {
        const wrapped = wrapLinesByPx(row.text, contentW - 13, 10.6, false, 3);
        wrapped.forEach((wl, idx) => {
          if (y > maxY) return;
          if (idx === 0) {
            bodySvg += `<circle cx="${padX + 4}" cy="${y - 3.5}" r="2" fill="#60a5fa"/>`;
          }
          bodySvg += `<text x="${padX + 13}" y="${y}" fill="#dbe2ee" font-size="10.6" font-family="SF Pro Text,PingFang SC,-apple-system,sans-serif">${escapeSvgText(wl)}</text>`;
          y += 16;
        });
        y += 2;
      } else if (row.kind === 'table') {
        const wrapped = wrapLinesByPx(row.text, contentW - 12, 10, true, 2);
        const boxH = wrapped.length * 14.5 + 4;
        if (y + boxH - 12 <= maxY + 8) {
          bodySvg += `<rect x="${padX - 2}" y="${y - 11}" width="${contentW + 4}" height="${boxH}" rx="4" fill="rgba(255,255,255,0.045)"/>`;
          for (const wl of wrapped) {
            if (y > maxY) break;
            bodySvg += `<text x="${padX + 5}" y="${y}" fill="#cbd5e1" font-size="10" font-family="SF Mono,PingFang SC,monospace">${escapeSvgText(wl)}</text>`;
            y += 14.5;
          }
          y += 5;
        }
      } else if (row.kind === 'code-kw') {
        const wrapped = wrapLinesByPx(row.text, contentW, 10.2, true, 3);
        for (const wl of wrapped) {
          if (y > maxY) break;
          bodySvg += `<text x="${padX}" y="${y}" fill="#7dd3fc" font-size="10.2" font-family="SF Mono,Menlo,monospace">${escapeSvgText(wl)}</text>`;
          y += 15.5;
        }
      } else {
        const isMono = !isMd;
        const fs = isMd ? 10.6 : 10.2;
        const font = isMd
          ? 'SF Pro Text,PingFang SC,-apple-system,sans-serif'
          : 'SF Mono,Menlo,PingFang SC,monospace';
        const wrapped = wrapLinesByPx(row.text, contentW, fs, isMono, 4);
        for (const wl of wrapped) {
          if (y > maxY) break;
          bodySvg += `<text x="${padX}" y="${y}" fill="#cbd5e1" font-size="${fs}" font-family="${font}">${escapeSvgText(wl)}</text>`;
          y += 15.5;
        }
        y += 2;
      }
    }

    const accent = isMd ? '#8b5cf6' : '#3b82f6';
    // 顶部标题严格限制在 x=68..252 之间（184px），彻底避让右上角格式角标
    const headerTitle = truncateByPx(item.name, 184, 10.5, false);
    const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" preserveAspectRatio="xMidYMin meet">
  <defs>
    <linearGradient id="tbg" x1="0" y1="0" x2="0.35" y2="1">
      <stop offset="0%" stop-color="#1b1e28"/>
      <stop offset="100%" stop-color="#111319"/>
    </linearGradient>
    <linearGradient id="fade" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#111319" stop-opacity="0"/>
      <stop offset="100%" stop-color="#111319" stop-opacity="0.96"/>
    </linearGradient>
    <clipPath id="safe-text-clip">
      <rect x="0" y="38" width="${W - 12}" height="${H - 38}"/>
    </clipPath>
  </defs>
  <rect width="${W}" height="${H}" fill="url(#tbg)"/>
  <rect x="0" y="0" width="${W}" height="38" fill="rgba(255,255,255,0.035)"/>
  <line x1="0" y1="38" x2="${W}" y2="38" stroke="rgba(255,255,255,0.07)" stroke-width="1"/>
  <circle cx="19" cy="19" r="3.8" fill="#ef4444" opacity="0.72"/>
  <circle cx="32" cy="19" r="3.8" fill="#f59e0b" opacity="0.72"/>
  <circle cx="45" cy="19" r="3.8" fill="#22c55e" opacity="0.72"/>
  <rect x="59" y="13" width="3.5" height="12" rx="1.75" fill="${accent}"/>
  <text x="69" y="22.5" fill="#94a3b8" font-size="10.5" font-family="SF Pro Text,PingFang SC,sans-serif">${escapeSvgText(headerTitle)}</text>
  <g clip-path="url(#safe-text-clip)">${bodySvg}</g>
  <rect x="0" y="${H - 46}" width="${W}" height="46" fill="url(#fade)"/>
</svg>`;
    writeFileAtomicSync(destPath, svg);
    return { path: destPath, mime: 'image/svg+xml' };
  } catch (_) {
    return null;
  }
}

// 大体积 HTML（含数十张 base64 图片或嵌入视频，>1.5MB 时 macOS qlmanage 易超限/超时）：
// 自动抽取完整 <head>/<style> + 首屏 DOM + 前 4 张内联图，剥离首屏以下超长 base64 媒体，让 QuickLook 秒级渲染真实页面首屏
function prepareHtmlForQuickLook(srcPath, tmpDir) {
  try {
    const stat = fs.statSync(srcPath);
    if (stat.size <= 1.5 * 1024 * 1024) return srcPath;

    // 仅流式读取前 2MB（避免 13MB+ 大体积报告整文件载入内存引发堆飙升）
    const maxRead = Math.min(stat.size, 2 * 1024 * 1024);
    const buf = Buffer.allocUnsafe(maxRead);
    const fd = fs.openSync(srcPath, 'r');
    let bytesRead = 0;
    try {
      bytesRead = fs.readSync(fd, buf, 0, maxRead, 0);
    } finally {
      fs.closeSync(fd);
    }
    const raw = buf.toString('utf8', 0, bytesRead);
    // 1. 先剥离所有嵌入 base64 视频/音频，避免 WebKit 解码大视频卡死
    let cleaned = raw.replace(/data:(?:video|audio)\/[a-z0-9.+-]+;base64,[A-Za-z0-9+/=\s]+/gi, '');

    // 2. 仅保留前 4 张且累计 <= 650KB 的 base64 图片，其余替换为轻质占位图，保证首屏真实图可见且总大小可控
    const tinySvg = 'data:image/svg+xml,%3Csvg xmlns=%22http://www.w3.org/2000/svg%22 viewBox=%220 0 16 9%22%3E%3Crect width=%2216%22 height=%229%22 fill=%22%23e2e8f0%22/%3E%3C/svg%3E';
    let keptImgs = 0;
    let keptBytes = 0;
    cleaned = cleaned.replace(/data:image\/[a-z0-9.+-]+;base64,[A-Za-z0-9+/=\s]+/gi, (match) => {
      if (keptImgs < 4 && keptBytes + match.length <= 680 * 1024) {
        keptImgs++;
        keptBytes += match.length;
        return match;
      }
      return tinySvg;
    });

    // 3. 限制总长度在 900KB 内并优雅闭合，确保 qlmanage 毫秒级出图
    if (cleaned.length > 900 * 1024) {
      const cutAt = cleaned.lastIndexOf('>', 900 * 1024);
      cleaned = cleaned.slice(0, cutAt > 0 ? cutAt + 1 : 900 * 1024) + '\n</body></html>';
    }

    const trimPath = path.join(tmpDir, 'preview_fold.html');
    fs.writeFileSync(trimPath, cleaned, 'utf8');
    return trimPath;
  } catch (_) {
    return srcPath;
  }
}

// HTML 兜底可视化首屏报告卡 SVG（即使 qlmanage 超时/不可用也能呈现真实标题、KPI 指标卡、内嵌图预览与章节排版，永不回退空白图标）
function generateHtmlReportSvg(item, srcPath, destPath) {
  try {
    const fd = fs.openSync(srcPath, 'r');
    const chunk = Buffer.alloc(650 * 1024);
    const bytesRead = fs.readSync(fd, chunk, 0, chunk.length, 0);
    fs.closeSync(fd);
    const headText = chunk.slice(0, bytesRead).toString('utf8');

    const stripTags = (s) =>
      String(s || '')
        .replace(/<script[\s\S]*?<\/script>/gi, ' ')
        .replace(/<style[\s\S]*?<\/style>/gi, ' ')
        .replace(/<[^>]+>/g, ' ')
        .replace(/&nbsp;/g, ' ')
        .replace(/&amp;/g, '&')
        .replace(/&lt;/g, '<')
        .replace(/&gt;/g, '>')
        .replace(/&quot;/g, '"')
        .replace(/\s+/g, ' ')
        .trim();

    const titleMatch = headText.match(/<h1[^>]*>([\s\S]*?)<\/h1>/i) || headText.match(/<title[^>]*>([\s\S]*?)<\/title>/i);
    const pageTitle = stripTags(titleMatch ? titleMatch[1] : item.name.replace(/\.html?$/i, ''));

    // 提取 KPI 卡片（如测试报告中的 .kpi / .stat / .metric 指标）
    const kpis = [];
    const kpiRe = /class="[^"]*(?:kpi|stat-card|metric|summary-card)[^"]*"[^>]*>([\s\S]{1,500}?)<\/div>\s*(?=<div|<\/div>)/gi;
    let km;
    while ((km = kpiRe.exec(headText)) && kpis.length < 4) {
      const inner = km[1];
      const lblM = inner.match(/class="[^"]*(?:lbl|label|title)[^"]*"[^>]*>([\s\S]*?)<\/div>/i);
      const valM = inner.match(/class="[^"]*(?:val|value|num)[^"]*"[^>]*>([\s\S]*?)<\/div>/i);
      if (lblM && valM) {
        kpis.push({ lbl: stripTags(lblM[1]), val: stripTags(valM[1]) });
      } else {
        const txt = stripTags(inner);
        if (txt && txt.length >= 2) kpis.push({ lbl: '', val: txt.slice(0, 26) });
      }
    }

    // 尝试提取报告内嵌的真实图片（最多 2 张且单张 <= 140KB），用于真实画面预览
    const embeddedImgs = [];
    const imgRe = /src="(data:image\/(?:jpeg|jpg|png|webp);base64,[A-Za-z0-9+/=\s]{200,190000})"/gi;
    let im;
    while ((im = imgRe.exec(headText)) && embeddedImgs.length < 2) {
      embeddedImgs.push(im[1].replace(/\s+/g, ''));
    }

    // 提取章节标题与正文摘要行
    const sections = [];
    const secRe = /<(h2|h3|th|p|li)[^>]*>([\s\S]{1,260}?)<\/\1>/gi;
    let sm;
    while ((sm = secRe.exec(headText)) && sections.length < 16) {
      const tag = sm[1].toLowerCase();
      const txt = stripTags(sm[2]);
      if (!txt || txt.length < 3 || txt === pageTitle) continue;
      if (sections.some((x) => x.text === txt)) continue;
      sections.push({ isHeading: tag === 'h2' || tag === 'h3', text: txt });
    }

    const W = 420;
    const H = 560;
    const titleLines = wrapLinesByPx(pageTitle || item.name, W - 48, 14.5, false, 2);

    let y = 66;
    let titleSvg = '';
    for (const tl of titleLines) {
      titleSvg += `<text x="24" y="${y}" fill="#f8fafc" font-size="14.5" font-weight="700" font-family="SF Pro Display,PingFang SC,-apple-system,sans-serif">${escapeSvgText(tl)}</text>`;
      y += 20;
    }

    let kpiSvg = '';
    const kpiY = Math.max(102, y + 6);
    if (kpis.length > 0) {
      const cols = Math.min(2, kpis.length);
      const cardW = (W - 48 - (cols - 1) * 10) / cols;
      kpis.slice(0, 4).forEach((kp, idx) => {
        const col = idx % cols;
        const row = Math.floor(idx / cols);
        const cx = 24 + col * (cardW + 10);
        const cy = kpiY + row * 46;
        kpiSvg += `<rect x="${cx}" y="${cy}" width="${cardW}" height="38" rx="8" fill="rgba(255,255,255,0.08)" stroke="rgba(255,255,255,0.14)"/>`;
        if (kp.lbl) {
          kpiSvg += `<text x="${cx + 10}" y="${cy + 14.5}" fill="#94a3b8" font-size="9" font-family="SF Pro Text,PingFang SC,sans-serif">${escapeSvgText(truncateByPx(kp.lbl, cardW - 20, 9, false))}</text>`;
          kpiSvg += `<text x="${cx + 10}" y="${cy + 30}" fill="#f8fafc" font-size="12" font-weight="700" font-family="SF Pro Display,PingFang SC,sans-serif">${escapeSvgText(truncateByPx(kp.val, cardW - 20, 12, false))}</text>`;
        } else {
          kpiSvg += `<text x="${cx + 10}" y="${cy + 23}" fill="#e2e8f0" font-size="10.5" font-weight="600" font-family="SF Pro Text,PingFang SC,sans-serif">${escapeSvgText(truncateByPx(kp.val, cardW - 20, 10.5, false))}</text>`;
        }
      });
    }

    const headerH = kpis.length > 2 ? (kpiY + 100) : (kpis.length > 0 ? (kpiY + 54) : (y + 18));
    let bodyY = headerH + 20;
    let bodySvg = '';

    // 如果有提取到的报告内嵌真实截图，在正文顶部渲染真实双列视觉卡片！
    if (embeddedImgs.length > 0) {
      const cols = embeddedImgs.length;
      const imgGap = 10;
      const imgW = (W - 48 - (cols - 1) * imgGap) / cols;
      const imgH = cols === 1 ? 150 : 122;
      embeddedImgs.forEach((dataUri, idx) => {
        const ix = 24 + idx * (imgW + imgGap);
        const clipId = `himg_${idx}`;
        bodySvg +=
          `<defs><clipPath id="${clipId}"><rect x="${ix}" y="${bodyY}" width="${imgW}" height="${imgH}" rx="8"/></clipPath></defs>` +
          `<rect x="${ix}" y="${bodyY}" width="${imgW}" height="${imgH}" rx="8" fill="#e2e8f0" stroke="#cbd5e1"/>` +
          `<image href="${dataUri}" x="${ix}" y="${bodyY}" width="${imgW}" height="${imgH}" preserveAspectRatio="xMidYMid slice" clip-path="url(#${clipId})"/>`;
      });
      bodyY += imgH + 22;
    }

    for (const sec of sections) {
      if (bodyY > H - 24) break;
      const lines = wrapLinesByPx(sec.text, W - 56, sec.isHeading ? 12 : 10.6, false, sec.isHeading ? 1 : 2);
      if (sec.isHeading) {
        bodySvg += `<rect x="22" y="${bodyY - 11}" width="3.5" height="13" rx="1.75" fill="#2563eb"/>`;
        bodySvg += `<text x="32" y="${bodyY}" fill="#0f172a" font-size="12" font-weight="700" font-family="SF Pro Text,PingFang SC,sans-serif">${escapeSvgText(lines[0] || '')}</text>`;
        bodyY += 20;
      } else {
        for (const ln of lines) {
          if (bodyY > H - 22) break;
          bodySvg += `<text x="24" y="${bodyY}" fill="#475569" font-size="10.6" font-family="SF Pro Text,PingFang SC,sans-serif">${escapeSvgText(ln)}</text>`;
          bodyY += 15.5;
        }
        bodyY += 4;
      }
    }

    const sizeLabel = item.size > 1048576 ? `${(item.size / 1048576).toFixed(1)} MB` : `${Math.round(item.size / 1024)} KB`;
    const svg = `<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" width="${W}" height="${H}">
  <defs>
    <linearGradient id="hdr" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#0f172a"/>
      <stop offset="100%" stop-color="#1e293b"/>
    </linearGradient>
    <linearGradient id="fade" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#f8fafc" stop-opacity="0"/>
      <stop offset="100%" stop-color="#f8fafc" stop-opacity="1"/>
    </linearGradient>
  </defs>
  <rect width="${W}" height="${H}" fill="#f8fafc"/>
  <rect width="${W}" height="${headerH}" fill="url(#hdr)"/>
  <circle cx="24" cy="24" r="4" fill="#ef4444" opacity="0.85"/>
  <circle cx="38" cy="24" r="4" fill="#f59e0b" opacity="0.85"/>
  <circle cx="52" cy="24" r="4" fill="#22c55e" opacity="0.85"/>
  <rect x="${W - 118}" y="15" width="96" height="18" rx="9" fill="rgba(59,130,246,0.22)" stroke="rgba(96,165,250,0.4)"/>
  <text x="${W - 70}" y="27.5" text-anchor="middle" fill="#93c5fd" font-size="9.5" font-weight="600" font-family="SF Mono,Menlo,monospace">HTML · ${escapeSvgText(sizeLabel)}</text>
  ${titleSvg}
  ${kpiSvg}
  ${bodySvg}
  <rect x="0" y="${H - 42}" width="${W}" height="42" fill="url(#fade)"/>
</svg>`;
    writeFileAtomicSync(destPath, svg);
    return { path: destPath, mime: 'image/svg+xml' };
  } catch (err) {
    console.error('[Vault] generateHtmlReportSvg error:', err && err.message);
    return null;
  }
}

async function generateQuickLookThumb(srcPath, thumbPath, thumbName, preserveAlphaPng) {
  const tmpDir = resolveInside(THUMBS_DIR, `.qltmp_${process.pid}_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`);
  try {
    fs.mkdirSync(tmpDir, { recursive: true });
    const targetSrc = /\.html?$/i.test(srcPath) ? prepareHtmlForQuickLook(srcPath, tmpDir) : srcPath;
    await execFileAsync('/usr/bin/qlmanage', ['-t', '-s', '600', '-o', tmpDir, targetSrc], { timeout: 20000 });
    const produced = fs.readdirSync(tmpDir).find((f) => /\.(png|jpe?g)$/i.test(f));
    if (!produced) return null;
    const rawFile = path.join(tmpDir, produced);
    const fmt = preserveAlphaPng ? 'png' : 'jpeg';
    const extOut = preserveAlphaPng ? 'png' : 'jpg';
    const tmpOut = resolveInside(THUMBS_DIR, `${thumbName}.tmp.${process.pid}.${Date.now()}.${extOut}`);
    await execFileAsync('/usr/bin/sips', ['-Z', '600', '-s', 'format', fmt, rawFile, '--out', tmpOut]);
    if (fs.existsSync(tmpOut)) {
      fs.renameSync(tmpOut, thumbPath);
      return { path: thumbPath, mime: preserveAlphaPng ? 'image/png' : 'image/jpeg' };
    }
    return null;
  } catch (_) {
    return null;
  } finally {
    try {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    } catch (_) {}
  }
}

const VIDEO_THUMB_EXTS = new Set(['mp4', 'mov', 'm4v', 'webm', 'mkv', 'avi', 'flv', 'wmv', 'mpg', 'mpeg', 'ts']);
const RICH_TEXT_SVG_EXTS = new Set([
  'md', 'markdown', 'txt', 'log', 'rst', 'tex',
  'json', 'jsonc', 'js', 'jsx', 'mjs', 'cjs', 'ts', 'tsx', 'py', 'sql',
  'css', 'scss', 'sass', 'less', 'xml', 'yaml', 'yml', 'toml', 'ini', 'conf', 'cfg', 'env',
  'sh', 'bash', 'zsh', 'java', 'c', 'cpp', 'h', 'go', 'rs', 'rb', 'php', 'swift', 'kt', 'vue', 'svelte'
]);

// ==================== 双端应用程序扫描（macOS .app + Windows .lnk/.exe）、真实图标提取与一键启动 ====================
const APP_SCAN_ROOTS = IS_WIN
  ? [
      { dir: DESKTOP_DIR, sourceLabel: '桌面应用', priority: 0, maxDepth: 1 },
      { dir: path.join(process.env.PUBLIC || 'C:\\Users\\Public', 'Desktop'), sourceLabel: '公共桌面', priority: 1, maxDepth: 1 },
      { dir: path.join(process.env.ProgramData || 'C:\\ProgramData', 'Microsoft', 'Windows', 'Start Menu', 'Programs'), sourceLabel: '开始菜单', priority: 2, maxDepth: 2 },
      { dir: path.join(process.env.APPDATA || path.join(os.homedir(), 'AppData', 'Roaming'), 'Microsoft', 'Windows', 'Start Menu', 'Programs'), sourceLabel: '用户应用', priority: 3, maxDepth: 2 }
    ]
  : [
      { dir: DESKTOP_DIR, sourceLabel: '桌面应用', priority: 0, maxDepth: 1 },
      { dir: '/Applications', sourceLabel: '应用程序', priority: 1, maxDepth: 1 },
      { dir: path.join(os.homedir(), 'Applications'), sourceLabel: '用户应用', priority: 2, maxDepth: 1 },
      { dir: '/System/Applications', sourceLabel: '系统应用', priority: 3, maxDepth: 1 },
      { dir: '/System/Applications/Utilities', sourceLabel: '实用工具', priority: 4, maxDepth: 1 }
    ];

function isWinAppFile(name) {
  return /\.(lnk|exe|url)$/i.test(String(name || ''));
}

function resolveAppBundleFromEntry(fullPath) {
  try {
    if (IS_WIN) {
      const resolved = path.resolve(fullPath);
      if (!isWinAppFile(resolved)) return null;
      const st = fs.statSync(resolved);
      if (!st.isFile()) return null;
      return resolved;
    }
    const real = fs.realpathSync(fullPath);
    if (!real.toLowerCase().endsWith('.app')) return null;
    const st = fs.statSync(real);
    if (!st.isDirectory()) return null;
    return real;
  } catch (_) {
    return null;
  }
}

function findMacAppByName(appName) {
  const clean = path.basename(String(appName || '').trim());
  if (!clean) return null;
  const lowerRaw = clean.toLowerCase();

  if (IS_WIN) {
    const baseNoExt = clean.replace(/\.(lnk|exe|url)$/i, '').toLowerCase();
    const candidates = scanMacApps();
    const exact = candidates.find((a) =>
      a.fileName.toLowerCase() === lowerRaw || a.name.toLowerCase() === baseNoExt
    );
    if (exact) return { appPath: exact.appPath, sourceLabel: exact.sourceLabel };
    return null;
  }

  const withExt = lowerRaw.endsWith('.app') ? clean : `${clean}.app`;
  const lowerTarget = withExt.toLowerCase();

  for (const root of APP_SCAN_ROOTS) {
    if (!fs.existsSync(root.dir)) continue;
    const direct = path.join(root.dir, withExt);
    const resolved = resolveAppBundleFromEntry(direct);
    if (resolved) return { appPath: resolved, sourceLabel: root.sourceLabel };
    try {
      const ents = fs.readdirSync(root.dir);
      for (const name of ents) {
        if (name.toLowerCase() === lowerTarget) {
          const r = resolveAppBundleFromEntry(path.join(root.dir, name));
          if (r) return { appPath: r, sourceLabel: root.sourceLabel };
        }
      }
    } catch (_) {}
  }
  return null;
}

async function readAppBundleInfo(appPath) {
  const fallbackName = path.basename(appPath).replace(/\.(app|lnk|exe|url)$/i, '');
  const info = {
    displayName: fallbackName,
    bundleId: '',
    appVersion: '',
    iconFile: '',
    targetPath: appPath
  };
  if (IS_WIN) {
    if (/\.lnk$/i.test(appPath)) {
      try {
        const ps = [
          '$s=(New-Object -ComObject WScript.Shell).CreateShortcut($env:VAULT_LNK_PATH)',
          'Write-Output ($s.TargetPath)'
        ].join(';');
        const { stdout } = await execFileAsync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', ps], {
          env: { ...process.env, VAULT_LNK_PATH: appPath },
          timeout: 8000
        });
        const t = String(stdout || '').trim();
        if (t) info.targetPath = t;
      } catch (_) {}
    }
    return info;
  }
  const plistPath = path.join(appPath, 'Contents', 'Info.plist');
  if (!fs.existsSync(plistPath)) return info;
  try {
    const { stdout } = await execFileAsync('/usr/bin/plutil', ['-convert', 'json', '-o', '-', plistPath]);
    const data = JSON.parse(stdout || '{}');
    info.bundleId = String(data.CFBundleIdentifier || '');
    info.appVersion = String(data.CFBundleShortVersionString || data.CFBundleVersion || '');
    info.iconFile = String(data.CFBundleIconFile || data.CFBundleIconName || '');
    if (fallbackName) {
      info.displayName = fallbackName;
    } else if (data.CFBundleDisplayName || data.CFBundleName) {
      info.displayName = String(data.CFBundleDisplayName || data.CFBundleName);
    }
  } catch (_) {}
  return info;
}

async function generateAppIconThumb(item) {
  const appPath = item.appPath || '';
  const pngName = `v3_app_${item.id}.png`;
  const pngPath = resolveInside(THUMBS_DIR, pngName);
  if (fs.existsSync(pngPath)) {
    return { path: pngPath, mime: 'image/png' };
  }
  if (!appPath || !fs.existsSync(appPath)) {
    return null;
  }
  if (thumbJobs.has(pngName)) return thumbJobs.get(pngName);

  const job = runThumbTask(async () => {
    try {
      fs.mkdirSync(THUMBS_DIR, { recursive: true });
      if (IS_WIN) {
        const tmpOut = resolveInside(THUMBS_DIR, `${pngName}.tmp.${process.pid}.${Date.now()}.png`);
        const ps = [
          'Add-Type -AssemblyName System.Drawing',
          '$p=$env:VAULT_APP_PATH',
          'if ($p -match "\\.lnk$") { try { $t=(New-Object -ComObject WScript.Shell).CreateShortcut($p).TargetPath; if ($t -and (Test-Path $t)) { $p=$t } } catch {} }',
          '$ic=[System.Drawing.Icon]::ExtractAssociatedIcon($p)',
          'if ($ic) { $bmp=$ic.ToBitmap(); $bmp.Save($env:VAULT_OUT_PNG, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose(); $ic.Dispose() }'
        ].join(';');
        await execFileAsync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', ps], {
          env: { ...process.env, VAULT_APP_PATH: appPath, VAULT_OUT_PNG: tmpOut },
          timeout: 12000
        });
        if (fs.existsSync(tmpOut)) {
          fs.renameSync(tmpOut, pngPath);
          return { path: pngPath, mime: 'image/png' };
        }
        return null;
      }

      if (!IS_MAC) return null;

      const resDir = path.join(appPath, 'Contents', 'Resources');
      let icnsPath = '';
      const info = await readAppBundleInfo(appPath);
      if (info.iconFile && fs.existsSync(resDir)) {
        const candidates = [
          info.iconFile,
          info.iconFile.toLowerCase().endsWith('.icns') ? info.iconFile : `${info.iconFile}.icns`
        ];
        for (const cand of candidates) {
          const p = path.join(resDir, cand);
          if (fs.existsSync(p) && fs.statSync(p).isFile()) {
            icnsPath = p;
            break;
          }
        }
      }
      if (!icnsPath && fs.existsSync(resDir)) {
        try {
          const icnsFiles = fs.readdirSync(resDir).filter((f) => f.toLowerCase().endsWith('.icns'));
          if (icnsFiles.length > 0) {
            icnsFiles.sort((a, b) => {
              const sa = /appicon/i.test(a) ? 0 : /icon/i.test(a) ? 1 : 2;
              const sb = /appicon/i.test(b) ? 0 : /icon/i.test(b) ? 1 : 2;
              return sa - sb;
            });
            icnsPath = path.join(resDir, icnsFiles[0]);
          }
        } catch (_) {}
      }

      if (icnsPath) {
        const tmpOut = resolveInside(THUMBS_DIR, `${pngName}.tmp.${process.pid}.${Date.now()}.png`);
        await execFileAsync('/usr/bin/sips', ['-s', 'format', 'png', '-z', '256', '256', icnsPath, '--out', tmpOut]);
        if (fs.existsSync(tmpOut)) {
          fs.renameSync(tmpOut, pngPath);
          return { path: pngPath, mime: 'image/png' };
        }
      }

      const tmpDir = path.join(os.tmpdir(), `vault-app-icon-${item.id}-${Date.now()}`);
      fs.mkdirSync(tmpDir, { recursive: true });
      try {
        await execFileAsync('/usr/bin/qlmanage', ['-t', '-s', '256', '-o', tmpDir, appPath]);
        const gen = fs.readdirSync(tmpDir).find((f) => f.toLowerCase().endsWith('.png'));
        if (gen) {
          copyFileSmart(path.join(tmpDir, gen), pngPath);
          cachedThumbCountAt = 0;
          return { path: pngPath, mime: 'image/png' };
        }
      } catch (_) {
      } finally {
        try { fs.rmSync(tmpDir, { recursive: true, force: true }); } catch (_) {}
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      thumbJobs.delete(pngName);
    }
  });
  thumbJobs.set(pngName, job);
  return job;
}

function scanMacApps() {
  const activeByAppPath = new Set();
  for (const it of libraryItems) {
    if (!it.trashed && it.kind === 'app' && it.appPath) {
      activeByAppPath.add(it.appPath.toLowerCase());
    }
  }
  const seenReal = new Set();
  const list = [];

  function walkRoot(dir, root, depth) {
    if (!fs.existsSync(dir) || depth > (root.maxDepth || 1)) return;
    let ents;
    try {
      ents = fs.readdirSync(dir, { withFileTypes: true });
    } catch (_) {
      return;
    }
    for (const ent of ents) {
      if (ent.name.startsWith('.')) continue;
      const fullPath = path.join(dir, ent.name);
      if (IS_WIN) {
        if (ent.isDirectory() && depth < (root.maxDepth || 1)) {
          walkRoot(fullPath, root, depth + 1);
          continue;
        }
        if (!isWinAppFile(ent.name)) continue;
        if (/uninstall|卸载|readme|帮助|help/i.test(ent.name)) continue;
        const real = resolveAppBundleFromEntry(fullPath);
        if (!real) continue;
        const key = real.toLowerCase();
        if (seenReal.has(key)) continue;
        seenReal.add(key);
        let mtime = 0;
        try { mtime = fs.statSync(real).mtimeMs; } catch (_) {}
        list.push({
          name: ent.name.replace(/\.(lnk|exe|url)$/i, ''),
          fileName: ent.name,
          appPath: real,
          sourceLabel: root.sourceLabel,
          priority: root.priority,
          mtime,
          imported: activeByAppPath.has(key)
        });
      } else {
        if (!ent.name.toLowerCase().endsWith('.app')) continue;
        const real = resolveAppBundleFromEntry(fullPath);
        if (!real) continue;
        const key = real.toLowerCase();
        if (seenReal.has(key)) continue;
        seenReal.add(key);
        let mtime = 0;
        try { mtime = fs.statSync(real).mtimeMs; } catch (_) {}
        list.push({
          name: ent.name.replace(/\.app$/i, ''),
          fileName: ent.name,
          appPath: real,
          sourceLabel: root.sourceLabel,
          priority: root.priority,
          mtime,
          imported: activeByAppPath.has(key)
        });
      }
    }
  }

  for (const root of APP_SCAN_ROOTS) {
    walkRoot(root.dir, root, 1);
  }

  list.sort((a, b) => {
    if (a.priority !== b.priority) return a.priority - b.priority;
    return a.name.localeCompare(b.name, 'zh-CN');
  });
  return list;
}

async function importMacAppByPath(rawAppPath, opts = {}) {
  const resolved = resolveAppBundleFromEntry(rawAppPath);
  if (!resolved) {
    throw new Error(IS_WIN ? '无效的 Windows 应用程序或快捷方式（.exe / .lnk）' : '无效的 macOS 应用程序包（.app）');
  }
  const existing = libraryItems.find((it) => !it.trashed && it.kind === 'app' && String(it.appPath || '').toLowerCase() === resolved.toLowerCase());
  if (existing) {
    return { skipped: true, existing };
  }
  const info = await readAppBundleInfo(resolved);
  const now = Date.now();
  const id = generateId();
  // 若未指定目标嵌套目录，自动创建并归入「应用程序」文件夹
  let folderId = opts.folderId && findFolderById(opts.folderId) ? opts.folderId : null;
  if (!folderId) {
    const appFolder = ensureFolderPath('应用程序', null);
    if (appFolder) folderId = appFolder.id;
  }
  const appExt = IS_WIN ? (getExt(resolved) || 'exe') : 'app';
  const item = {
    id,
    kind: 'app',
    name: info.displayName,
    ext: appExt,
    appPath: resolved,
    bundleId: info.bundleId,
    appVersion: info.appVersion,
    size: 0,
    hash: hashBuffer(Buffer.from(resolved)),
    createdAt: now,
    updatedAt: now,
    starred: false,
    trashed: false,
    trashedAt: null,
    from: opts.from || 'app',
    srcPath: resolved,
    folderId,
    note: info.appVersion ? `版本 ${info.appVersion} · ${resolved}` : resolved,
    tags: ['应用程序'],
    versions: 1,
    history: [],
    syncedAt: null,
    syncedTo: ''
  };
  libraryItems.unshift(item);
  // 预提取真实应用图标 PNG（异步不阻塞）
  generateAppIconThumb(item).catch(() => {});
  return { skipped: false, item };
}

async function getOrCreateThumb(item) {
  if (item.kind === 'app') {
    return generateAppIconThumb(item);
  }
  const ext = (item.ext || getExt(item.name)).toLowerCase();
  const srcPath = getItemFilePath(item);
  if (!fs.existsSync(srcPath)) {
    return null;
  }

  // 1. SVG 直接返回原文件
  if (ext === 'svg') {
    return { path: srcPath, mime: 'image/svg+xml' };
  }

  const hashPart = (item.hash || '').slice(0, 10) || '0';

  // 2. 音频文件：生成基于真实字节能量的发光声波缩略图
  if (THUMB_AUDIO_EXTS.has(ext)) {
    const svgName = `v5_aud_${item.id}_${hashPart}.svg`;
    const svgPath = resolveInside(THUMBS_DIR, svgName);
    if (fs.existsSync(svgPath)) return { path: svgPath, mime: 'image/svg+xml' };
    if (thumbJobs.has(svgName)) return thumbJobs.get(svgName);
    const job = runThumbTask(() => {
      try {
        fs.mkdirSync(THUMBS_DIR, { recursive: true });
        return generateAudioWaveformSvg(item, srcPath, svgPath);
      } finally {
        thumbJobs.delete(svgName);
      }
    });
    thumbJobs.set(svgName, job);
    return job;
  }

  // 3. Markdown / TXT / 代码：直接生成高对比暗黑排版实景缩略图（避免 QuickLook 透明黑字压扁成暗灰）
  if (RICH_TEXT_SVG_EXTS.has(ext)) {
    const svgName = `v8_txt_${item.id}_${hashPart}.svg`;
    const svgPath = resolveInside(THUMBS_DIR, svgName);
    if (fs.existsSync(svgPath)) return { path: svgPath, mime: 'image/svg+xml' };
    if (thumbJobs.has(svgName)) return thumbJobs.get(svgName);
    const job = runThumbTask(() => {
      try {
        fs.mkdirSync(THUMBS_DIR, { recursive: true });
        return generateTextPreviewSvg(item, srcPath, svgPath);
      } finally {
        thumbJobs.delete(svgName);
      }
    });
    thumbJobs.set(svgName, job);
    return job;
  }

  const isImage = THUMB_SIPS_EXTS.has(ext);
  const isQL = THUMB_QL_EXTS.has(ext);
  if (!isImage && !isQL) {
    return null;
  }

  // PDF / Office / CSV / HTML 等页面类 QuickLook 必须保留 PNG（不转 JPEG，防止透明背景变黑灰）
  const isVideo = VIDEO_THUMB_EXTS.has(ext);
  const keepPng = isQL && !isVideo;
  const thumbExt = keepPng ? 'png' : 'jpg';
  const thumbMime = keepPng ? 'image/png' : 'image/jpeg';
  const thumbName = `v3_${item.id}_${hashPart}.${thumbExt}`;
  const thumbPath = resolveInside(THUMBS_DIR, thumbName);

  if (fs.existsSync(thumbPath)) {
    return { path: thumbPath, mime: thumbMime };
  }
  if (ext === 'html' || ext === 'htm') {
    const fallbackSvgPath = resolveInside(THUMBS_DIR, `v4_htmlfb_${item.id}_${hashPart}.svg`);
    if (fs.existsSync(fallbackSvgPath)) {
      return { path: fallbackSvgPath, mime: 'image/svg+xml' };
    }
  }

  if (thumbJobs.has(thumbName)) {
    return thumbJobs.get(thumbName);
  }

  const job = runThumbTask(async () => {
    try {
      fs.mkdirSync(THUMBS_DIR, { recursive: true });
      if (isImage) {
        if (!IS_MAC) {
          // Windows / Linux 直接返回浏览器原生支持的图片文件，零外部依赖
          if (['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'ico', 'avif'].includes(ext)) {
            return { path: srcPath, mime: getMime(item.name) };
          }
          return null;
        }
        const tmpOut = resolveInside(THUMBS_DIR, `${thumbName}.tmp.${process.pid}.${Date.now()}.jpg`);
        await execFileAsync('/usr/bin/sips', ['-Z', '600', '-s', 'format', 'jpeg', srcPath, '--out', tmpOut]);
        if (fs.existsSync(tmpOut)) {
          fs.renameSync(tmpOut, thumbPath);
          return { path: thumbPath, mime: 'image/jpeg' };
        }
        return null;
      }

      if (isQL) {
        if (IS_MAC) {
          const qlRes = await generateQuickLookThumb(srcPath, thumbPath, thumbName, keepPng);
          if (qlRes) return qlRes;
        }
        if (ext === 'html' || ext === 'htm') {
          const fallbackSvgPath = resolveInside(THUMBS_DIR, `v4_htmlfb_${item.id}_${hashPart}.svg`);
          return generateHtmlReportSvg(item, srcPath, fallbackSvgPath);
        }
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      thumbJobs.delete(thumbName);
    }
  });

  thumbJobs.set(thumbName, job);
  return job;
}

// ==================== 扫描桌面（只读） ====================
function scanDesktopFiles() {
  const results = [];
  if (!fs.existsSync(DESKTOP_DIR)) return results;

  const activeBySrc = new Set();
  const activeByNameSize = new Set();
  for (const it of libraryItems) {
    if (it.trashed) continue;
    if (it.srcPath) activeBySrc.add(it.srcPath);
    activeByNameSize.add(`${it.name}::${it.size}`);
  }

  const baseResolved = path.resolve(DESKTOP_DIR);
  const MAX_SCAN = 5000;

  function walk(currentDir, relPrefix) {
    if (results.length >= MAX_SCAN) return;
    let entries;
    try {
      entries = fs.readdirSync(currentDir, { withFileTypes: true });
    } catch (_) {
      return;
    }
    for (const ent of entries) {
      if (results.length >= MAX_SCAN) break;
      if (ent.name.startsWith('.')) continue; // 跳过隐藏文件如 .DS_Store / .localized
      const fullPath = path.join(currentDir, ent.name);
      const rel = relPrefix ? `${relPrefix}/${ent.name}` : ent.name;

      // 支持桌面上的 .app 应用程序快捷方式 / 符号链接
      if (ent.isSymbolicLink()) {
        if (ent.name.toLowerCase().endsWith('.app')) {
          const realApp = resolveAppBundleFromEntry(fullPath);
          if (realApp) {
            const imported = libraryItems.some((it) => !it.trashed && it.kind === 'app' && it.appPath === realApp);
            let mtime = 0;
            try { mtime = fs.statSync(realApp).mtimeMs; } catch (_) {}
            results.push({
              rel,
              name: ent.name,
              ext: 'app',
              kind: 'app',
              appPath: realApp,
              size: 0,
              mtime,
              category: '应用程序',
              imported
            });
          }
        }
        continue;
      }

      let resolved;
      try {
        resolved = path.resolve(fullPath);
        if (resolved !== baseResolved && !resolved.startsWith(baseResolved + path.sep)) continue;
      } catch (_) {
        continue;
      }

      if (ent.isDirectory()) {
        // 桌面上的 .app 应用程序直接作为可导入应用项展示，不递归其内部 Contents/
        if (/\.app$/i.test(ent.name)) {
          const realApp = resolveAppBundleFromEntry(fullPath);
          if (realApp) {
            const imported = libraryItems.some((it) => !it.trashed && it.kind === 'app' && it.appPath === realApp);
            let mtime = 0;
            try { mtime = fs.statSync(realApp).mtimeMs; } catch (_) {}
            results.push({
              rel,
              name: ent.name,
              ext: 'app',
              kind: 'app',
              appPath: realApp,
              size: 0,
              mtime,
              category: '应用程序',
              imported
            });
          }
          continue;
        }
        // macOS 的 .bundle / .framework / .xcodeproj 等包目录跳过递归
        if (/\.(bundle|framework|xcodeproj|xcworkspace)$/i.test(ent.name)) continue;
        walk(fullPath, rel);
      } else if (ent.isFile()) {
        try {
          const stat = fs.statSync(fullPath);
          const ext = getExt(ent.name);
          if (IS_WIN && isWinAppFile(ent.name)) {
            const imported = libraryItems.some((it) => !it.trashed && it.kind === 'app' && String(it.appPath || '').toLowerCase() === fullPath.toLowerCase());
            results.push({
              rel,
              name: ent.name,
              ext,
              kind: 'app',
              appPath: fullPath,
              size: 0,
              mtime: stat.mtimeMs,
              category: '应用程序',
              imported
            });
            continue;
          }
          const imported = activeBySrc.has(rel) || activeByNameSize.has(`${ent.name}::${stat.size}`);
          results.push({
            rel,
            name: ent.name,
            ext,
            size: stat.size,
            mtime: stat.mtimeMs,
            category: getCategory(ext),
            imported
          });
        } catch (_) {}
      }
    }
  }

  walk(DESKTOP_DIR, '');
  results.sort((a, b) => b.mtime - a.mtime);
  return results;
}

// ==================== 静态文件服务 ====================
const STATIC_FILES = new Map([
  ['/', 'index.html'],
  ['/index.html', 'index.html'],
  ['/styles.css', 'styles.css'],
  ['/app.js', 'app.js']
]);

function serveStatic(req, res, pathname) {
  const mapped = STATIC_FILES.get(pathname);
  if (!mapped) return false;
  const target = resolveInside(APP_DIR, mapped);
  if (!fs.existsSync(target)) {
    sendJson(res, 404, { ok: false, error: '静态资源不存在' });
    return true;
  }
  const stat = fs.statSync(target);
  res.writeHead(200, {
    'Content-Type': getMime(mapped),
    'Content-Length': stat.size,
    'Cache-Control': 'no-cache'
  });
  fs.createReadStream(target).pipe(res);
  return true;
}

// ==================== 21 个 API 处理函数 ====================

// 1. GET /api/status
function handleStatus(req, res) {
  let activeCount = 0;
  let trashedCount = 0;
  let activeSize = 0;
  let trashedSize = 0;
  for (const it of libraryItems) {
    if (it.trashed) {
      trashedCount++;
      trashedSize += it.size || 0;
    } else {
      activeCount++;
      activeSize += it.size || 0;
    }
  }
  const thumbCount = getCachedThumbCount(false);

  let linkedDesktopCount = 0;
  for (const it of libraryItems) {
    if (!it.trashed && getLinkedDesktopRel(it)) linkedDesktopCount++;
  }

  sendJson(res, 200, {
    ok: true,
    count: activeCount,
    activeCount,
    trashedCount,
    totalCount: libraryItems.length,
    totalSize: activeSize + trashedSize,
    activeSize,
    trashedSize,
    thumbCount,
    twoWaySyncEnabled,
    syncRevision,
    syncEventSeq,
    recentSyncEvents: recentSyncEvents.slice(-15),
    linkedDesktopCount,
    platform: process.platform,
    storePath: STORE_DIR,
    desktopPath: DESKTOP_DIR
  });
}

// 2. GET /api/library
function handleLibrary(req, res) {
  const files = [];
  const trash = [];
  for (const it of libraryItems) {
    const enriched = enrichItem(it);
    if (it.trashed) {
      trash.push(enriched);
    } else {
      files.push(enriched);
    }
  }
  sendJson(res, 200, {
    ok: true,
    files,
    trash,
    folders: libraryFolders,
    categories: CATEGORIES
  });
}

// 3. POST /api/import
function handleImport(req, res) {
  return new Promise((resolve) => {
    const rawHeaderName = req.headers['x-file-name'];
    if (!rawHeaderName) {
      sendJson(res, 400, { ok: false, error: '缺少 X-File-Name 请求头' });
      return resolve();
    }
    let decodedName;
    try {
      decodedName = decodeURIComponent(String(rawHeaderName));
    } catch (_) {
      decodedName = String(rawHeaderName);
    }
    const fileName = sanitizeFilename(decodedName);

    // 可选嵌套文件夹路径头（拖拽文件夹上传时保留完整原始嵌套目录结构）
    let folderPathHeader = '';
    if (req.headers['x-folder-path']) {
      try {
        folderPathHeader = decodeURIComponent(String(req.headers['x-folder-path']));
      } catch (_) {
        folderPathHeader = String(req.headers['x-folder-path']);
      }
    }
    const baseFolderIdHeader = req.headers['x-folder-id'] ? String(req.headers['x-folder-id']).trim() : '';
    let suiteKeyHeader = '';
    if (req.headers['x-suite-key']) {
      try {
        suiteKeyHeader = decodeURIComponent(String(req.headers['x-suite-key'])).trim().slice(0, 64);
      } catch (_) {
        suiteKeyHeader = String(req.headers['x-suite-key']).trim().slice(0, 64);
      }
    }

    const contentLengthHeader = req.headers['content-length'];
    if (contentLengthHeader !== undefined) {
      const declaredLen = Number(contentLengthHeader);
      if (Number.isFinite(declaredLen) && declaredLen > MAX_UPLOAD_BYTES) {
        sendJson(res, 413, { ok: false, error: '文件大小超过 2GB 上限' });
        req.resume();
        return resolve();
      }
      // 快速路径判重：若声明了 Content-Length 且已存在同名同体积文件，直接跳过
      if (Number.isFinite(declaredLen) && declaredLen >= 0) {
        const dup = isDuplicateActive(fileName, declaredLen);
        if (dup) {
          req.resume();
          sendJson(res, 200, {
            ok: true,
            skipped: true,
            duplicate: true,
            name: fileName,
            size: declaredLen,
            existingId: dup.id,
            message: `已跳过重复文件：${fileName}`
          });
          return resolve();
        }
      }
    }

    ensureStoreDirs();
    const id = generateId();
    const tmpFile = resolveInside(STORE_DIR, `.upload_${id}.tmp`);
    const ws = fs.createWriteStream(tmpFile);
    const hash = crypto.createHash('sha256');
    let bytes = 0;
    let aborted = false;

    function cleanupTmp() {
      try {
        if (fs.existsSync(tmpFile)) fs.unlinkSync(tmpFile);
      } catch (_) {}
    }

    req.on('data', (chunk) => {
      if (aborted) return;
      bytes += chunk.length;
      if (bytes > MAX_UPLOAD_BYTES) {
        aborted = true;
        ws.destroy();
        cleanupTmp();
        sendJson(res, 413, { ok: false, error: '文件大小超过 2GB 上限' });
        req.resume();
        return resolve();
      }
      hash.update(chunk);
      if (!ws.write(chunk)) {
        req.pause();
        ws.once('drain', () => req.resume());
      }
    });

    req.on('aborted', () => {
      if (aborted) return;
      aborted = true;
      ws.destroy();
      cleanupTmp();
      resolve();
    });

    req.on('error', (err) => {
      if (aborted) return;
      aborted = true;
      ws.destroy();
      cleanupTmp();
      sendJson(res, 500, { ok: false, error: err.message || '上传读取失败' });
      resolve();
    });

    ws.on('error', (err) => {
      if (aborted) return;
      aborted = true;
      cleanupTmp();
      sendJson(res, 500, { ok: false, error: err.message || '写入临时文件失败' });
      resolve();
    });

    req.on('end', () => {
      if (aborted) return;
      ws.end(() => {
        if (aborted) return;
        try {
          const dup = isDuplicateActive(fileName, bytes);
          if (dup) {
            cleanupTmp();
            sendJson(res, 200, {
              ok: true,
              skipped: true,
              duplicate: true,
              name: fileName,
              size: bytes,
              existingId: dup.id,
              message: `已跳过重复文件：${fileName}`
            });
            return resolve();
          }

          const digest = hash.digest('hex');
          const ext = getExt(fileName);
          const itemDir = getItemDir(id);
          fs.mkdirSync(itemDir, { recursive: true });
          const finalPath = resolveInside(itemDir, fileName);
          fs.renameSync(tmpFile, finalPath);

          let targetFolderId = baseFolderIdHeader && findFolderById(baseFolderIdHeader) ? baseFolderIdHeader : null;
          if (folderPathHeader) {
            const ensured = ensureFolderPath(folderPathHeader, targetFolderId);
            if (ensured) targetFolderId = ensured.id;
          } else {
            // 无需手动点击按钮：直接导入或拖入音视频/图片根夹时，自动按格式与男声/女声归类到对应子目录
            const mediaKind = detectMediaKind({ name: fileName, ext });
            if (mediaKind) {
              const mediaRootNames = { audio: '测试音频', image: '测试图片', video: '测试视频' };
              const targetFolderObj = targetFolderId ? findFolderById(targetFolderId) : null;
              const isMediaRoot = !targetFolderObj || Object.values(mediaRootNames).includes(targetFolderObj.name);
              if (isMediaRoot) {
                const rootName = targetFolderObj ? targetFolderObj.name : mediaRootNames[mediaKind];
                const rootFolder = ensureFolderPath(rootName, null);
                if (rootFolder) {
                  const subSegs = computeAutoPathForItem({ name: fileName, ext }, mediaKind, 'format-attr', [rootName], {});
                  const finalFolder = subSegs.length ? ensureFolderPath(subSegs.join('/'), rootFolder.id) : rootFolder;
                  if (finalFolder) targetFolderId = finalFolder.id;
                }
              }
            }
          }

          const now = Date.now();
          const item = {
            id,
            name: fileName,
            ext,
            size: bytes,
            hash: digest,
            createdAt: now,
            updatedAt: now,
            starred: false,
            trashed: false,
            trashedAt: null,
            from: 'upload',
            srcPath: folderPathHeader ? `${folderPathHeader}/${fileName}` : '',
            localPath: '',
            desktopIno: null,
            desktopMtime: null,
            folderId: targetFolderId,
            suiteKey: suiteKeyHeader,
            links: [],
            note: '',
            tags: inferSmartTags(fileName),
            versions: 1,
            history: [{ v: 1, size: bytes, hash: digest, at: now }],
            syncedAt: null,
            syncedTo: ''
          };

          // 对可编辑文本（<= 4MB）在导入时自动建立 v0001 初始快照
          if (isEditableExt(ext) && bytes <= MAX_EDIT_BYTES) {
            const vDir = getVersionsDir(id);
            fs.mkdirSync(vDir, { recursive: true });
            copyFileSmart(finalPath, getVersionPath(id, 1));
          }

          libraryItems.unshift(item);

          locateLocalSourceFileAsync(fileName, bytes, digest, folderPathHeader || '')
            .then((matched) => {
              if (matched) {
                item.localPath = matched.fullPath;
                item.desktopIno = matched.ino;
                item.desktopMtime = matched.mtimeMs;
                item.syncedAt = Date.now();
              }
              scheduleSaveIndex();
              sendJson(res, 200, {
                ok: true,
                skipped: false,
                localLinked: Boolean(matched),
                localDisplayPath: matched ? matched.displayPath : '',
                item: enrichItem(item)
              });
              resolve();
            })
            .catch(() => {
              scheduleSaveIndex();
              sendJson(res, 200, {
                ok: true,
                skipped: false,
                localLinked: false,
                item: enrichItem(item)
              });
              resolve();
            });
        } catch (err) {
          cleanupTmp();
          sendJson(res, err.status || 500, { ok: false, error: err.message || '保存导入文件失败' });
          resolve();
        }
      });
    });
  });
}

// 4. POST /api/import-desktop
async function handleImportDesktop(req, res) {
  const body = await readJsonBody(req);
  const rels = Array.isArray(body.rels) ? body.rels : [];
  if (rels.length === 0) {
    throw new HttpError(400, '请选择要从桌面导入的文件');
  }

  ensureStoreDirs();
  const imported = [];
  const skipped = [];
  const errors = [];

  for (const rawRel of rels) {
    if (typeof rawRel !== 'string' || !rawRel.trim()) continue;
    const rel = rawRel.replace(/\\/g, '/').replace(/^\/+/, '');
    let srcPath;
    try {
      srcPath = resolveInside(DESKTOP_DIR, rel);
    } catch (err) {
      throw new HttpError(403, `非法桌面路径：${rel}`);
    }

    if (!fs.existsSync(srcPath)) {
      errors.push({ rel, error: '源文件不存在' });
      continue;
    }

    const lstat = fs.lstatSync(srcPath);
    // 桌面上的应用程序（macOS .app 包/符号链接，或 Windows .lnk / .exe / .url）按应用快捷方式轻量导入并归入「应用程序」文件夹
    const isDesktopApp = IS_WIN
      ? (lstat.isFile() && isWinAppFile(srcPath))
      : (srcPath.toLowerCase().endsWith('.app') && (lstat.isDirectory() || lstat.isSymbolicLink()));
    if (isDesktopApp) {
      try {
        const resApp = await importMacAppByPath(srcPath, {
          from: 'desktop',
          folderId: body.folderId || null
        });
        if (resApp.skipped) {
          skipped.push({ rel, name: resApp.existing.name, size: 0, reason: 'duplicate', existingId: resApp.existing.id });
        } else {
          imported.push(enrichItem(resApp.item));
        }
      } catch (err) {
        errors.push({ rel, error: err.message || '导入应用失败' });
      }
      continue;
    }

    if (lstat.isSymbolicLink() || !lstat.isFile()) {
      errors.push({ rel, error: '仅支持导入普通文件或应用程序' });
      continue;
    }
    if (lstat.size > MAX_UPLOAD_BYTES) {
      errors.push({ rel, error: '文件超过 2GB 上限' });
      continue;
    }

    const fileName = sanitizeFilename(path.basename(srcPath));
    const dup = isDuplicateActive(fileName, lstat.size);
    if (dup) {
      skipped.push({ rel, name: fileName, size: lstat.size, reason: 'duplicate', existingId: dup.id });
      continue;
    }

    try {
      const id = generateId();
      const itemDir = getItemDir(id);
      fs.mkdirSync(itemDir, { recursive: true });
      const destPath = resolveInside(itemDir, fileName);

      // 只读取并复制副本（macOS APFS 自动走零拷贝写时复制，绝不修改或移动桌面原文件）
      copyFileSmart(srcPath, destPath);
      const digest = hashFileSync(destPath);
      const ext = getExt(fileName);
      const now = Date.now();
      const relDir = path.dirname(rel);
      let desktopFolderId = body.folderId && findFolderById(body.folderId) ? body.folderId : null;
      if (relDir && relDir !== '.') {
        const ensured = ensureFolderPath(relDir, desktopFolderId);
        if (ensured) desktopFolderId = ensured.id;
      }

      const item = {
        id,
        name: fileName,
        ext,
        size: lstat.size,
        hash: digest,
        createdAt: now,
        updatedAt: now,
        starred: false,
        trashed: false,
        trashedAt: null,
        from: 'desktop',
        srcPath: rel,
        folderId: desktopFolderId,
        desktopIno: lstat.ino,
        desktopMtime: lstat.mtimeMs,
        note: '',
        tags: inferSmartTags(fileName),
        versions: 1,
        history: [{ v: 1, size: lstat.size, hash: digest, at: now }],
        syncedAt: null,
        syncedTo: ''
      };

      if (isEditableExt(ext) && lstat.size <= MAX_EDIT_BYTES) {
        const vDir = getVersionsDir(id);
        fs.mkdirSync(vDir, { recursive: true });
        copyFileSmart(destPath, getVersionPath(id, 1));
      }

      libraryItems.unshift(item);
      imported.push(enrichItem(item));
    } catch (err) {
      errors.push({ rel, error: err.message || '复制失败' });
    }
  }

  if (imported.length > 0) {
    scheduleSaveIndex();
  }

  sendJson(res, 200, {
    ok: true,
    imported,
    skipped,
    errors
  });
}

// 5. GET /api/desktop
function handleDesktopList(req, res) {
  const files = scanDesktopFiles();
  sendJson(res, 200, {
    ok: true,
    desktopPath: DESKTOP_DIR,
    count: files.length,
    files
  });
}

// 5-b. GET /api/apps（扫描桌面 + /Applications + 系统应用）
function handleAppsList(req, res) {
  const apps = scanMacApps();
  sendJson(res, 200, {
    ok: true,
    count: apps.length,
    apps
  });
}

// 5-c. POST /api/import-apps（支持按路径或拖拽的应用名导入 macOS 应用程序）
async function handleImportApps(req, res) {
  const body = await readJsonBody(req);
  const appPaths = Array.isArray(body.appPaths) ? body.appPaths : [];
  const appNames = Array.isArray(body.appNames) ? body.appNames : [];
  const folderId = body.folderId && findFolderById(body.folderId) ? body.folderId : null;

  ensureStoreDirs();
  const imported = [];
  const skipped = [];
  const errors = [];

  for (const rawPath of appPaths) {
    if (typeof rawPath !== 'string' || !rawPath.trim()) continue;
    try {
      const r = await importMacAppByPath(rawPath.trim(), { from: 'app', folderId });
      if (r.skipped) skipped.push({ name: r.existing.name, reason: 'duplicate', existingId: r.existing.id });
      else imported.push(enrichItem(r.item));
    } catch (err) {
      errors.push({ name: path.basename(rawPath), error: err.message || '导入失败' });
    }
  }

  for (const rawName of appNames) {
    if (typeof rawName !== 'string' || !rawName.trim()) continue;
    const found = findMacAppByName(rawName.trim());
    if (!found) {
      errors.push({ name: rawName, error: '未在桌面或应用程序目录中找到该应用' });
      continue;
    }
    try {
      const r = await importMacAppByPath(found.appPath, {
        from: found.sourceLabel === '桌面应用' ? 'desktop' : 'app',
        folderId
      });
      if (r.skipped) skipped.push({ name: r.existing.name, reason: 'duplicate', existingId: r.existing.id });
      else imported.push(enrichItem(r.item));
    } catch (err) {
      errors.push({ name: rawName, error: err.message || '导入失败' });
    }
  }

  if (imported.length > 0) {
    scheduleSaveIndex();
  }

  sendJson(res, 200, { ok: true, imported, skipped, errors });
}

// 6. GET /api/content?id=
function handleContent(req, res, urlObj) {
  const id = urlObj.searchParams.get('id') || '';
  const item = findItemOrThrow(id);
  const filePath = getItemFilePath(item);
  if (!fs.existsSync(filePath)) {
    throw new HttpError(404, '文件内容不存在于存储库中');
  }

  const stat = fs.statSync(filePath);
  const total = stat.size;
  const mime = getMime(item.name);
  const download = urlObj.searchParams.get('download') === '1';
  const encodedName = encodeURIComponent(item.name);
  const disposition = `${download ? 'attachment' : 'inline'}; filename*=UTF-8''${encodedName}`;

  const rangeHeader = req.headers.range;
  if (rangeHeader && total > 0) {
    const match = /^bytes=(\d*)-(\d*)$/.exec(rangeHeader.trim());
    if (!match) {
      res.writeHead(416, { 'Content-Range': `bytes */${total}` });
      res.end();
      return;
    }
    let start = match[1] === '' ? 0 : parseInt(match[1], 10);
    let end = match[2] === '' ? total - 1 : parseInt(match[2], 10);
    if (match[1] === '' && match[2] !== '') {
      // 后缀范围 bytes=-N
      const suffixLen = parseInt(match[2], 10);
      start = Math.max(0, total - suffixLen);
      end = total - 1;
    }
    if (Number.isNaN(start) || Number.isNaN(end) || start > end || start >= total) {
      res.writeHead(416, { 'Content-Range': `bytes */${total}` });
      res.end();
      return;
    }
    end = Math.min(end, total - 1);
    const chunkSize = end - start + 1;
    res.writeHead(206, {
      'Content-Type': mime,
      'Content-Length': chunkSize,
      'Content-Range': `bytes ${start}-${end}/${total}`,
      'Accept-Ranges': 'bytes',
      'Content-Disposition': disposition,
      'Cache-Control': 'no-cache'
    });
    fs.createReadStream(filePath, { start, end }).pipe(res);
    return;
  }

  res.writeHead(200, {
    'Content-Type': mime,
    'Content-Length': total,
    'Accept-Ranges': 'bytes',
    'Content-Disposition': disposition,
    'Cache-Control': 'no-cache'
  });
  fs.createReadStream(filePath).pipe(res);
}

// 7. GET /api/thumb?id=
async function handleThumb(req, res, urlObj) {
  const id = urlObj.searchParams.get('id') || '';
  const item = findItemOrThrow(id);
  const result = await getOrCreateThumb(item);
  if (!result || !fs.existsSync(result.path)) {
    sendJson(res, 404, { ok: false, fallback: true, error: '无法生成缩略图' });
    return;
  }
  const stat = fs.statSync(result.path);
  res.writeHead(200, {
    'Content-Type': result.mime,
    'Content-Length': stat.size,
    'Cache-Control': 'public, max-age=86400'
  });
  fs.createReadStream(result.path).pipe(res);
}

// 8. POST /api/save?id=
async function handleSave(req, res, urlObj) {
  const id = urlObj.searchParams.get('id') || '';
  const item = findItemOrThrow(id);
  if (!isEditableExt(item.ext)) {
    throw new HttpError(400, '该文件类型不支持应用内编辑');
  }

  const body = await readJsonBody(req);
  if (typeof body.content !== 'string') {
    throw new HttpError(400, '缺少文本内容 content');
  }

  const buf = Buffer.from(body.content, 'utf8');
  if (buf.length > MAX_EDIT_BYTES) {
    throw new HttpError(413, '单文件编辑上限为 4MB，请改用本地编辑器');
  }

  const filePath = getItemFilePath(item);
  const newHash = hashBuffer(buf);

  // 内容哈希未变则不建版本，避免空版本堆积
  if (newHash === item.hash && fs.existsSync(filePath)) {
    sendJson(res, 200, {
      ok: true,
      unchanged: true,
      version: item.versions,
      item: enrichItem(item)
    });
    return;
  }

  // 确保历史基准快照存在
  ensureInitialSnapshot(item, filePath);

  const nextV = (Number(item.versions) || 1) + 1;
  const now = Date.now();
  const vPath = getVersionPath(item.id, nextV);

  // 原子写入正文与新版本快照
  writeFileAtomicSync(filePath, buf);
  writeFileAtomicSync(vPath, buf);

  const prevHash = item.hash;
  const prevSize = item.size;
  item.size = buf.length;
  item.hash = newHash;
  item.updatedAt = now;
  item.versions = nextV;
  item.history.push({ v: nextV, size: buf.length, hash: newHash, at: now });
  pruneOldVersions(item);
  const syncRes = syncContentToDesktop(item, buf, prevHash, prevSize);
  removeThumbForId(item.id);
  syncRevision++;

  scheduleSaveIndex();
  sendJson(res, 200, {
    ok: true,
    unchanged: false,
    version: nextV,
    syncedDesktop: syncRes.synced,
    syncedPath: syncRes.displayPath,
    item: enrichItem(item)
  });
}

// 8.5 POST /api/save-xlsx?id=（零依赖原地修改 xlsx/xlsm 单元格 XML，完整保留原始配色、合并单元格与样式，支持版本回退与双向同步）
async function handleSaveXlsx(req, res, urlObj) {
  const id = urlObj.searchParams.get('id') || '';
  const item = findItemOrThrow(id);
  const ext = (item.ext || getExt(item.name)).toLowerCase();
  if (!isXlsxEditable(ext)) {
    throw new HttpError(400, '仅支持 .xlsx / .xlsm 表格在线编辑');
  }
  const filePath = getItemFilePath(item);
  if (!fs.existsSync(filePath)) {
    throw new HttpError(404, '文件不存在');
  }
  const st = fs.statSync(filePath);
  if (st.size > MAX_XLSX_EDIT_BYTES) {
    throw new HttpError(413, '表格文件超过 20MB 在线编辑上限，请用本地 Excel / WPS 打开编辑');
  }

  const body = await readJsonBody(req);
  const edits = Array.isArray(body.edits) ? body.edits : [];
  if (edits.length === 0) {
    sendJson(res, 200, { ok: true, unchanged: true, version: item.versions || 1, item: enrichItem(item) });
    return;
  }

  const parsedOrig = await parseXlsxFile(filePath);
  const editsBySheetTarget = new Map();
  for (const ed of edits) {
    const sIdx = Number(ed.sheetIndex);
    const sh = parsedOrig.sheets[sIdx];
    if (!sh || !sh.target) continue;
    if (!editsBySheetTarget.has(sh.target)) editsBySheetTarget.set(sh.target, []);
    editsBySheetTarget.get(sh.target).push(ed);
  }
  if (editsBySheetTarget.size === 0) {
    throw new HttpError(400, '未找到可保存的有效工作表修改');
  }

  const workDir = path.join(os.tmpdir(), `vault_xlsx_${item.id}_${process.pid}_${Date.now()}`);
  const outXlsx = `${workDir}.xlsx`;
  try {
    fs.mkdirSync(workDir, { recursive: true });
    if (IS_WIN) {
      const zipCopy = `${workDir}_src.zip`;
      copyFileSmart(filePath, zipCopy);
      await execFileAsync('powershell.exe', [
        '-NoProfile', '-NonInteractive', '-Command',
        'Expand-Archive -LiteralPath $env:VAULT_ZIP_IN -DestinationPath $env:VAULT_ZIP_OUT -Force'
      ], { env: { ...process.env, VAULT_ZIP_IN: zipCopy, VAULT_ZIP_OUT: workDir }, timeout: 20000 });
      try { fs.rmSync(zipCopy, { force: true }); } catch (_) {}
    } else {
      await execFileAsync('/usr/bin/unzip', ['-oq', filePath, '-d', workDir], { timeout: 15000 });
    }

    for (const [relTarget, sheetEdits] of editsBySheetTarget.entries()) {
      const sheetFullPath = resolveInside(workDir, relTarget);
      if (!fs.existsSync(sheetFullPath)) continue;
      const xml = fs.readFileSync(sheetFullPath, 'utf8');
      const nextXml = patchXlsxSheetXml(xml, sheetEdits);
      fs.writeFileSync(sheetFullPath, nextXml, 'utf8');
    }

    if (IS_WIN) {
      const outZip = `${workDir}_out.zip`;
      await execFileAsync('powershell.exe', [
        '-NoProfile', '-NonInteractive', '-Command',
        'Add-Type -AssemblyName System.IO.Compression.FileSystem; [System.IO.Compression.ZipFile]::CreateFromDirectory($env:VAULT_ZIP_SRC, $env:VAULT_ZIP_DST)'
      ], { env: { ...process.env, VAULT_ZIP_SRC: workDir, VAULT_ZIP_DST: outZip }, timeout: 25000 });
      fs.renameSync(outZip, outXlsx);
    } else {
      await execFileAsync('/usr/bin/zip', ['-qr', outXlsx, '.'], { cwd: workDir, timeout: 20000 });
    }

    // 落盘前完整性自检：重新解析确认生成的工作簿 100% 合法可读
    const verified = await parseXlsxFile(outXlsx);
    const newBuf = fs.readFileSync(outXlsx);
    const newHash = crypto.createHash('sha256').update(newBuf).digest('hex');

    if (newHash === item.hash) {
      sendJson(res, 200, { ok: true, unchanged: true, version: item.versions || 1, sheets: verified.sheets, item: enrichItem(item) });
      return;
    }

    ensureInitialSnapshot(item, filePath);
    const nextV = (Number(item.versions) || 1) + 1;
    const now = Date.now();
    const vPath = getVersionPath(item.id, nextV);
    fs.mkdirSync(getVersionsDir(item.id), { recursive: true });

    const prevHash = item.hash;
    const prevSize = item.size;
    writeFileAtomicSync(filePath, newBuf);
    writeFileAtomicSync(vPath, newBuf);

    item.size = newBuf.length;
    item.hash = newHash;
    item.updatedAt = now;
    item.versions = nextV;
    item.history = Array.isArray(item.history) ? item.history : [];
    item.history.push({ v: nextV, size: newBuf.length, hash: newHash, at: now });
    pruneOldVersions(item);

    const syncRes = syncContentToDesktop(item, newBuf, prevHash, prevSize);
    removeThumbForId(item.id);
    syncRevision++;
    scheduleSaveIndex();

    sendJson(res, 200, {
      ok: true,
      unchanged: false,
      version: nextV,
      syncedDesktop: syncRes.synced,
      syncedPath: syncRes.displayPath,
      sheets: verified.sheets,
      item: enrichItem(item)
    });
  } finally {
    try { fs.rmSync(workDir, { recursive: true, force: true }); } catch (_) {}
    try { fs.rmSync(outXlsx, { force: true }); } catch (_) {}
  }
}

// 9. GET /api/versions?id=
function handleVersions(req, res, urlObj) {
  const id = urlObj.searchParams.get('id') || '';
  const item = findItemOrThrow(id);
  const history = Array.isArray(item.history) ? item.history : [];
  const list = history
    .slice()
    .sort((a, b) => b.v - a.v)
    .map((h) => ({
      ...h,
      isCurrent: h.v === item.versions
    }));
  sendJson(res, 200, {
    ok: true,
    id: item.id,
    name: item.name,
    currentVersion: item.versions,
    versions: list
  });
}

// 10. GET /api/version-content?id=&v=
function handleVersionContent(req, res, urlObj) {
  const id = urlObj.searchParams.get('id') || '';
  const vRaw = urlObj.searchParams.get('v') || '';
  const v = Number(vRaw);
  const item = findItemOrThrow(id);
  const vPath = getVersionPath(item.id, v);

  let targetPath = vPath;
  if (!fs.existsSync(targetPath)) {
    // 若恰好查看当前版本且尚未生成快照，回退到主文件
    if (v === item.versions) {
      targetPath = getItemFilePath(item);
    }
  }
  if (!fs.existsSync(targetPath)) {
    throw new HttpError(404, `版本 v${v} 快照不存在`);
  }

  const stat = fs.statSync(targetPath);
  if (stat.size > MAX_EDIT_BYTES) {
    throw new HttpError(413, '该版本文件超过 4MB，无法在线读取文本');
  }
  const content = fs.readFileSync(targetPath, 'utf8');
  sendJson(res, 200, {
    ok: true,
    id: item.id,
    v,
    size: stat.size,
    content
  });
}

// 11. POST /api/revert?id=
async function handleRevert(req, res, urlObj) {
  const id = urlObj.searchParams.get('id') || '';
  const item = findItemOrThrow(id);
  const body = await readJsonBody(req);
  const targetV = Number(body.v);
  const targetPath = getVersionPath(item.id, targetV);

  if (!fs.existsSync(targetPath)) {
    throw new HttpError(404, `目标版本 v${targetV} 不存在`);
  }

  const filePath = getItemFilePath(item);
  ensureInitialSnapshot(item, filePath);

  // 防丢保障：如果磁盘上当前正文与最新快照不一致（例如被外部编辑器改动过），先把当前正文存为新版本
  if (fs.existsSync(filePath)) {
    const currentBuf = fs.readFileSync(filePath);
    const currentHash = hashBuffer(currentBuf);
    const latestHist = item.history[item.history.length - 1];
    if (!latestHist || latestHist.hash !== currentHash) {
      const backupV = (Number(item.versions) || 1) + 1;
      const backupPath = getVersionPath(item.id, backupV);
      writeFileAtomicSync(backupPath, currentBuf);
      item.versions = backupV;
      item.history.push({
        v: backupV,
        size: currentBuf.length,
        hash: currentHash,
        at: Date.now()
      });
    }
  }

  // 读取目标旧版本内容并写入为新的最新版本（例：v4 退回 v1 -> 版本数变为 v5，任何历史不丢失）
  const restoredBuf = fs.readFileSync(targetPath);
  const restoredHash = hashBuffer(restoredBuf);
  const nextV = (Number(item.versions) || 1) + 1;
  const now = Date.now();
  const nextVPath = getVersionPath(item.id, nextV);

  writeFileAtomicSync(filePath, restoredBuf);
  writeFileAtomicSync(nextVPath, restoredBuf);

  const prevHash = item.hash;
  const prevSize = item.size;
  item.size = restoredBuf.length;
  item.hash = restoredHash;
  item.updatedAt = now;
  item.versions = nextV;
  item.history.push({
    v: nextV,
    size: restoredBuf.length,
    hash: restoredHash,
    at: now,
    revertedFrom: targetV
  });
  pruneOldVersions(item);
  const syncRes = syncContentToDesktop(item, restoredBuf, prevHash, prevSize);
  removeThumbForId(item.id);
  syncRevision++;

  scheduleSaveIndex();
  const isSpreadsheet = isXlsxEditable(item.ext || getExt(item.name));
  sendJson(res, 200, {
    ok: true,
    version: nextV,
    revertedFrom: targetV,
    isSpreadsheet,
    syncedDesktop: syncRes.synced,
    syncedPath: syncRes.displayPath,
    content: isSpreadsheet ? '' : restoredBuf.toString('utf8'),
    item: enrichItem(item)
  });
}

// 12. POST /api/rename?id=
async function handleRename(req, res, urlObj) {
  const id = urlObj.searchParams.get('id') || '';
  const item = findItemOrThrow(id);
  const body = await readJsonBody(req);
  let inputName = sanitizeFilename(body.name || '');
  if (!inputName) {
    throw new HttpError(400, '新文件名不能为空');
  }

  // 应用程序仅重命名 Vault 中的显示名称，绝不改名真实系统 .app 包
  if (item.kind === 'app') {
    const cleanAppName = inputName.replace(/\.app$/i, '').trim();
    if (!cleanAppName) throw new HttpError(400, '应用名称不能为空');
    if (cleanAppName === item.name) {
      sendJson(res, 200, { ok: true, unchanged: true, item: enrichItem(item) });
      return;
    }
    item.name = cleanAppName;
    item.updatedAt = Date.now();
    scheduleSaveIndex();
    sendJson(res, 200, { ok: true, syncedDesktop: false, syncedPath: '', item: enrichItem(item) });
    return;
  }

  // 保留原扩展名
  const origExt = item.ext || getExt(item.name);
  let newName = inputName;
  if (origExt) {
    const suffix = `.${origExt}`;
    if (!newName.toLowerCase().endsWith(suffix.toLowerCase())) {
      // 如果用户把带其他后缀的名称填进来，或只填了主名，强制追加原扩展名
      const baseOnly = newName.replace(/\.+$/, '');
      newName = `${baseOnly}${suffix}`;
    } else {
      // 保持扩展名大小写统一
      newName = newName.slice(0, newName.length - suffix.length) + suffix;
    }
  }

  if (newName === item.name) {
    sendJson(res, 200, { ok: true, unchanged: true, item: enrichItem(item) });
    return;
  }

  const oldPath = getItemFilePath(item);
  const dir = getItemDir(item.id);
  const newPath = resolveInside(dir, newName);

  if (fs.existsSync(oldPath)) {
    fs.renameSync(oldPath, newPath);
  }

  const syncRes = syncRenameToDesktop(item, newName);
  item.name = newName;
  item.updatedAt = Date.now();
  // 合并新文件名推断出的智能标签（保留已有标签）
  const mergedTags = new Set(Array.isArray(item.tags) ? item.tags : []);
  for (const t of inferSmartTags(newName)) mergedTags.add(t);
  item.tags = Array.from(mergedTags);
  removeThumbForId(item.id);
  syncRevision++;

  scheduleSaveIndex();
  sendJson(res, 200, {
    ok: true,
    syncedDesktop: syncRes.synced,
    syncedPath: syncRes.displayPath,
    item: enrichItem(item)
  });
}

// 13. POST /api/meta?id=
async function handleMeta(req, res, urlObj) {
  const id = urlObj.searchParams.get('id') || '';
  const item = findItemOrThrow(id);
  const body = await readJsonBody(req);

  if (typeof body.starred === 'boolean') {
    item.starred = body.starred;
  }
  if (typeof body.note === 'string') {
    item.note = body.note.slice(0, 5000);
  }
  if (typeof body.suiteKey === 'string') {
    item.suiteKey = body.suiteKey.trim().slice(0, 64);
  }
  if (Array.isArray(body.tags)) {
    const clean = [];
    const seen = new Set();
    for (const raw of body.tags) {
      const t = String(raw || '').trim().slice(0, 32);
      if (t && !seen.has(t)) {
        seen.add(t);
        clean.push(t);
      }
    }
    item.tags = clean;
  }

  scheduleSaveIndex();
  sendJson(res, 200, { ok: true, item: enrichItem(item) });
}

// 14. POST /api/trash
async function handleTrash(req, res) {
  const body = await readJsonBody(req);
  const ids = Array.isArray(body.ids) ? body.ids : [];
  const now = Date.now();
  const moved = [];
  for (const id of ids) {
    assertSafeId(id);
    const item = libraryItems.find((x) => x.id === id);
    if (item && !item.trashed) {
      item.trashed = true;
      item.trashedAt = now;
      moved.push(id);
    }
  }
  if (moved.length > 0) scheduleSaveIndex();
  sendJson(res, 200, { ok: true, count: moved.length, ids: moved });
}

// 15. POST /api/restore
async function handleRestore(req, res) {
  const body = await readJsonBody(req);
  const ids = Array.isArray(body.ids) ? body.ids : [];
  const restored = [];
  for (const id of ids) {
    assertSafeId(id);
    const item = libraryItems.find((x) => x.id === id);
    if (item && item.trashed) {
      item.trashed = false;
      item.trashedAt = null;
      restored.push(id);
    }
  }
  if (restored.length > 0) scheduleSaveIndex();
  sendJson(res, 200, { ok: true, count: restored.length, ids: restored });
}

// 16. POST /api/purge
async function handlePurge(req, res) {
  const body = await readJsonBody(req);
  const ids = Array.isArray(body.ids) ? body.ids : [];
  const idSet = new Set();
  for (const id of ids) {
    assertSafeId(id);
    idSet.add(id);
  }

  const purged = [];
  const remaining = [];
  for (const item of libraryItems) {
    if (idSet.has(item.id)) {
      // 只删除 vault-store/ 下的文件与缩略图，绝不触碰 ~/Desktop
      const itemDir = getItemDir(item.id);
      if (fs.existsSync(itemDir)) {
        fs.rmSync(itemDir, { recursive: true, force: true });
      }
      removeThumbForId(item.id);
      purged.push(item.id);
    } else {
      remaining.push(item);
    }
  }

  libraryItems = remaining;
  if (purged.length > 0) scheduleSaveIndex();
  sendJson(res, 200, { ok: true, count: purged.length, ids: purged });
}

// 17. POST /api/clear
async function handleClear(req, res) {
  const body = await readJsonBody(req);
  const scope = body.scope === 'trash' ? 'trash' : body.scope === 'all' ? 'all' : '';
  if (!scope) {
    throw new HttpError(400, 'scope 必须为 "all" 或 "trash"');
  }

  let removedCount = 0;
  if (scope === 'trash') {
    const remaining = [];
    for (const item of libraryItems) {
      if (item.trashed) {
        const itemDir = getItemDir(item.id);
        if (fs.existsSync(itemDir)) {
          fs.rmSync(itemDir, { recursive: true, force: true });
        }
        removeThumbForId(item.id);
        removedCount++;
      } else {
        remaining.push(item);
      }
    }
    libraryItems = remaining;
  } else {
    // scope === 'all': 只清理 vault-store/files、vault-store/.thumbs 和虚拟目录树，绝不触碰 ~/Desktop
    removedCount = libraryItems.length;
    libraryItems = [];
    libraryFolders = [];
    scheduleSaveFolders();
    if (fs.existsSync(FILES_DIR)) {
      for (const ent of fs.readdirSync(FILES_DIR)) {
        const target = resolveInside(FILES_DIR, ent);
        fs.rmSync(target, { recursive: true, force: true });
      }
    }
    if (fs.existsSync(THUMBS_DIR)) {
      for (const ent of fs.readdirSync(THUMBS_DIR)) {
        const target = resolveInside(THUMBS_DIR, ent);
        fs.rmSync(target, { recursive: true, force: true });
      }
    }
  }

  scheduleSaveIndex();
  sendJson(res, 200, { ok: true, scope, removedCount });
}

// 18. POST /api/sync-to-desktop
async function handleSyncToDesktop(req, res) {
  const body = await readJsonBody(req);
  const ids = Array.isArray(body.ids) ? body.ids : [];
  if (ids.length === 0) {
    throw new HttpError(400, '请选择要同步到桌面的文件');
  }

  let subDir = typeof body.dir === 'string' ? body.dir.trim() : '';
  subDir = subDir.replace(/\\/g, '/').replace(/^\/+|\/+$/g, '');
  let targetDir = DESKTOP_DIR;
  if (subDir) {
    targetDir = resolveInside(DESKTOP_DIR, subDir);
  }
  fs.mkdirSync(targetDir, { recursive: true });

  const dateTag = formatDateCompact();
  const results = [];
  const errors = [];

  for (const id of ids) {
    try {
      const item = findItemOrThrow(id);
      const srcPath = getItemFilePath(item);
      if (!fs.existsSync(srcPath)) {
        errors.push({ id, name: item.name, error: '库内文件缺失' });
        continue;
      }

      const safeName = sanitizeFilename(item.name);
      const extDot = safeName.lastIndexOf('.');
      const baseName = extDot > 0 ? safeName.slice(0, extDot) : safeName;
      const extWithDot = extDot > 0 ? safeName.slice(extDot) : '';

      let finalName = safeName;
      let destPath = resolveInside(targetDir, finalName);
      let renamed = false;

      // 同名文件自动加日期后缀，绝不覆盖桌面已有文件
      if (fs.existsSync(destPath)) {
        renamed = true;
        finalName = `${baseName}_${dateTag}${extWithDot}`;
        destPath = resolveInside(targetDir, finalName);
        let seq = 2;
        while (fs.existsSync(destPath)) {
          finalName = `${baseName}_${dateTag}_${seq}${extWithDot}`;
          destPath = resolveInside(targetDir, finalName);
          seq++;
        }
      }

      copyFileSmart(srcPath, destPath);
      const relOut = path.relative(DESKTOP_DIR, destPath).replace(/\\/g, '/');
      const dStat = fs.statSync(destPath);
      item.syncedAt = Date.now();
      item.syncedTo = relOut;
      item.desktopIno = dStat.ino;
      item.desktopMtime = dStat.mtimeMs;

      results.push({
        id: item.id,
        name: item.name,
        finalName,
        targetPath: destPath,
        relPath: relOut,
        renamed
      });
    } catch (err) {
      errors.push({ id, error: err.message || '同步失败' });
    }
  }

  if (results.length > 0) {
    scheduleSaveIndex();
  }

  sendJson(res, 200, {
    ok: true,
    count: results.length,
    results,
    errors
  });
}

async function launchTargetOS(targetPath) {
  if (IS_MAC) {
    await execFileAsync('open', [targetPath]);
  } else if (IS_WIN) {
    const child = spawn('cmd.exe', ['/c', 'start', '""', targetPath], {
      detached: true,
      windowsHide: true,
      stdio: 'ignore'
    });
    child.unref();
  } else {
    const child = spawn('xdg-open', [targetPath], { detached: true, stdio: 'ignore' });
    child.unref();
  }
}

async function revealTargetOS(targetPath) {
  if (IS_MAC) {
    await execFileAsync('open', ['-R', targetPath]);
  } else if (IS_WIN) {
    const child = spawn('explorer.exe', [`/select,${targetPath}`], {
      detached: true,
      stdio: 'ignore'
    });
    child.unref();
  } else {
    const child = spawn('xdg-open', [path.dirname(targetPath)], { detached: true, stdio: 'ignore' });
    child.unref();
  }
}

// 19. POST /api/open
async function handleOpen(req, res, urlObj) {
  const body = await readJsonBody(req);
  const id = body.id || urlObj.searchParams.get('id') || '';
  const item = findItemOrThrow(id);
  if (item.kind === 'app') {
    if (!item.appPath || !fs.existsSync(item.appPath)) {
      throw new HttpError(404, '应用程序已移动或不存在：' + (item.appPath || item.name));
    }
    await launchTargetOS(item.appPath);
    sendJson(res, 200, { ok: true, id: item.id, launched: true, appName: item.name });
    return;
  }
  const filePath = getItemFilePath(item);
  if (!fs.existsSync(filePath)) {
    throw new HttpError(404, '文件不存在');
  }
  await launchTargetOS(filePath);
  sendJson(res, 200, { ok: true, id: item.id });
}

// 20. POST /api/reveal
async function handleReveal(req, res, urlObj) {
  const body = await readJsonBody(req);
  const id = body.id || urlObj.searchParams.get('id') || '';
  const item = findItemOrThrow(id);
  if (item.kind === 'app') {
    if (!item.appPath || !fs.existsSync(item.appPath)) {
      throw new HttpError(404, '应用程序不存在');
    }
    await revealTargetOS(item.appPath);
    sendJson(res, 200, { ok: true, id: item.id });
    return;
  }
  const filePath = getItemFilePath(item);
  if (!fs.existsSync(filePath)) {
    throw new HttpError(404, '文件不存在');
  }
  await revealTargetOS(filePath);
  sendJson(res, 200, { ok: true, id: item.id });
}

// 21. POST /api/clean-thumbs
function handleCleanThumbs(req, res) {
  let removedCount = 0;
  cachedThumbCountAt = 0;
  if (fs.existsSync(THUMBS_DIR)) {
    for (const ent of fs.readdirSync(THUMBS_DIR)) {
      const target = resolveInside(THUMBS_DIR, ent);
      try {
        fs.rmSync(target, { recursive: true, force: true });
        removedCount++;
      } catch (_) {}
    }
  }
  sendJson(res, 200, { ok: true, removedCount });
}

// 22. 嵌套虚拟文件夹管理 API（创建 / 路径补齐 / 重命名 / 移动 / 删除 / 批量移动文件）
async function handleCreateFolder(req, res) {
  const body = await readJsonBody(req);
  const parentId = body.parentId && findFolderById(body.parentId) ? body.parentId : null;
  if (typeof body.path === 'string' && body.path.trim()) {
    const leaf = ensureFolderPath(body.path, parentId);
    if (!leaf) throw new HttpError(400, '文件夹路径无效');
    sendJson(res, 200, { ok: true, folder: leaf, folders: libraryFolders });
    return;
  }
  const name = sanitizeFolderName(body.name);
  if (!name) throw new HttpError(400, '文件夹名称不能为空');
  const dup = libraryFolders.find(
    (f) => (f.parentId || null) === parentId && f.name.toLowerCase() === name.toLowerCase()
  );
  if (dup) throw new HttpError(409, `同级目录下已存在「${name}」`);

  const color = typeof body.color === 'string' && /^#[0-9a-fA-F]{3,8}$/.test(body.color.trim())
    ? body.color.trim()
    : inferFolderColorByName(name);
  const folder = {
    id: 'fld_' + crypto.randomBytes(6).toString('hex'),
    name,
    parentId,
    color,
    createdAt: Date.now()
  };
  libraryFolders.push(folder);
  scheduleSaveFolders();
  sendJson(res, 200, { ok: true, folder, folders: libraryFolders });
}

async function handleRenameFolder(req, res, urlObj) {
  const id = urlObj.searchParams.get('id') || '';
  const folder = findFolderById(id);
  if (!folder) throw new HttpError(404, '文件夹不存在');
  const body = await readJsonBody(req);
  if (body.name !== undefined) {
    const name = sanitizeFolderName(body.name);
    if (!name) throw new HttpError(400, '文件夹名称不能为空');
    const dup = libraryFolders.find(
      (f) => f.id !== folder.id && (f.parentId || null) === (folder.parentId || null) && f.name.toLowerCase() === name.toLowerCase()
    );
    if (dup) throw new HttpError(409, `同级目录下已存在「${name}」`);
    folder.name = name;
    folder.color = inferFolderColorByName(name);
  }
  if (typeof body.color === 'string' && /^#[0-9a-fA-F]{3,8}$/.test(body.color.trim())) {
    folder.color = body.color.trim();
  }
  if (typeof body.starred === 'boolean') {
    folder.starred = body.starred;
  }
  scheduleSaveFolders();
  sendJson(res, 200, { ok: true, folder, folders: libraryFolders });
}

async function handleMoveFolder(req, res, urlObj) {
  const id = urlObj.searchParams.get('id') || '';
  const folder = findFolderById(id);
  if (!folder) throw new HttpError(404, '文件夹不存在');
  const body = await readJsonBody(req);
  const nextParentId = body.parentId ? String(body.parentId) : null;
  if (nextParentId) {
    if (!findFolderById(nextParentId)) throw new HttpError(404, '目标父文件夹不存在');
    if (nextParentId === folder.id || isDescendantFolder(nextParentId, folder.id)) {
      throw new HttpError(400, '不能将文件夹移动到自身或其子文件夹内');
    }
  }
  folder.parentId = nextParentId;
  scheduleSaveFolders();
  sendJson(res, 200, { ok: true, folder, folders: libraryFolders });
}

async function handleDeleteFolder(req, res, urlObj) {
  const id = urlObj.searchParams.get('id') || '';
  const folder = findFolderById(id);
  if (!folder) throw new HttpError(404, '文件夹不存在');
  const parentId = folder.parentId || null;

  // 子文件夹与该目录内文件安全上移至父级目录（绝不误删用户文件）
  for (const child of libraryFolders) {
    if (child.parentId === folder.id) {
      child.parentId = parentId;
    }
  }
  let movedFiles = 0;
  for (const item of libraryItems) {
    if (item.folderId === folder.id) {
      item.folderId = parentId;
      movedFiles++;
    }
  }
  libraryFolders = libraryFolders.filter((f) => f.id !== folder.id);
  scheduleSaveFolders();
  if (movedFiles > 0) scheduleSaveIndex();
  sendJson(res, 200, { ok: true, id: folder.id, movedFiles, folders: libraryFolders });
}

async function handleMoveFiles(req, res) {
  const body = await readJsonBody(req);
  const ids = Array.isArray(body.ids) ? body.ids : [];
  if (ids.length === 0) throw new HttpError(400, '请选择要移动的文件');
  const folderId = body.folderId ? String(body.folderId) : null;
  if (folderId && !findFolderById(folderId)) {
    throw new HttpError(404, '目标文件夹不存在');
  }
  let moved = 0;
  for (const id of ids) {
    const it = libraryItems.find((x) => x.id === id);
    if (it) {
      it.folderId = folderId;
      it.updatedAt = Date.now();
      moved++;
    }
  }
  if (moved > 0) scheduleSaveIndex();
  sendJson(res, 200, { ok: true, moved, folderId });
}

// 22.5 智能分类建夹（按文件格式 MP3/WAV/JPG/PNG/MP4 + 男声/女声/男性/女性/场景自动创建子文件夹）
const AUTO_ORG_SUB_COLORS = {
  '测试音频': '#06b6d4',
  '测试图片': '#818cf8',
  '测试视频': '#f43f5e',
  'MP3': '#38bdf8',
  'WAV': '#14b8a6',
  'M4A': '#a855f7',
  'FLAC': '#f59e0b',
  'JPG': '#6366f1',
  'JPEG': '#6366f1',
  'PNG': '#ec4899',
  'WEBP': '#10b981',
  'MP4': '#f43f5e',
  'MOV': '#fb923c',
  '男声': '#3b82f6',
  '男性': '#3b82f6',
  '女声': '#ec4899',
  '女性': '#ec4899',
  '批测30人音色': '#a855f7',
  '新增30形象': '#a855f7',
  '自动化与接口语音': '#10b981',
  '边界与质检样本': '#f59e0b',
  '其他数字人音色': '#818cf8'
};

const PERSON20_GENDER_HINT = {
  '01': 'male', '02': 'male', '03': 'male', '04': 'female', '05': 'female',
  '06': 'male', '07': 'male', '08': 'male', '09': 'female', '10': 'male',
  '11': 'female', '12': 'female', '13': 'female', '14': 'female', '15': 'female',
  '16': 'female', '17': 'female', '18': 'female', '19': 'female', '20': 'female'
};

const PREFIX_GENDER_HINT = {
  '01': 'female', '02': 'female', '03': 'male', '04': 'male', '06': 'male', '07': 'male',
  '08': 'female', '09': 'female', '12': 'male', '17': 'female', '18': 'female',
  '22': 'female', '24': 'female', '25': 'female', '26': 'female', '27': 'female'
};

function getFolderAncestorNames(folderId) {
  const names = [];
  let cur = findFolderById(folderId);
  let guard = 0;
  while (cur && guard++ < 24) {
    names.push(cur.name);
    cur = cur.parentId ? findFolderById(cur.parentId) : null;
  }
  return names;
}

function getSubtreeFolderIds(rootId) {
  const set = new Set([rootId]);
  let changed = true;
  while (changed) {
    changed = false;
    for (const f of libraryFolders) {
      if (f.parentId && set.has(f.parentId) && !set.has(f.id)) {
        set.add(f.id);
        changed = true;
      }
    }
  }
  return set;
}

function detectMediaKind(item) {
  const ext = (item.ext || getExt(item.name)).toLowerCase();
  if (CATEGORY_EXT_MAP['音频'].has(ext)) return 'audio';
  if (CATEGORY_EXT_MAP['图片'].has(ext)) return 'image';
  if (CATEGORY_EXT_MAP['视频'].has(ext)) return 'video';
  return 'other';
}

function detectItemGender(item, kind, ancestorNames, dynamicPersonGender) {
  const name = String(item.name || '');
  const note = String(item.note || '');
  const text = `${name} ${note}`;
  const hasFemaleAnc = ancestorNames.some((n) => n === '女性' || n === '女声');
  const hasMaleAnc = ancestorNames.some((n) => n === '男性' || n === '男声');

  if (/(?:^|[^a-z])female(?:[^a-z]|$)|女声|女性|女主播|李姐|苏瑶|婷婷/i.test(text)) return 'female';
  if (/(?:^|[^a-z])male(?:[^a-z]|$)|男声|男性|老张/i.test(text)) return 'male';

  const m20 = name.match(/(?:批测20人_音色_|PERSON-)(\d{2})/i);
  if (m20) {
    const code = m20[1];
    if (dynamicPersonGender[code]) return dynamicPersonGender[code];
    if (PERSON20_GENDER_HINT[code]) return PERSON20_GENDER_HINT[code];
  }
  if (kind === 'audio') {
    const mdh = name.match(/^数字人音色_(\d{2})_/);
    if (mdh && PREFIX_GENDER_HINT[mdh[1]]) return PREFIX_GENDER_HINT[mdh[1]];
  }
  if (hasFemaleAnc) return 'female';
  if (hasMaleAnc) return 'male';
  return '';
}

function ensureAutoChildFolder(parentId, name) {
  const existing = libraryFolders.find(
    (f) => (f.parentId || null) === (parentId || null) && f.name.toLowerCase() === name.toLowerCase()
  );
  if (existing) {
    if (AUTO_ORG_SUB_COLORS[name]) existing.color = AUTO_ORG_SUB_COLORS[name];
    return existing;
  }
  const color = AUTO_ORG_SUB_COLORS[name] || FOLDER_PALETTE[libraryFolders.length % FOLDER_PALETTE.length];
  const f = {
    id: 'fld_' + crypto.randomBytes(6).toString('hex'),
    name,
    parentId: parentId || null,
    color,
    createdAt: Date.now()
  };
  libraryFolders.push(f);
  return f;
}

function pruneEmptySubfolders(rootId) {
  let removed = 0;
  let changed = true;
  while (changed) {
    changed = false;
    const subSet = getSubtreeFolderIds(rootId);
    for (const fid of Array.from(subSet)) {
      if (fid === rootId) continue;
      const hasChildFolder = libraryFolders.some((f) => f.parentId === fid);
      const hasDirectFile = libraryItems.some((it) => !it.trashed && it.folderId === fid);
      if (!hasChildFolder && !hasDirectFile) {
        libraryFolders = libraryFolders.filter((f) => f.id !== fid);
        removed++;
        changed = true;
      }
    }
  }
  return removed;
}

function computeAutoPathForItem(item, kind, mode, ancestorNames, dynamicPersonGender) {
  const extRaw = (item.ext || getExt(item.name) || 'OTHER').toUpperCase();
  const extLabel = extRaw === 'JPEG' ? 'JPG' : extRaw;
  const gender = detectItemGender(item, kind, ancestorNames, dynamicPersonGender);
  const name = String(item.name || '');

  if (mode === 'format') {
    return [extLabel];
  }

  if (kind === 'audio') {
    const voiceLabel = gender === 'male' ? '男声' : (gender === 'female' ? '女声' : '');
    let sceneLabel = voiceLabel;
    if (!sceneLabel) {
      if (/^批测30人_音色_/.test(name)) sceneLabel = '批测30人音色';
      else if (/边界|质检|异常|超限|格式_/.test(name)) sceneLabel = '边界与质检样本';
      else if (/自动化语音|接口音频|基础样本/.test(name)) sceneLabel = '自动化与接口语音';
      else sceneLabel = '其他数字人音色';
    }
    if (mode === 'gender') {
      return [sceneLabel];
    }
    if (extLabel === 'M4A' || extLabel === 'FLAC') {
      return [extLabel];
    }
    return [extLabel, sceneLabel];
  }

  if (kind === 'image') {
    let subLabel = gender === 'male' ? '男性' : (gender === 'female' ? '女性' : '');
    if (!subLabel) {
      if (/PERSON30-/i.test(name) || ancestorNames.includes('新增30形象')) subLabel = '新增30形象';
      else subLabel = '其他图片';
    }
    if (mode === 'gender') return [subLabel];
    return [extLabel, subLabel];
  }

  if (kind === 'video') {
    const subLabel = gender === 'male' ? '男性' : (gender === 'female' ? '女性' : '其他视频');
    if (mode === 'gender') return [subLabel];
    return [extLabel, subLabel];
  }

  return [extLabel];
}

async function handleAutoOrganizeFolders(req, res) {
  const body = await readJsonBody(req);
  const mode = (body.mode === 'format' || body.mode === 'gender') ? body.mode : 'format-attr';
  const scope = body.scope === 'all-media' ? 'all-media' : 'folder';
  const keepOnlyThreeMediaRoots = Boolean(body.keepOnlyThreeMediaRoots);

  // 动态提取库内已标注的 PERSON-XX 性别映射
  const dynamicPersonGender = {};
  for (const it of libraryItems) {
    if (it.trashed) continue;
    const m = String(it.name || '').match(/PERSON-(\d{2})_(male|female)(?:[^a-z]|$)/i);
    if (m) dynamicPersonGender[m[1]] = m[2].toLowerCase();
  }

  // 先缓存所有文件的当前祖先文件夹名，便于继承既有「男性/女性/新增30形象」归属
  const itemAncMap = new Map();
  for (const it of libraryItems) {
    if (!it.trashed) {
      itemAncMap.set(it.id, it.folderId ? getFolderAncestorNames(it.folderId) : []);
    }
  }

  let organizedFiles = 0;
  const touchedRoots = new Set();

  if (scope === 'all-media') {
    const rootAudio = ensureAutoChildFolder(null, '测试音频');
    const rootImage = ensureAutoChildFolder(null, '测试图片');
    const rootVideo = ensureAutoChildFolder(null, '测试视频');
    const keepRootIds = new Set([rootAudio.id, rootImage.id, rootVideo.id]);
    touchedRoots.add(rootAudio.id);
    touchedRoots.add(rootImage.id);
    touchedRoots.add(rootVideo.id);

    for (const it of libraryItems) {
      if (it.trashed) continue;
      const kind = detectMediaKind(it);
      if (kind !== 'audio' && kind !== 'image' && kind !== 'video') continue;
      const rootFolder = kind === 'audio' ? rootAudio : (kind === 'image' ? rootImage : rootVideo);
      const parts = computeAutoPathForItem(it, kind, mode, itemAncMap.get(it.id) || [], dynamicPersonGender);
      let parentId = rootFolder.id;
      for (const seg of parts) {
        parentId = ensureAutoChildFolder(parentId, seg).id;
      }
      it.folderId = parentId;
      organizedFiles++;
    }

    if (keepOnlyThreeMediaRoots) {
      // 仅保留 测试音频 / 测试图片 / 测试视频 三个主文件夹；非媒体目录解除文件夹关联但绝不删除任何文件
      const allowedFolderIds = new Set();
      for (const rid of keepRootIds) {
        for (const fid of getSubtreeFolderIds(rid)) allowedFolderIds.add(fid);
      }
      for (const it of libraryItems) {
        if (it.folderId && !allowedFolderIds.has(it.folderId)) {
          it.folderId = null;
        }
      }
      libraryFolders = libraryFolders.filter((f) => allowedFolderIds.has(f.id));
    }
  } else {
    const folderId = String(body.folderId || '');
    const targetFolder = findFolderById(folderId);
    if (!targetFolder) throw new HttpError(404, '目标文件夹不存在');
    touchedRoots.add(targetFolder.id);
    const subIds = getSubtreeFolderIds(targetFolder.id);

    for (const it of libraryItems) {
      if (it.trashed || !it.folderId || !subIds.has(it.folderId)) continue;
      const kind = detectMediaKind(it);
      const parts = computeAutoPathForItem(it, kind, mode, itemAncMap.get(it.id) || [], dynamicPersonGender);
      let parentId = targetFolder.id;
      for (const seg of parts) {
        parentId = ensureAutoChildFolder(parentId, seg).id;
      }
      it.folderId = parentId;
      organizedFiles++;
    }
  }

  let prunedFolders = 0;
  for (const rid of touchedRoots) {
    prunedFolders += pruneEmptySubfolders(rid);
  }

  syncRevision++;
  scheduleSaveFolders();
  scheduleSaveIndex();

  sendJson(res, 200, {
    ok: true,
    scope,
    mode,
    organizedFiles,
    prunedFolders,
    folders: libraryFolders
  });
}

// 23. 测试文档链路映射 API（GET /api/relations?id= & POST /api/links）
function handleRelations(req, res, urlObj) {
  const id = urlObj.searchParams.get('id') || '';
  const item = findItemOrThrow(id);
  const rel = computeItemRelations(item);
  sendJson(res, 200, { ok: true, ...rel });
}

async function handleLinks(req, res) {
  const body = await readJsonBody(req);
  const sourceId = String(body.sourceId || '');
  const targetId = String(body.targetId || '');
  const action = body.action === 'remove' ? 'remove' : 'add';
  if (!sourceId || !targetId || sourceId === targetId) {
    throw new HttpError(400, '请选择有效的两个不同文件进行关联');
  }
  const src = findItemOrThrow(sourceId);
  const dst = findItemOrThrow(targetId);
  src.links = Array.isArray(src.links) ? src.links : [];
  dst.links = Array.isArray(dst.links) ? dst.links : [];

  if (action === 'add') {
    if (!src.links.includes(dst.id)) src.links.push(dst.id);
    if (!dst.links.includes(src.id)) dst.links.push(src.id);
  } else {
    src.links = src.links.filter((x) => x !== dst.id);
    dst.links = dst.links.filter((x) => x !== src.id);
  }

  syncRevision++;
  scheduleSaveIndex();
  sendJson(res, 200, {
    ok: true,
    action,
    relations: computeItemRelations(src)
  });
}

async function handleSyncConfig(req, res) {
  const body = await readJsonBody(req);
  if (typeof body.enabled === 'boolean') {
    twoWaySyncEnabled = body.enabled;
  }
  if (twoWaySyncEnabled) {
    runDesktopToVaultSyncPass();
  }
  sendJson(res, 200, { ok: true, twoWaySyncEnabled, syncRevision });
}

// 批量重新匹配库内未关联的电脑原文件（基于文件名 + 体积 + SHA-256 精确哈希验证，绝不误关联）
async function handleSyncRelink(req, res) {
  let newlyLinked = 0;
  let totalLinked = 0;
  for (const item of libraryItems) {
    if (item.trashed) continue;
    const existing = resolveLinkedDesktopPath(item);
    if (existing && fs.existsSync(existing.fullPath)) {
      totalLinked++;
      continue;
    }
    const found = await locateLocalSourceFileAsync(item.name, item.size, item.hash, item.srcPath || '');
    if (found) {
      item.localPath = found.fullPath;
      item.desktopIno = found.ino;
      item.desktopMtime = found.mtimeMs;
      item.syncedAt = item.syncedAt || Date.now();
      newlyLinked++;
      totalLinked++;
    }
  }
  if (newlyLinked > 0) {
    syncRevision++;
    scheduleSaveIndex();
  }
  sendJson(res, 200, { ok: true, newlyLinked, totalLinked, syncRevision });
}

// ==================== 路由分发 ====================
async function requestHandler(req, res) {
  try {
    const urlObj = new URL(req.url, `http://${HOST}:${PORT}`);
    const pathname = urlObj.pathname;
    const method = req.method.toUpperCase();

    // 静态文件
    if (method === 'GET' && !pathname.startsWith('/api/')) {
      if (serveStatic(req, res, pathname)) return;
      sendJson(res, 404, { ok: false, error: '页面不存在' });
      return;
    }

    // 21 个 API 路由
    if (method === 'GET' && pathname === '/api/status') return handleStatus(req, res);
    if (method === 'GET' && pathname === '/api/library') return handleLibrary(req, res);
    if (method === 'POST' && pathname === '/api/import') return await handleImport(req, res);
    if (method === 'POST' && pathname === '/api/import-desktop') return await handleImportDesktop(req, res);
    if (method === 'GET' && pathname === '/api/desktop') return handleDesktopList(req, res);
    if (method === 'GET' && pathname === '/api/apps') return handleAppsList(req, res);
    if (method === 'POST' && pathname === '/api/import-apps') return await handleImportApps(req, res);
    if (method === 'GET' && pathname === '/api/content') return handleContent(req, res, urlObj);
    if (method === 'GET' && pathname === '/api/office-preview') return await handleOfficePreview(req, res, urlObj);
    if (method === 'GET' && pathname.startsWith('/api/ql-preview/')) return await handleQlPreview(req, res, pathname);
    if (method === 'GET' && pathname === '/api/thumb') return await handleThumb(req, res, urlObj);
    if (method === 'POST' && pathname === '/api/save') return await handleSave(req, res, urlObj);
    if (method === 'POST' && pathname === '/api/save-xlsx') return await handleSaveXlsx(req, res, urlObj);
    if (method === 'GET' && pathname === '/api/versions') return handleVersions(req, res, urlObj);
    if (method === 'GET' && pathname === '/api/version-content') return handleVersionContent(req, res, urlObj);
    if (method === 'POST' && pathname === '/api/revert') return await handleRevert(req, res, urlObj);
    if (method === 'POST' && pathname === '/api/rename') return await handleRename(req, res, urlObj);
    if (method === 'POST' && pathname === '/api/meta') return await handleMeta(req, res, urlObj);
    if (method === 'POST' && pathname === '/api/trash') return await handleTrash(req, res);
    if (method === 'POST' && pathname === '/api/restore') return await handleRestore(req, res);
    if (method === 'POST' && pathname === '/api/purge') return await handlePurge(req, res);
    if (method === 'POST' && pathname === '/api/clear') return await handleClear(req, res);
    if (method === 'POST' && pathname === '/api/sync-to-desktop') return await handleSyncToDesktop(req, res);
    if (method === 'POST' && pathname === '/api/open') return await handleOpen(req, res, urlObj);
    if (method === 'POST' && pathname === '/api/reveal') return await handleReveal(req, res, urlObj);
    if (method === 'POST' && pathname === '/api/clean-thumbs') return handleCleanThumbs(req, res);
    if (method === 'POST' && pathname === '/api/folders') return await handleCreateFolder(req, res);
    if (method === 'POST' && pathname === '/api/folders/rename') return await handleRenameFolder(req, res, urlObj);
    if (method === 'POST' && pathname === '/api/folders/move') return await handleMoveFolder(req, res, urlObj);
    if (method === 'POST' && pathname === '/api/folders/delete') return await handleDeleteFolder(req, res, urlObj);
    if (method === 'POST' && pathname === '/api/folders/auto-organize') return await handleAutoOrganizeFolders(req, res);
    if (method === 'POST' && pathname === '/api/move') return await handleMoveFiles(req, res);
    if (method === 'GET' && pathname === '/api/relations') return handleRelations(req, res, urlObj);
    if (method === 'POST' && pathname === '/api/links') return await handleLinks(req, res);
    if (method === 'POST' && pathname === '/api/sync-config') return await handleSyncConfig(req, res);
    if (method === 'POST' && pathname === '/api/sync-relink') return await handleSyncRelink(req, res);

    sendJson(res, 404, { ok: false, error: `未知接口：${method} ${pathname}` });
  } catch (err) {
    const status = err instanceof HttpError ? err.status : 500;
    const message = err && err.message ? err.message : '服务器内部错误';
    if (status >= 500) {
      console.error('[Vault Error]', err);
    }
    sendJson(res, status, { ok: false, error: message });
  }
}

// ==================== 启动服务 ====================
loadIndex();
const desktopSyncTimer = setInterval(runDesktopToVaultSyncPass, 3500);
if (desktopSyncTimer.unref) desktopSyncTimer.unref();
const cachePruneTimer = setTimeout(pruneThumbCacheBudget, 5000);
if (cachePruneTimer.unref) cachePruneTimer.unref();

const server = http.createServer((req, res) => {
  requestHandler(req, res);
});

server.listen(PORT, HOST, () => {
  console.log(`[Vault] 本地文件库已启动: http://${HOST}:${PORT}`);
  console.log(`[Vault] 存储目录: ${STORE_DIR}`);
  console.log(`[Vault] 桌面目录(只读导入/安全导出): ${DESKTOP_DIR}`);
});

function gracefulShutdown() {
  flushIndexSync();
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 500);
}

process.on('SIGINT', gracefulShutdown);
process.on('SIGTERM', gracefulShutdown);
