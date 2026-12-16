#!/usr/bin/env node
'use strict';

/**
 * 零依赖 Vault 自动入库工具（在线优先 + 离线安全直写 vault-store 兜底）
 * 供其他测试对话 / 自动化脚本把产出文件一键保存到本地 Vault 文件库并自动分类、打标签、判重。
 *
 * 用法：
 *   node vault-import.js <文件或目录...> [--tag 测试,压测] [--suite "批次或需求名"] [--note "备注说明"] [--port 7788]
 */

const fs = require('fs');
const path = require('path');
const http = require('http');
const crypto = require('crypto');

const APP_DIR = __dirname;
const STORE_DIR = path.join(APP_DIR, 'vault-store');
const FILES_DIR = path.join(STORE_DIR, 'files');
const INDEX_PATH = path.join(STORE_DIR, 'index.json');
const MAX_UPLOAD_BYTES = 2 * 1024 * 1024 * 1024;
const MAX_EDIT_BYTES = 4 * 1024 * 1024;

const CATEGORY_EXT_MAP = {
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

const EDITABLE_EXTS = new Set([
  'txt', 'md', 'markdown', 'csv', 'tsv', 'json', 'jsonc',
  'js', 'jsx', 'mjs', 'cjs', 'ts', 'tsx', 'py', 'sql',
  'html', 'htm', 'css', 'scss', 'sass', 'less', 'xml', 'svg',
  'yaml', 'yml', 'toml', 'ini', 'conf', 'cfg', 'env',
  'sh', 'bash', 'zsh', 'fish', 'java', 'c', 'cpp', 'h', 'hpp',
  'go', 'rs', 'rb', 'php', 'swift', 'kt', 'vue', 'svelte',
  'log', 'rst', 'properties', 'graphql', 'proto', 'dockerfile', 'makefile'
]);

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

const args = process.argv.slice(2);
const targets = [];
let extraTags = [];
let note = '';
let suiteKey = '';
let port = Number(process.env.VAULT_PORT || process.env.PORT) || 7788;
let allowAll = false;

// 重要测试文档白名单（默认仅允许文档/报告/表格/演示，硬拦截截图、脚本、日志、原始 JSON 等过程产物）
const IMPORTANT_DOC_EXTS = new Set([
  'md', 'markdown', 'html', 'htm', 'pdf',
  'doc', 'docx', 'rtf', 'odt', 'pages',
  'xls', 'xlsx', 'xlsm', 'csv', 'tsv', 'ods', 'numbers',
  'ppt', 'pptx', 'key', 'odp', 'txt'
]);

const EXCLUDED_EXTS = new Set([
  // 截图 / 图片 / 录屏
  'png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp', 'ico', 'svg', 'tif', 'tiff', 'heic', 'heif', 'avif',
  'mp4', 'mov', 'webm', 'mkv', 'avi', 'm4v',
  // 脚本 / 代码
  'js', 'jsx', 'mjs', 'cjs', 'ts', 'tsx', 'py', 'pyc', 'sh', 'bash', 'zsh', 'rb', 'php', 'go', 'rs', 'java', 'c', 'cpp', 'h', 'css', 'scss', 'sql',
  // 日志 / 临时数据 / 原始 JSON
  'log', 'tmp', 'temp', 'bak', 'json', 'jsonl', 'yaml', 'yml', 'xml', 'map', 'lock', 'pid', 'cache'
]);

for (let i = 0; i < args.length; i++) {
  const a = args[i];
  if (a === '--tag' || a === '-t') {
    const val = args[++i] || '';
    extraTags = extraTags.concat(val.split(/[,，\s]+/).map((s) => s.trim()).filter(Boolean));
  } else if (a === '--note' || a === '-n') {
    note = args[++i] || '';
  } else if (a === '--suite' || a === '--batch' || a === '-s') {
    suiteKey = (args[++i] || '').trim();
  } else if (a === '--port' || a === '-p') {
    port = Number(args[++i]) || 7788;
  } else if (a === '--all' || a === '--force') {
    allowAll = true;
  } else if (!a.startsWith('-')) {
    targets.push(a);
  }
}

if (targets.length === 0) {
  console.error('用法: node vault-import.js <文件或目录...> [--tag 标签1,标签2] [--suite "批次/需求名"] [--note "备注"] [--all]');
  process.exit(1);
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
  for (const [cat, set] of Object.entries(CATEGORY_EXT_MAP)) {
    if (set.has(e)) return cat;
  }
  return '其他';
}

function inferSmartTags(filename) {
  const tags = new Set();
  const base = path.basename(filename);
  for (const rule of SMART_TAG_RULES) {
    if (rule.re.test(base)) tags.add(rule.tag);
  }
  const compactDate = base.match(/(?:^|[_\-\s])(20\d{2})(0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])?(?=[_\-\s.]|$)/);
  if (compactDate) {
    tags.add(`${compactDate[1]}年${parseInt(compactDate[2], 10)}月`);
  } else {
    const sepDate = base.match(/(?:^|[_\-\s])(20\d{2})[-_.](0[1-9]|1[0-2])(?:[-_.](?:0[1-9]|[12]\d|3[01]))?(?=[_\-\s.]|$)/);
    if (sepDate) tags.add(`${sepDate[1]}年${parseInt(sepDate[2], 10)}月`);
  }
  return Array.from(tags);
}

function isAllowedImportFile(filePath) {
  if (allowAll) return true;
  const base = path.basename(filePath);
  const ext = getExt(base);
  if (EXCLUDED_EXTS.has(ext)) return false;
  return IMPORTANT_DOC_EXTS.has(ext);
}

function collectFiles(inputPaths) {
  const out = [];
  let filteredOut = 0;
  function walk(p) {
    const resolved = path.resolve(p);
    if (!fs.existsSync(resolved)) {
      console.error(`[跳过] 路径不存在: ${p}`);
      return;
    }
    const st = fs.lstatSync(resolved);
    if (st.isSymbolicLink()) return;
    if (st.isFile()) {
      const base = path.basename(resolved);
      if (base.startsWith('.')) return;
      if (!isAllowedImportFile(resolved)) {
        filteredOut++;
        console.log(`[已拦截非核心文档] ${base}（仅自动归档测试计划/测试点/测试用例/测试报告等文档；如需强制导入请加 --all）`);
        return;
      }
      out.push(resolved);
    } else if (st.isDirectory()) {
      const base = path.basename(resolved);
      if (base === 'node_modules' || base === '.git' || base === 'vault-store') return;
      for (const ent of fs.readdirSync(resolved)) {
        if (ent.startsWith('.')) continue;
        walk(path.join(resolved, ent));
      }
    }
  }
  inputPaths.forEach(walk);
  return { files: out, filteredOut };
}

function checkServerOnline() {
  return new Promise((resolve) => {
    const req = http.get({ host: '127.0.0.1', port, path: '/api/status', timeout: 1500 }, (res) => {
      res.resume();
      resolve(res.statusCode === 200);
    });
    req.on('error', () => resolve(false));
    req.on('timeout', () => { req.destroy(); resolve(false); });
  });
}

function uploadOneOnline(filePath) {
  return new Promise((resolve, reject) => {
    const stat = fs.statSync(filePath);
    const name = path.basename(filePath);
    const headers = {
      'X-File-Name': encodeURIComponent(name),
      'Content-Type': 'application/octet-stream',
      'Content-Length': stat.size
    };
    if (suiteKey) {
      headers['X-Suite-Key'] = encodeURIComponent(suiteKey);
    }
    const req = http.request(
      {
        host: '127.0.0.1',
        port,
        path: '/api/import',
        method: 'POST',
        headers
      },
      (res) => {
        const chunks = [];
        res.on('data', (c) => chunks.push(c));
        res.on('end', () => {
          try {
            const json = JSON.parse(Buffer.concat(chunks).toString('utf8'));
            resolve({ status: res.statusCode, data: json, name });
          } catch (e) {
            reject(new Error(`服务端返回异常 (${res.statusCode})`));
          }
        });
      }
    );
    req.on('error', reject);
    fs.createReadStream(filePath).pipe(req);
  });
}

function updateMetaOnline(id, tags, noteText, suiteText) {
  return new Promise((resolve, reject) => {
    const bodyObj = { tags, note: noteText };
    if (suiteText) bodyObj.suiteKey = suiteText;
    const payload = JSON.stringify(bodyObj);
    const req = http.request(
      {
        host: '127.0.0.1',
        port,
        path: '/api/meta?id=' + encodeURIComponent(id),
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Content-Length': Buffer.byteLength(payload)
        }
      },
      (res) => {
        res.resume();
        res.on('end', () => resolve());
      }
    );
    req.on('error', reject);
    req.write(payload);
    req.end();
  });
}

function hashFileSync(fp) {
  const h = crypto.createHash('sha256');
  const fd = fs.openSync(fp, 'r');
  try {
    const buf = Buffer.allocUnsafe(64 * 1024);
    let n;
    while ((n = fs.readSync(fd, buf, 0, buf.length, null)) > 0) h.update(buf.subarray(0, n));
  } finally {
    fs.closeSync(fd);
  }
  return h.digest('hex');
}

function importOffline(files) {
  fs.mkdirSync(FILES_DIR, { recursive: true });
  let items = [];
  if (fs.existsSync(INDEX_PATH)) {
    try {
      const parsed = JSON.parse(fs.readFileSync(INDEX_PATH, 'utf8'));
      if (Array.isArray(parsed)) items = parsed;
    } catch (_) {}
  }

  let imported = 0;
  let skipped = 0;
  let failed = 0;

  for (const fp of files) {
    try {
      const st = fs.statSync(fp);
      if (st.size > MAX_UPLOAD_BYTES) {
        failed++;
        console.error(`[失败] 超过 2GB 上限: ${fp}`);
        continue;
      }
      const name = path.basename(fp).replace(/[\x00-\x1f\x7f]/g, '').trim();
      const dup = items.find((it) => !it.trashed && it.name === name && it.size === st.size);
      if (dup) {
        skipped++;
        console.log(`[跳过重复] ${name}`);
        continue;
      }

      const id = crypto.randomBytes(8).toString('hex');
      const itemDir = path.join(FILES_DIR, id);
      fs.mkdirSync(itemDir, { recursive: true });
      const destPath = path.join(itemDir, name);
      fs.copyFileSync(fp, destPath);

      const ext = getExt(name);
      const digest = hashFileSync(destPath);
      const now = Date.now();
      const mergedTags = Array.from(new Set(inferSmartTags(name).concat(extraTags)));

      if (EDITABLE_EXTS.has(ext) && st.size <= MAX_EDIT_BYTES) {
        const vDir = path.join(itemDir, '.versions');
        fs.mkdirSync(vDir, { recursive: true });
        fs.copyFileSync(destPath, path.join(vDir, 'v0001'));
      }

      items.unshift({
        id,
        name,
        ext,
        size: st.size,
        hash: digest,
        createdAt: now,
        updatedAt: now,
        starred: false,
        trashed: false,
        trashedAt: null,
        from: 'upload',
        srcPath: '',
        note: note || '',
        tags: mergedTags,
        suiteKey: suiteKey || '',
        links: [],
        versions: 1,
        history: [{ v: 1, size: st.size, hash: digest, at: now }],
        syncedAt: null,
        syncedTo: ''
      });

      imported++;
      console.log(`[离线入库] ${name} → 分类: ${getCategory(ext)} | 标签: ${mergedTags.join(', ') || '无'}`);
    } catch (err) {
      failed++;
      console.error(`[异常] ${fp}: ${err.message}`);
    }
  }

  if (imported > 0) {
    const tmp = `${INDEX_PATH}.tmp.${process.pid}.${Date.now()}`;
    fs.writeFileSync(tmp, JSON.stringify(items, null, 2));
    fs.renameSync(tmp, INDEX_PATH);
  }

  console.log(`完成（离线模式）：入库 ${imported} 个，跳过重复 ${skipped} 个，失败 ${failed} 个。`);
  if (failed > 0) process.exit(1);
}

async function main() {
  const { files, filteredOut } = collectFiles(targets);
  if (files.length === 0) {
    if (filteredOut > 0) {
      console.log(`已拦截 ${filteredOut} 个非核心文档（截图/脚本/日志/JSON），本次无需入库。`);
      process.exit(0);
    }
    console.error('未找到可导入的文件。');
    process.exit(1);
  }

  const online = await checkServerOnline();
  if (!online) {
    importOffline(files);
    return;
  }

  let imported = 0;
  let skipped = 0;
  let failed = 0;

  for (const fp of files) {
    try {
      const res = await uploadOneOnline(fp);
      if (!res.data || !res.data.ok) {
        failed++;
        console.error(`[失败] ${res.name}: ${(res.data && res.data.error) || res.status}`);
      } else if (res.data.skipped) {
        skipped++;
        console.log(`[跳过重复] ${res.name}`);
      } else {
        imported++;
        const item = res.data.item;
        if (extraTags.length > 0 || note || suiteKey) {
          const mergedTags = Array.from(new Set((item.tags || []).concat(extraTags)));
          await updateMetaOnline(item.id, mergedTags, note || item.note || '', suiteKey || item.suiteKey || '');
          item.tags = mergedTags;
          if (suiteKey) item.suiteKey = suiteKey;
        }
        console.log(`[已入库] ${item.name} → 分类: ${item.category} | 标签: ${(item.tags || []).join(', ') || '无'}${item.suiteKey ? ' | 批次: ' + item.suiteKey : ''}`);
      }
    } catch (err) {
      failed++;
      console.error(`[异常] ${fp}: ${err.message}`);
    }
  }

  console.log(`完成（在线模式）：入库 ${imported} 个，跳过重复 ${skipped} 个，失败 ${failed} 个。`);
  if (failed > 0) process.exit(1);
}

main();
