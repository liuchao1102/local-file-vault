(function () {
  'use strict';

  // ==================== 常量与 3D 分类材质配置 ====================
  var PAGE_SIZE = 180;
  var RECENT_MS = 7 * 24 * 60 * 60 * 1000;
  var MAX_EDIT_BYTES = 4 * 1024 * 1024;

  var CATEGORIES = [
    {
      name: '应用程序', color: '#6366f1', rgb: '99, 102, 241', style: 'indigo', tag: 'APP', sub: 'macOS 应用程序',
      glow: 'rgba(99, 102, 241, 0.28)',
      back: 'linear-gradient(155deg, #3730a3 0%, #1e1b4b 100%)',
      tab: 'linear-gradient(180deg, #4f46e5 0%, #3730a3 100%)',
      front: 'linear-gradient(158deg, rgba(165,180,252,0.4) 0%, rgba(99,102,241,0.32) 52%, rgba(30,27,75,0.56) 100%)',
      cardA: 'linear-gradient(180deg, #eef2ff, #c7d2fe)', cardB: 'linear-gradient(180deg, #bae6fd, #60a5fa)'
    },
    {
      name: '文档', color: '#818cf8', rgb: '129, 140, 248', style: 'glass', tag: 'DOC', sub: '文档与笔记',
      glow: 'rgba(129, 140, 248, 0.26)',
      back: 'linear-gradient(155deg, #4b6164 0%, #232f32 100%)',
      tab: 'linear-gradient(180deg, #5c7578 0%, #415558 100%)',
      front: 'linear-gradient(158deg, rgba(210,230,228,0.34) 0%, rgba(124,158,156,0.28) 52%, rgba(44,64,66,0.5) 100%)'
    },
    {
      name: '表格', color: '#10b981', rgb: '16, 185, 129', style: 'emerald', tag: 'XLS', sub: '数据表格',
      glow: 'rgba(16, 185, 129, 0.26)',
      back: 'linear-gradient(155deg, #137d57 0%, #093d2a 100%)',
      tab: 'linear-gradient(180deg, #18996b 0%, #106c4b 100%)',
      front: 'linear-gradient(158deg, rgba(110,231,183,0.36) 0%, rgba(16,185,129,0.3) 50%, rgba(6,78,59,0.52) 100%)',
      cardA: 'linear-gradient(180deg, #ecfdf5, #d1fae5)', cardB: 'linear-gradient(180deg, #93c5fd, #60a5fa)'
    },
    {
      name: '演示', color: '#fb923c', rgb: '251, 146, 60', style: 'amber', tag: 'PPT', sub: '幻灯演示',
      glow: 'rgba(251, 146, 60, 0.26)',
      back: 'linear-gradient(155deg, #b45d14 0%, #5c2d08 100%)',
      tab: 'linear-gradient(180deg, #cc6c19 0%, #964c0f 100%)',
      front: 'linear-gradient(158deg, rgba(253,186,116,0.38) 0%, rgba(249,115,22,0.3) 50%, rgba(124,45,18,0.52) 100%)',
      cardA: 'linear-gradient(180deg, #fffbeb, #fef3c7)', cardB: 'linear-gradient(180deg, #fda4af, #fb7185)'
    },
    {
      name: 'PDF', color: '#f43f5e', rgb: '244, 63, 94', style: 'crimson', tag: 'PDF', sub: '便携文档',
      glow: 'rgba(244, 63, 94, 0.26)',
      back: 'linear-gradient(155deg, #ad2129 0%, #571014 100%)',
      tab: 'linear-gradient(180deg, #c92932 0%, #911c23 100%)',
      front: 'linear-gradient(158deg, rgba(253,164,175,0.38) 0%, rgba(244,63,94,0.3) 50%, rgba(136,19,55,0.54) 100%)',
      cardA: 'linear-gradient(180deg, #ffffff, #fee2e2)', cardB: 'linear-gradient(180deg, #fde08d, #f59e0b)'
    },
    {
      name: '图片', color: '#a855f7', rgb: '168, 85, 247', style: 'violet', tag: 'IMG', sub: '图像视觉',
      glow: 'rgba(168, 85, 247, 0.26)',
      back: 'linear-gradient(155deg, #5b37c9 0%, #27175c 100%)',
      tab: 'linear-gradient(180deg, #6e45eb 0%, #4c2ead 100%)',
      front: 'linear-gradient(158deg, rgba(216,180,254,0.38) 0%, rgba(139,92,246,0.3) 50%, rgba(59,29,122,0.54) 100%)',
      cardA: 'linear-gradient(180deg, #f5f3ff, #ddd6fe)', cardB: 'linear-gradient(180deg, #f9a8d4, #ec4899)'
    },
    {
      name: '视频', color: '#ec4899', rgb: '236, 72, 153', style: 'rose', tag: 'VID', sub: '影音视频',
      glow: 'rgba(236, 72, 153, 0.26)',
      back: 'linear-gradient(155deg, #ad1c59 0%, #540c2a 100%)',
      tab: 'linear-gradient(180deg, #c92268 0%, #91174a 100%)',
      front: 'linear-gradient(158deg, rgba(249,168,212,0.38) 0%, rgba(236,72,153,0.3) 50%, rgba(112,18,62,0.54) 100%)',
      cardA: 'linear-gradient(180deg, #fdf2f8, #fbcfe8)', cardB: 'linear-gradient(180deg, #a5b4fc, #818cf8)'
    },
    {
      name: '音频', color: '#06b6d4', rgb: '6, 182, 212', style: 'cyan', tag: 'AUD', sub: '音频素材',
      glow: 'rgba(6, 182, 212, 0.26)',
      back: 'linear-gradient(155deg, #0d7e9c 0%, #073b4a 100%)',
      tab: 'linear-gradient(180deg, #1094b8 0%, #0a6b85 100%)',
      front: 'linear-gradient(158deg, rgba(165,243,252,0.36) 0%, rgba(6,182,212,0.28) 50%, rgba(12,74,110,0.54) 100%)',
      cardA: 'linear-gradient(180deg, #ecfeff, #cffafe)', cardB: 'linear-gradient(180deg, #c4b5fd, #8b5cf6)'
    },
    {
      name: '压缩包', color: '#14b8a6', rgb: '20, 184, 166', style: 'zipped', tag: 'ZIP', sub: '归档压缩',
      glow: 'rgba(20, 184, 166, 0.24)',
      back: 'linear-gradient(155deg, #32343c 0%, #17181d 100%)',
      tab: 'linear-gradient(180deg, #40424c 0%, #2a2c34 100%)',
      front: 'linear-gradient(158deg, rgba(120,126,142,0.34) 0%, rgba(56,60,72,0.38) 52%, rgba(22,24,30,0.62) 100%)'
    },
    {
      name: '代码', color: '#3b82f6', rgb: '59, 130, 246', style: 'cobalt', tag: '</>', sub: '源码配置',
      glow: 'rgba(59, 130, 246, 0.28)',
      back: 'linear-gradient(155deg, #2768e6 0%, #123a94 100%)',
      tab: 'linear-gradient(180deg, #367af8 0%, #215dd1 100%)',
      front: 'linear-gradient(158deg, rgba(147,197,253,0.38) 0%, rgba(59,130,246,0.32) 50%, rgba(23,55,142,0.54) 100%)'
    },
    {
      name: '字体', color: '#d946ef', rgb: '217, 70, 239', style: 'design', tag: 'Aa', sub: '字体规范',
      glow: 'rgba(217, 70, 239, 0.26)',
      back: 'linear-gradient(155deg, #2769e6 0%, #133e9e 100%)',
      tab: 'linear-gradient(180deg, #387cf8 0%, #2363db 100%)',
      front: 'linear-gradient(158deg, rgba(147,197,253,0.38) 0%, rgba(59,130,246,0.32) 50%, rgba(23,55,142,0.54) 100%)'
    },
    {
      name: '其他', color: '#84cc16', rgb: '132, 204, 22', style: 'slate', tag: 'BIN', sub: '其他文件',
      glow: 'rgba(132, 204, 22, 0.24)',
      back: 'linear-gradient(155deg, #434550 0%, #23242b 100%)',
      tab: 'linear-gradient(180deg, #525462 0%, #383a44 100%)',
      front: 'linear-gradient(158deg, rgba(161,168,184,0.32) 0%, rgba(82,86,98,0.34) 52%, rgba(34,36,44,0.56) 100%)',
      cardA: 'linear-gradient(180deg, #f4f4f5, #d4d4d8)', cardB: 'linear-gradient(180deg, #a1a1aa, #71717a)'
    }
  ];

  var CAT_MAP = {};
  CATEGORIES.forEach(function (c) { CAT_MAP[c.name] = c; });

  // 测试文档专题分类（4 类专属配色与 11 类格式分类互不重复，每类文件夹卡片点缀色完全独立）
  var TEST_CATEGORIES = [
    {
      name: '测试计划', stageNum: '01', stageIdx: 1, color: '#38bdf8', rgb: '56, 189, 248', tag: 'PLAN', sub: '测试排期与计划',
      re: /测试计划|复测计划|验收计划|排期计划|测试方案|test[\s_-]*plan/i,
      glow: 'rgba(56, 189, 248, 0.26)',
      back: 'linear-gradient(155deg, #0369a1 0%, #082f49 100%)',
      tab: 'linear-gradient(180deg, #0284c7 0%, #0369a1 100%)',
      front: 'linear-gradient(160deg, rgba(56,189,248,0.78) 0%, rgba(2,132,199,0.92) 100%)',
      cardA: 'linear-gradient(180deg, #f0f9ff, #bae6fd)', cardB: 'linear-gradient(180deg, #93c5fd, #38bdf8)'
    },
    {
      name: '测试点', stageNum: '02', stageIdx: 2, color: '#c084fc', rgb: '192, 132, 252', tag: 'POINT', sub: '测试大纲与检查点',
      re: /测试点|测试大纲|测试清单|验收清单|检查点|复测清单|待测项|test[\s_-]*point|checklist/i,
      glow: 'rgba(192, 132, 252, 0.26)',
      back: 'linear-gradient(155deg, #6b21a8 0%, #3b0764 100%)',
      tab: 'linear-gradient(180deg, #7e22ce 0%, #6b21a8 100%)',
      front: 'linear-gradient(160deg, rgba(192,132,252,0.78) 0%, rgba(126,34,206,0.92) 100%)',
      cardA: 'linear-gradient(180deg, #faf5ff, #e9d5ff)', cardB: 'linear-gradient(180deg, #f0abfc, #c084fc)'
    },
    {
      name: '测试用例', stageNum: '03', stageIdx: 3, color: '#22c55e', rgb: '34, 197, 94', tag: 'CASE', sub: '用例集与验证步骤',
      re: /测试用例|复测用例|用例集|用例表|待复测项|test[\s_-]*case/i,
      glow: 'rgba(34, 197, 94, 0.26)',
      back: 'linear-gradient(155deg, #166534 0%, #052e16 100%)',
      tab: 'linear-gradient(180deg, #15803d 0%, #166534 100%)',
      front: 'linear-gradient(160deg, rgba(74,222,128,0.78) 0%, rgba(22,163,74,0.92) 100%)',
      cardA: 'linear-gradient(180deg, #f0fdf4, #bbf7d0)', cardB: 'linear-gradient(180deg, #fde68a, #22c55e)'
    },
    {
      name: '测试报告', stageNum: '04', stageIdx: 4, color: '#f59e0b', rgb: '245, 158, 11', tag: 'REPORT', sub: '验收与质量总结',
      re: /测试报告|验收报告|复测报告|回归报告|巡检报告|验证报告|评估报告|测试总结|质量报告|压测报告|缺陷报告|test[\s_-]*report/i,
      glow: 'rgba(245, 158, 11, 0.28)',
      back: 'linear-gradient(155deg, #92400e 0%, #451a03 100%)',
      tab: 'linear-gradient(180deg, #b45309 0%, #92400e 100%)',
      front: 'linear-gradient(160deg, rgba(251,191,36,0.8) 0%, rgba(217,119,6,0.94) 100%)',
      cardA: 'linear-gradient(180deg, #fffbeb, #fde68a)', cardB: 'linear-gradient(180deg, #fca5a5, #f59e0b)'
    }
  ];

  function matchesTestCategory(item, tc) {
    if (item.testStage && item.testStage === tc.name) return true;
    var tags = Array.isArray(item.tags) ? item.tags : [];
    if (tags.indexOf(tc.name) !== -1) return true;
    var text = (item.name || '') + ' ' + (item.note || '') + ' ' + tags.join(' ');
    return tc.re.test(text);
  }

  var IMAGE_EXTS = { jpg: 1, jpeg: 1, png: 1, gif: 1, webp: 1, svg: 1, bmp: 1, ico: 1, avif: 1, heic: 1, heif: 1, tiff: 1, tif: 1 };
  var VIDEO_EXTS = { mp4: 1, mov: 1, webm: 1, m4v: 1, mkv: 1, avi: 1 };
  var AUDIO_EXTS = { mp3: 1, wav: 1, ogg: 1, m4a: 1, flac: 1, aac: 1, opus: 1 };
  var MD_EXTS = { md: 1, markdown: 1 };
  var HTML_EXTS = { html: 1, htm: 1 };
  var CSV_EXTS = { csv: 1, tsv: 1 };
  var OFFICE_PREVIEW_EXTS = {
    xlsx: 1, xlsm: 1, xls: 1, ods: 1, numbers: 1,
    docx: 1, doc: 1, rtf: 1, odt: 1, pages: 1,
    pptx: 1, ppt: 1, odp: 1, key: 1
  };
  var QL_NATIVE_PREVIEW_EXTS = {
    xlsx: 1, xlsm: 1, xls: 1, ods: 1, numbers: 1, csv: 1, tsv: 1,
    docx: 1, doc: 1, rtf: 1, odt: 1, pages: 1,
    pptx: 1, ppt: 1, odp: 1, key: 1
  };
  var DOC_THUMB_EXTS = {
    pdf: 1, xlsx: 1, xls: 1, xlsm: 1, ods: 1, numbers: 1, csv: 1, tsv: 1,
    docx: 1, doc: 1, rtf: 1, odt: 1, pages: 1, pptx: 1, ppt: 1, odp: 1, key: 1,
    html: 1, htm: 1, md: 1, markdown: 1, txt: 1, log: 1, rst: 1, tex: 1,
    json: 1, jsonc: 1, js: 1, jsx: 1, ts: 1, tsx: 1, py: 1, sql: 1, css: 1, scss: 1,
    xml: 1, yaml: 1, yml: 1, toml: 1, ini: 1, conf: 1, sh: 1, bash: 1, zsh: 1,
    java: 1, c: 1, cpp: 1, h: 1, go: 1, rs: 1, rb: 1, php: 1, swift: 1, kt: 1, vue: 1,
    ttf: 1, otf: 1, woff: 1, woff2: 1
  };

  function isWindowsHost() {
    if (state.status && state.status.platform) return state.status.platform === 'win32';
    return /Windows/i.test(navigator.userAgent || '');
  }

  function isAppItem(item) {
    if (!item) return false;
    var ext = (item.ext || '').toLowerCase();
    return !!(item.isApp || item.kind === 'app' || ext === 'app' || ext === 'lnk');
  }

  function supportsRealThumb(item) {
    if (isAppItem(item)) return true;
    var ext = (item.ext || '').toLowerCase();
    return !!(IMAGE_EXTS[ext] || VIDEO_EXTS[ext] || AUDIO_EXTS[ext] || DOC_THUMB_EXTS[ext] || item.editable);
  }

  var TEXT_SVG_EXTS = {
    md: 1, markdown: 1, txt: 1, log: 1, rst: 1, tex: 1,
    json: 1, jsonc: 1, js: 1, jsx: 1, mjs: 1, cjs: 1, ts: 1, tsx: 1, py: 1, sql: 1,
    css: 1, scss: 1, sass: 1, less: 1, xml: 1, yaml: 1, yml: 1, toml: 1, ini: 1, conf: 1, cfg: 1, env: 1,
    sh: 1, bash: 1, zsh: 1, java: 1, c: 1, cpp: 1, h: 1, go: 1, rs: 1, rb: 1, php: 1, swift: 1, kt: 1, vue: 1, svelte: 1
  };

  function isTextSvgThumb(item) {
    var ext = (item.ext || '').toLowerCase();
    return !!TEXT_SVG_EXTS[ext];
  }

  function isDocLikeThumb(item) {
    var ext = (item.ext || '').toLowerCase();
    return !!(
      ext === 'pdf' || ext === 'xlsx' || ext === 'xls' || ext === 'xlsm' || ext === 'csv' || ext === 'tsv' ||
      ext === 'docx' || ext === 'doc' || ext === 'rtf' || ext === 'odt' || ext === 'pages' ||
      ext === 'pptx' || ext === 'ppt' || ext === 'odp' || ext === 'key' || ext === 'numbers' || ext === 'ods' ||
      ext === 'html' || ext === 'htm'
    );
  }

  // ==================== 状态 ====================
  var CUSTOM_FOLDER_COLORS = [
    '#818cf8', '#38bdf8', '#10b981', '#f59e0b',
    '#f43f5e', '#a855f7', '#ec4899', '#06b6d4',
    '#3b82f6', '#fb923c', '#14b8a6', '#84cc16'
  ];

  var state = {
    initialized: false,
    loading: true,
    files: [],
    trash: [],
    folders: [],              // 嵌套虚拟文件夹树 [{id, name, parentId, color, createdAt}]
    expandedFolders: {},      // 默认全部收起；展开的 folderId 记为 true
    status: null,
    view: 'all',
    folderScope: 'all',       // 首页文件夹展示范围: 'all' | 'custom' | 'filetype' | 'ext' | 'test'
    displayMode: 'ring',      // 默认视图模式: 'ring' | '3d' | 'list'
    folderPage: null,         // null 或 { kind: 'cat' | 'ext' | 'test-cat' | 'custom', name: string, id?: string }
    folderMode: 'ring',       // 文件夹详情页模式: 'ring' | 'spread' | 'list'
    ringTarget: 0,
    ringCurrent: 0,
    ringAutoOrbit: false,
    ringOrbitSpeed: 1.0,      // 0.5x ~ 3.0x
    ringOrbitTimer: null,
    ringRafId: null,
    ringFocusId: null,
    ringHintDismissed: false,
    category: '',
    appGroupFilter: '',       // 应用程序自动分类筛选（与 Vault Bar 同步）
    extFilter: '',
    testCategory: '',
    customFolderId: '',
    tag: '',
    tagsExpanded: false,
    search: '',
    sort: 'newest',
    renderLimit: PAGE_SIZE,
    filtered: [],
    selectedIds: {},
    lastSelectedId: null,
    previewId: null,
    editMode: false,
    xlsxEditMode: false,
    xlsxSheets: [],
    xlsxEditsMap: {},
    editorOriginal: '',
    editorDirty: false,
    saving: false,
    versionsOpen: false,
    versionsList: [],
    viewingVersion: null,
    desktopFiles: [],
    desktopSelected: {},
    desktopFilter: '',
    // 同步、重命名、嵌套文件夹与移动目标
    syncTargetIds: [],
    renameTargetId: null,
    folderModalMode: 'create',
    folderModalParentId: null,
    folderModalEditId: null,
    folderModalColor: '#818cf8',
    moveTargetIds: [],
    moveSelectedFolderId: null,
    organizeScope: 'all-media',
    organizeFolderId: null,
    organizeMode: 'format-attr',
    pendingUploadFolderId: undefined,
    lastSeenSyncSeq: null,
    // 测试文档链路映射状态
    previewRelations: null,
    linkModalKeyword: '',
    // Spotlight 搜索工作台状态
    spotlightItems: [],
    spotlightActiveIdx: 0,
    dragDepth: 0
  };

  // ==================== DOM 引用 ====================
  var els = {
    sidebar: document.getElementById('sidebar'),
    sidebarBackdrop: document.getElementById('sidebar-backdrop'),
    btnOpenSidebar: document.getElementById('btn-open-sidebar'),
    btnCloseSidebar: document.getElementById('btn-close-sidebar'),
    btnCollapseSidebar: document.getElementById('btn-collapse-sidebar'),
    btnExpandSidebar: document.getElementById('btn-expand-sidebar'),
    btnThemeToggle: document.getElementById('btn-theme-toggle'),
    themeToggleLabel: document.getElementById('theme-toggle-label'),
    sidebarFileCount: document.getElementById('sidebar-file-count'),
    sidebarSearchTrigger: document.getElementById('sidebar-search-trigger'),
    countAll: document.getElementById('count-all'),
    countApps: document.getElementById('count-apps'),
    countRecent: document.getElementById('count-recent'),
    countStarred: document.getElementById('count-starred'),
    countEdited: document.getElementById('count-edited'),
    countTrash: document.getElementById('count-trash'),
    treeRootCustom: document.getElementById('tree-root-custom'),
    treeRootCustomCount: document.getElementById('tree-root-custom-count'),
    treeRootAll: document.getElementById('tree-root-all'),
    treeRootFiletypeCount: document.getElementById('tree-root-filetype-count'),
    treeRootExt: document.getElementById('tree-root-ext'),
    treeRootExtCount: document.getElementById('tree-root-ext-count'),
    treeRootTest: document.getElementById('tree-root-test'),
    treeRootTestCount: document.getElementById('tree-root-test-count'),
    customFolderTree: document.getElementById('custom-folder-tree'),
    btnToggleExpandFolders: document.getElementById('btn-toggle-expand-folders'),
    btnToggleExpandLabel: document.getElementById('btn-toggle-expand-label'),
    btnNewRootFolder: document.getElementById('btn-new-root-folder'),
    btnResetCustomFolder: document.getElementById('btn-reset-custom-folder'),
    btnSidebarQuickImport: document.getElementById('btn-sidebar-quick-import'),
    categoryList: document.getElementById('category-list'),
    btnResetCategory: document.getElementById('btn-reset-category'),
    extList: document.getElementById('ext-list'),
    btnResetExt: document.getElementById('btn-reset-ext'),
    testCatList: document.getElementById('test-cat-list'),
    btnResetTestCat: document.getElementById('btn-reset-test-cat'),
    tagCloud: document.getElementById('tag-cloud'),
    btnResetTag: document.getElementById('btn-reset-tag'),
    storageSize: document.getElementById('storage-size'),
    btnCleanThumbs: document.getElementById('btn-clean-thumbs'),
    btnTwoWaySync: document.getElementById('btn-twoway-sync'),
    twoWaySyncLabel: document.getElementById('twoway-sync-label'),
    btnRelinkLocal: document.getElementById('btn-relink-local'),
    btnDesktopImport: document.getElementById('btn-desktop-import'),
    btnExportCsv: document.getElementById('btn-export-csv'),
    btnClearVault: document.getElementById('btn-clear-vault'),
    breadcrumbCurrent: document.getElementById('breadcrumb-current'),
    mainSearch: document.getElementById('main-search'),
    btnClearSearch: document.getElementById('btn-clear-search'),
    sortDropdown: document.getElementById('sort-dropdown'),
    sortSelectBtn: document.getElementById('sort-select-btn'),
    sortSelectLabel: document.getElementById('sort-select-label'),
    sortSelectMenu: document.getElementById('sort-select-menu'),
    btnImportFiles: document.getElementById('btn-import-files'),
    filePickerInput: document.getElementById('file-picker-input'),
    folderPickerInput: document.getElementById('folder-picker-input'),
    progressBanner: document.getElementById('progress-banner'),
    progressText: document.getElementById('progress-text'),
    progressRatio: document.getElementById('progress-ratio'),
    progressFill: document.getElementById('progress-fill'),
    trashBanner: document.getElementById('trash-banner'),
    btnEmptyTrash: document.getElementById('btn-empty-trash'),
    batchBar: document.getElementById('batch-bar'),
    batchCount: document.getElementById('batch-count'),
    btnBatchSelectAll: document.getElementById('btn-batch-select-all'),
    btnBatchClear: document.getElementById('btn-batch-clear'),
    batchActions: document.getElementById('batch-actions'),
    foldersSection: document.getElementById('folders-section'),
    folderScopeTabs: document.getElementById('folder-scope-tabs'),
    scopeCountAll: document.getElementById('scope-count-all'),
    scopeCountCustom: document.getElementById('scope-count-custom'),
    scopeCountFiletype: document.getElementById('scope-count-filetype'),
    scopeCountExt: document.getElementById('scope-count-ext'),
    scopeCountTest: document.getElementById('scope-count-test'),
    foldersSubtitle: document.getElementById('folders-subtitle'),
    btnFoldersAutoOrganize: document.getElementById('btn-folders-auto-organize'),
    btnFoldersNewCustom: document.getElementById('btn-folders-new-custom'),
    folderCards: document.getElementById('folder-cards'),
    // 专属文件夹详情页与 3D 环形轮播 DOM
    folderPageHero: document.getElementById('folder-page-hero'),
    btnFolderBack: document.getElementById('btn-folder-back'),
    folderHeroBadge: document.getElementById('folder-hero-badge'),
    folderHeroName: document.getElementById('folder-hero-name'),
    folderHeroStats: document.getElementById('folder-hero-stats'),
    btnHeroUploadFiles: document.getElementById('btn-hero-upload-files'),
    btnHeroUploadFolder: document.getElementById('btn-hero-upload-folder'),
    btnHeroAutoOrganize: document.getElementById('btn-hero-auto-organize'),
    btnHeroNewSubfolder: document.getElementById('btn-hero-new-subfolder'),
    folderSubfoldersWrap: document.getElementById('folder-subfolders-wrap'),
    subfoldersBarTitle: document.getElementById('subfolders-bar-title'),
    folderSubfoldersGrid: document.getElementById('folder-subfolders-grid'),
    btnFolderModeRing: document.getElementById('btn-folder-mode-ring'),
    btnFolderModeSpread: document.getElementById('btn-folder-mode-spread'),
    btnFolderModeList: document.getElementById('btn-folder-mode-list'),
    ringStageWrap: document.getElementById('ring-stage-wrap'),
    ringDynamicGlow: document.getElementById('ring-dynamic-glow'),
    ringGestureHint: document.getElementById('ring-gesture-hint'),
    ringViewport: document.getElementById('ring-viewport'),
    ringTrack: document.getElementById('ring-track'),
    btnRingPrev: document.getElementById('btn-ring-prev'),
    btnRingNext: document.getElementById('btn-ring-next'),
    btnDockPrev: document.getElementById('btn-dock-prev'),
    btnDockNext: document.getElementById('btn-dock-next'),
    ringFocusMeta: document.getElementById('ring-focus-meta'),
    ringFocusTitle: document.getElementById('ring-focus-title'),
    ringFocusSub: document.getElementById('ring-focus-sub'),
    btnRingOpen: document.getElementById('btn-ring-open'),
    btnRingStar: document.getElementById('btn-ring-star'),
    ringStarText: document.getElementById('ring-star-text'),
    btnRingSync: document.getElementById('btn-ring-sync'),
    btnRingTrash: document.getElementById('btn-ring-trash'),
    btnRingOrbit: document.getElementById('btn-ring-orbit'),
    ringOrbitLabel: document.getElementById('ring-orbit-label'),
    ringSpeedSlider: document.getElementById('ring-speed-slider'),
    ringSpeedFill: document.getElementById('ring-speed-fill'),
    ringSpeedThumb: document.getElementById('ring-speed-thumb'),
    ringSpeedValue: document.getElementById('ring-speed-value'),
    ringCounter: document.getElementById('ring-counter'),
    filesSection: document.querySelector('.files-section'),
    filesSectionTitle: document.getElementById('files-section-title'),
    filesResultMeta: document.getElementById('files-result-meta'),
    appsGroupBar: document.getElementById('apps-group-bar'),
    btnModeRing: document.getElementById('btn-mode-ring'),
    btnModeList: document.getElementById('btn-mode-list'),
    btnMode3d: document.getElementById('btn-mode-3d'),
    loadingSkeleton: document.getElementById('loading-skeleton'),
    fileTableWrap: document.getElementById('file-table-wrap'),
    checkAllBox: document.getElementById('check-all-box'),
    fileList: document.getElementById('file-list'),
    fileGrid3d: document.getElementById('file-grid-3d'),
    loadMoreWrap: document.getElementById('load-more-wrap'),
    btnLoadMore: document.getElementById('btn-load-more'),
    emptyState: document.getElementById('empty-state'),
    emptyIcon: document.getElementById('empty-icon'),
    emptyTitle: document.getElementById('empty-title'),
    emptyDesc: document.getElementById('empty-desc'),
    emptyActions: document.getElementById('empty-actions'),
    emptyFilterActions: document.getElementById('empty-filter-actions'),
    emptyBtnImport: document.getElementById('empty-btn-import'),
    emptyBtnDesktop: document.getElementById('empty-btn-desktop'),
    emptyBtnResetFilters: document.getElementById('empty-btn-reset-filters'),
    dropOverlay: document.getElementById('drop-overlay'),
    dropOverlayTitle: document.getElementById('drop-overlay-title'),
    dropOverlaySub: document.getElementById('drop-overlay-sub'),
    uploadFxExt: document.getElementById('upload-fx-ext'),
    uploadFxStatusText: document.getElementById('upload-fx-status-text'),
    uploadFxPercent: document.getElementById('upload-fx-percent'),
    uploadFxBar: document.getElementById('upload-fx-bar'),
    btnUploadFxClose: document.getElementById('btn-upload-fx-close'),
    // 预览/编辑/版本弹窗
    previewModal: document.getElementById('preview-modal'),
    previewPosition: document.getElementById('preview-position'),
    previewTitle: document.getElementById('preview-title'),
    editorDirtyBadge: document.getElementById('editor-dirty-badge'),
    previewMetaBar: document.getElementById('preview-meta-bar'),
    previewRelationsBar: document.getElementById('preview-relations-bar'),
    relationsSuitePill: document.getElementById('relations-suite-pill'),
    relationsPipeline: document.getElementById('relations-pipeline'),
    relationsPopover: document.getElementById('relations-popover'),
    btnRelationsManage: document.getElementById('btn-relations-manage'),
    btnPreviewLinks: document.getElementById('btn-preview-links'),
    metaEditorPanel: document.getElementById('meta-editor-panel'),
    metaTagsInput: document.getElementById('meta-tags-input'),
    metaNoteInput: document.getElementById('meta-note-input'),
    btnSaveMeta: document.getElementById('btn-save-meta'),
    btnCloseMeta: document.getElementById('btn-close-meta'),
    versionBanner: document.getElementById('version-banner'),
    versionBannerText: document.getElementById('version-banner-text'),
    btnVersionRevertCurrent: document.getElementById('btn-version-revert-current'),
    btnVersionBackLatest: document.getElementById('btn-version-back-latest'),
    previewBody: document.getElementById('preview-body'),
    editorContainer: document.getElementById('editor-container'),
    editorTextarea: document.getElementById('editor-textarea'),
    editorCharCount: document.getElementById('editor-char-count'),
    editorLineCount: document.getElementById('editor-line-count'),
    editorByteCount: document.getElementById('editor-byte-count'),
    editorDirtyStatus: document.getElementById('editor-dirty-status'),
    versionsPanel: document.getElementById('versions-panel'),
    btnCloseVersions: document.getElementById('btn-close-versions'),
    versionsList: document.getElementById('versions-list'),
    btnPrevFile: document.getElementById('btn-prev-file'),
    btnNextFile: document.getElementById('btn-next-file'),
    btnPreviewEdit: document.getElementById('btn-preview-edit'),
    btnPreviewSave: document.getElementById('btn-preview-save'),
    btnPreviewCancelEdit: document.getElementById('btn-preview-cancel-edit'),
    btnPreviewVersions: document.getElementById('btn-preview-versions'),
    btnPreviewMetaToggle: document.getElementById('btn-preview-meta-toggle'),
    btnPreviewRename: document.getElementById('btn-preview-rename'),
    btnPreviewMove: document.getElementById('btn-preview-move'),
    btnPreviewSync: document.getElementById('btn-preview-sync'),
    btnPreviewStar: document.getElementById('btn-preview-star'),
    btnPreviewOpen: document.getElementById('btn-preview-open'),
    btnPreviewReveal: document.getElementById('btn-preview-reveal'),
    btnPreviewTrash: document.getElementById('btn-preview-trash'),
    btnPreviewRestore: document.getElementById('btn-preview-restore'),
    btnPreviewPurge: document.getElementById('btn-preview-purge'),
    btnClosePreview: document.getElementById('btn-close-preview'),
    // 桌面导入弹窗
    desktopModal: document.getElementById('desktop-modal'),
    desktopModalTitle: document.getElementById('desktop-modal-title'),
    desktopModalSub: document.getElementById('desktop-modal-sub'),
    desktopModeTabs: document.getElementById('desktop-mode-tabs'),
    desktopFilterInput: document.getElementById('desktop-filter-input'),
    btnDesktopSelectAll: document.getElementById('btn-desktop-select-all'),
    btnDesktopRefresh: document.getElementById('btn-desktop-refresh'),
    desktopList: document.getElementById('desktop-list'),
    desktopSelectedInfo: document.getElementById('desktop-selected-info'),
    btnCloseDesktop: document.getElementById('btn-close-desktop'),
    btnCancelDesktop: document.getElementById('btn-cancel-desktop'),
    btnConfirmDesktop: document.getElementById('btn-confirm-desktop'),
    // 同步弹窗
    syncModal: document.getElementById('sync-modal'),
    syncSummary: document.getElementById('sync-summary'),
    syncDirInput: document.getElementById('sync-dir-input'),
    btnCloseSync: document.getElementById('btn-close-sync'),
    btnCancelSync: document.getElementById('btn-cancel-sync'),
    btnConfirmSync: document.getElementById('btn-confirm-sync'),
    // 重命名弹窗
    renameModal: document.getElementById('rename-modal'),
    renameInput: document.getElementById('rename-input'),
    renameExtSuffix: document.getElementById('rename-ext-suffix'),
    btnCloseRename: document.getElementById('btn-close-rename'),
    btnCancelRename: document.getElementById('btn-cancel-rename'),
    btnConfirmRename: document.getElementById('btn-confirm-rename'),
    // Spotlight 搜索弹窗
    searchModal: document.getElementById('search-modal'),
    btnCloseSearch: document.getElementById('btn-close-search'),
    spotlightInput: document.getElementById('spotlight-input'),
    btnSpotlightClear: document.getElementById('btn-spotlight-clear'),
    spotlightResults: document.getElementById('spotlight-results'),
    spotlightCountMeta: document.getElementById('spotlight-count-meta'),
    // 新建/编辑嵌套文件夹弹窗
    folderModal: document.getElementById('folder-modal'),
    folderModalTitle: document.getElementById('folder-modal-title'),
    folderParentPill: document.getElementById('folder-parent-pill'),
    folderNameInput: document.getElementById('folder-name-input'),
    folderLivePreview: document.getElementById('folder-live-preview'),
    btnCloseFolderModal: document.getElementById('btn-close-folder-modal'),
    btnCancelFolderModal: document.getElementById('btn-cancel-folder-modal'),
    btnConfirmFolderModal: document.getElementById('btn-confirm-folder-modal'),
    // 移动文件到文件夹弹窗
    moveModal: document.getElementById('move-modal'),
    moveSummary: document.getElementById('move-summary'),
    moveFolderList: document.getElementById('move-folder-list'),
    btnMoveNewFolder: document.getElementById('btn-move-new-folder'),
    btnCloseMoveModal: document.getElementById('btn-close-move-modal'),
    btnCancelMoveModal: document.getElementById('btn-cancel-move-modal'),
    btnConfirmMoveModal: document.getElementById('btn-confirm-move-modal'),
    // 智能分类建夹弹窗
    organizeModal: document.getElementById('organize-modal'),
    organizeModalTitle: document.getElementById('organize-modal-title'),
    organizeModalSub: document.getElementById('organize-modal-sub'),
    organizeModeList: document.getElementById('organize-mode-list'),
    btnCloseOrganizeModal: document.getElementById('btn-close-organize-modal'),
    btnCancelOrganizeModal: document.getElementById('btn-cancel-organize-modal'),
    btnConfirmOrganizeModal: document.getElementById('btn-confirm-organize-modal'),
    // 测试文档关联映射弹窗
    linkModal: document.getElementById('link-modal'),
    linkModalSubtitle: document.getElementById('link-modal-subtitle'),
    linkSuiteInput: document.getElementById('link-suite-input'),
    btnSaveLinkSuite: document.getElementById('btn-save-link-suite'),
    linkSuiteSuggestions: document.getElementById('link-suite-suggestions'),
    linkSearchInput: document.getElementById('link-search-input'),
    linkCandidatesList: document.getElementById('link-candidates-list'),
    linkModalSummary: document.getElementById('link-modal-summary'),
    btnCloseLinkModal: document.getElementById('btn-close-link-modal'),
    btnDoneLinkModal: document.getElementById('btn-done-link-modal'),
    // 确认弹窗
    confirmModal: document.getElementById('confirm-modal'),
    confirmTitle: document.getElementById('confirm-title'),
    confirmMessage: document.getElementById('confirm-message'),
    btnCloseConfirm: document.getElementById('btn-close-confirm'),
    btnCancelConfirm: document.getElementById('btn-cancel-confirm'),
    btnOkConfirm: document.getElementById('btn-ok-confirm'),
    contextMenu: document.getElementById('vault-context-menu'),
    toastContainer: document.getElementById('toast-container')
  };

  // ==================== VisionOS 弹窗纵深背景状态同步 ====================
  function syncModalBodyState() {
    var anyOpen =
      !els.previewModal.classList.contains('hidden') ||
      !els.desktopModal.classList.contains('hidden') ||
      !els.syncModal.classList.contains('hidden') ||
      !els.renameModal.classList.contains('hidden') ||
      !els.searchModal.classList.contains('hidden') ||
      !els.folderModal.classList.contains('hidden') ||
      !els.moveModal.classList.contains('hidden') ||
      (els.organizeModal && !els.organizeModal.classList.contains('hidden')) ||
      !els.linkModal.classList.contains('hidden') ||
      !els.confirmModal.classList.contains('hidden');
    document.body.classList.toggle('modal-open', anyOpen);
  }

  // ==================== 15 类文件夹专属定制图标与真 3D 物理开合文件夹构建 ====================
  // 根据文件夹名称智能生成专属语义配色、图标类型、徽章与微纹理材质（无需手动选色）
  function resolveFolderVisualTheme(name) {
    var raw = String(name || '').trim();
    var leaf = raw.indexOf('/') !== -1 ? (raw.split('/').filter(Boolean).pop() || raw) : raw;
    if (/应用|软件|程序|(?:^|[^a-z])apps?(?:[^a-z]|$)/i.test(leaf)) {
      return { color: '#6366f1', emblemKey: '应用程序', badge: 'APP', motif: 'grid', label: '应用程序样式' };
    }
    if (/女声|女性|(?:^|[^a-z])female(?:[^a-z]|$)/i.test(leaf)) {
      return { color: '#ec4899', emblemKey: 'female', badge: 'FEMALE', motif: 'wave', label: '女声 / 女性人物样式' };
    }
    if (/男声|男性|(?:^|[^a-z])male(?:[^a-z]|$)/i.test(leaf)) {
      return { color: '#3b82f6', emblemKey: 'male', badge: 'MALE', motif: 'wave', label: '男声 / 男性人物样式' };
    }
    if (/视频|影片|录屏|剪辑|video|mp4|mov|mkv|avi|webm/i.test(leaf)) {
      var vTag = /mov/i.test(leaf) ? 'MOV' : (/mp4/i.test(leaf) ? 'MP4' : 'VIDEO');
      return { color: '#f43f5e', emblemKey: '视频', badge: vTag, motif: 'cinema', label: '视频影像样式' };
    }
    if (/音频|音色|语音|声音|配音|播客|audio|voice|mp3|wav|m4a|flac|aac|ogg/i.test(leaf)) {
      var aTag = /mp3/i.test(leaf) ? 'MP3' : (/wav/i.test(leaf) ? 'WAV' : (/m4a/i.test(leaf) ? 'M4A' : (/flac/i.test(leaf) ? 'FLAC' : 'AUDIO')));
      return { color: '#06b6d4', emblemKey: '音频', badge: aTag, motif: 'wave', label: '音频声线样式' };
    }
    if (/图片|图像|人像|形象|海报|照片|视觉|设计|figma|image|img|photo|jpg|jpeg|png|webp|svg/i.test(leaf)) {
      var iTag = /png/i.test(leaf) ? 'PNG' : (/jpg|jpeg/i.test(leaf) ? 'JPG' : (/webp/i.test(leaf) ? 'WEBP' : 'IMAGE'));
      return { color: '#8b5cf6', emblemKey: '图片', badge: iTag, motif: 'gallery', label: '图片视觉样式' };
    }
    if (/文本|文案|文档|笔记|需求|方案|合同|协议|prd|doc|txt|md/i.test(leaf)) {
      return { color: '#10b981', emblemKey: '文档', badge: 'TEXT', motif: 'paper', label: '文本文档样式' };
    }
    if (/表格|数据|统计|报表|预算|财务|excel|xls|csv|tsv/i.test(leaf)) {
      return { color: '#22c55e', emblemKey: '表格', badge: 'DATA', motif: 'grid', label: '数据表格样式' };
    }
    if (/密码|口令|隐私|保密|password|passwd|secret/i.test(leaf)) {
      return { color: '#f59e0b', emblemKey: 'lock', badge: 'LOCK', motif: 'grid', label: '密码与安全锁样式' };
    }
    if (/api[\s_-]*key|apikey|密钥|凭据|token|cert|证书|(?:^|[^a-z])key(?:[^a-z]|$)/i.test(leaf)) {
      return { color: '#a855f7', emblemKey: 'key', badge: 'KEY', motif: 'grid', label: '密钥与 API Key 样式' };
    }
    if (/服务器|主机|集群|节点|运维|server|vps|host|infra|ops/i.test(leaf)) {
      return { color: '#0ea5e9', emblemKey: 'server', badge: 'SERVER', motif: 'grid', label: '服务器集群样式' };
    }
    if (/代码|接口|脚本|前端|后端|工程|api|code|dev|sql|json/i.test(leaf)) {
      return { color: '#6366f1', emblemKey: '代码', badge: 'CODE', motif: 'grid', label: '代码工程样式' };
    }
    if (/测试计划|test[\s_-]*plan/i.test(leaf)) {
      return { color: '#38bdf8', emblemKey: '测试计划', badge: 'PLAN', motif: 'grid', label: '测试计划样式' };
    }
    if (/测试点|验收清单|检查点/i.test(leaf)) {
      return { color: '#c084fc', emblemKey: '测试点', badge: 'POINT', motif: 'grid', label: '测试点样式' };
    }
    if (/测试用例|用例集/i.test(leaf)) {
      return { color: '#22c55e', emblemKey: '测试用例', badge: 'CASE', motif: 'grid', label: '测试用例样式' };
    }
    if (/测试报告|验收报告|复测报告/i.test(leaf)) {
      return { color: '#f59e0b', emblemKey: '测试报告', badge: 'REPORT', motif: 'grid', label: '测试报告样式' };
    }
    if (/测试|质检|边界|压测|批测|异常|qa|test/i.test(leaf)) {
      return { color: '#14b8a6', emblemKey: 'flask', badge: 'TEST', motif: 'grid', label: '测试实验样式' };
    }
    if (/压缩|备份|归档|安装包|zip|rar|7z|dmg|backup/i.test(leaf)) {
      return { color: '#94a3b8', emblemKey: '压缩包', badge: 'ZIP', motif: 'grid', label: '归档压缩样式' };
    }
    if (/pdf|演示|ppt|幻灯片/i.test(leaf)) {
      return { color: '#fb923c', emblemKey: '演示', badge: 'SLIDE', motif: 'paper', label: '演示文稿样式' };
    }
    var hash = 0;
    for (var i = 0; i < leaf.length; i++) hash = ((hash << 5) - hash + leaf.charCodeAt(i)) | 0;
    var autoColor = CUSTOM_FOLDER_COLORS[Math.abs(hash) % CUSTOM_FOLDER_COLORS.length];
    var cleanBadge = leaf ? leaf.replace(/[^A-Za-z0-9]/g, '').slice(0, 5).toUpperCase() : '';
    return {
      color: autoColor,
      emblemKey: 'default',
      badge: cleanBadge || 'FOLDER',
      motif: 'grid',
      label: '智能定制目录样式'
    };
  }

  function folderEmblemSvg(name, strokeColor, fillColor) {
    var st = strokeColor || 'rgba(255,255,255,0.92)';
    var fl = fillColor || 'rgba(255,255,255,0.92)';
    if (name === 'female') {
      return (
        '<circle cx="12" cy="13.6" r="2.5" stroke="' + st + '" stroke-width="1.45"/>' +
        '<path d="M12 16.2v3.1M10.4 17.9h3.2" stroke="' + st + '" stroke-width="1.45" stroke-linecap="round"/>'
      );
    }
    if (name === 'male') {
      return (
        '<circle cx="11.1" cy="16.4" r="2.5" stroke="' + st + '" stroke-width="1.45"/>' +
        '<path d="M13 14.5l2.6-2.6M13.5 11.9h2.1v2.1" stroke="' + st + '" stroke-width="1.45" stroke-linecap="round" stroke-linejoin="round"/>'
      );
    }
    if (name === 'server') {
      return (
        '<rect x="7.4" y="11.5" width="9.2" height="3.3" rx="0.9" stroke="' + st + '" stroke-width="1.35"/>' +
        '<rect x="7.4" y="16.1" width="9.2" height="3.3" rx="0.9" stroke="' + st + '" stroke-width="1.35"/>' +
        '<circle cx="9.6" cy="13.15" r="0.7" fill="' + fl + '"/>' +
        '<circle cx="9.6" cy="17.75" r="0.7" fill="' + fl + '"/>' +
        '<path d="M12.2 13.15h2.6M12.2 17.75h2.6" stroke="' + st + '" stroke-width="1.2" stroke-linecap="round"/>'
      );
    }
    if (name === 'lock') {
      return (
        '<rect x="8.1" y="14.7" width="7.8" height="5.1" rx="1.3" stroke="' + st + '" stroke-width="1.4"/>' +
        '<path d="M9.8 14.7v-1.3a2.2 2.2 0 014.4 0v1.3" stroke="' + st + '" stroke-width="1.4" stroke-linecap="round"/>' +
        '<circle cx="12" cy="17.1" r="0.85" fill="' + fl + '"/>'
      );
    }
    if (name === 'key') {
      return (
        '<circle cx="9.7" cy="15.5" r="2.2" stroke="' + st + '" stroke-width="1.45"/>' +
        '<path d="M11.9 15.5h4.8M14.7 15.5v1.9M16.4 15.5v1.4" stroke="' + st + '" stroke-width="1.45" stroke-linecap="round"/>'
      );
    }
    if (name === '文档') {
      return (
        '<path d="M8.4 13h7.2M8.4 15.6h5.6M8.4 18.2h4" stroke="' + st + '" stroke-width="1.5" stroke-linecap="round"/>'
      );
    }
    if (name === '表格') {
      return (
        '<rect x="7.8" y="12.2" width="8.4" height="6.6" rx="1.2" stroke="' + st + '" stroke-width="1.35"/>' +
        '<path d="M7.8 14.8h8.4M11.6 12.2v6.6" stroke="' + st + '" stroke-width="1.2"/>'
      );
    }
    if (name === '演示') {
      return (
        '<rect x="7.4" y="12" width="9.2" height="6.2" rx="1.2" stroke="' + st + '" stroke-width="1.35"/>' +
        '<path d="M10.9 13.8l2.8 1.3-2.8 1.3v-2.6z" fill="' + fl + '"/>' +
        '<path d="M12 18.2v1.3M9.8 19.5h4.4" stroke="' + st + '" stroke-width="1.2" stroke-linecap="round"/>'
      );
    }
    if (name === 'PDF') {
      return (
        '<path d="M8.8 11.8h4.5l2.3 2.3v5.1a.9.9 0 01-.9.9H8.8a.9.9 0 01-.9-.9v-6.5a.9.9 0 01.9-.9z" stroke="' + st + '" stroke-width="1.3" stroke-linejoin="round"/>' +
        '<path d="M13.1 11.8v2.4h2.5M9.8 16.4h4.4" stroke="' + st + '" stroke-width="1.2" stroke-linecap="round" stroke-linejoin="round"/>'
      );
    }
    if (name === '图片') {
      return (
        '<circle cx="9.6" cy="13.8" r="1.25" fill="' + fl + '"/>' +
        '<path d="M7.2 18.8l3.2-3.2 2.1 1.8 1.9-2.2 2.5 3.6" stroke="' + st + '" stroke-width="1.45" stroke-linecap="round" stroke-linejoin="round"/>'
      );
    }
    if (name === '应用程序') {
      return (
        '<rect x="7.4" y="11.4" width="3.8" height="3.8" rx="1.1" fill="' + fl + '"/>' +
        '<rect x="12.8" y="11.4" width="3.8" height="3.8" rx="1.1" fill="' + fl + '" opacity="0.82"/>' +
        '<rect x="7.4" y="16.2" width="3.8" height="3.8" rx="1.1" fill="' + fl + '" opacity="0.82"/>' +
        '<rect x="12.8" y="16.2" width="3.8" height="3.8" rx="1.1" fill="' + fl + '"/>'
      );
    }
    if (name === '视频') {
      return (
        '<path d="M10.2 12.4l5.2 3.1-5.2 3.1v-6.2z" fill="' + fl + '"/>'
      );
    }
    if (name === '音频') {
      return (
        '<path d="M8.2 15.2v2.4M10.7 13.1v5.6M13.3 12.2v7.2M15.8 14.3v3.8" stroke="' + st + '" stroke-width="1.55" stroke-linecap="round"/>'
      );
    }
    if (name === '压缩包') {
      return (
        '<path d="M12 11.3v7.8M10.6 12.7h1.4M12 14.4h1.4M10.6 16.1h1.4" stroke="' + st + '" stroke-width="1.35" stroke-linecap="round"/>' +
        '<rect x="10.7" y="17.2" width="2.6" height="2.2" rx="0.8" fill="' + fl + '"/>'
      );
    }
    if (name === '代码') {
      return (
        '<path d="M9.7 13.1L7.3 15.5l2.4 2.4M14.3 13.1l2.4 2.4-2.4 2.4M12.7 12.3l-1.4 6.4" stroke="' + st + '" stroke-width="1.45" stroke-linecap="round" stroke-linejoin="round"/>'
      );
    }
    if (name === '字体') {
      return (
        '<path d="M9.1 18.6l2.9-6.6 2.9 6.6M10.2 16.4h3.6" stroke="' + st + '" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>'
      );
    }
    if (name === 'flask') {
      return (
        '<path d="M9.6 10.4h4.8" stroke="' + st + '" stroke-width="1.4" stroke-linecap="round"/>' +
        '<path d="M10.4 10.6v2.35l-2.85 4.65a1.25 1.25 0 001.07 1.9h6.76a1.25 1.25 0 001.07-1.9l-2.85-4.65V10.6" stroke="' + st + '" stroke-width="1.35" stroke-linejoin="round"/>' +
        '<path d="M8.85 16.05h6.3l.95 1.55a.85.85 0 01-.73 1.3H8.63a.85.85 0 01-.73-1.3l.95-1.55z" fill="' + fl + '" opacity="0.88"/>' +
        '<circle cx="11.2" cy="14.55" r="0.72" fill="' + fl + '"/>' +
        '<circle cx="13.2" cy="13.5" r="0.52" fill="' + fl + '" opacity="0.82"/>'
      );
    }
    if (name === '测试计划') {
      return (
        '<path d="M8.6 13.2h6.8M8.6 15.6h6.8M8.6 18h4.2" stroke="' + st + '" stroke-width="1.35" stroke-linecap="round"/>' +
        '<circle cx="15.2" cy="18" r="1.2" fill="' + fl + '"/>'
      );
    }
    if (name === '测试点') {
      return (
        '<circle cx="12" cy="15.5" r="3.4" stroke="' + st + '" stroke-width="1.35"/>' +
        '<circle cx="12" cy="15.5" r="1.25" fill="' + fl + '"/>' +
        '<path d="M12 11.1v1.2M12 18.7v1.2M7.6 15.5h1.2M15.2 15.5h1.2" stroke="' + st + '" stroke-width="1.2" stroke-linecap="round"/>'
      );
    }
    if (name === '测试用例') {
      return (
        '<path d="M8.6 15.6l2.3 2.3 4.6-4.6" stroke="' + st + '" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"/>'
      );
    }
    if (name === '测试报告') {
      return (
        '<rect x="8" y="15.6" width="2" height="3.2" rx="0.6" fill="' + fl + '" opacity="0.82"/>' +
        '<rect x="11" y="13.6" width="2" height="5.2" rx="0.6" fill="' + fl + '"/>' +
        '<rect x="14" y="12.1" width="2" height="6.7" rx="0.6" fill="' + fl + '"/>'
      );
    }
    // 其他 / 默认：几何星芒
    return (
      '<path d="M12 12.1l1 2.4 2.4 1-2.4 1-1 2.4-1-2.4-2.4-1 2.4-1 1-2.4z" fill="' + fl + '"/>'
    );
  }

  // 侧栏与搜索列表专用的 Iconsax Two-Tone Bulk 精致语义图标（16~20px 零杂讯、双层半透玻璃质感）
  function muteSidebarColor(emblemKey, fallbackHex, depth) {
    // 晶莹清透的磨砂玻璃色系（柔和不刺眼，同时在暗底上清晰通透、毫不发灰发暗）
    var MUTED_MAP = {
      '应用程序': '#7d8ef5',
      '视频': '#ea7188',
      '图片': '#9f89ef',
      '文档': '#52cc96',
      '音频': '#4cbcd9',
      'server': '#5ea9e3',
      'lock': '#edb747',
      'key': '#b78bef',
      '代码': '#7e93f5',
      '表格': '#52cc92',
      '演示': '#ed8e5c',
      'PDF': '#ed7474',
      '压缩包': '#c9b393',
      '字体': '#b4bdd1',
      '测试计划': '#65a6ef',
      '测试点': '#ab8bef',
      '测试用例': '#52cc8f',
      '测试报告': '#edb547',
      'flask': '#4cc9ba',
      'female': '#eb83ae',
      'male': '#6dadeb',
      '其他': '#b4bdd1'
    };
    if (depth && depth >= 2) {
      var SUB_MUTED_MAP = {
        '视频': '#f294a6',
        '图片': '#b9a7f5',
        '文档': '#7adcb0',
        '音频': '#78d0e8',
        '代码': '#9eaff7',
        'female': '#f2a5c5',
        'male': '#90c2f2'
      };
      return SUB_MUTED_MAP[emblemKey] || '#b9a7f5';
    }
    return MUTED_MAP[emblemKey] || '#9f89ef';
  }

  function sidebarSemanticSvg(emblemKey, c, sz, depth) {
    var s = sz || 18;
    var mc = muteSidebarColor(emblemKey, c, depth);
    // 晶透磨砂玻璃质感：68% 清透柔彩玻璃体 + 顶部白霜高光边 + 纯白清晰磨砂浮雕内图标
    var rim = 'rgba(255,255,255,0.82)';
    var fg = 'var(--sb-glass-glyph, #ffffff)';
    var fo = '0.68';
    var so = '0.92';
    var body = '';
    if (emblemKey === '应用程序') {
      body =
        '<rect x="2.8" y="3.2" width="18.4" height="17.6" rx="4.8" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<path d="M6.2 4.3H17.8" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<rect x="7.1" y="7.5" width="3.9" height="3.9" rx="1.1" fill="' + fg + '"/>' +
        '<rect x="13" y="7.5" width="3.9" height="3.9" rx="1.1" fill="' + fg + '" opacity="0.84"/>' +
        '<rect x="7.1" y="13.2" width="3.9" height="3.9" rx="1.1" fill="' + fg + '" opacity="0.84"/>' +
        '<rect x="13" y="13.2" width="3.9" height="3.9" rx="1.1" fill="' + fg + '"/>';
    } else if (emblemKey === '视频') {
      body =
        '<rect x="2.4" y="4.2" width="19.2" height="15.6" rx="4.6" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<path d="M5.6 5.3H18.4" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<path d="M10.1 8.8L15.4 12L10.1 15.2V8.8Z" fill="' + fg + '"/>';
    } else if (emblemKey === '图片') {
      body =
        '<rect x="2.6" y="3.4" width="18.8" height="17.2" rx="4.8" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<path d="M6 4.5H18" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<circle cx="8.8" cy="8.6" r="1.55" fill="' + fg + '"/>' +
        '<path d="M4.8 17.1L9.2 12.6C9.75 12.05 10.65 12.08 11.2 12.64L13.1 14.6L15.2 12.6C15.75 12.05 16.65 12.08 17.2 12.64L19.4 15" stroke="' + fg + '" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>';
    } else if (emblemKey === '文档') {
      body =
        '<path d="M6.4 2.8H13.5L19.2 8.5V17.6C19.2 19.6 17.7 21.2 15.6 21.2H6.4C4.4 21.2 3.2 19.6 3.2 17.6V6.4C3.2 4.4 4.4 2.8 6.4 2.8Z" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '" stroke-linejoin="round"/>' +
        '<path d="M6.2 3.9H12.8" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<path d="M13.5 3.1V7.2C13.5 8 14.1 8.6 14.9 8.6H18.9" stroke="rgba(255,255,255,0.65)" stroke-width="1.35" stroke-linecap="round" stroke-linejoin="round"/>' +
        '<path d="M7.8 12.5H14.8M7.8 16H12.3" stroke="' + fg + '" stroke-width="1.75" stroke-linecap="round"/>';
    } else if (emblemKey === '音频') {
      body =
        '<rect x="2.6" y="3.4" width="18.8" height="17.2" rx="5.2" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<path d="M6.2 4.5H17.8" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<path d="M7.6 10.5V13.5M10.5 8V16M13.5 9.2V14.8M16.4 10.9V13.1" stroke="' + fg + '" stroke-width="1.85" stroke-linecap="round"/>';
    } else if (emblemKey === 'server') {
      body =
        '<rect x="3" y="3.8" width="18" height="7" rx="2.6" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<rect x="3" y="13.2" width="18" height="7" rx="2.6" fill="' + mc + '" fill-opacity="0.58" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<path d="M5.4 4.8H18.6" stroke="' + rim + '" stroke-width="1.1" stroke-linecap="round"/>' +
        '<circle cx="7.2" cy="7.3" r="1.2" fill="' + fg + '"/>' +
        '<circle cx="7.2" cy="16.7" r="1.2" fill="' + fg + '"/>' +
        '<path d="M11.3 7.3H16.6M11.3 16.7H16.6" stroke="' + fg + '" stroke-width="1.65" stroke-linecap="round"/>';
    } else if (emblemKey === 'lock') {
      body =
        '<path d="M8.3 10.2V7.7C8.3 5.4 9.85 3.6 12 3.6C14.15 3.6 15.7 5.4 15.7 7.7V10.2" stroke="' + mc + '" stroke-width="1.95" stroke-opacity="0.96" stroke-linecap="round"/>' +
        '<rect x="4.2" y="9.8" width="15.6" height="11.2" rx="3.8" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<path d="M6.8 10.9H17.2" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<circle cx="12" cy="15.4" r="1.6" fill="' + fg + '"/>';
    } else if (emblemKey === 'key') {
      body =
        '<circle cx="8.5" cy="12" r="4.7" fill="' + mc + '" fill-opacity="0.74" stroke="' + mc + '" stroke-width="1.5" stroke-opacity="0.96"/>' +
        '<circle cx="8.5" cy="12" r="1.5" fill="' + fg + '"/>' +
        '<path d="M13.1 12H20.6M17.2 12V15.2M20 12V14.4" stroke="' + mc + '" stroke-width="2" stroke-linecap="round"/>';
    } else if (emblemKey === '表格') {
      body =
        '<rect x="2.8" y="3.8" width="18.4" height="16.4" rx="4.2" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<path d="M5.8 4.9H18.2" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<path d="M3.5 9.8H20.5M9.6 9.8V19.6" stroke="' + fg + '" stroke-width="1.6" stroke-linecap="round" stroke-opacity="0.9"/>';
    } else if (emblemKey === '演示') {
      body =
        '<rect x="2.8" y="3.8" width="18.4" height="12.8" rx="3.6" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<path d="M5.8 4.9H18.2" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<path d="M10.2 8L14.8 10.2L10.2 12.4V8Z" fill="' + fg + '"/>' +
        '<path d="M12 16.8V20M8.8 20H15.2" stroke="' + mc + '" stroke-width="1.8" stroke-opacity="0.94" stroke-linecap="round"/>';
    } else if (emblemKey === 'PDF') {
      body =
        '<path d="M6.4 2.8H13.5L19.2 8.5V17.6C19.2 19.6 17.7 21.2 15.6 21.2H6.4C4.4 21.2 3.2 19.6 3.2 17.6V6.4C3.2 4.4 4.4 2.8 6.4 2.8Z" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '" stroke-linejoin="round"/>' +
        '<path d="M6.2 3.9H12.8" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<path d="M8.3 15.4C10.3 11.2 12.1 10.2 14.8 14.9M8 14.6H15.2" stroke="' + fg + '" stroke-width="1.65" stroke-linecap="round"/>';
    } else if (emblemKey === '压缩包') {
      body =
        '<rect x="3.8" y="3" width="16.4" height="18" rx="4.2" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<path d="M6.5 4.1H17.5" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<path d="M12 4.4V13.8M10.4 7H12M12 9.4H13.6M10.4 11.8H12" stroke="' + fg + '" stroke-width="1.6" stroke-linecap="round"/>' +
        '<rect x="10" y="14.2" width="4" height="3.2" rx="1" fill="' + fg + '"/>';
    } else if (emblemKey === '代码') {
      body =
        '<rect x="2.6" y="3.8" width="18.8" height="16.4" rx="4.4" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<path d="M5.8 4.9H18.2" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<path d="M9.6 9.2L6.8 12L9.6 14.8M14.4 9.2L17.2 12L14.4 14.8" stroke="' + fg + '" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>';
    } else if (emblemKey === '字体') {
      body =
        '<rect x="2.8" y="3.4" width="18.4" height="17.2" rx="4.6" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<path d="M5.8 4.5H18.2" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<path d="M8.3 16.4L12 7.6L15.7 16.4M9.6 13.8H14.4" stroke="' + fg + '" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>';
    } else if (emblemKey === 'flask') {
      body =
        '<rect x="2.8" y="3.2" width="18.4" height="17.6" rx="4.8" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<path d="M6.2 4.3H17.8" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<path d="M9.3 6.9H14.7M10.3 7.1V10.3L7.2 15.2C6.75 15.9 7.25 16.85 8.1 16.85H15.9C16.75 16.85 17.25 15.9 16.8 15.2L13.7 10.3V7.1" stroke="' + fg + '" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>' +
        '<path d="M8.6 13.8H15.4L16.35 15.3C16.6 15.7 16.32 16.25 15.84 16.25H8.16C7.68 16.25 7.4 15.7 7.65 15.3L8.6 13.8Z" fill="' + fg + '" opacity="0.9"/>' +
        '<circle cx="11.2" cy="12.1" r="0.85" fill="' + fg + '"/>';
    } else if (emblemKey === '测试计划') {
      body =
        '<rect x="3.2" y="4.6" width="17.6" height="16.2" rx="4.4" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<path d="M8.2 3V5.8M15.8 3V5.8" stroke="' + mc + '" stroke-width="1.85" stroke-opacity="0.96" stroke-linecap="round"/>' +
        '<path d="M6.2 5.7H17.8" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<path d="M7.9 11.4H16.1M7.9 15.2H12.9" stroke="' + fg + '" stroke-width="1.75" stroke-linecap="round"/>';
    } else if (emblemKey === '测试点') {
      body =
        '<circle cx="12" cy="12" r="8.6" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<circle cx="12" cy="12" r="3.6" stroke="' + fg + '" stroke-width="1.65"/>' +
        '<circle cx="12" cy="12" r="1.4" fill="' + fg + '"/>';
    } else if (emblemKey === '测试用例') {
      body =
        '<rect x="3.2" y="3.2" width="17.6" height="17.6" rx="4.8" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<path d="M6.4 4.3H17.6" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<path d="M8.2 12.2L10.8 14.8L16 9.4" stroke="' + fg + '" stroke-width="1.95" stroke-linecap="round" stroke-linejoin="round"/>';
    } else if (emblemKey === '测试报告') {
      body =
        '<rect x="3.2" y="3.2" width="17.6" height="17.6" rx="4.6" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '"/>' +
        '<path d="M6.4 4.3H17.6" stroke="' + rim + '" stroke-width="1.2" stroke-linecap="round"/>' +
        '<path d="M8.4 16V13.2M12 16V9.7M15.6 16V7.9" stroke="' + fg + '" stroke-width="1.95" stroke-linecap="round"/>';
    } else if (emblemKey === 'female') {
      body =
        '<circle cx="12" cy="9.2" r="5" fill="' + mc + '" fill-opacity="0.72" stroke="' + mc + '" stroke-width="1.5" stroke-opacity="0.96"/>' +
        '<path d="M12 14.4V20.4M9.2 17.8H14.8" stroke="' + mc + '" stroke-width="1.95" stroke-linecap="round"/>';
    } else if (emblemKey === 'male') {
      body =
        '<circle cx="9.8" cy="14.2" r="5" fill="' + mc + '" fill-opacity="0.72" stroke="' + mc + '" stroke-width="1.5" stroke-opacity="0.96"/>' +
        '<path d="M13.6 10.4L19 5M14.6 5H19V9.4" stroke="' + mc + '" stroke-width="1.95" stroke-linecap="round" stroke-linejoin="round"/>';
    } else {
      body =
        '<path d="M3 7.2A2.6 2.6 0 015.6 4.6h3.4c.74 0 1.44.34 1.9.92l.9 1.08h6.6A2.6 2.6 0 0121 9.2v8a2.8 2.8 0 01-2.8 2.8H5.8A2.8 2.8 0 013 17.2V7.2z" fill="' + mc + '" fill-opacity="' + fo + '" stroke="' + mc + '" stroke-width="1.25" stroke-opacity="' + so + '" stroke-linejoin="round"/>' +
        '<path d="M3.2 10.6h5.8c.9 0 1.55-.95 2.45-.95h9.35v7.55a2.6 2.6 0 01-2.6 2.6H5.8a2.6 2.6 0 01-2.6-2.6v-6.6z" fill="#ffffff" fill-opacity="0.18"/>' +
        '<path d="M3.8 10.6h5.1c.85 0 1.5-.9 2.35-.9h8.95" stroke="' + rim + '" stroke-width="1.25" stroke-linecap="round"/>';
    }
    return '<svg class="sb-matte-icon sb-glass-icon" width="' + s + '" height="' + s + '" viewBox="0 0 24 24" fill="none">' + body + '</svg>';
  }

  function miniFolderSvg(color, name, size, depth) {
    var sz = size || 16;
    var theme = resolveFolderVisualTheme(name);
    var isKnownCat = !!(CAT_MAP[name] || TEST_CATEGORIES.some(function (t) { return t.name === name; }));
    var c = isKnownCat ? (color || theme.color) : theme.color;
    var emblemKey = isKnownCat ? name : theme.emblemKey;
    if (sz <= 20) {
      return sidebarSemanticSvg(emblemKey, c, sz, depth || 1);
    }
    var emblem = folderEmblemSvg(emblemKey, 'rgba(255,255,255,0.95)', 'rgba(255,255,255,0.95)');
    return (
      '<svg width="' + sz + '" height="' + sz + '" viewBox="0 0 24 24" fill="none">' +
        /* 背板与耳标（较深半透明层次） */
        '<path d="M2.5 6.4A2.4 2.4 0 014.9 4h4.45c.68 0 1.32.3 1.76.82l1.14 1.36h6.85a2.4 2.4 0 012.4 2.4v2.6H2.5V6.4z" fill="' + c + '" opacity="0.58"/>' +
        /* 夹层内页微光边 */
        '<rect x="4.5" y="6.8" width="15" height="3.6" rx="1.2" fill="rgba(255,255,255,0.34)"/>' +
        /* 前盖主体（左低右高弧形阶梯口，与 3D 文件夹统一造型） */
        '<path d="M4.6 10.3h4.2c1.1 0 1.6-1.8 2.9-1.8h7.5a2.6 2.6 0 012.6 2.6v7.5a2.6 2.6 0 01-2.6 2.6H4.8a2.6 2.6 0 01-2.6-2.6v-5.7a2.6 2.6 0 012.4-2.6z" fill="' + c + '"/>' +
        /* 暗黑微渐变阴影让白色专属图标高对比醒目 */
        '<path d="M4.6 10.3h4.2c1.1 0 1.6-1.8 2.9-1.8h7.5a2.6 2.6 0 012.6 2.6v7.5a2.6 2.6 0 01-2.6 2.6H4.8a2.6 2.6 0 01-2.6-2.6v-5.7a2.6 2.6 0 012.4-2.6z" fill="rgba(10,12,18,0.2)"/>' +
        /* 顶部阶梯玻璃高光边 */
        '<path d="M4.6 10.5h4.2c1.1 0 1.6-1.8 2.9-1.8h7.3" stroke="rgba(255,255,255,0.52)" stroke-width="0.95" stroke-linecap="round"/>' +
        /* 分类专属徽标 */
        emblem +
      '</svg>'
    );
  }

  function fileTypeIconSvg(category, size) {
    var s = size || 19;
    var c = (CAT_MAP[category] && CAT_MAP[category].color) || '#8b8b96';
    if (category === '图片') {
      return '<svg width="' + s + '" height="' + s + '" viewBox="0 0 20 20" fill="none"><rect x="2.5" y="3.5" width="15" height="13" rx="2.5" stroke="' + c + '" stroke-width="1.4"/><circle cx="7" cy="8" r="1.35" fill="' + c + '"/><path d="M3.5 14.5l4-3.7 2.8 2.3 2.3-2 3.9 3.4" stroke="' + c + '" stroke-width="1.35" stroke-linecap="round" stroke-linejoin="round"/></svg>';
    }
    if (category === '视频') {
      return '<svg width="' + s + '" height="' + s + '" viewBox="0 0 20 20" fill="none"><rect x="2.5" y="4" width="15" height="12" rx="2.5" stroke="' + c + '" stroke-width="1.4"/><path d="M8.5 7.5l4.3 2.5-4.3 2.5V7.5z" fill="' + c + '"/></svg>';
    }
    if (category === '音频') {
      return '<svg width="' + s + '" height="' + s + '" viewBox="0 0 20 20" fill="none"><path d="M8 14.5V6l8-1.5v8.5" stroke="' + c + '" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/><circle cx="6" cy="14.5" r="1.9" stroke="' + c + '" stroke-width="1.4"/><circle cx="14" cy="13" r="1.9" stroke="' + c + '" stroke-width="1.4"/></svg>';
    }
    if (category === '代码') {
      return '<svg width="' + s + '" height="' + s + '" viewBox="0 0 20 20" fill="none"><path d="M7 6.5L3.6 10 7 13.5M13 6.5L16.4 10 13 13.5M11.1 4.9L8.9 15.1" stroke="' + c + '" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/></svg>';
    }
    if (category === '压缩包') {
      return '<svg width="' + s + '" height="' + s + '" viewBox="0 0 20 20" fill="none"><rect x="3.5" y="3" width="13" height="14" rx="2.2" stroke="' + c + '" stroke-width="1.4"/><path d="M10 3v14M8.5 6h3M8.5 9h3M8.5 12h3" stroke="' + c + '" stroke-width="1.35" stroke-linecap="round"/></svg>';
    }
    if (category === '表格') {
      return '<svg width="' + s + '" height="' + s + '" viewBox="0 0 20 20" fill="none"><rect x="3" y="3.5" width="14" height="13" rx="2" stroke="' + c + '" stroke-width="1.4"/><path d="M3 8h14M8 8v8.5M13 8v8.5" stroke="' + c + '" stroke-width="1.3"/></svg>';
    }
    return '<svg width="' + s + '" height="' + s + '" viewBox="0 0 20 20" fill="none"><path d="M5 3h6.6L15.5 7v9a1.5 1.5 0 01-1.5 1.5H5A1.5 1.5 0 013.5 16V4.5A1.5 1.5 0 015 3z" stroke="' + c + '" stroke-width="1.4" stroke-linejoin="round"/><path d="M6.8 10.5h6.4M6.8 13.3h4.6" stroke="' + c + '" stroke-width="1.3" stroke-linecap="round"/></svg>';
  }

  function formatRelativeTime(ts) {
    if (!ts) return '刚刚';
    var diff = Math.max(0, Date.now() - ts);
    var mins = Math.floor(diff / 60000);
    if (mins < 2) return '刚刚更新';
    if (mins < 60) return mins + ' 分钟前';
    var hrs = Math.floor(mins / 60);
    if (hrs < 24) return hrs + ' 小时前';
    var days = Math.floor(hrs / 24);
    if (days < 30) return days + ' 天前';
    return Math.floor(days / 30) + ' 月前';
  }

  // 3D 文件夹前盖「左低右高弧形阶梯口」双层光学切角描边 + 顶部水晶高光棱线
  function renderFolderFrontRimSvg(tintRgb) {
    var topStroke = tintRgb ? ('rgba(' + tintRgb + ',0.78)') : 'rgba(255,255,255,0.74)';
    var outerStroke = tintRgb ? ('rgba(' + tintRgb + ',0.28)') : 'rgba(255,255,255,0.22)';
    return (
      '<svg class="f3d-front-rim" viewBox="0 0 162 90" width="162" height="90" fill="none" aria-hidden="true">' +
        '<path d="M16 11.5 L50 11.5 C59 11.5 64 0.75 74 0.75 L146 0.75 A15.25 15.25 0 0 1 161.25 16 L161.25 74 A15.25 15.25 0 0 1 146 89.25 L16 89.25 A15.25 15.25 0 0 1 0.75 74 L0.75 26.75 A15.25 15.25 0 0 1 16 11.5 Z" stroke="' + outerStroke + '" stroke-width="1.1"/>' +
        '<path d="M2.6 22.5 A15.25 15.25 0 0 1 16 11.6 L50 11.6 C59 11.6 64 0.9 74 0.9 L146 0.9 A15.25 15.25 0 0 1 159.8 11.5" stroke="' + topStroke + '" stroke-width="1.65" stroke-linecap="round"/>' +
        '<path d="M14 13.1 L50.5 13.1 C59.4 13.1 64.6 2.5 74.2 2.5 L147 2.5" stroke="rgba(255,255,255,0.26)" stroke-width="0.85" stroke-linecap="round"/>' +
      '</svg>'
    );
  }

  // 构建真 CSS 3D 物理开合文件夹（支持悬停翻盖开合、内页上浮扇开、金属拉链滑动与实时光影）
  function renderPhysical3DFolder(cat, stat) {
    var sizeText = escapeHtml(formatSize(stat.size));
    var relText = escapeHtml(formatRelativeTime(stat.latestAt));
    var styleVars =
      '--f-back:' + cat.back + ';' +
      '--f-tab:' + cat.tab + ';' +
      '--f-front:' + cat.front + ';' +
      (cat.cardA ? '--f-card-a:' + cat.cardA + ';' : '') +
      (cat.cardB ? '--f-card-b:' + cat.cardB + ';' : '');

    var papersHtml = '';
    var frontInnerHtml = '';

    if (cat.style === 'glass') {
      // 复刻参考图 Onboarding：双白纸页 + 磨砂玻璃前盖 + 双徽章 + 相对更新时间
      papersHtml =
        '<div class="f3d-sheet f3d-sheet-doc-1">' +
          '<span class="f3d-line" style="width:76%"></span>' +
          '<span class="f3d-line" style="width:58%"></span>' +
          '<span class="f3d-line" style="width:86%"></span>' +
        '</div>' +
        '<div class="f3d-sheet f3d-sheet-doc-2">' +
          '<span class="f3d-line" style="width:65%"></span>' +
          '<span class="f3d-line" style="width:88%"></span>' +
          '<span class="f3d-line" style="width:50%"></span>' +
        '</div>';
      frontInnerHtml =
        '<div class="f3d-footer-row">' +
          '<span class="f3d-avatars">' +
            '<span class="f3d-av" style="background:#2f6f6a">M</span>' +
            '<span class="f3d-av" style="background:#467a72">D</span>' +
          '</span>' +
          '<span class="f3d-pill-frost">' + relText + '</span>' +
        '</div>';
    } else if (cat.style === 'cobalt' || cat.style === 'design') {
      // 复刻参考图 Design System：紫/白/黄三卡扇开 + 炫蓝玻璃盖 + 大水印 + 计数胶囊
      var centerLabel = cat.style === 'design' ? 'Aa' : '&lt;/&gt;';
      var watermark = cat.style === 'design' ? 'a' : '{ }';
      papersHtml =
        '<div class="f3d-sheet f3d-swatch-l"></div>' +
        '<div class="f3d-sheet f3d-swatch-r"></div>' +
        '<div class="f3d-sheet f3d-swatch-c">' + centerLabel + '</div>';
      frontInnerHtml =
        '<span class="f3d-watermark">' + watermark + '</span>' +
        '<span class="f3d-top-pill">' + stat.count + ' 项</span>';
    } else if (cat.style === 'zipped') {
      // 复刻参考图 Zipped：哑光黑钛 + 物理金属拉链（悬停拉链滑块下移！）+ 容量胶囊
      var teeth = '';
      for (var t = 0; t < 8; t++) teeth += '<span class="f3d-zip-teeth"></span>';
      papersHtml = '';
      frontInnerHtml =
        '<div class="f3d-zipper">' + teeth + '</div>' +
        '<div class="f3d-footer-row" style="justify-content:flex-end">' +
          '<span class="f3d-pill-dark">ZIP · ' + sizeText + '</span>' +
        '</div>';
    } else {
      // 其他分类：彩色双斜卡 + 磨砂前盖 + 分类专属水印徽标 + 标签与体积胶囊
      var emblemWatermark =
        '<svg class="f3d-emblem-svg" width="34" height="34" viewBox="5 9 14 13" fill="none">' +
          folderEmblemSvg(cat.name, 'rgba(255,255,255,0.42)', 'rgba(255,255,255,0.42)') +
        '</svg>';
      papersHtml =
        '<div class="f3d-sheet f3d-card-a">' + escapeHtml(cat.tag) + '</div>' +
        '<div class="f3d-sheet f3d-card-b"></div>';
      frontInnerHtml =
        emblemWatermark +
        '<div class="f3d-footer-row">' +
          '<span class="f3d-pill-dark">' + escapeHtml(cat.tag) + '</span>' +
          '<span class="f3d-pill-frost">' + sizeText + '</span>' +
        '</div>';
    }

    return (
      '<div class="f3d-stage" style="' + styleVars + '">' +
        '<div class="f3d-shadow"></div>' +
        '<div class="f3d-back"></div>' +
        '<div class="f3d-papers">' + papersHtml + '</div>' +
        '<div class="f3d-front">' + renderFolderFrontRimSvg('') + frontInnerHtml + '</div>' +
      '</div>'
    );
  }

  // Type A：嵌套文件夹专属 3D 磨砂缎面叠层夹（与文件类型夹同系高质感玻璃语言，但以缎面暗彩+双层叠背+真实子夹珍珠白页签+右上子夹胶囊区分）
  function renderNested3DFolder(cf, childFolders, stat) {
    var theme = resolveFolderVisualTheme(cf.name);
    var accent = theme.color;
    var rgb = hexToRgbStr(accent);
    var sizeText = escapeHtml(formatSize(stat.size));
    var kidCnt = childFolders.length;
    var styleVars =
      '--f-accent:' + accent + ';' +
      '--f-rgb:' + rgb + ';';

    var chipsHtml = '';
    if (kidCnt >= 2) {
      var first = childFolders[0];
      var second = childFolders[1];
      var tA = resolveFolderVisualTheme(first.name);
      var tB = resolveFolderVisualTheme(second.name);
      chipsHtml =
        '<div class="f3d-sheet f3d-nested-tab f3d-nested-tab-a" style="--tab-c:' + escapeHtml(tA.color) + ';--tab-rgb:' + hexToRgbStr(tA.color) + '">' +
          '<span class="f3d-nested-tab-dot"></span>' +
          '<span class="f3d-nested-tab-txt">' + escapeHtml(first.name) + '</span>' +
        '</div>' +
        '<div class="f3d-sheet f3d-nested-tab f3d-nested-tab-b" style="--tab-c:' + escapeHtml(tB.color) + ';--tab-rgb:' + hexToRgbStr(tB.color) + '">' +
          '<span class="f3d-nested-tab-dot"></span>' +
          '<span class="f3d-nested-tab-txt">' + escapeHtml(second.name) + '</span>' +
        '</div>';
    } else if (kidCnt === 1) {
      var only = childFolders[0];
      var tOnly = resolveFolderVisualTheme(only.name);
      chipsHtml =
        '<div class="f3d-sheet f3d-nested-tab f3d-nested-tab-a" style="--tab-c:' + escapeHtml(tOnly.color) + ';--tab-rgb:' + hexToRgbStr(tOnly.color) + '">' +
          '<span class="f3d-nested-tab-dot"></span>' +
          '<span class="f3d-nested-tab-txt">' + escapeHtml(only.name) + '</span>' +
        '</div>' +
        '<div class="f3d-sheet f3d-nested-tab f3d-nested-tab-b f3d-nested-tab-blank"></div>';
    } else {
      chipsHtml =
        '<div class="f3d-sheet f3d-nested-tab f3d-nested-tab-a f3d-nested-tab-blank">' +
          '<span class="f3d-nested-paper-line" style="width:72%"></span>' +
          '<span class="f3d-nested-paper-line" style="width:48%"></span>' +
        '</div>' +
        '<div class="f3d-sheet f3d-nested-tab f3d-nested-tab-b f3d-nested-tab-blank"></div>';
    }

    var centerEmblem =
      '<svg class="f3d-emblem-svg f3d-nested-center-emblem" width="34" height="34" viewBox="5 9 14 13" fill="none">' +
        folderEmblemSvg(theme.emblemKey, 'rgba(255,255,255,0.88)', 'rgba(255,255,255,0.88)') +
      '</svg>';

    var topCornerPill = kidCnt > 0
      ? '<span class="f3d-nested-count-pill">' + kidCnt + ' 子夹</span>'
      : '<span class="f3d-nested-count-pill">' + stat.count + ' 项</span>';

    return (
      '<div class="f3d-stage f3d-stage--nested" style="' + styleVars + '">' +
        '<div class="f3d-shadow"></div>' +
        '<div class="f3d-nested-layer-2"></div>' +
        '<div class="f3d-back f3d-back--nested"></div>' +
        '<div class="f3d-papers">' + chipsHtml + '</div>' +
        '<div class="f3d-front f3d-front--nested motif-' + escapeHtml(theme.motif) + '">' +
          renderFolderFrontRimSvg('') +
          topCornerPill +
          centerEmblem +
          '<div class="f3d-footer-row">' +
            '<span class="f3d-pill-dark">' + escapeHtml(theme.badge) + '</span>' +
            '<span class="f3d-pill-frost">' + sizeText + '</span>' +
          '</div>' +
        '</div>' +
      '</div>'
    );
  }

  // Type C：测试专题专属 3D 精密 QA 档案盒（顶部 4 阶段链路进度灯条 + 工程规范黑卡 + 阶段遥测编号）
  function renderQaDossier3DFolder(tc, stat) {
    var rgb = tc.rgb || hexToRgbStr(tc.color || '#f59e0b');
    var sizeText = escapeHtml(formatSize(stat.size));
    var stageIdx = tc.stageIdx || 1;
    var stageNum = tc.stageNum || '01';
    var styleVars =
      '--f-accent:' + tc.color + ';' +
      '--f-rgb:' + rgb + ';';

    var railHtml = '';
    for (var s = 1; s <= 4; s++) {
      var cls = 'f3d-qa-seg' + (s === stageIdx ? ' is-current' : (s < stageIdx ? ' is-passed' : ''));
      railHtml += '<span class="' + cls + '"></span>';
    }

    var emblemSvg =
      '<svg class="f3d-qa-emblem" width="26" height="26" viewBox="5 9 14 13" fill="none">' +
        folderEmblemSvg(tc.name, 'rgba(255,255,255,0.92)', 'rgba(255,255,255,0.92)') +
      '</svg>';

    return (
      '<div class="f3d-stage f3d-stage--qa" style="' + styleVars + '">' +
        '<div class="f3d-shadow"></div>' +
        '<div class="f3d-back f3d-back--qa"></div>' +
        '<div class="f3d-papers">' +
          '<div class="f3d-sheet f3d-qa-sheet-a">' +
            '<span class="f3d-qa-sheet-bar"></span>' +
            '<span class="f3d-qa-sheet-code">' + stageNum + ' · ' + escapeHtml(tc.tag) + '</span>' +
            '<span class="f3d-qa-sheet-ln"></span>' +
            '<span class="f3d-qa-sheet-ln short"></span>' +
          '</div>' +
          '<div class="f3d-sheet f3d-qa-sheet-b">' +
            '<span class="f3d-qa-sheet-ln"></span>' +
            '<span class="f3d-qa-sheet-ln short"></span>' +
            '<span class="f3d-qa-sheet-ln"></span>' +
          '</div>' +
        '</div>' +
        '<div class="f3d-front f3d-front--qa">' +
          renderFolderFrontRimSvg('') +
          '<div class="f3d-qa-rail" aria-hidden="true">' + railHtml + '</div>' +
          '<div class="f3d-qa-center">' +
            emblemSvg +
            '<span class="f3d-qa-stage-id">STAGE ' + stageNum + '</span>' +
          '</div>' +
          '<div class="f3d-footer-row">' +
            '<span class="f3d-pill-dark">' + escapeHtml(tc.tag) + '</span>' +
            '<span class="f3d-pill-frost">' + (stat.count > 0 ? sizeText : '暂无文档') + '</span>' +
          '</div>' +
        '</div>' +
      '</div>'
    );
  }

  // ==================== 按文件后缀名自动归类（.md / .docx / .xlsx / .csv / .png 等） ====================
  var EXT_META_PRESETS = {
    md:       { color: '#818cf8', sub: 'Markdown 文档', emblemKey: '文档' },
    markdown: { color: '#818cf8', sub: 'Markdown 文档', emblemKey: '文档' },
    docx:     { color: '#3b82f6', sub: 'Word 文档', emblemKey: '文档' },
    doc:      { color: '#3b82f6', sub: 'Word 文档', emblemKey: '文档' },
    xlsx:     { color: '#10b981', sub: 'Excel 表格', emblemKey: '表格' },
    xls:      { color: '#10b981', sub: 'Excel 表格', emblemKey: '表格' },
    csv:      { color: '#14b8a6', sub: 'CSV 数据表', emblemKey: '表格' },
    tsv:      { color: '#14b8a6', sub: 'TSV 数据表', emblemKey: '表格' },
    pptx:     { color: '#fb923c', sub: 'PPT 演示文稿', emblemKey: '演示' },
    ppt:      { color: '#fb923c', sub: 'PPT 演示文稿', emblemKey: '演示' },
    pdf:      { color: '#f43f5e', sub: 'PDF 文档', emblemKey: 'PDF' },
    html:     { color: '#f97316', sub: 'HTML 网页报告', emblemKey: '代码' },
    htm:      { color: '#f97316', sub: 'HTML 网页报告', emblemKey: '代码' },
    txt:      { color: '#94a3b8', sub: '纯文本文档', emblemKey: '文档' },
    log:      { color: '#94a3b8', sub: '文本日志', emblemKey: '文档' },
    json:     { color: '#38bdf8', sub: 'JSON 结构化数据', emblemKey: '代码' },
    yaml:     { color: '#38bdf8', sub: 'YAML 配置文件', emblemKey: '代码' },
    yml:      { color: '#38bdf8', sub: 'YAML 配置文件', emblemKey: '代码' },
    xml:      { color: '#38bdf8', sub: 'XML 数据文件', emblemKey: '代码' },
    js:       { color: '#facc15', sub: 'JavaScript 脚本', emblemKey: '代码' },
    ts:       { color: '#60a5fa', sub: 'TypeScript 源码', emblemKey: '代码' },
    py:       { color: '#38bdf8', sub: 'Python 脚本', emblemKey: '代码' },
    sh:       { color: '#22c55e', sub: 'Shell 脚本', emblemKey: '代码' },
    css:      { color: '#a855f7', sub: 'CSS 样式表', emblemKey: '代码' },
    png:      { color: '#a855f7', sub: 'PNG 透明图像', emblemKey: '图片' },
    jpg:      { color: '#c084fc', sub: 'JPG 高清图片', emblemKey: '图片' },
    jpeg:     { color: '#c084fc', sub: 'JPEG 高清图片', emblemKey: '图片' },
    webp:     { color: '#d946ef', sub: 'WebP 轻量化图片', emblemKey: '图片' },
    gif:      { color: '#e879f9', sub: 'GIF 动图', emblemKey: '图片' },
    svg:      { color: '#f472b6', sub: 'SVG 矢量图', emblemKey: '图片' },
    mp4:      { color: '#ec4899', sub: 'MP4 高清视频', emblemKey: '视频' },
    mov:      { color: '#f43f5e', sub: 'MOV 视频素材', emblemKey: '视频' },
    mkv:      { color: '#fb7185', sub: 'MKV 视频素材', emblemKey: '视频' },
    webm:     { color: '#ec4899', sub: 'WebM 视频素材', emblemKey: '视频' },
    mp3:      { color: '#06b6d4', sub: 'MP3 音频素材', emblemKey: '音频' },
    wav:      { color: '#22d3ee', sub: 'WAV 无损音频', emblemKey: '音频' },
    flac:     { color: '#0ea5e9', sub: 'FLAC 无损音频', emblemKey: '音频' },
    m4a:      { color: '#38bdf8', sub: 'M4A 音频素材', emblemKey: '音频' },
    ogg:      { color: '#06b6d4', sub: 'OGG 音频素材', emblemKey: '音频' },
    aac:      { color: '#0ea5e9', sub: 'AAC 音频素材', emblemKey: '音频' },
    zip:      { color: '#2dd4bf', sub: 'ZIP 压缩归档', emblemKey: '压缩包' },
    rar:      { color: '#14b8a6', sub: 'RAR 压缩归档', emblemKey: '压缩包' },
    '7z':     { color: '#14b8a6', sub: '7Z 压缩归档', emblemKey: '压缩包' },
    tar:      { color: '#2dd4bf', sub: 'TAR 归档包', emblemKey: '压缩包' },
    gz:       { color: '#2dd4bf', sub: 'GZ 压缩归档', emblemKey: '压缩包' },
    app:      { color: '#6366f1', sub: 'macOS 应用程序', emblemKey: '应用程序' },
    exe:      { color: '#6366f1', sub: 'Windows 应用程序', emblemKey: '应用程序' },
    lnk:      { color: '#818cf8', sub: 'Windows 应用快捷方式', emblemKey: '应用程序' }
  };

  function getFileExtKey(item) {
    if (!item) return '无后缀';
    var raw = String(item.ext || '').trim().toLowerCase().replace(/^\.+/, '');
    if (!raw && item.name) {
      var dot = String(item.name).lastIndexOf('.');
      if (dot > 0 && dot < item.name.length - 1) {
        raw = String(item.name).slice(dot + 1).trim().toLowerCase();
      }
    }
    return raw || '无后缀';
  }

  function getExtMeta(extKey) {
    var key = String(extKey || '无后缀').toLowerCase();
    var preset = EXT_META_PRESETS[key];
    var color = preset ? preset.color : '';
    if (!color) {
      var h = 0;
      for (var i = 0; i < key.length; i++) h = ((h << 5) - h + key.charCodeAt(i)) | 0;
      color = CUSTOM_FOLDER_COLORS[Math.abs(h) % CUSTOM_FOLDER_COLORS.length];
    }
    var rgb = hexToRgbStr(color);
    var upper = key === '无后缀' ? 'FILE' : key.toUpperCase();
    var displayName = key === '无后缀' ? '无后缀文件' : ('.' + key);
    return {
      key: key,
      name: displayName,
      displayName: displayName,
      upper: upper,
      color: color,
      rgb: rgb,
      glow: 'rgba(' + rgb + ', 0.24)',
      sub: preset ? preset.sub : (upper + ' 格式文件'),
      emblemKey: preset ? preset.emblemKey : 'default'
    };
  }

  function buildExtStats() {
    var map = {};
    state.files.forEach(function (f) {
      var key = getFileExtKey(f);
      if (!map[key]) map[key] = { key: key, count: 0, size: 0, latestAt: 0 };
      map[key].count++;
      map[key].size += (f.size || 0);
      var t = f.updatedAt || f.createdAt || 0;
      if (t > map[key].latestAt) map[key].latestAt = t;
    });
    return Object.keys(map).map(function (k) {
      var st = map[k];
      st.meta = getExtMeta(k);
      return st;
    }).sort(function (a, b) {
      return b.count - a.count || a.key.localeCompare(b.key);
    });
  }

  // Type D：按后缀名自动归类 3D 磨砂玻璃格式夹（醒目等宽后缀字标 + 专属格式色调）
  function renderExt3DFolder(extStat) {
    var meta = extStat.meta;
    var sizeText = escapeHtml(formatSize(extStat.size));
    var styleVars =
      '--f-accent:' + meta.color + ';' +
      '--f-rgb:' + meta.rgb + ';';
    var badgeLabel = meta.key === '无后缀' ? 'RAW' : ('.' + meta.upper.slice(0, 5));

    return (
      '<div class="f3d-stage f3d-stage--nested" style="' + styleVars + '">' +
        '<div class="f3d-shadow"></div>' +
        '<div class="f3d-nested-layer-2"></div>' +
        '<div class="f3d-back f3d-back--nested"></div>' +
        '<div class="f3d-papers">' +
          '<div class="f3d-sheet f3d-nested-tab f3d-nested-tab-a" style="--tab-c:' + escapeHtml(meta.color) + ';--tab-rgb:' + meta.rgb + '">' +
            '<span class="f3d-nested-tab-dot"></span>' +
            '<span class="f3d-nested-tab-txt">' + escapeHtml(meta.upper.slice(0, 5)) + '</span>' +
          '</div>' +
          '<div class="f3d-sheet f3d-nested-tab f3d-nested-tab-b f3d-nested-tab-blank">' +
            '<span class="f3d-nested-paper-line" style="width:68%"></span>' +
            '<span class="f3d-nested-paper-line" style="width:46%"></span>' +
          '</div>' +
        '</div>' +
        '<div class="f3d-front f3d-front--nested motif-grid">' +
          renderFolderFrontRimSvg('') +
          '<span class="f3d-nested-count-pill">' + extStat.count + ' 项</span>' +
          '<span class="f3d-ext-wordmark">' + escapeHtml(badgeLabel) + '</span>' +
          '<div class="f3d-footer-row">' +
            '<span class="f3d-pill-dark">' + escapeHtml(meta.upper.slice(0, 5)) + '</span>' +
            '<span class="f3d-pill-frost">' + sizeText + '</span>' +
          '</div>' +
        '</div>' +
      '</div>'
    );
  }

  function emptyStateSvg(type) {
    if (type === 'trash') {
      return '<svg width="26" height="26" viewBox="0 0 24 24" fill="none"><path d="M4 7h16M9 7V5a1 1 0 011-1h4a1 1 0 011 1v2M6 7l1 12a2 2 0 002 1.8h6a2 2 0 002-1.8l1-12" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>';
    }
    if (type === 'search') {
      return '<svg width="26" height="26" viewBox="0 0 24 24" fill="none"><circle cx="11" cy="11" r="6.5" stroke="currentColor" stroke-width="1.5"/><path d="M16 16l4.5 4.5M8.8 11h4.4" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/></svg>';
    }
    return '<svg width="26" height="26" viewBox="0 0 24 24" fill="none"><path d="M3.5 7.5A2 2 0 015.5 5.5h4.2l1.8 2h7a2 2 0 012 2v8a2 2 0 01-2 2h-13a2 2 0 01-2-2v-10z" stroke="currentColor" stroke-width="1.5" stroke-linejoin="round"/><path d="M12 11v5m0 0l-2-2m2 2l2-2" stroke="#7eb0ff" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>';
  }

  // ==================== 实时 3D 陀螺仪倾斜与磁吸聚光物理引擎 ====================
  function bind3DTiltPhysics(container, selector, maxTiltDeg, opts) {
    var rxProp = (opts && opts.rxProp) || '--rx';
    var ryProp = (opts && opts.ryProp) || '--ry';
    var shouldSkip = (opts && opts.shouldSkip) || null;
    var activeCard = null;
    var rafId = null;
    var pendingEvent = null;

    function applyTilt() {
      rafId = null;
      if (!pendingEvent || !activeCard) return;
      if (shouldSkip && shouldSkip()) {
        resetCard(activeCard);
        return;
      }
      var rect = activeCard.getBoundingClientRect();
      if (!rect.width || !rect.height) return;
      var x = pendingEvent.clientX - rect.left;
      var y = pendingEvent.clientY - rect.top;
      var px = Math.max(0, Math.min(1, x / rect.width));
      var py = Math.max(0, Math.min(1, y / rect.height));
      var ry = ((px - 0.5) * 2 * maxTiltDeg).toFixed(2) + 'deg';
      var rx = ((0.5 - py) * 2 * maxTiltDeg).toFixed(2) + 'deg';
      activeCard.style.setProperty(rxProp, rx);
      activeCard.style.setProperty(ryProp, ry);
      activeCard.style.setProperty('--mx', (px * 100).toFixed(1) + '%');
      activeCard.style.setProperty('--my', (py * 100).toFixed(1) + '%');
    }

    function resetCard(card) {
      if (!card) return;
      card.classList.remove('tilting');
      card.style.setProperty(rxProp, '0deg');
      card.style.setProperty(ryProp, '0deg');
    }

    container.addEventListener('pointermove', function (e) {
      if (e.pointerType === 'touch' || state.draggingFolderId) return;
      if (shouldSkip && shouldSkip()) {
        resetCard(activeCard);
        activeCard = null;
        return;
      }
      var card = e.target.closest(selector);
      if (card !== activeCard) {
        resetCard(activeCard);
        activeCard = card;
        if (activeCard) activeCard.classList.add('tilting');
      }
      if (!activeCard) return;
      pendingEvent = e;
      if (!rafId) rafId = requestAnimationFrame(applyTilt);
    });

    container.addEventListener('pointerleave', function () {
      resetCard(activeCard);
      activeCard = null;
      pendingEvent = null;
    });
  }

  function bindRowSpotlight(container) {
    var rafId = null;
    var lastEv = null;
    container.addEventListener('pointermove', function (e) {
      if (e.pointerType === 'touch' || state.draggingFolderId) return;
      lastEv = e;
      if (rafId) return;
      rafId = requestAnimationFrame(function () {
        rafId = null;
        if (!lastEv) return;
        var row = lastEv.target.closest('.file-row');
        if (!row) return;
        var rect = row.getBoundingClientRect();
        row.style.setProperty('--mx', (lastEv.clientX - rect.left) + 'px');
        row.style.setProperty('--my', (lastEv.clientY - rect.top) + 'px');
      });
    });
  }

  // ==================== 工具函数 ====================
  function escapeHtml(str) {
    return String(str == null ? '' : str)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function escapeRegExp(str) {
    return str.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  }

  function highlightText(text, keyword) {
    var safe = escapeHtml(text);
    if (!keyword) return safe;
    try {
      var re = new RegExp('(' + escapeRegExp(escapeHtml(keyword)) + ')', 'ig');
      return safe.replace(re, '<mark class="hl">$1</mark>');
    } catch (_) {
      return safe;
    }
  }

  function formatSize(bytes) {
    var n = Number(bytes) || 0;
    if (n < 1024) return n + ' B';
    if (n < 1024 * 1024) return (n / 1024).toFixed(1) + ' KB';
    if (n < 1024 * 1024 * 1024) return (n / (1024 * 1024)).toFixed(1) + ' MB';
    return (n / (1024 * 1024 * 1024)).toFixed(2) + ' GB';
  }

  function utf8ByteLength(str) {
    if (typeof TextEncoder !== 'undefined') {
      return new TextEncoder().encode(str).length;
    }
    return unescape(encodeURIComponent(str)).length;
  }

  function formatTime(ts) {
    if (!ts) return '-';
    var d = new Date(ts);
    var y = d.getFullYear();
    var m = String(d.getMonth() + 1).padStart(2, '0');
    var day = String(d.getDate()).padStart(2, '0');
    var hh = String(d.getHours()).padStart(2, '0');
    var mm = String(d.getMinutes()).padStart(2, '0');
    return y + '-' + m + '-' + day + ' ' + hh + ':' + mm;
  }

  function indexToExcelCol(idx) {
    var s = '';
    var n = idx + 1;
    while (n > 0) {
      var rem = (n - 1) % 26;
      s = String.fromCharCode(65 + rem) + s;
      n = Math.floor((n - 1) / 26);
    }
    return s;
  }

  function toast(message, type) {
    var el = document.createElement('div');
    el.className = 'toast ' + (type || 'info');
    el.innerHTML = '<span class="toast-dot"></span><span class="toast-msg">' + escapeHtml(message) + '</span>';
    els.toastContainer.appendChild(el);
    setTimeout(function () {
      el.style.opacity = '0';
      el.style.transform = 'translateY(6px)';
      el.style.transition = 'opacity 0.2s, transform 0.2s';
      setTimeout(function () {
        if (el.parentNode) el.parentNode.removeChild(el);
      }, 220);
    }, 3400);
  }

  function showProgress(text, done, total) {
    els.progressBanner.classList.remove('hidden');
    els.progressText.textContent = text;
    els.progressRatio.textContent = done + ' / ' + total;
    var pct = total > 0 ? Math.min(100, Math.round((done / total) * 100)) : 0;
    els.progressFill.style.width = pct + '%';
  }

  function hideProgress() {
    els.progressBanner.classList.add('hidden');
    els.progressFill.style.width = '0%';
  }

  function apiJson(url, options) {
    return fetch(url, options || {}).then(function (res) {
      return res.json().then(function (data) {
        if (!res.ok || !data.ok) {
          throw new Error((data && data.error) || ('请求失败 (' + res.status + ')'));
        }
        return data;
      }, function () {
        throw new Error('服务器返回异常 (' + res.status + ')');
      });
    });
  }

  function findItemById(id) {
    for (var i = 0; i < state.files.length; i++) {
      if (state.files[i].id === id) return state.files[i];
    }
    for (var j = 0; j < state.trash.length; j++) {
      if (state.trash[j].id === id) return state.trash[j];
    }
    return null;
  }

  function replaceItemInState(updated) {
    if (!updated) return;
    var list = updated.trashed ? state.trash : state.files;
    for (var i = 0; i < list.length; i++) {
      if (list[i].id === updated.id) {
        list[i] = updated;
        return;
      }
    }
  }

  function getSelectedIds() {
    var validSet = {};
    state.filtered.forEach(function (f) { validSet[f.id] = true; });
    return Object.keys(state.selectedIds).filter(function (id) {
      return state.selectedIds[id] && validSet[id];
    });
  }

  function clearSelection() {
    state.selectedIds = {};
    state.lastSelectedId = null;
    renderBatchBar();
    syncRowSelectionClasses();
  }

  function isEditableTarget(el) {
    if (!el) return false;
    var tag = (el.tagName || '').toUpperCase();
    return tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT' || el.isContentEditable;
  }

  // ==================== CSV / TSV 与 Office 内联渲染 ====================
  function parseDelimitedText(text, delimiter) {
    var rows = [];
    var row = [];
    var cell = '';
    var inQuotes = false;
    var str = String(text || '').replace(/^\uFEFF/, '');
    for (var i = 0; i < str.length; i++) {
      var ch = str[i];
      if (inQuotes) {
        if (ch === '"' && str[i + 1] === '"') {
          cell += '"';
          i++;
        } else if (ch === '"') {
          inQuotes = false;
        } else {
          cell += ch;
        }
      } else {
        if (ch === '"') {
          inQuotes = true;
        } else if (ch === delimiter) {
          row.push(cell);
          cell = '';
        } else if (ch === '\r') {
          if (str[i + 1] === '\n') i++;
          row.push(cell);
          rows.push(row);
          row = [];
          cell = '';
          if (rows.length >= 500) break;
        } else if (ch === '\n') {
          row.push(cell);
          rows.push(row);
          row = [];
          cell = '';
          if (rows.length >= 500) break;
        } else {
          cell += ch;
        }
      }
    }
    if (cell.length > 0 || row.length > 0) {
      row.push(cell);
      rows.push(row);
    }
    var maxCols = 1;
    rows.forEach(function (r) { if (r.length > maxCols) maxCols = r.length; });
    if (maxCols > 60) maxCols = 60;
    var normalized = rows.map(function (r) {
      var out = new Array(maxCols);
      for (var c = 0; c < maxCols; c++) out[c] = r[c] == null ? '' : r[c];
      return out;
    });
    return [{ name: '数据表', rows: normalized, colCount: maxCols, totalRows: rows.length, truncated: rows.length >= 500 }];
  }

  function renderSpreadsheetViewer(sheets) {
    if (!sheets || sheets.length === 0) {
      els.previewBody.innerHTML = '<div class="confirm-message">工作簿中暂无可显示的数据表</div>';
      return;
    }

    var activeIdx = 0;
    var filterKw = '';

    els.previewBody.innerHTML =
      '<div class="sheet-viewer">' +
        '<div class="sheet-toolbar">' +
          '<div class="sheet-tabs" id="sheet-tabs"></div>' +
          '<div class="sheet-tools-right">' +
            '<input id="sheet-filter-input" class="sheet-filter-input" type="text" placeholder="筛选当前表内容…" />' +
            '<span id="sheet-stats" class="sheet-stats"></span>' +
          '</div>' +
        '</div>' +
        '<div class="sheet-grid-wrap" id="sheet-grid-wrap"></div>' +
      '</div>';

    var tabsEl = document.getElementById('sheet-tabs');
    var filterEl = document.getElementById('sheet-filter-input');
    var statsEl = document.getElementById('sheet-stats');
    var gridEl = document.getElementById('sheet-grid-wrap');

    function drawTabs() {
      tabsEl.innerHTML = sheets.map(function (sh, idx) {
        return '<button class="sheet-tab' + (idx === activeIdx ? ' active' : '') + '" data-sheet-idx="' + idx + '" type="button">' +
          escapeHtml(sh.name) + '</button>';
      }).join('');
    }

    function drawGrid() {
      var sh = sheets[activeIdx];
      var rows = sh.rows || [];
      var colCount = sh.colCount || 1;
      var kw = filterKw.trim().toLowerCase();

      var matched = [];
      for (var r = 0; r < rows.length; r++) {
        if (!kw || r === 0) {
          matched.push({ idx: r + 1, cells: rows[r] });
        } else {
          var hit = rows[r].some(function (cell) {
            return String(cell || '').toLowerCase().indexOf(kw) !== -1;
          });
          if (hit) matched.push({ idx: r + 1, cells: rows[r] });
        }
      }

      statsEl.textContent =
        (kw ? ('命中 ' + Math.max(0, matched.length - (rows.length > 0 ? 1 : 0)) + ' 行 / ') : '') +
        '共 ' + sh.totalRows + ' 行 × ' + colCount + ' 列' +
        (sh.truncated ? '（已展示前 500 行）' : '');

      if (rows.length === 0) {
        gridEl.innerHTML = '<div class="confirm-message">该工作表为空</div>';
        return;
      }

      var thead = '<thead><tr><th class="row-num-col">#</th>';
      for (var c = 0; c < colCount; c++) thead += '<th>' + indexToExcelCol(c) + '</th>';
      thead += '</tr></thead>';

      var tbody = '<tbody>';
      matched.forEach(function (entry) {
        tbody += '<tr><td class="row-num-col">' + entry.idx + '</td>';
        for (var c = 0; c < colCount; c++) {
          var val = entry.cells[c] || '';
          tbody += '<td>' + (kw ? highlightText(val, filterKw.trim()) : escapeHtml(val)) + '</td>';
        }
        tbody += '</tr>';
      });
      tbody += '</tbody>';

      gridEl.innerHTML = '<table class="sheet-table">' + thead + tbody + '</table>';
    }

    tabsEl.addEventListener('click', function (e) {
      var btn = e.target.closest('[data-sheet-idx]');
      if (!btn) return;
      activeIdx = Number(btn.getAttribute('data-sheet-idx'));
      drawTabs();
      drawGrid();
    });

    filterEl.addEventListener('input', function () {
      filterKw = filterEl.value;
      drawGrid();
    });

    drawTabs();
    drawGrid();
  }

  function renderDocxViewer(blocks) {
    if (!blocks || blocks.length === 0) {
      els.previewBody.innerHTML = '<div class="confirm-message">文档暂无可显示的文本内容</div>';
      return;
    }
    var html = blocks.map(function (b) {
      if (b.type === 'heading') {
        var lv = Math.min(4, Math.max(1, Number(b.level) || 2));
        return '<h' + lv + '>' + escapeHtml(b.text) + '</h' + lv + '>';
      }
      if (b.type === 'table') {
        var rows = b.rows || [];
        if (!rows.length) return '';
        var t = '<table>';
        rows.forEach(function (r, rIdx) {
          var tag = rIdx === 0 ? 'th' : 'td';
          t += '<tr>' + r.map(function (cell) {
            return '<' + tag + '>' + escapeHtml(cell).replace(/\n/g, '<br />') + '</' + tag + '>';
          }).join('') + '</tr>';
        });
        t += '</table>';
        return t;
      }
      return '<p>' + escapeHtml(b.text).replace(/\n/g, '<br />') + '</p>';
    }).join('\n');
    els.previewBody.innerHTML = '<article class="preview-markdown">' + html + '</article>';
  }

  function renderPptxViewer(slides) {
    if (!slides || slides.length === 0) {
      els.previewBody.innerHTML = '<div class="confirm-message">演示文稿中未提取到文字幻灯片</div>';
      return;
    }
    var html = slides.map(function (s) {
      var linesHtml = (s.lines && s.lines.length)
        ? '<ul class="slide-lines">' + s.lines.map(function (l) { return '<li>' + escapeHtml(l) + '</li>'; }).join('') + '</ul>'
        : '<div style="color:var(--text-muted);font-size:12.5px">（本页无额外正文）</div>';
      return (
        '<div class="slide-card">' +
          '<div class="slide-card-head">' +
            '<span class="slide-num-pill">Slide ' + s.index + '</span>' +
            '<div class="slide-title">' + escapeHtml(s.title) + '</div>' +
          '</div>' +
          linesHtml +
        '</div>'
      );
    }).join('');
    els.previewBody.innerHTML = '<div class="slides-deck">' + html + '</div>';
  }

  // ==================== Markdown 渲染器 ====================
  function renderMarkdown(mdText) {
    var lines = String(mdText || '').replace(/\r\n/g, '\n').split('\n');
    var html = [];
    var i = 0;

    function renderInline(str) {
      var s = escapeHtml(str);
      s = s.replace(/`([^`]+)`/g, '<code>$1</code>');
      s = s.replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+|\/[^\s)]+)\)/g, '<a href="$2" target="_blank" rel="noopener noreferrer">$1</a>');
      s = s.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');
      s = s.replace(/\*([^*]+)\*/g, '<em>$1</em>');
      s = s.replace(/~~([^~]+)~~/g, '<del>$1</del>');
      return s;
    }

    function isTableSep(line) {
      return /^\s*\|?(\s*:?-+:?\s*\|)+\s*:?-+:?\s*\|?\s*$/.test(line);
    }

    function splitRow(line) {
      return line.trim().replace(/^\|/, '').replace(/\|$/, '').split('|').map(function (c) {
        return c.trim();
      });
    }

    while (i < lines.length) {
      var line = lines[i];

      if (/^```/.test(line.trim())) {
        var codeBuf = [];
        i++;
        while (i < lines.length && !/^```/.test(lines[i].trim())) {
          codeBuf.push(lines[i]);
          i++;
        }
        i++;
        html.push('<pre><code>' + escapeHtml(codeBuf.join('\n')) + '</code></pre>');
        continue;
      }

      if (!line.trim()) { i++; continue; }

      var hMatch = line.match(/^(#{1,6})\s+(.+)$/);
      if (hMatch) {
        var level = hMatch[1].length;
        html.push('<h' + level + '>' + renderInline(hMatch[2]) + '</h' + level + '>');
        i++;
        continue;
      }

      if (/^(\*{3,}|-{3,}|_{3,})\s*$/.test(line.trim())) {
        html.push('<hr />');
        i++;
        continue;
      }

      if (line.indexOf('|') !== -1 && i + 1 < lines.length && isTableSep(lines[i + 1])) {
        var headers = splitRow(line);
        i += 2;
        var rows = [];
        while (i < lines.length && lines[i].trim() && lines[i].indexOf('|') !== -1) {
          rows.push(splitRow(lines[i]));
          i++;
        }
        var tHtml = '<table><thead><tr>';
        headers.forEach(function (h) { tHtml += '<th>' + renderInline(h) + '</th>'; });
        tHtml += '</tr></thead><tbody>';
        rows.forEach(function (r) {
          tHtml += '<tr>';
          headers.forEach(function (_, idx) {
            tHtml += '<td>' + renderInline(r[idx] || '') + '</td>';
          });
          tHtml += '</tr>';
        });
        tHtml += '</tbody></table>';
        html.push(tHtml);
        continue;
      }

      if (/^\s*>\s?/.test(line)) {
        var qLines = [];
        while (i < lines.length && /^\s*>\s?/.test(lines[i])) {
          qLines.push(lines[i].replace(/^\s*>\s?/, ''));
          i++;
        }
        html.push('<blockquote>' + qLines.map(renderInline).join('<br />') + '</blockquote>');
        continue;
      }

      if (/^\s*[-*+]\s+/.test(line)) {
        var ulItems = [];
        while (i < lines.length && /^\s*[-*+]\s+/.test(lines[i])) {
          ulItems.push('<li>' + renderInline(lines[i].replace(/^\s*[-*+]\s+/, '')) + '</li>');
          i++;
        }
        html.push('<ul>' + ulItems.join('') + '</ul>');
        continue;
      }

      if (/^\s*\d+\.\s+/.test(line)) {
        var olItems = [];
        while (i < lines.length && /^\s*\d+\.\s+/.test(lines[i])) {
          olItems.push('<li>' + renderInline(lines[i].replace(/^\s*\d+\.\s+/, '')) + '</li>');
          i++;
        }
        html.push('<ol>' + olItems.join('') + '</ol>');
        continue;
      }

      var pLines = [];
      while (
        i < lines.length &&
        lines[i].trim() &&
        !/^(#{1,6}\s|```|\s*>\s?|\s*[-*+]\s+|\s*\d+\.\s+)/.test(lines[i])
      ) {
        pLines.push(renderInline(lines[i]));
        i++;
      }
      html.push('<p>' + pLines.join('<br />') + '</p>');
    }

    return html.join('\n');
  }

  // ==================== 数据加载与过滤 ====================
  function loadData(silent) {
    if (!state.initialized) {
      state.loading = true;
      els.loadingSkeleton.classList.remove('hidden');
      els.fileTableWrap.classList.add('hidden');
      els.fileGrid3d.classList.add('hidden');
      els.emptyState.classList.add('hidden');
    }

    return Promise.all([
      apiJson('/api/library'),
      apiJson('/api/status')
    ]).then(function (results) {
      var nextFiles = results[0].files || [];
      var nextTrash = results[0].trash || [];
      var nextFolders = results[0].folders || [];
      var nextStatus = results[1];

      // 按后端 qaExpertMode 动态同步前端通用文案 / QA 专家文案
      var qaOn = Boolean(nextStatus && nextStatus.qaExpertMode);
      var orgFoot = document.getElementById('organize-modal-footer-info');
      if (orgFoot) {
        orgFoot.textContent = qaOn ? '主目录仅保留：测试音频 · 测试图片 · 测试视频' : '主目录仅保留：音频 · 图片 · 视频';
      }
      var fldLbl = document.getElementById('folder-name-label');
      if (fldLbl) {
        fldLbl.textContent = qaOn
          ? '文件夹名称（支持用 / 一次创建多级，如 测试音频/MP3/男声）'
          : '文件夹名称（支持用 / 一次创建多级，如 资料/照片/2026）';
      }

      // 首次初始化同步事件游标，避免加载历史事件重复弹窗；后续轮询实时播报电脑端改动/重命名
      var latestSeq = Number(nextStatus.syncEventSeq || 0);
      var newSyncEvents = [];
      if (state.lastSeenSyncSeq === null) {
        state.lastSeenSyncSeq = latestSeq;
      } else if (Array.isArray(nextStatus.recentSyncEvents)) {
        nextStatus.recentSyncEvents.forEach(function (ev) {
          if (ev && Number(ev.seq) > state.lastSeenSyncSeq) {
            newSyncEvents.push(ev);
            state.lastSeenSyncSeq = Number(ev.seq);
          }
        });
      }

      // 静默刷新时若文件数、目录数、体积与同步版本均无变化则不打断当前 DOM 动画
      if (
        silent &&
        state.initialized &&
        newSyncEvents.length === 0 &&
        nextFiles.length === state.files.length &&
        nextTrash.length === state.trash.length &&
        nextFolders.length === state.folders.length &&
        state.status &&
        nextStatus.totalSize === state.status.totalSize &&
        nextStatus.syncRevision === state.status.syncRevision &&
        nextStatus.twoWaySyncEnabled === state.status.twoWaySyncEnabled
      ) {
        return;
      }

      state.files = nextFiles;
      state.trash = nextTrash;
      state.folders = nextFolders;
      state.status = nextStatus;
      state.initialized = true;
      state.loading = false;
      els.loadingSkeleton.classList.add('hidden');

      if (newSyncEvents.length > 0) {
        newSyncEvents.forEach(function (ev) {
          if (ev.type === 'content') {
            toast('电脑端已修改「' + ev.name + '」，Vault 文件库已自动同步（v' + ev.versions + '）', 'success');
            if (state.previewId === ev.id && !state.editMode) {
              var updatedItem = findItemById(ev.id);
              if (updatedItem) {
                updatePreviewHeaderUI(updatedItem);
                renderPreviewContent(updatedItem);
                if (state.versionsOpen) loadVersions(ev.id);
              }
            }
          } else if (ev.type === 'rename') {
            toast('电脑端已重命名「' + ev.oldName + '」→「' + ev.name + '」，Vault 文件库已自动同步', 'success');
            if (state.previewId === ev.id) {
              var renamedItem = findItemById(ev.id);
              if (renamedItem) updatePreviewHeaderUI(renamedItem);
            }
          }
        });
      }

      var exist = {};
      state.files.forEach(function (f) { exist[f.id] = true; });
      state.trash.forEach(function (f) { exist[f.id] = true; });
      Object.keys(state.selectedIds).forEach(function (id) {
        if (!exist[id]) delete state.selectedIds[id];
      });
      if (state.customFolderId && !getFolderById(state.customFolderId)) {
        state.customFolderId = '';
        if (state.folderPage && state.folderPage.kind === 'custom') state.folderPage = null;
      }
      if (standalonePreviewId) {
        if (!state.previewId) {
          openPreview(standalonePreviewId, true);
        }
      } else {
        renderAll();
      }
    }).catch(function (err) {
      state.loading = false;
      els.loadingSkeleton.classList.add('hidden');
      if (!silent) toast('加载文件库失败：' + err.message, 'error');
    });
  }

  function getFilteredItems() {
    var now = Date.now();
    var source = state.view === 'trash' ? state.trash : state.files;

    var list = source.filter(function (item) {
      if (state.view === 'apps' && !isAppItem(item)) return false;
      if (state.appGroupFilter && isAppItem(item) && (item.appGroup || '效率') !== state.appGroupFilter) return false;
      if (state.view === 'recent' && (now - (item.createdAt || 0) > RECENT_MS)) return false;
      if (state.view === 'starred' && !item.starred) return false;
      if (state.view === 'edited' && !((item.versions || 1) > 1)) return false;
      if (state.category && item.category !== state.category) return false;
      if (state.extFilter && getFileExtKey(item) !== state.extFilter) return false;
      if (state.testCategory) {
        var tcObj = TEST_CATEGORIES.find(function (t) { return t.name === state.testCategory; });
        if (tcObj && !matchesTestCategory(item, tcObj)) return false;
      }
      if (state.customFolderId) {
        var subtree = getSubtreeFolderIdSet(state.customFolderId);
        if (!subtree[item.folderId]) return false;
      }
      if (!state.folderPage && !state.category && !state.extFilter && !state.testCategory && !state.customFolderId && !state.search && state.view !== 'trash') {
        if (state.folderScope === 'custom' && !item.folderId) return false;
        if (state.folderScope === 'test') {
          var isAnyTestDoc = TEST_CATEGORIES.some(function (t) { return matchesTestCategory(item, t); });
          if (!isAnyTestDoc) return false;
        }
      }
      if (state.tag) {
        var tags = Array.isArray(item.tags) ? item.tags : [];
        if (tags.indexOf(state.tag) === -1) return false;
      }
      if (state.search) {
        var kw = state.search.toLowerCase();
        var haystack = [
          item.name || '',
          item.ext || '',
          item.category || '',
          (item.tags || []).join(' '),
          item.note || ''
        ].join(' ').toLowerCase();
        if (haystack.indexOf(kw) === -1) return false;
      }
      return true;
    });

    list.sort(function (a, b) {
      if (state.sort === 'oldest') return (a.createdAt || 0) - (b.createdAt || 0);
      if (state.sort === 'name') return (a.name || '').localeCompare(b.name || '', 'zh-CN');
      if (state.sort === 'size') return (b.size || 0) - (a.size || 0);
      if (state.sort === 'type') return (a.ext || '').localeCompare(b.ext || '') || (a.name || '').localeCompare(b.name || '');
      if (state.sort === 'modified') return (b.updatedAt || 0) - (a.updatedAt || 0);
      return (b.createdAt || 0) - (a.createdAt || 0);
    });

    return list;
  }

  // ==================== 专属文件夹详情页 + 3D 环形轮播物理引擎 ====================
  var ringCardNodes = {}; // { [id]: HTMLElement }
  var ringPointerHovering = false;
  var ringDragging = false;
  var ringHintTimer = null;
  var ringLastDockId = null;
  var ringColorCache = {}; // { [id]: 'rgba(r,g,b,0.18)' }

  // 长文件名（含长数字串）中间省略：保留开头与完整后缀，悬停展示全名
  function middleEllipsis(name, maxLen) {
    var str = String(name || '');
    var limit = maxLen || 32;
    if (str.length <= limit) return str;
    var dot = str.lastIndexOf('.');
    var hasExt = dot > 0 && dot >= str.length - 8;
    var ext = hasExt ? str.slice(dot) : '';
    var tailKeep = Math.min(8, Math.max(4, ext.length + 3));
    var headKeep = Math.max(8, limit - tailKeep - 1);
    return str.slice(0, headKeep) + '…' + str.slice(str.length - tailKeep);
  }

  function dismissRingHint() {
    if (state.ringHintDismissed) return;
    state.ringHintDismissed = true;
    if (ringHintTimer) {
      clearTimeout(ringHintTimer);
      ringHintTimer = null;
    }
    if (els.ringGestureHint) els.ringGestureHint.classList.add('faded');
  }

  var ambientSampleCanvas = null;
  var ambientSampleCtx = null;
  var ringCachedVpW = 0;
  var ringCachedCardW = 0;
  var ringLastDockTotal = -1;
  var ringLastDockIdx = -1;

  function measureRingMetrics() {
    if (!els.ringViewport) return;
    var w = els.ringViewport.clientWidth;
    if (w > 0) ringCachedVpW = w;
    var firstCard = els.ringTrack && els.ringTrack.firstElementChild;
    if (firstCard && firstCard.offsetWidth > 0) {
      ringCachedCardW = firstCard.offsetWidth;
    } else if (!ringCachedCardW) {
      ringCachedCardW = Math.min(320, Math.max(248, window.innerHeight * 0.32));
    }
  }

  // 从中心卡片真实缩略图采样克制的主色调，产生柔和的动态环境弥散光（拖拽中跳过 Canvas 同步采样避免掉帧）
  function applyDynamicStageGlow(item, imgEl) {
    if (!els.ringStageWrap || !item) return;
    var fallbackMeta = getActiveFolderMeta();
    var fallbackGlow = (fallbackMeta && fallbackMeta.glow) || 'rgba(59, 130, 246, 0.2)';
    if (ringColorCache[item.id]) {
      els.ringStageWrap.style.setProperty('--stage-ambient', ringColorCache[item.id]);
      return;
    }
    if (ringDragging) return;
    if (!imgEl || !imgEl.complete || !imgEl.naturalWidth || isTextSvgThumb(item)) {
      els.ringStageWrap.style.setProperty('--stage-ambient', fallbackGlow);
      return;
    }
    try {
      if (!ambientSampleCanvas) {
        ambientSampleCanvas = document.createElement('canvas');
        ambientSampleCanvas.width = 18;
        ambientSampleCanvas.height = 18;
        ambientSampleCtx = ambientSampleCanvas.getContext('2d', { willReadFrequently: true });
      }
      var ctx = ambientSampleCtx;
      if (!ctx) return;
      ctx.clearRect(0, 0, 18, 18);
      ctx.drawImage(imgEl, 0, 0, 18, 18);
      var data = ctx.getImageData(0, 0, 18, 18).data;
      var rSum = 0, gSum = 0, bSum = 0, weightSum = 0;
      for (var i = 0; i < data.length; i += 4) {
        var a = data[i + 3];
        if (a < 100) continue;
        var r = data[i], g = data[i + 1], b = data[i + 2];
        var maxC = Math.max(r, g, b);
        var minC = Math.min(r, g, b);
        var sat = maxC === 0 ? 0 : (maxC - minC) / maxC;
        var lum = (r + g + b) / 3;
        // 避开纯黑/纯白像素，优先取有色氛围像素
        var w = (lum > 24 && lum < 235) ? (0.35 + sat * 2.2) : 0.08;
        rSum += r * w;
        gSum += g * w;
        bSum += b * w;
        weightSum += w;
      }
      if (weightSum > 0.5) {
        var ar = Math.round(rSum / weightSum);
        var ag = Math.round(gSum / weightSum);
        var ab = Math.round(bSum / weightSum);
        // 压低过亮/过饱和，保证暗色 UI 高级克制
        var avg = (ar + ag + ab) / 3;
        ar = Math.round(avg + (ar - avg) * 0.78);
        ag = Math.round(avg + (ag - avg) * 0.78);
        ab = Math.round(avg + (ab - avg) * 0.78);
        var ambient = 'rgba(' + ar + ', ' + ag + ', ' + ab + ', 0.21)';
        var cacheKeys = Object.keys(ringColorCache);
        if (cacheKeys.length >= 60) delete ringColorCache[cacheKeys[0]];
        ringColorCache[item.id] = ambient;
        els.ringStageWrap.style.setProperty('--stage-ambient', ambient);
        return;
      }
    } catch (_) {}
    els.ringStageWrap.style.setProperty('--stage-ambient', fallbackGlow);
  }

  // ==================== 嵌套虚拟文件夹树工具函数 ====================
  function hexToRgbStr(hex) {
    var h = String(hex || '#818cf8').replace('#', '');
    if (h.length === 3) h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2];
    var num = parseInt(h, 16);
    if (!Number.isFinite(num)) return '129, 140, 248';
    return ((num >> 16) & 255) + ', ' + ((num >> 8) & 255) + ', ' + (num & 255);
  }

  function getFolderById(id) {
    if (!id) return null;
    for (var i = 0; i < state.folders.length; i++) {
      if (state.folders[i].id === id) return state.folders[i];
    }
    return null;
  }

  function getChildFolders(parentId) {
    var pid = parentId || null;
    return state.folders.filter(function (f) { return (f.parentId || null) === pid; }).sort(function (a, b) {
      return (a.name || '').localeCompare(b.name || '', 'zh-CN');
    });
  }

  function getFolderAncestors(folderId) {
    var chain = [];
    var seen = {};
    var cur = getFolderById(folderId);
    while (cur && !seen[cur.id]) {
      seen[cur.id] = true;
      chain.unshift(cur);
      cur = cur.parentId ? getFolderById(cur.parentId) : null;
    }
    return chain;
  }

  function getSubtreeFolderIdSet(rootId) {
    var set = {};
    if (!rootId) return set;
    var queue = [rootId];
    set[rootId] = true;
    while (queue.length) {
      var cur = queue.shift();
      state.folders.forEach(function (f) {
        if (f.parentId === cur && !set[f.id]) {
          set[f.id] = true;
          queue.push(f.id);
        }
      });
    }
    return set;
  }

  function countFilesInFolderSubtree(folderId) {
    var set = getSubtreeFolderIdSet(folderId);
    var cnt = 0;
    state.files.forEach(function (f) {
      if (f.folderId && set[f.folderId]) cnt++;
    });
    return cnt;
  }

  function getActiveFolderMeta() {
    if (!state.folderPage) return null;
    if (state.folderPage.kind === 'custom') {
      var fld = getFolderById(state.folderPage.id);
      if (!fld) return null;
      var rgb = hexToRgbStr(fld.color);
      return {
        name: fld.name,
        color: fld.color || '#818cf8',
        rgb: rgb,
        glow: 'rgba(' + rgb + ', 0.24)',
        sub: '嵌套知识库目录'
      };
    }
    if (state.folderPage.kind === 'ext') {
      return getExtMeta(state.folderPage.name);
    }
    if (state.folderPage.kind === 'test-cat') {
      return TEST_CATEGORIES.find(function (t) { return t.name === state.folderPage.name; }) || null;
    }
    return CAT_MAP[state.folderPage.name] || null;
  }

  function modIndex(i, n) {
    if (!n) return 0;
    return ((i % n) + n) % n;
  }

  function enterFolderPage(kind, nameOrId) {
    if (state.view === 'trash') state.view = 'all';
    if (kind === 'custom') {
      var fld = getFolderById(nameOrId);
      if (!fld) return;
      state.folderPage = { kind: 'custom', id: fld.id, name: fld.name };
      state.customFolderId = fld.id;
      state.category = '';
      state.extFilter = '';
      state.testCategory = '';
      // 自动展开当前子目录的父级祖先链（不强制展开其下级子目录）
      getFolderAncestors(fld.id).forEach(function (anc) {
        if (anc.id !== fld.id) state.expandedFolders[anc.id] = true;
      });
    } else if (kind === 'ext') {
      state.folderPage = { kind: 'ext', name: nameOrId };
      state.extFilter = nameOrId;
      state.category = '';
      state.testCategory = '';
      state.customFolderId = '';
    } else if (kind === 'test-cat') {
      state.folderPage = { kind: 'test-cat', name: nameOrId };
      state.testCategory = nameOrId;
      state.category = '';
      state.extFilter = '';
      state.customFolderId = '';
    } else {
      state.folderPage = { kind: 'cat', name: nameOrId };
      state.category = nameOrId;
      state.extFilter = '';
      state.testCategory = '';
      state.customFolderId = '';
    }
    state.folderMode = 'ring';
    state.ringTarget = 0;
    state.ringCurrent = 0;
    state.renderLimit = PAGE_SIZE;
    state.selectedIds = {};
    ringLastDockId = null;
    clearRingNodes();
    renderAll();
    if (!state.ringHintDismissed && els.ringGestureHint) {
      els.ringGestureHint.classList.remove('faded');
      if (ringHintTimer) clearTimeout(ringHintTimer);
      ringHintTimer = setTimeout(dismissRingHint, 4200);
    }
    var scroller = document.querySelector('.content-scroll');
    if (scroller) scroller.scrollTo({ top: 0, behavior: 'smooth' });
  }

  function exitFolderPage() {
    stopRingAutoOrbit();
    stopRingLoop();
    clearRingNodes();
    state.folderPage = null;
    state.category = '';
    state.extFilter = '';
    state.testCategory = '';
    state.customFolderId = '';
    state.selectedIds = {};
    renderAll();
  }

  function getActiveViewMode() {
    if (state.folderPage) {
      if (state.folderMode === 'spread') return '3d';
      if (state.folderMode === 'list') return 'list';
      return 'ring';
    }
    return state.displayMode || 'list';
  }

  function isRingViewActive() {
    return getActiveViewMode() === 'ring' && state.filtered.length > 0;
  }

  function setUnifiedViewMode(mode) {
    if (state.folderPage) {
      setFolderMode(mode === '3d' ? 'spread' : mode);
      return;
    }
    if (state.displayMode === mode) return;
    state.displayMode = mode;
    if (mode !== 'ring') {
      stopRingAutoOrbit();
      stopRingLoop();
    } else {
      state.ringTarget = 0;
      state.ringCurrent = 0;
      ringLastDockId = null;
      clearRingNodes();
    }
    renderAppsGroupBar();
    renderBreadcrumb();
    renderFileList();
  }

  var APP_GROUP_ORDER = ['常用', '开发', '效率', '设计', '影音', '系统'];

  function isAppsContextActive() {
    if (state.view === 'apps') return true;
    if (state.folderPage && state.folderPage.kind === 'cat' && state.folderPage.name === '应用程序') return true;
    if (state.folderPage && state.folderPage.kind === 'custom' && state.folderPage.name === '应用程序') return true;
    return false;
  }

  function renderAppsGroupBar() {
    if (!els.appsGroupBar) return;
    if (!isAppsContextActive()) {
      els.appsGroupBar.classList.add('hidden');
      if (state.appGroupFilter) state.appGroupFilter = '';
      return;
    }
    var appItems = state.files.filter(isAppItem);
    var counts = {};
    appItems.forEach(function (it) {
      var g = it.appGroup || '效率';
      counts[g] = (counts[g] || 0) + 1;
    });
    var pills = ['<button class="apps-group-pill' + (!state.appGroupFilter ? ' active' : '') + '" type="button" data-app-group=""><span>全部</span><span class="apps-group-cnt">' + appItems.length + '</span></button>'];
    APP_GROUP_ORDER.forEach(function (g) {
      var c = counts[g] || 0;
      if (c === 0 && state.appGroupFilter !== g) return;
      pills.push(
        '<button class="apps-group-pill' + (state.appGroupFilter === g ? ' active' : '') + '" type="button" data-app-group="' + escapeHtml(g) + '">' +
          '<span>' + escapeHtml(g) + '</span><span class="apps-group-cnt">' + c + '</span>' +
        '</button>'
      );
    });
    els.appsGroupBar.innerHTML = pills.join('');
    els.appsGroupBar.classList.remove('hidden');
  }

  function setFolderMode(mode) {
    state.folderMode = mode;
    if (mode !== 'ring') {
      stopRingAutoOrbit();
      stopRingLoop();
    }
    renderAll();
  }

  function clearRingNodes() {
    ringCardNodes = {};
    ringLastDockId = null;
    ringLastDockIdx = -1;
    ringLastDockTotal = -1;
    if (els.ringTrack) els.ringTrack.innerHTML = '';
  }

  function stopRingLoop() {
    if (state.ringRafId) {
      cancelAnimationFrame(state.ringRafId);
      state.ringRafId = null;
    }
  }

  function getOrbitIntervalMs() {
    return Math.round(2400 / Math.max(0.5, Math.min(3.0, state.ringOrbitSpeed || 1.0)));
  }

  function restartRingOrbitTimer() {
    if (state.ringOrbitTimer) {
      clearInterval(state.ringOrbitTimer);
      state.ringOrbitTimer = null;
    }
    if (!state.ringAutoOrbit) return;
    state.ringOrbitTimer = setInterval(function () {
      if (!isRingViewActive()) return stopRingAutoOrbit();
      if (ringPointerHovering || ringDragging || document.body.classList.contains('modal-open')) return;
      stepRing(1);
    }, getOrbitIntervalMs());
  }

  function stopRingAutoOrbit() {
    state.ringAutoOrbit = false;
    if (state.ringOrbitTimer) {
      clearInterval(state.ringOrbitTimer);
      state.ringOrbitTimer = null;
    }
    if (els.btnRingOrbit) {
      els.btnRingOrbit.classList.remove('active-toggle');
    }
    if (els.ringOrbitLabel) {
      els.ringOrbitLabel.textContent = '自动旋转';
    }
  }

  function toggleRingAutoOrbit() {
    dismissRingHint();
    if (state.ringAutoOrbit) {
      stopRingAutoOrbit();
      return;
    }
    if (state.filtered.length <= 1) return;
    state.ringAutoOrbit = true;
    els.btnRingOrbit.classList.add('active-toggle');
    if (els.ringOrbitLabel) els.ringOrbitLabel.textContent = '旋转中';
    restartRingOrbitTimer();
  }

  function setRingOrbitSpeed(nextSpeed) {
    var clamped = Math.max(0.5, Math.min(3.0, Math.round(nextSpeed * 10) / 10));
    state.ringOrbitSpeed = clamped;
    var pct = ((clamped - 0.5) / 2.5) * 100;
    if (els.ringSpeedFill) els.ringSpeedFill.style.width = pct.toFixed(1) + '%';
    if (els.ringSpeedThumb) els.ringSpeedThumb.style.left = pct.toFixed(1) + '%';
    if (els.ringSpeedValue) els.ringSpeedValue.textContent = clamped.toFixed(1) + 'x';
    if (els.ringSpeedSlider) els.ringSpeedSlider.setAttribute('aria-valuenow', clamped.toFixed(1));
    if (state.ringAutoOrbit) {
      restartRingOrbitTimer();
    }
  }

  function stepRing(delta) {
    var n = state.filtered.length;
    if (n <= 1) return;
    dismissRingHint();
    state.ringTarget += delta;
    ensureRingLoop();
  }

  function spinRingToIndex(targetIdx) {
    var n = state.filtered.length;
    if (n <= 1) return;
    dismissRingHint();
    var curMod = modIndex(Math.round(state.ringTarget), n);
    var diff = targetIdx - curMod;
    if (diff > n / 2) diff -= n;
    if (diff < -n / 2) diff += n;
    state.ringTarget = Math.round(state.ringTarget) + diff;
    ensureRingLoop();
  }

  // 获取卡片所属文件夹的专属点缀主题色（进入某文件夹则统一用该文件夹色，全部视图则按文件归类色）
  function getCardTheme(item) {
    var folderMeta = getActiveFolderMeta();
    if (folderMeta) {
      return {
        name: folderMeta.name,
        sub: folderMeta.sub || item.category,
        color: folderMeta.color,
        rgb: folderMeta.rgb || '59, 130, 246',
        glow: folderMeta.glow || 'rgba(59, 130, 246, 0.24)'
      };
    }
    var catMeta = CAT_MAP[item.category] || CATEGORIES[CATEGORIES.length - 1];
    return {
      name: catMeta.name,
      sub: catMeta.sub || item.category,
      color: catMeta.color,
      rgb: catMeta.rgb || '59, 130, 246',
      glow: catMeta.glow || 'rgba(59, 130, 246, 0.24)'
    };
  }

  // 构建图2同款黑曜石微点阵实景缩略图卡片（保留 15 类文件夹独立点缀色与边缘微光，全格式内嵌完整真实缩略图）
  function buildObsidianArtifactCardHtml(item, slotIdx, kw) {
    var extLower = (item.ext || '').toLowerCase();
    var extUpper = (item.ext || item.category || 'FILE').toUpperCase().slice(0, 5);
    var isImg = !!IMAGE_EXTS[extLower];
    var isVid = !!VIDEO_EXTS[extLower];
    var hasThumb = supportsRealThumb(item);
    var cropCls = isTextSvgThumb(item)
      ? ' text-crop'
      : (isDocLikeThumb(item) ? ' doc-crop' : (AUDIO_EXTS[extLower] ? ' audio-crop' : ''));
    var thumbUrl = '/api/thumb?id=' + encodeURIComponent(item.id) + '&r=9&v=' + (item.updatedAt || 0);
    var verCount = item.versions || 1;

    var bgLayers =
      '<div class="art-dot-grid" aria-hidden="true"></div>' +
      '<div class="art-top-glow" aria-hidden="true"></div>' +
      '<div class="art-left-glow" aria-hidden="true"></div>' +
      '<div class="art-left-bloom" aria-hidden="true"></div>';

    var arrowSvg = '<svg width="11" height="11" viewBox="0 0 16 16" fill="none"><path d="M3.5 8h9M9 4.5L12.5 8 9 11.5" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>';
    var zoomBadge =
      '<span class="ring-zoom-badge" aria-hidden="true">' +
        '<svg width="19" height="19" viewBox="0 0 20 20" fill="none">' +
          '<circle cx="9" cy="9" r="5.5" stroke="currentColor" stroke-width="1.65"/>' +
          '<path d="M13.2 13.2L17 17M9 6.8v4.4M6.8 9h4.4" stroke="currentColor" stroke-width="1.65" stroke-linecap="round"/>' +
        '</svg>' +
      '</span>';

    var fallbackPocket =
      '<div class="art-pocket" aria-hidden="true">' +
        '<div class="art-pocket-back"></div>' +
        '<div class="art-pocket-sheet">' +
          '<span class="art-pocket-ext">' + escapeHtml(extUpper) + '</span>' +
          '<span class="art-pocket-line"></span>' +
          '<span class="art-pocket-line" style="width:12px"></span>' +
        '</div>' +
        '<div class="art-pocket-front"></div>' +
      '</div>';

    var isApp = isAppItem(item);
    var frameInner = hasThumb
      ? '<img class="ring-card-thumb' + (isApp ? ' thumb-app' : cropCls) + '" loading="lazy" decoding="async" src="' + thumbUrl + '" alt="" data-fallback-cat="' + escapeHtml(item.category) + '" data-fallback-ext="' + escapeHtml(extUpper) + '" />' +
        '<span class="ring-ext-pill">' + escapeHtml(isApp ? 'APP' : extUpper) + '</span>' +
        (isApp ? '<span class="app-launch-badge">▶ 点击启动</span>' : (isVid ? '<span class="card-3d-play-badge">▶</span>' : zoomBadge))
      : fallbackPocket +
        '<span class="ring-ext-pill">' + escapeHtml(extUpper) + '</span>' +
        zoomBadge;

    var badgeIcon =
      '<svg width="15" height="15" viewBox="5 9 14 13" fill="none">' +
        folderEmblemSvg(item.category, 'currentColor', 'currentColor') +
      '</svg>';

    var shortName = middleEllipsis(item.name, 22);
    var titleHtml = kw ? highlightText(shortName, kw) : escapeHtml(shortName);
    var metaLine = isApp
      ? ('应用程序' + (item.appVersion ? (' · v' + item.appVersion) : '') + ' · 点击启动')
      : (formatSize(item.size) + ' · ' + formatRelativeTime(item.updatedAt || item.createdAt) +
        (verCount > 1 ? (' · v' + verCount) : (item.from === 'desktop' ? ' · 桌面' : '')));
    var rightChip = item.starred
      ? '<span class="art-row-chip accent" title="已收藏">★</span>'
      : (verCount > 1
        ? '<span class="art-row-chip accent">v' + verCount + '</span>'
        : '<span class="art-row-chip">' + arrowSvg + '</span>');

    return (
      '<div class="art-card is-media' + (isApp ? ' is-app-card' : '') + '">' +
        bgLayers +
        '<div class="art-media-frame' + (isApp ? ' is-app' : (isImg || isVid ? ' is-photo' : '')) + '">' +
          frameInner +
        '</div>' +
        '<div class="art-media-footer">' +
          '<span class="art-row-icon">' + badgeIcon + '</span>' +
          '<div class="art-row-info">' +
            '<div class="art-row-val" title="' + escapeHtml(item.name) + '">' + titleHtml + '</div>' +
            '<div class="art-row-label">' + escapeHtml(metaLine) + '</div>' +
          '</div>' +
          rightChip +
        '</div>' +
      '</div>'
    );
  }

  function createRingCardNode(item, slotIdx) {
    var theme = getCardTheme(item);
    var card = document.createElement('div');
    card.className = 'ring-card';
    card.setAttribute('data-ring-id', item.id);
    card.style.setProperty('--card-accent', theme.color);
    card.style.setProperty('--card-rgb', theme.rgb);
    card.style.setProperty('--card-glow', theme.glow);

    card.innerHTML =
      '<div class="ring-card-shell">' +
        '<div class="ring-card-sweep"></div>' +
        buildObsidianArtifactCardHtml(item, slotIdx, '') +
        '<div class="ring-card-vignette"></div>' +
      '</div>';

    var img = card.querySelector('img.ring-card-thumb');
    if (img) {
      img.addEventListener('load', function () {
        if (state.ringFocusId === item.id) {
          applyDynamicStageGlow(item, img);
        }
      });
      img.addEventListener('error', function () {
        var frame = img.parentNode;
        if (!frame) return;
        frame.innerHTML =
          '<div class="ring-card-doc">' +
            fileTypeIconSvg(item.category, 34) +
            '<span class="card-3d-ext-pill">' + escapeHtml(item.ext || item.category) + '</span>' +
          '</div>';
      });
    }

    return card;
  }

  function updateRingDock(item, activeIdx, total) {
    if (!item) return;
    var changed = ringLastDockId !== item.id;
    if (!changed && ringLastDockIdx === activeIdx && ringLastDockTotal === total) {
      return;
    }
    ringLastDockId = item.id;
    ringLastDockIdx = activeIdx;
    ringLastDockTotal = total;
    state.ringFocusId = item.id;

    var isAppDock = isAppItem(item);
    var dockSubText = isAppDock
      ? ('应用程序' + (item.appVersion ? (' · v' + item.appVersion) : '') + ' · 点击启动')
      : (formatSize(item.size) + ' · ' + formatTime(item.updatedAt || item.createdAt) + ((item.versions || 1) > 1 ? (' · v' + item.versions) : ''));

    els.ringFocusTitle.textContent = middleEllipsis(item.name, 34);
    els.ringFocusTitle.title = item.name;
    els.ringFocusSub.textContent = dockSubText;

    if (els.btnRingOpen) {
      var openSpan = els.btnRingOpen.querySelector('span');
      if (openSpan) openSpan.textContent = isAppDock ? '启动应用' : '打开预览';
    }
    if (els.btnRingSync) {
      els.btnRingSync.classList.toggle('hidden', isAppDock);
    }
    if (els.btnRingStar) els.btnRingStar.classList.toggle('is-starred', !!item.starred);
    if (els.ringStarText) els.ringStarText.textContent = item.starred ? '已收藏' : '收藏';
    els.ringCounter.textContent = (activeIdx + 1) + ' / ' + total;

    if (changed && !ringDragging) {
      var centerNode = ringCardNodes[item.id];
      var centerImg = centerNode ? centerNode.querySelector('img.ring-card-thumb') : null;
      applyDynamicStageGlow(item, centerImg);
    }
  }

  function layoutRingFrame() {
    var list = state.filtered;
    var n = list.length;
    if (getActiveViewMode() !== 'ring' || n === 0) {
      stopRingLoop();
      return;
    }

    // 使用缓存尺寸，彻底消除每帧读取 clientWidth/offsetWidth 导致的强制同步回流
    if (!ringCachedVpW || !ringCachedCardW) measureRingMetrics();
    var vpW = ringCachedVpW || 960;
    var cardW = ringCachedCardW || Math.min(320, Math.max(248, window.innerHeight * 0.32));

    var centerFloat = state.ringCurrent;
    var centerInt = Math.round(centerFloat);
    var activeIdx = modIndex(centerInt, n);

    var halfWin = Math.min(3, Math.floor((n - 1) / 2));
    var visibleMap = {};
    var visibleEntries = [];

    for (var offset = -halfWin; offset <= halfWin; offset++) {
      var idx = modIndex(centerInt + offset, n);
      var item = list[idx];
      if (!item || visibleMap[item.id]) continue;
      visibleMap[item.id] = true;
      var delta = (centerInt + offset) - centerFloat;
      visibleEntries.push({ item: item, idx: idx, delta: delta });
    }
    if (n > 1 && n <= 6 && visibleEntries.length < n) {
      var backOffset = halfWin + 1;
      var bIdx = modIndex(centerInt + backOffset, n);
      var bItem = list[bIdx];
      if (bItem && !visibleMap[bItem.id]) {
        visibleMap[bItem.id] = true;
        visibleEntries.push({ item: bItem, idx: bIdx, delta: (centerInt + backOffset) - centerFloat });
      }
    }

    Object.keys(ringCardNodes).forEach(function (id) {
      if (!visibleMap[id]) {
        var old = ringCardNodes[id];
        if (old && old.parentNode) old.parentNode.removeChild(old);
        delete ringCardNodes[id];
      }
    });

    var stepX1 = Math.min(cardW * 0.80, vpW * 0.235);
    var stepX2 = Math.min(cardW * 0.68, vpW * 0.195);

    for (var vi = 0; vi < visibleEntries.length; vi++) {
      var entry = visibleEntries[vi];
      var id = entry.item.id;
      var node = ringCardNodes[id];
      if (!node) {
        node = createRingCardNode(entry.item, entry.idx);
        node._vignetteEl = node.querySelector('.ring-card-vignette');
        ringCardNodes[id] = node;
        els.ringTrack.appendChild(node);
      }

      var delta = entry.delta;
      var absD = Math.abs(delta);
      var sign = delta < 0 ? -1 : (delta > 0 ? 1 : 0);
      var isCenter = absD < 0.35;

      var x = absD <= 1
        ? delta * stepX1
        : sign * (stepX1 + (absD - 1) * stepX2);
      var z = -absD * 68;
      var y = absD <= 1
        ? absD * 4
        : (4 + (absD - 1) * 14);
      var rotY = absD <= 1
        ? (-delta * 27)
        : (-sign * Math.min(36, 27 + (absD - 1) * 7.5));
      var rotZ = absD <= 1
        ? (delta * 3.4)
        : (sign * Math.min(7.5, 3.4 + (absD - 1) * 2.8));
      var scale = absD <= 1
        ? (1 - absD * 0.115)
        : Math.max(0.62, 0.885 - (absD - 1) * 0.125);
      var opacity = absD <= 2.15
        ? Math.max(0.84, 1 - absD * 0.06)
        : Math.max(0, 1 - (absD - 2.15) / 0.55);
      var zIndex = Math.round(100 - absD * 26);

      // 纯 GPU 合成器变换（连续小数坐标 + 保持 translate3d 不退层 + 零 CSS filter 栅格化）
      node.style.transform =
        'translate3d(' + x.toFixed(2) + 'px,' + y.toFixed(2) + 'px,' + z.toFixed(2) + 'px) ' +
        'rotateY(' + rotY.toFixed(2) + 'deg) rotateZ(' + rotZ.toFixed(2) + 'deg) scale(' + scale.toFixed(4) + ')';
      node.style.opacity = opacity.toFixed(3);
      node.style.zIndex = String(zIndex);
      if (node._vignetteEl) {
        var dimOp = isCenter ? 0 : Math.min(0.42, absD * 0.17);
        node._vignetteEl.style.opacity = dimOp.toFixed(3);
      }
      if (node._isCenter !== isCenter) {
        node._isCenter = isCenter;
        node.classList.toggle('is-center', isCenter);
      }
      if (node._ringIdx !== entry.idx) {
        node._ringIdx = entry.idx;
        node.setAttribute('data-ring-idx', String(entry.idx));
      }
    }

    updateRingDock(list[activeIdx], activeIdx, n);
  }

  function ensureRingLoop() {
    if (state.ringRafId) return;
    var lastTs = 0;
    function tick(ts) {
      var dt = lastTs ? Math.min(0.05, Math.max(0.004, (ts - lastTs) / 1000)) : (1 / 60);
      lastTs = ts;
      var diff = state.ringTarget - state.ringCurrent;
      if (Math.abs(diff) < 0.0012 && !ringDragging) {
        state.ringCurrent = state.ringTarget;
        layoutRingFrame();
        state.ringRafId = null;
        var focusItem = state.filtered[modIndex(Math.round(state.ringCurrent), state.filtered.length)];
        if (focusItem) {
          var cNode = ringCardNodes[focusItem.id];
          applyDynamicStageGlow(focusItem, cNode ? cNode.querySelector('img.ring-card-thumb') : null);
        }
        return;
      }
      // 时间无关指数阻尼：60Hz / 120Hz ProMotion 刷新率下阻尼手感和跟手度完全一致
      var lambda = ringDragging ? 34 : 11.5;
      var alpha = 1 - Math.exp(-lambda * dt);
      state.ringCurrent += diff * alpha;
      layoutRingFrame();
      state.ringRafId = requestAnimationFrame(tick);
    }
    state.ringRafId = requestAnimationFrame(tick);
  }

  function renderFolderPageHero() {
    if (!state.folderPage) {
      els.folderPageHero.classList.add('hidden');
      return;
    }

    var meta = getActiveFolderMeta();
    var accent = (meta && meta.color) || '#3b82f6';
    var glow = (meta && meta.glow) || 'rgba(59,130,246,0.22)';
    els.folderPageHero.style.setProperty('--hero-accent', accent);
    els.folderPageHero.style.setProperty('--hero-glow', glow);
    els.folderPageHero.classList.remove('hidden');

    var totalBytes = 0;
    var latestAt = 0;
    state.filtered.forEach(function (f) {
      totalBytes += (f.size || 0);
      var t = f.updatedAt || f.createdAt || 0;
      if (t > latestAt) latestAt = t;
    });

    els.folderHeroBadge.innerHTML = miniFolderSvg(
      accent,
      state.folderPage.kind === 'ext' ? ((meta && meta.emblemKey) || '其他') : state.folderPage.name,
      28
    );
    if (state.folderPage.kind === 'custom') {
      var ancestors = getFolderAncestors(state.folderPage.id);
      els.folderHeroName.innerHTML = ancestors.map(function (anc, idx) {
        var isLast = idx === ancestors.length - 1;
        if (isLast) return '<span>' + escapeHtml(anc.name) + '</span>';
        return '<button class="hero-crumb-btn" type="button" data-jump-folder="' + escapeHtml(anc.id) + '">' + escapeHtml(anc.name) + '</button><span class="hero-crumb-sep">/</span>';
      }).join('');
      els.btnHeroNewSubfolder.classList.remove('hidden');
      if (els.btnHeroAutoOrganize) els.btnHeroAutoOrganize.classList.remove('hidden');
      if (els.btnHeroUploadFiles) els.btnHeroUploadFiles.classList.remove('hidden');
      if (els.btnHeroUploadFolder) els.btnHeroUploadFolder.classList.remove('hidden');

      var childFolders = getChildFolders(state.folderPage.id);
      if (childFolders.length > 0) {
        els.folderSubfoldersWrap.classList.remove('hidden');
        els.subfoldersBarTitle.textContent = '子文件夹（' + childFolders.length + '）';
        els.folderSubfoldersGrid.innerHTML = childFolders.map(function (cf) {
          var subCnt = countFilesInFolderSubtree(cf.id);
          var grandCnt = getChildFolders(cf.id).length;
          var metaTxt = subCnt + ' 个文件' + (grandCnt > 0 ? (' · ' + grandCnt + ' 个子目录') : '');
          var starHtml = cf.starred ? '<span class="subfolder-star-badge" title="已收藏文件夹">★</span>' : '';
          return (
            '<button class="subfolder-chip-card" type="button" draggable="true" data-open-custom-folder="' + escapeHtml(cf.id) + '">' +
              miniFolderSvg(cf.color || '#818cf8', cf.name, 24) +
              '<div class="subfolder-chip-info">' +
                '<div class="subfolder-chip-name" title="' + escapeHtml(cf.name) + '">' + escapeHtml(cf.name) + starHtml + '</div>' +
                '<div class="subfolder-chip-meta">' + escapeHtml(metaTxt) + '</div>' +
              '</div>' +
            '</button>'
          );
        }).join('');
      } else {
        els.folderSubfoldersWrap.classList.add('hidden');
      }
    } else {
      els.folderHeroName.textContent = state.folderPage.kind === 'ext'
        ? ((meta && meta.displayName) || ('.' + state.folderPage.name))
        : state.folderPage.name;
      els.btnHeroNewSubfolder.classList.add('hidden');
      if (els.btnHeroAutoOrganize) els.btnHeroAutoOrganize.classList.add('hidden');
      if (els.btnHeroUploadFiles) els.btnHeroUploadFiles.classList.add('hidden');
      if (els.btnHeroUploadFolder) els.btnHeroUploadFolder.classList.add('hidden');
      els.folderSubfoldersWrap.classList.add('hidden');
    }
    // 环形轮播模式下底部 Dock 已展示精确序号/总数，顶部精简为层级与最近更新时间，减少信息重复
    if (state.folderMode === 'ring') {
      els.folderHeroStats.textContent =
        (meta && meta.sub ? meta.sub : '专属 3D 文件夹') +
        (latestAt ? (' · 最近更新 ' + formatRelativeTime(latestAt)) : '') +
        ' · 共 ' + formatSize(totalBytes);
    } else {
      els.folderHeroStats.textContent =
        state.filtered.length + ' 个文件 · ' + formatSize(totalBytes) +
        (latestAt ? (' · ' + formatRelativeTime(latestAt)) : '') +
        (meta && meta.sub ? (' · ' + meta.sub) : '');
    }

    if (els.btnFolderModeRing) els.btnFolderModeRing.classList.toggle('active', state.folderMode === 'ring');
    if (els.btnFolderModeSpread) els.btnFolderModeSpread.classList.toggle('active', state.folderMode === 'spread');
    if (els.btnFolderModeList) els.btnFolderModeList.classList.toggle('active', state.folderMode === 'list');
  }

  // ==================== 渲染侧栏、批量条、真 3D 文件夹、列表与 3D 空间画廊 ====================
  function setBadgeCount(el, num) {
    el.textContent = num;
    el.classList.toggle('is-zero', num === 0);
    el.classList.toggle('has-count', num > 0);
  }

  function renderSidebar() {
    var now = Date.now();
    var appsCount = 0;
    var recentCount = 0;
    var starredCount = 0;
    var editedCount = 0;
    var catCounts = {};
    var tagCounts = {};

    state.files.forEach(function (f) {
      if (isAppItem(f)) appsCount++;
      if (now - (f.createdAt || 0) <= RECENT_MS) recentCount++;
      if (f.starred) starredCount++;
      if ((f.versions || 1) > 1) editedCount++;
      catCounts[f.category] = (catCounts[f.category] || 0) + 1;
      (f.tags || []).forEach(function (t) {
        tagCounts[t] = (tagCounts[t] || 0) + 1;
      });
    });
    (state.folders || []).forEach(function (fld) {
      if (fld && fld.starred) starredCount++;
    });

    els.sidebarFileCount.textContent = state.files.length + ' 个文件';
    setBadgeCount(els.countAll, state.files.length);
    setBadgeCount(els.countApps, appsCount);
    setBadgeCount(els.countRecent, recentCount);
    setBadgeCount(els.countStarred, starredCount);
    setBadgeCount(els.countEdited, editedCount);
    setBadgeCount(els.countTrash, state.trash.length);
    var totalBytes = state.status ? (state.status.totalSize || 0) : 0;
    var formattedSize = formatSize(totalBytes);
    els.storageSize.textContent = formattedSize;
    var storageTile = document.getElementById('storage-info-tile');
    if (storageTile) {
      storageTile.setAttribute('data-rail-tip', '存储空间 · ' + formattedSize);
    }
    var barFill = document.getElementById('storage-bar-fill');
    if (barFill) {
      var gb = totalBytes / (1024 * 1024 * 1024);
      var pct = totalBytes <= 0 ? 4 : Math.max(10, Math.min(92, Math.round(Math.log10(1 + gb * 9) * 62 + 12)));
      barFill.style.width = pct + '%';
    }

    // 同步侧栏双向实时同步状态条
    if (els.btnTwoWaySync && state.status) {
      var syncOn = state.status.twoWaySyncEnabled !== false;
      var linkedCnt = Number(state.status.linkedDesktopCount || 0);
      els.btnTwoWaySync.classList.toggle('active', syncOn);
      els.btnTwoWaySync.setAttribute(
        'data-rail-tip',
        syncOn
          ? ('实时同步 · 已开启' + (linkedCnt > 0 ? (' (' + linkedCnt + ')') : ''))
          : '实时同步 · 已暂停'
      );
      els.twoWaySyncLabel.innerHTML = syncOn
        ? ('<span>实时同步</span>' + (linkedCnt > 0 ? ('<span class="twoway-count">' + linkedCnt + ' 项</span>') : ''))
        : '<span>同步已暂停</span>';
    }

    // 渲染嵌套知识库目录树（支持无限级展开折叠、子目录计数、悬浮新建/重命名/删除与拖拽投放）
    els.btnResetCustomFolder.classList.toggle('hidden', !state.customFolderId);
    renderCustomFolderTree();

    var rootCustomCnt = getChildFolders(null).length;
    var activeFiletypeCnt = CATEGORIES.filter(function (c) { return (catCounts[c.name] || 0) > 0; }).length;
    var extStatsList = buildExtStats();
    var activeTestCnt = TEST_CATEGORIES.filter(function (tc) {
      return state.files.some(function (f) { return matchesTestCategory(f, tc); });
    }).length;
    if (els.treeRootCustomCount) els.treeRootCustomCount.textContent = String(rootCustomCnt);
    if (els.treeRootFiletypeCount) els.treeRootFiletypeCount.textContent = String(activeFiletypeCnt);
    if (els.treeRootExtCount) els.treeRootExtCount.textContent = String(extStatsList.length);
    if (els.treeRootTestCount) els.treeRootTestCount.textContent = String(activeTestCnt);

    var isScopeHome = !state.folderPage && state.view === 'all' && !state.category && !state.extFilter && !state.testCategory && !state.customFolderId;
    if (els.treeRootCustom) els.treeRootCustom.classList.toggle('scope-active', isScopeHome && state.folderScope === 'custom');
    if (els.treeRootAll) els.treeRootAll.classList.toggle('scope-active', isScopeHome && state.folderScope === 'filetype');
    if (els.treeRootExt) els.treeRootExt.classList.toggle('scope-active', isScopeHome && state.folderScope === 'ext');
    if (els.treeRootTest) els.treeRootTest.classList.toggle('scope-active', isScopeHome && state.folderScope === 'test');

    document.querySelectorAll('.nav-item').forEach(function (btn) {
      var isAllActive = btn.dataset.view === 'all' && state.view === 'all' && !state.category && !state.extFilter && !state.testCategory && !state.customFolderId && state.folderScope === 'all';
      var isOtherActive = btn.dataset.view !== 'all' && btn.dataset.view === state.view && !state.category && !state.extFilter && !state.testCategory && !state.customFolderId;
      btn.classList.toggle('active', isAllActive || isOtherActive);
    });

    els.btnResetCategory.classList.toggle('hidden', !state.category);
    els.categoryList.innerHTML = CATEGORIES.map(function (c) {
      var cnt = catCounts[c.name] || 0;
      var cls = 'cat-item' + (state.category === c.name ? ' active' : '') + (cnt === 0 ? ' empty-cat' : '');
      return (
        '<button class="' + cls + '" data-cat="' + escapeHtml(c.name) + '" type="button">' +
          '<span class="cat-folder-svg">' + miniFolderSvg(c.color, c.name, 17) + '</span>' +
          '<span class="cat-name">' + escapeHtml(c.name) + '</span>' +
          '<span class="cat-count">' + cnt + '</span>' +
        '</button>'
      );
    }).join('');

    // 按后缀名自动归类（.md / .docx / .xlsx / .csv / .png / .mp4 / .mp3 等）
    if (els.btnResetExt) els.btnResetExt.classList.toggle('hidden', !state.extFilter);
    if (els.extList) {
      if (extStatsList.length === 0) {
        els.extList.innerHTML = '<div class="nested-tree-empty">导入文件后自动按后缀归类</div>';
      } else {
        els.extList.innerHTML = extStatsList.map(function (es) {
          var cls = 'cat-item' + (state.extFilter === es.key ? ' active' : '');
          return (
            '<button class="' + cls + '" data-ext="' + escapeHtml(es.key) + '" type="button" title="' + escapeHtml(es.meta.displayName + ' · ' + es.meta.sub) + '">' +
              '<span class="cat-folder-svg">' + sidebarSemanticSvg(es.meta.emblemKey, es.meta.color, 17) + '</span>' +
              '<span class="cat-name ext-item-label">' + escapeHtml(es.meta.displayName) + '</span>' +
              '<span class="cat-count">' + es.count + '</span>' +
            '</button>'
          );
        }).join('');
      }
    }

    // 测试专题分类（测试计划 / 测试点 / 测试用例 / 测试报告）
    els.btnResetTestCat.classList.toggle('hidden', !state.testCategory);
    els.testCatList.innerHTML = TEST_CATEGORIES.map(function (tc) {
      var cnt = 0;
      state.files.forEach(function (f) { if (matchesTestCategory(f, tc)) cnt++; });
      var cls = 'cat-item' + (state.testCategory === tc.name ? ' active' : '') + (cnt === 0 ? ' empty-cat' : '');
      return (
        '<button class="' + cls + '" data-test-cat="' + escapeHtml(tc.name) + '" type="button">' +
          '<span class="cat-folder-svg">' + miniFolderSvg(tc.color, tc.name, 17) + '</span>' +
          '<span class="cat-name">' + escapeHtml(tc.name) + '</span>' +
          '<span class="cat-count">' + cnt + '</span>' +
        '</button>'
      );
    }).join('');

    els.btnResetTag.classList.toggle('hidden', !state.tag);
    var sortedTags = Object.keys(tagCounts).sort(function (a, b) {
      return tagCounts[b] - tagCounts[a] || a.localeCompare(b, 'zh-CN');
    });
    if (sortedTags.length === 0) {
      els.tagCloud.innerHTML = '<span class="tag-empty-hint">导入文件后自动生成标签</span>';
    } else {
      var MAX_COLLAPSED_TAGS = 8;
      var allVisible = sortedTags.slice(0, 28);
      var listToShow = state.tagsExpanded ? allVisible : allVisible.slice(0, MAX_COLLAPSED_TAGS);
      if (!state.tagsExpanded && state.tag && allVisible.indexOf(state.tag) >= MAX_COLLAPSED_TAGS) {
        listToShow = listToShow.concat([state.tag]);
      }
      var tagsHtml = listToShow.map(function (t) {
        var active = state.tag === t ? ' active' : '';
        return '<button class="tag-pill' + active + '" data-tag="' + escapeHtml(t) + '" type="button">' +
          '<span class="tag-hash">#</span>' +
          '<span class="tag-text">' + escapeHtml(t) + '</span>' +
          '<span class="tag-num">' + tagCounts[t] + '</span>' +
        '</button>';
      }).join('');
      if (allVisible.length > MAX_COLLAPSED_TAGS) {
        var remain = allVisible.length - MAX_COLLAPSED_TAGS;
        tagsHtml += '<button class="tag-pill tag-pill-more" data-tag-toggle="1" type="button">' +
          (state.tagsExpanded ? '收起' : ('+' + remain + ' 更多')) +
        '</button>';
      }
      els.tagCloud.innerHTML = tagsHtml;
    }
  }

  function updateToggleExpandFoldersBtn() {
    if (!els.btnToggleExpandFolders) return;
    els.btnToggleExpandFolders.classList.remove('hidden');
    var parentIds = [];
    state.folders.forEach(function (f) {
      if (getChildFolders(f.id).length > 0) parentIds.push(f.id);
    });
    var customOpen = !!(els.customFolderTree && !els.customFolderTree.classList.contains('collapsed'));
    var catOpen = !!(els.categoryList && !els.categoryList.classList.contains('collapsed'));
    var extOpen = !!(els.extList && !els.extList.classList.contains('collapsed'));
    var testOpen = !!(els.testCatList && !els.testCatList.classList.contains('collapsed'));
    var allNestedOpen = parentIds.length === 0 || parentIds.every(function (id) { return !!state.expandedFolders[id]; });
    var allExpanded = customOpen && catOpen && extOpen && testOpen && allNestedOpen;
    els.btnToggleExpandFolders.classList.toggle('is-expanded', allExpanded);
    els.btnToggleExpandFolders.title = allExpanded ? '一键收起全部目录' : '一键展开全部目录';
    if (els.btnToggleExpandLabel) {
      els.btnToggleExpandLabel.textContent = allExpanded ? '收起' : '展开';
    }
  }

  function renderCustomFolderTree() {
    if (!els.customFolderTree) return;
    var roots = getChildFolders(null);
    if (roots.length === 0) {
      els.customFolderTree.innerHTML = '<div class="nested-tree-empty">拖入本地文件夹自动保留层级，或点右上角 + 新建文件夹</div>';
      updateToggleExpandFoldersBtn();
      return;
    }

    function buildBranch(parentId, depth) {
      var curDepth = depth || 1;
      var nodes = getChildFolders(parentId);
      return nodes.map(function (f) {
        var children = getChildFolders(f.id);
        var hasKids = children.length > 0;
        var collapsed = !state.expandedFolders[f.id];
        var cnt = countFilesInFolderSubtree(f.id);
        var activeCls = state.customFolderId === f.id ? ' active' : '';
        var caretCls = 'nested-caret' + (hasKids ? (collapsed ? ' collapsed' : '') : ' is-leaf');
        var childrenHtml = hasKids
          ? '<div class="nested-children' + (collapsed ? ' hidden' : '') + '">' + buildBranch(f.id, curDepth + 1) + '</div>'
          : '';
        return (
          '<div class="nested-node">' +
            '<div class="nested-row' + activeCls + '" draggable="true" data-custom-folder-id="' + escapeHtml(f.id) + '" title="' + escapeHtml(f.name) + '">' +
              '<button class="' + caretCls + '" type="button" data-toggle-folder="' + escapeHtml(f.id) + '" aria-label="展开或收起">' +
                '<svg width="10" height="10" viewBox="0 0 12 12" fill="none"><path d="M3 4.5l3 3 3-3" stroke="currentColor" stroke-width="1.35" stroke-linecap="round" stroke-linejoin="round"/></svg>' +
              '</button>' +
              '<span class="nested-folder-icon">' + miniFolderSvg(f.color || '#8478b8', f.name, 17, curDepth) + '</span>' +
              '<span class="nested-folder-name">' + escapeHtml(f.name) + '</span>' +
              (f.starred ? '<span class="nested-folder-star" title="已收藏文件夹">★</span>' : '') +
              '<span class="nested-folder-count">' + cnt + '</span>' +
              '<span class="nested-row-actions">' +
                '<button class="nested-mini-btn" type="button" data-upload-to-folder="' + escapeHtml(f.id) + '" title="上传文件到此文件夹"><svg width="11.5" height="11.5" viewBox="0 0 16 16" fill="none"><path d="M8 12V4m0 0L4.8 7.2M8 4l3.2 3.2" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg></button>' +
                '<button class="nested-mini-btn" type="button" data-add-sub="' + escapeHtml(f.id) + '" title="新建子文件夹"><svg width="11.5" height="11.5" viewBox="0 0 16 16" fill="none"><path d="M8 3.5v9M3.5 8h9" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/></svg></button>' +
                '<button class="nested-mini-btn" type="button" data-rename-folder="' + escapeHtml(f.id) + '" title="重命名"><svg width="11" height="11" viewBox="0 0 16 16" fill="none"><path d="M11.3 2.7l2 2-7.8 7.8-2.6.6.6-2.6 7.8-7.8z" stroke="currentColor" stroke-width="1.45" stroke-linejoin="round"/></svg></button>' +
                '<button class="nested-mini-btn danger" type="button" data-delete-folder="' + escapeHtml(f.id) + '" title="删除文件夹（文件保留）"><svg width="11" height="11" viewBox="0 0 16 16" fill="none"><path d="M4.2 4.2l7.6 7.6M11.8 4.2l-7.6 7.6" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/></svg></button>' +
              '</span>' +
            '</div>' +
            childrenHtml +
          '</div>'
        );
      }).join('');
    }

    els.customFolderTree.innerHTML = buildBranch(null);
    updateToggleExpandFoldersBtn();
  }

  function closeDrawer() {
    if (els.sidebar) els.sidebar.classList.remove('open');
    if (els.sidebarBackdrop) els.sidebarBackdrop.classList.add('hidden');
  }

  function setFolderScope(scope) {
    var nextScope = (scope === 'custom' || scope === 'filetype' || scope === 'ext' || scope === 'test') ? scope : 'all';
    stopRingAutoOrbit();
    stopRingLoop();
    clearRingNodes();
    state.folderPage = null;
    if (state.view === 'trash') state.view = 'all';
    state.category = '';
    state.extFilter = '';
    state.testCategory = '';
    state.customFolderId = '';
    state.folderScope = nextScope;
    state.selectedIds = {};
    state.renderLimit = PAGE_SIZE;
    closeDrawer();
    renderAll();
    var scroller = document.querySelector('.content-scroll');
    if (scroller) scroller.scrollTo({ top: 0, behavior: 'smooth' });
  }

  function renderFolderCards() {
    if (state.folderPage || state.search || state.tag || (state.view !== 'all' && state.view !== 'starred')) {
      els.foldersSection.classList.add('hidden');
      return;
    }

    if (state.view === 'starred') {
      var starredFolders = (state.folders || []).filter(function (f) { return !!f.starred; });
      if (starredFolders.length === 0) {
        els.foldersSection.classList.add('hidden');
        return;
      }
      if (els.folderScopeTabs) els.folderScopeTabs.classList.add('hidden');
      if (els.btnFoldersNewCustom) els.btnFoldersNewCustom.classList.add('hidden');
      if (els.foldersSubtitle) els.foldersSubtitle.textContent = '已收藏的文件夹 · 右键可快速取消收藏或重命名';
      var starredCardsHtml = starredFolders.map(function (cf, idx) {
        var subSet = getSubtreeFolderIdSet(cf.id);
        var st = { count: 0, size: 0, latestAt: cf.createdAt || 0 };
        state.files.forEach(function (f) {
          if (f.folderId && subSet[f.folderId]) {
            st.count++;
            st.size += (f.size || 0);
            var t = f.updatedAt || f.createdAt || 0;
            if (t > st.latestAt) st.latestAt = t;
          }
        });
        var kids = getChildFolders(cf.id);
        var fTheme = resolveFolderVisualTheme(cf.name);
        var accent = fTheme.color;
        var rgb = hexToRgbStr(accent);
        return (
          '<div class="folder-card folder-card--nested is-starred" draggable="true" data-custom-folder-id="' + escapeHtml(cf.id) +
            '" style="--idx:' + idx + ';--folder-glow:rgba(' + rgb + ', 0.24);--card-accent:' + escapeHtml(accent) + '">' +
            '<span class="folder-star-badge" title="已收藏文件夹">★</span>' +
            renderNested3DFolder(cf, kids, st) +
            '<div class="folder-card-info">' +
              '<div class="folder-card-name">' + escapeHtml(cf.name) + '</div>' +
              '<div class="folder-card-meta">' + st.count + ' 个文件' + (kids.length > 0 ? (' · ' + kids.length + ' 个子文件夹') : ' · 已收藏目录') + '</div>' +
            '</div>' +
          '</div>'
        );
      }).join('');
      els.foldersSection.classList.remove('hidden');
      els.folderCards.innerHTML =
        '<div class="folder-group folder-group--nested">' +
          '<div class="folder-group-head">' +
            '<div class="folder-group-head-left">' +
              '<span class="folder-group-dot" style="background:#f59e0b;box-shadow:0 0 8px rgba(245,158,11,0.65)"></span>' +
              '<span class="folder-group-title">已收藏文件夹</span>' +
              '<span class="folder-group-badge">STARRED · ' + starredFolders.length + '</span>' +
            '</div>' +
          '</div>' +
          '<div class="folder-group-grid">' + starredCardsHtml + '</div>' +
        '</div>';
      return;
    }

    if (els.folderScopeTabs) els.folderScopeTabs.classList.remove('hidden');
    if (els.btnFoldersNewCustom) els.btnFoldersNewCustom.classList.remove('hidden');

    var stats = {};
    state.files.forEach(function (f) {
      if (!stats[f.category]) stats[f.category] = { count: 0, size: 0, latestAt: 0 };
      stats[f.category].count++;
      stats[f.category].size += (f.size || 0);
      var t = f.updatedAt || f.createdAt || 0;
      if (t > stats[f.category].latestAt) stats[f.category].latestAt = t;
    });

    var visibleCats = CATEGORIES.filter(function (c) { return stats[c.name] && stats[c.name].count > 0; });

    // 统计 4 类测试专题（测试计划/测试点/测试用例/测试报告）
    var testStats = {};
    TEST_CATEGORIES.forEach(function (tc) {
      testStats[tc.name] = { count: 0, size: 0, latestAt: 0 };
      state.files.forEach(function (f) {
        if (!matchesTestCategory(f, tc)) return;
        testStats[tc.name].count++;
        testStats[tc.name].size += (f.size || 0);
        var t = f.updatedAt || f.createdAt || 0;
        if (t > testStats[tc.name].latestAt) testStats[tc.name].latestAt = t;
      });
    });
    var visibleTestCats = TEST_CATEGORIES.filter(function (tc) { return testStats[tc.name].count > 0; });

    var rootCustomFolders = getChildFolders(null);
    var extStatsList = buildExtStats();
    var totalFolderCount = rootCustomFolders.length + visibleCats.length + extStatsList.length + visibleTestCats.length;

    // 实时同步 5 视角 Tab 计数与高亮态
    if (els.scopeCountAll) els.scopeCountAll.textContent = String(totalFolderCount);
    if (els.scopeCountCustom) els.scopeCountCustom.textContent = String(rootCustomFolders.length);
    if (els.scopeCountFiletype) els.scopeCountFiletype.textContent = String(visibleCats.length);
    if (els.scopeCountExt) els.scopeCountExt.textContent = String(extStatsList.length);
    if (els.scopeCountTest) els.scopeCountTest.textContent = String(visibleTestCats.length);
    if (els.folderScopeTabs) {
      els.folderScopeTabs.querySelectorAll('[data-folder-scope]').forEach(function (btn) {
        btn.classList.toggle('active', btn.getAttribute('data-folder-scope') === state.folderScope);
      });
    }
    if (els.btnFoldersNewCustom) {
      els.btnFoldersNewCustom.classList.toggle('hidden', state.folderScope !== 'all' && state.folderScope !== 'custom');
    }
    if (els.btnFoldersAutoOrganize) {
      els.btnFoldersAutoOrganize.classList.toggle('hidden', state.folderScope !== 'all' && state.folderScope !== 'custom');
    }

    var scopeSubtitles = {
      all: '点击任意文件夹进入 3D 专属空间',
      custom: '拖入目录保留嵌套层级 · 按名称自动生成专属样式',
      filetype: '按文件大类自动归类的 11 类格式文件夹',
      ext: '按文件扩展名（.md / .docx / .xlsx / .csv / .png 等）实时自动归类',
      test: '测试计划 → 测试点 → 测试用例 → 测试报告 · 支持跨阶段互跳'
    };
    if (els.foldersSubtitle) {
      els.foldersSubtitle.textContent = scopeSubtitles[state.folderScope] || scopeSubtitles.all;
    }

    if (totalFolderCount === 0 && state.folderScope === 'all') {
      els.foldersSection.classList.add('hidden');
      return;
    }

    els.foldersSection.classList.remove('hidden');

    // ① 嵌套文件夹卡片（叠层目录夹风格）
    var customCardsHtml = rootCustomFolders.map(function (cf, idx) {
      var subSet = getSubtreeFolderIdSet(cf.id);
      var st = { count: 0, size: 0, latestAt: cf.createdAt || 0 };
      state.files.forEach(function (f) {
        if (f.folderId && subSet[f.folderId]) {
          st.count++;
          st.size += (f.size || 0);
          var t = f.updatedAt || f.createdAt || 0;
          if (t > st.latestAt) st.latestAt = t;
        }
      });
      var kids = getChildFolders(cf.id);
      var fTheme = resolveFolderVisualTheme(cf.name);
      var accent = fTheme.color;
      var rgb = hexToRgbStr(accent);
      return (
        '<div class="folder-card folder-card--nested' + (cf.starred ? ' is-starred' : '') + '" draggable="true" data-custom-folder-id="' + escapeHtml(cf.id) +
          '" style="--idx:' + idx + ';--folder-glow:rgba(' + rgb + ', 0.24);--card-accent:' + escapeHtml(accent) + '">' +
          (cf.starred ? '<span class="folder-star-badge" title="已收藏文件夹">★</span>' : '') +
          renderNested3DFolder(cf, kids, st) +
          '<div class="folder-card-info">' +
            '<div class="folder-card-name">' + escapeHtml(cf.name) + '</div>' +
            '<div class="folder-card-meta">' + st.count + ' 个文件' + (kids.length > 0 ? (' · ' + kids.length + ' 个子文件夹') : ' · 自建目录') + '</div>' +
          '</div>' +
        '</div>'
      );
    }).join('');

    // ② 按文件类型分类卡片（经典 3D 媒体格式夹风格）
    var catCardsHtml = visibleCats.map(function (c, idx) {
      var st = stats[c.name];
      var active = state.category === c.name ? ' active' : '';
      return (
        '<div class="folder-card folder-card--filetype' + active + '" data-cat="' + escapeHtml(c.name) +
          '" style="--idx:' + Math.min(idx, 12) + ';--folder-glow:' + c.glow + '">' +
          renderPhysical3DFolder(c, st) +
          '<div class="folder-card-info">' +
            '<div class="folder-card-name">' + escapeHtml(c.name) + '</div>' +
            '<div class="folder-card-meta">' + st.count + ' 个文件 · ' + escapeHtml(c.sub) + '</div>' +
          '</div>' +
        '</div>'
      );
    }).join('');

    // ②-b 按后缀名自动归类卡片（.md / .xlsx / .csv / .png / .mp4 等实时自动归类）
    var extCardsHtml = extStatsList.map(function (es, idx) {
      var active = state.extFilter === es.key ? ' active' : '';
      return (
        '<div class="folder-card folder-card--ext' + active + '" data-ext="' + escapeHtml(es.key) +
          '" style="--idx:' + Math.min(idx, 12) + ';--folder-glow:' + es.meta.glow + ';--card-accent:' + es.meta.color + '">' +
          renderExt3DFolder(es) +
          '<div class="folder-card-info">' +
            '<div class="folder-card-name">' + escapeHtml(es.meta.displayName) + '</div>' +
            '<div class="folder-card-meta">' + es.count + ' 个文件 · ' + escapeHtml(es.meta.sub) + '</div>' +
          '</div>' +
        '</div>'
      );
    }).join('');

    // ③ 测试专题分类卡片（精密 QA 4 阶段工程档案盒风格；在「测试专题」独享视角展示全部 4 阶段以完整呈现链路）
    var testListToRender = state.folderScope === 'test' ? TEST_CATEGORIES : visibleTestCats;
    var testCardsHtml = testListToRender.map(function (tc, idx) {
      var st = testStats[tc.name];
      var active = state.testCategory === tc.name ? ' active' : '';
      var emptyCls = st.count === 0 ? ' is-empty-stage' : '';
      return (
        '<div class="folder-card folder-card--qa' + active + emptyCls + '" data-test-cat="' + escapeHtml(tc.name) +
          '" style="--idx:' + idx + ';--folder-glow:' + tc.glow + ';--card-accent:' + tc.color + '">' +
          renderQaDossier3DFolder(tc, st) +
          '<div class="folder-card-info">' +
            '<div class="folder-card-name">' + escapeHtml(tc.name) + '</div>' +
            '<div class="folder-card-meta">' + (st.count > 0 ? (st.count + ' 个文件 · ' + escapeHtml(tc.sub)) : ('0 个文件 · ' + escapeHtml(tc.sub))) + '</div>' +
          '</div>' +
        '</div>'
      );
    }).join('');

    var groups = [];
    var showHeaders = state.folderScope === 'all';

    if (state.folderScope === 'all' || state.folderScope === 'custom') {
      if (rootCustomFolders.length > 0) {
        groups.push(
          '<div class="folder-group folder-group--nested">' +
            (showHeaders
              ? '<div class="folder-group-head">' +
                  '<div class="folder-group-head-left">' +
                    '<span class="folder-group-dot" style="background:#818cf8;box-shadow:0 0 8px rgba(129,140,248,0.65)"></span>' +
                    '<span class="folder-group-title">我的文件夹</span>' +
                    '<span class="folder-group-badge">MY FOLDERS · ' + rootCustomFolders.length + '</span>' +
                    '<span class="folder-group-sub">自己创建或拖入本地文件夹，自动保留多级目录结构</span>' +
                  '</div>' +
                '</div>'
              : '') +
            '<div class="folder-group-grid">' + customCardsHtml + '</div>' +
          '</div>'
        );
      } else if (state.folderScope === 'custom') {
        groups.push(
          '<div class="folder-scope-empty">' +
            '<div class="folder-scope-empty-title">还没有自建或上传的文件夹</div>' +
            '<div class="folder-scope-empty-sub">直接把桌面或任意本地文件夹拖进窗口，将自动按原多级目录结构归档；也可以点击下方手动创建。</div>' +
            '<button class="btn btn-primary btn-sm" type="button" data-inline-new-folder>+ 新建文件夹</button>' +
          '</div>'
        );
      }
    }

    if (state.folderScope === 'all' || state.folderScope === 'filetype') {
      if (visibleCats.length > 0) {
        groups.push(
          '<div class="folder-group folder-group--filetype">' +
            (showHeaders
              ? '<div class="folder-group-head">' +
                  '<div class="folder-group-head-left">' +
                    '<span class="folder-group-dot" style="background:#38bdf8;box-shadow:0 0 8px rgba(56,189,248,0.65)"></span>' +
                    '<span class="folder-group-title">按文件类型分类</span>' +
                    '<span class="folder-group-badge">FILE VAULT · ' + visibleCats.length + '</span>' +
                    '<span class="folder-group-sub">文档 / 表格 / 图片 / 视频 / 音频 / 压缩包 / 代码等自动归类</span>' +
                  '</div>' +
                '</div>'
              : '') +
            '<div class="folder-group-grid">' + catCardsHtml + '</div>' +
          '</div>'
        );
      } else if (state.folderScope === 'filetype') {
        groups.push(
          '<div class="folder-scope-empty">' +
            '<div class="folder-scope-empty-title">暂无已归类文件</div>' +
            '<div class="folder-scope-empty-sub">导入任意文件后，系统会自动按扩展名归入对应的格式文件夹。</div>' +
          '</div>'
        );
      }
    }

    if (state.folderScope === 'all' || state.folderScope === 'ext') {
      if (extStatsList.length > 0) {
        groups.push(
          '<div class="folder-group folder-group--ext">' +
            (showHeaders
              ? '<div class="folder-group-head">' +
                  '<div class="folder-group-head-left">' +
                    '<span class="folder-group-dot" style="background:#10b981;box-shadow:0 0 8px rgba(16,185,129,0.65)"></span>' +
                    '<span class="folder-group-title">按后缀名分类</span>' +
                    '<span class="folder-group-badge">BY EXTENSION · ' + extStatsList.length + '</span>' +
                    '<span class="folder-group-sub">.md / .docx / .xlsx / .csv / .png / .mp4 等格式实时自动归类</span>' +
                  '</div>' +
                '</div>'
              : '') +
            '<div class="folder-group-grid">' + extCardsHtml + '</div>' +
          '</div>'
        );
      } else if (state.folderScope === 'ext') {
        groups.push(
          '<div class="folder-scope-empty">' +
            '<div class="folder-scope-empty-title">暂无后缀格式分类</div>' +
            '<div class="folder-scope-empty-sub">导入任意文件后，系统会自动识别后缀名（如 .md、.xlsx、.png）并自动归类展示。</div>' +
          '</div>'
        );
      }
    }

    if (state.folderScope === 'all' || state.folderScope === 'test') {
      if (testListToRender.length > 0) {
        groups.push(
          '<div class="folder-group folder-group--qa">' +
            (showHeaders
              ? '<div class="folder-group-head">' +
                  '<div class="folder-group-head-left">' +
                    '<span class="folder-group-dot" style="background:#f59e0b;box-shadow:0 0 8px rgba(245,158,11,0.65)"></span>' +
                    '<span class="folder-group-title">测试专题分类</span>' +
                    '<span class="folder-group-badge">TEST DOCS · ' + visibleTestCats.length + '/4</span>' +
                    '<span class="folder-group-sub">01 计划 → 02 测试点 → 03 用例 → 04 报告 · 同批次自动互联</span>' +
                  '</div>' +
                '</div>'
              : '') +
            '<div class="folder-group-grid">' + testCardsHtml + '</div>' +
          '</div>'
        );
      }
    }

    els.folderCards.innerHTML = groups.join('');
  }

  function renderBreadcrumb() {
    var viewNames = {
      all: '全部文件',
      apps: '应用程序',
      recent: '最近添加',
      starred: '收藏',
      edited: '已编辑',
      trash: '回收站'
    };
    var parts = [viewNames[state.view] || '全部文件'];
    if (state.customFolderId) {
      var ancNames = getFolderAncestors(state.customFolderId).map(function (a) { return a.name; });
      if (ancNames.length) parts.push(ancNames.join(' / '));
    } else if (state.extFilter) {
      parts.push('后缀: ' + getExtMeta(state.extFilter).displayName);
    } else if (state.testCategory) {
      parts.push('测试专题: ' + state.testCategory);
    } else if (state.category) {
      parts.push(state.category);
    } else if (!state.folderPage && state.view === 'all' && state.folderScope !== 'all') {
      var scopeLabels = { custom: '我的文件夹', filetype: '文件类型分类', ext: '按后缀名分类', test: '测试专题分类' };
      if (scopeLabels[state.folderScope]) parts.push(scopeLabels[state.folderScope]);
    }
    if (state.tag) parts.push('#' + state.tag);
    if (state.search) parts.push('"' + state.search + '"');
    els.breadcrumbCurrent.textContent = parts.join(' / ');
    var curCustom = getFolderById(state.customFolderId);
    var scopeFileTitles = { custom: '我的文件夹内文件', filetype: '按文件类型归档', ext: '按后缀名自动归类', test: '测试专题文档' };
    els.filesSectionTitle.textContent =
      (curCustom && curCustom.name) ||
      (state.extFilter && getExtMeta(state.extFilter).displayName) ||
      state.testCategory ||
      state.category ||
      (!state.folderPage && state.view === 'all' && scopeFileTitles[state.folderScope]) ||
      (state.view === 'all' ? 'Files' : viewNames[state.view]);
    els.trashBanner.classList.toggle('hidden', state.view !== 'trash' || state.trash.length === 0);

    var activeMode = getActiveViewMode();
    if (els.btnModeRing) els.btnModeRing.classList.toggle('active', activeMode === 'ring');
    if (els.btnMode3d) els.btnMode3d.classList.toggle('active', activeMode === '3d');
    if (els.btnModeList) els.btnModeList.classList.toggle('active', activeMode === 'list');
  }

  function renderBatchBar() {
    var ids = getSelectedIds();
    var allSelected = state.filtered.length > 0 && ids.length === state.filtered.length;
    els.checkAllBox.checked = allSelected;
    els.checkAllBox.indeterminate = ids.length > 0 && !allSelected;
    els.fileList.classList.toggle('has-selection', ids.length > 0);
    els.fileGrid3d.classList.toggle('has-selection', ids.length > 0);

    if (ids.length === 0) {
      els.batchBar.classList.add('hidden');
      return;
    }

    els.batchBar.classList.remove('hidden');
    els.batchCount.textContent = '已选 ' + ids.length + ' 项';

    if (state.view === 'trash') {
      els.batchActions.innerHTML =
        '<button class="btn btn-secondary btn-sm" data-batch="restore" type="button">批量恢复</button>' +
        '<button class="btn btn-danger btn-sm" data-batch="purge" type="button">彻底删除</button>';
    } else {
      els.batchActions.innerHTML =
        '<button class="btn btn-secondary btn-sm" data-batch="move" type="button">移动到文件夹</button>' +
        '<button class="btn btn-secondary btn-sm" data-batch="star" type="button">★ 批量收藏</button>' +
        '<button class="btn btn-secondary btn-sm" data-batch="unstar" type="button">☆ 取消收藏</button>' +
        '<button class="btn btn-secondary btn-sm" data-batch="sync" type="button">同步到桌面</button>' +
        '<button class="btn btn-danger btn-sm" data-batch="trash" type="button">移入回收站</button>';
    }
  }

  function syncRowSelectionClasses() {
    var ids = getSelectedIds();
    els.fileList.classList.toggle('has-selection', ids.length > 0);
    els.fileGrid3d.classList.toggle('has-selection', ids.length > 0);

    els.fileList.querySelectorAll('.file-row').forEach(function (row) {
      var id = row.getAttribute('data-id');
      var sel = !!state.selectedIds[id];
      row.classList.toggle('selected', sel);
      var cb = row.querySelector('.row-checkbox');
      if (cb) cb.checked = sel;
    });
    els.fileGrid3d.querySelectorAll('.card-3d').forEach(function (card) {
      var id = card.getAttribute('data-id');
      var sel = !!state.selectedIds[id];
      card.classList.toggle('selected', sel);
      var cb = card.querySelector('.row-checkbox');
      if (cb) cb.checked = sel;
    });
  }

  function renderFileList() {
    state.filtered = getFilteredItems();
    var total = state.filtered.length;
    els.filesResultMeta.textContent = total + ' 个文件';

    if (state.loading) return;

    var totalInView = state.view === 'trash' ? state.trash.length : state.files.length;

    var contentScroll = document.querySelector('.content-scroll');
    if (total === 0) {
      if (contentScroll) contentScroll.classList.remove('ring-fullscreen-mode');
      els.ringStageWrap.classList.add('hidden');
      stopRingLoop();
      els.fileTableWrap.classList.add('hidden');
      els.fileGrid3d.classList.add('hidden');
      els.loadMoreWrap.classList.add('hidden');
      els.emptyState.classList.remove('hidden');
      renderBatchBar();

      if (state.view === 'apps') {
        els.emptyIcon.innerHTML = emptyStateSvg('vault');
        els.emptyTitle.textContent = '还没有导入应用程序';
        els.emptyDesc.textContent = '可直接将桌面或本机应用（.app / .exe / .lnk）拖进窗口，或点击下方「导入本机应用」批量勾选，自动归入「应用程序」文件夹，点击即可直接启动。';
        els.emptyBtnImport.classList.add('hidden');
        els.emptyBtnDesktop.textContent = '导入本机应用';
        els.emptyActions.classList.remove('hidden');
        els.emptyFilterActions.classList.add('hidden');
      } else if (state.files.length === 0 && state.view !== 'trash') {
        els.emptyBtnImport.classList.remove('hidden');
        els.emptyBtnDesktop.textContent = '从桌面导入';
        els.emptyIcon.innerHTML = emptyStateSvg('vault');
        els.emptyTitle.textContent = '文件库还是空的';
        els.emptyDesc.textContent = '拖拽任意文件或文件夹到这里，或点击下方按钮导入独立副本（您的桌面原文件绝不会被移动或删除）。';
        els.emptyActions.classList.remove('hidden');
        els.emptyFilterActions.classList.add('hidden');
      } else if (state.view === 'trash' && totalInView === 0) {
        els.emptyIcon.innerHTML = emptyStateSvg('trash');
        els.emptyTitle.textContent = '回收站为空';
        els.emptyDesc.textContent = '删除的文件会先进入回收站，可随时恢复或二次确认后彻底清理。';
        els.emptyActions.classList.add('hidden');
        els.emptyFilterActions.classList.add('hidden');
      } else {
        els.emptyIcon.innerHTML = emptyStateSvg('search');
        els.emptyTitle.textContent = '没有匹配的文件';
        els.emptyDesc.textContent = '当前筛选条件或关键词未命中任何文件，可尝试放宽条件。';
        els.emptyActions.classList.add('hidden');
        els.emptyFilterActions.classList.remove('hidden');
      }
      return;
    }

    els.emptyState.classList.add('hidden');
    var activeMode = getActiveViewMode();
    if (activeMode === 'ring') {
      els.fileTableWrap.classList.add('hidden');
      els.fileGrid3d.classList.add('hidden');
      els.loadMoreWrap.classList.add('hidden');
      els.ringStageWrap.classList.remove('hidden');
      if (contentScroll) {
        var foldersHidden = !!(els.foldersSection && els.foldersSection.classList.contains('hidden'));
        contentScroll.classList.toggle('ring-fullscreen-mode', foldersHidden);
      }
      if (state.ringTarget >= total * 100 || state.ringTarget <= -total * 100) {
        state.ringTarget = modIndex(Math.round(state.ringTarget), total);
        state.ringCurrent = state.ringTarget;
      }
      // 下一帧补一次居中测量，避免由 hidden 刚显露时 clientWidth 为 0 导致卡片偏心
      measureRingMetrics();
      layoutRingFrame();
      requestAnimationFrame(function () {
        if (isRingViewActive()) {
          measureRingMetrics();
          layoutRingFrame();
        }
      });
      ensureRingLoop();
      renderBatchBar();
      return;
    }

    if (contentScroll) contentScroll.classList.remove('ring-fullscreen-mode');
    els.ringStageWrap.classList.add('hidden');
    stopRingLoop();

    var slice = state.filtered.slice(0, state.renderLimit);
    var kw = state.search;
    var isTrashView = state.view === 'trash';
    var use3dGrid = activeMode === '3d';

    if (use3dGrid) {
      els.fileTableWrap.classList.add('hidden');
      els.fileGrid3d.classList.remove('hidden');

      els.fileGrid3d.innerHTML = slice.map(function (item, idx) {
        var theme = getCardTheme(item);
        var selected = !!state.selectedIds[item.id];
        var starCls = item.starred ? 'star-btn starred' : 'star-btn';
        var starChar = item.starred ? '★' : '☆';
        var verHtml = (item.versions || 1) > 1 ? '<span class="badge version-badge">v' + item.versions + '</span>' : '';

        var isAppTile = isAppItem(item);
        var footerActions = isTrashView
          ? '<div style="display:flex;gap:4px">' +
              '<button class="row-action-btn success" data-row-action="restore" data-id="' + escapeHtml(item.id) + '" type="button">恢复</button>' +
              '<button class="row-action-btn danger" data-row-action="purge" data-id="' + escapeHtml(item.id) + '" type="button">彻底删除</button>' +
            '</div>'
          : '<div style="display:flex;align-items:center;gap:4px">' +
              verHtml +
              (isAppTile
                ? '<button class="row-action-btn" data-row-action="open" data-id="' + escapeHtml(item.id) + '" type="button">启动</button>'
                : '<button class="row-action-btn" data-row-action="sync" data-id="' + escapeHtml(item.id) + '" type="button">同步</button>') +
              '<button class="row-action-btn danger" data-row-action="trash" data-id="' + escapeHtml(item.id) + '" type="button">删除</button>' +
            '</div>';

        return (
          '<div class="card-3d is-art-card' + (selected ? ' selected' : '') + '" data-id="' + escapeHtml(item.id) + '" style="--idx:' + Math.min(idx, 16) + ';--card-accent:' + theme.color + ';--card-rgb:' + theme.rgb + ';--card-glow:' + theme.glow + '">' +
            '<div class="card-3d-art-wrap">' +
              '<div class="card-3d-top-bar">' +
                '<input class="row-checkbox card-3d-check" type="checkbox" data-check-id="' + escapeHtml(item.id) + '"' + (selected ? ' checked' : '') + ' />' +
                '<button class="' + starCls + '" style="opacity:' + (item.starred ? '1' : '') + '" data-star-id="' + escapeHtml(item.id) + '" type="button" title="收藏">' + starChar + '</button>' +
              '</div>' +
              buildObsidianArtifactCardHtml(item, idx, kw) +
            '</div>' +
            '<div class="card-3d-footer">' +
              '<span style="font-size:11px;color:#787c8a">' + (isAppTile ? '应用程序' : (item.from === 'desktop' ? '桌面副本' : '本地导入')) + '</span>' +
              footerActions +
            '</div>' +
          '</div>'
        );
      }).join('');

      els.fileGrid3d.querySelectorAll('img.ring-card-thumb').forEach(function (img) {
        img.addEventListener('error', function () {
          var parent = img.parentNode;
          if (!parent) return;
          var cat = img.getAttribute('data-fallback-cat') || '图片';
          var ext = img.getAttribute('data-fallback-ext') || 'IMG';
          parent.innerHTML =
            '<div class="card-3d-mini-doc">' +
              fileTypeIconSvg(cat, 26) +
              '<span class="card-3d-ext-pill">' + escapeHtml(ext) + '</span>' +
            '</div>';
        });
      });
    } else {
      els.fileGrid3d.classList.add('hidden');
      els.fileTableWrap.classList.remove('hidden');

      els.fileList.innerHTML = slice.map(function (item, idx) {
        var extLower = (item.ext || '').toLowerCase();
        var isVid = !!VIDEO_EXTS[extLower];
        var hasThumb = supportsRealThumb(item);
        var thumbUrl = '/api/thumb?id=' + encodeURIComponent(item.id) + '&r=9&v=' + (item.updatedAt || 0);
        var thumbHtml = hasThumb
          ? '<img class="file-thumb-img" loading="lazy" decoding="async" src="' + thumbUrl +
            '" alt="" data-fallback-cat="' + escapeHtml(item.category) + '" />' +
            (isVid ? '<span class="video-thumb-badge"><span>▶</span></span>' : '')
          : fileTypeIconSvg(item.category);

        var tagsHtml = (item.tags || []).slice(0, 4).map(function (t) {
          return '<span class="mini-tag">' + highlightText(t, kw) + '</span>';
        }).join('');

        var isDesk = item.from === 'desktop';
        var sourceHtml = isDesk
          ? '<span class="source-avatar desktop">桌</span><span>桌面</span>'
          : '<span class="source-avatar upload">传</span><span>本地</span>';

        var starCls = item.starred ? 'star-btn starred' : 'star-btn';
        var starChar = item.starred ? '★' : '☆';
        var verHtml = (item.versions || 1) > 1
          ? '<span class="badge version-badge">v' + item.versions + '</span>'
          : '';

        var selected = !!state.selectedIds[item.id];
        var actionsHtml = isTrashView
          ? '<div class="row-hover-actions always-visible">' +
              '<button class="row-action-btn success" data-row-action="restore" data-id="' + escapeHtml(item.id) + '" type="button">恢复</button>' +
              '<button class="row-action-btn danger" data-row-action="purge" data-id="' + escapeHtml(item.id) + '" type="button">彻底删除</button>' +
            '</div>'
          : '<div class="row-hover-actions">' +
              '<button class="row-action-btn" data-row-action="sync" data-id="' + escapeHtml(item.id) + '" type="button" title="同步到桌面">同步</button>' +
              '<button class="row-action-btn danger" data-row-action="trash" data-id="' + escapeHtml(item.id) + '" type="button" title="移入回收站">删除</button>' +
            '</div>' +
            verHtml +
            '<button class="' + starCls + '" data-star-id="' + escapeHtml(item.id) + '" type="button" title="收藏">' + starChar + '</button>';

        return (
          '<div class="file-row' + (selected ? ' selected' : '') + '" data-id="' + escapeHtml(item.id) + '" style="--idx:' + Math.min(idx, 18) + '">' +
            '<div class="col-check">' +
              '<input class="row-checkbox" type="checkbox" data-check-id="' + escapeHtml(item.id) + '"' + (selected ? ' checked' : '') + ' />' +
            '</div>' +
            '<div class="col-name">' +
              '<div class="file-thumb-box' + (hasThumb ? ' has-img' : '') + '">' + thumbHtml + '</div>' +
              '<div class="file-name-wrap">' +
                '<div class="file-name-text" title="' + escapeHtml(item.name) + '">' + highlightText(item.name, kw) + '</div>' +
                (tagsHtml ? '<div class="file-tags-inline">' + tagsHtml + '</div>' : '') +
              '</div>' +
            '</div>' +
            '<div class="col-size">' + formatSize(item.size) + '</div>' +
            '<div class="col-time">' + formatTime(item.updatedAt || item.createdAt) + '</div>' +
            '<div class="col-source">' + sourceHtml + '</div>' +
            '<div class="col-meta">' + actionsHtml + '</div>' +
          '</div>'
        );
      }).join('');

      els.fileList.querySelectorAll('img.file-thumb-img').forEach(function (img) {
        img.addEventListener('error', function () {
          var box = img.parentNode;
          if (box) {
            box.classList.remove('has-img');
            box.innerHTML = fileTypeIconSvg(img.getAttribute('data-fallback-cat') || '图片');
          }
        });
      });
    }

    if (total > slice.length) {
      els.loadMoreWrap.classList.remove('hidden');
      els.btnLoadMore.textContent = '加载更多（已显示 ' + slice.length + ' / ' + total + '）';
    } else {
      els.loadMoreWrap.classList.add('hidden');
    }

    renderBatchBar();
  }

  function renderAll() {
    renderSidebar();
    renderBreadcrumb();
    renderFolderCards();
    renderAppsGroupBar();
    renderFileList();
    renderFolderPageHero();
  }

  // ==================== 拖拽与上传钴蓝玻璃动效浮窗控制器 ====================
  var uploadFxHideTimer = null;
  var uploadFxDismissed = false;

  function formatUploadExtBadge(fileName) {
    var dot = String(fileName || '').lastIndexOf('.');
    if (dot <= 0 || dot >= fileName.length - 1) return 'FILE';
    var ext = String(fileName).slice(dot + 1).trim().toUpperCase();
    if (ext === 'TXT') return 'TEXT';
    return ext.slice(0, 5) || 'FILE';
  }

  function showUploadFxDrag(title, sub) {
    if (state.uploadFxActive) return;
    if (uploadFxHideTimer) { clearTimeout(uploadFxHideTimer); uploadFxHideTimer = null; }
    els.dropOverlay.classList.remove('hidden', 'is-uploading', 'is-done');
    els.dropOverlay.classList.add('is-dragging');
    if (els.btnUploadFxClose) els.btnUploadFxClose.classList.add('hidden');
    if (els.uploadFxExt) els.uploadFxExt.textContent = 'DROP';
    if (els.dropOverlayTitle) els.dropOverlayTitle.textContent = title || '释放以导入到 Vault 文件库';
    if (els.dropOverlaySub) els.dropOverlaySub.textContent = sub || '支持单文件、多文件与嵌套文件夹拖拽导入';
    if (els.uploadFxStatusText) els.uploadFxStatusText.textContent = '松开鼠标开始上传…';
    if (els.uploadFxPercent) els.uploadFxPercent.textContent = 'READY';
    if (els.uploadFxBar) els.uploadFxBar.style.width = '36%';
  }

  function hideUploadFxDrag() {
    if (state.uploadFxActive) return;
    els.dropOverlay.classList.remove('is-dragging');
    els.dropOverlay.classList.add('hidden');
  }

  function updateUploadFxProgress(opts) {
    if (uploadFxDismissed) return;
    if (uploadFxHideTimer) { clearTimeout(uploadFxHideTimer); uploadFxHideTimer = null; }
    els.dropOverlay.classList.remove('hidden', 'is-dragging', 'is-done');
    els.dropOverlay.classList.add('is-uploading');
    if (els.btnUploadFxClose) els.btnUploadFxClose.classList.remove('hidden');
    if (opts.ext && els.uploadFxExt) els.uploadFxExt.textContent = opts.ext;
    if (opts.title && els.dropOverlayTitle) els.dropOverlayTitle.textContent = opts.title;
    if (opts.sub != null && els.dropOverlaySub) els.dropOverlaySub.textContent = opts.sub;
    if (opts.statusText && els.uploadFxStatusText) els.uploadFxStatusText.textContent = opts.statusText;
    var pct = Math.max(0, Math.min(100, Math.round(opts.percent || 0)));
    if (els.uploadFxPercent) els.uploadFxPercent.textContent = pct + '%';
    if (els.uploadFxBar) els.uploadFxBar.style.width = pct + '%';
  }

  function finishUploadFx(summaryText) {
    state.uploadFxActive = false;
    if (uploadFxDismissed) {
      els.dropOverlay.classList.remove('is-uploading', 'is-done', 'is-dragging');
      els.dropOverlay.classList.add('hidden');
      return;
    }
    els.dropOverlay.classList.remove('hidden', 'is-dragging', 'is-uploading');
    els.dropOverlay.classList.add('is-done');
    if (els.uploadFxStatusText) els.uploadFxStatusText.textContent = summaryText || '上传完成';
    if (els.uploadFxPercent) els.uploadFxPercent.textContent = '100%';
    if (els.uploadFxBar) els.uploadFxBar.style.width = '100%';
    uploadFxHideTimer = setTimeout(function () {
      els.dropOverlay.classList.remove('is-done', 'is-uploading', 'is-dragging');
      els.dropOverlay.classList.add('hidden');
      uploadFxHideTimer = null;
    }, 820);
  }

  function postFileWithProgress(file, headers, onByteProgress) {
    return new Promise(function (resolve, reject) {
      var xhr = new XMLHttpRequest();
      xhr.open('POST', '/api/import', true);
      Object.keys(headers).forEach(function (k) {
        xhr.setRequestHeader(k, headers[k]);
      });
      if (xhr.upload && typeof onByteProgress === 'function') {
        xhr.upload.onprogress = function (ev) {
          if (ev.lengthComputable) onByteProgress(ev.loaded, ev.total);
        };
      }
      xhr.onload = function () {
        var data = null;
        try { data = JSON.parse(xhr.responseText || '{}'); } catch (_) {}
        resolve({ ok: xhr.status >= 200 && xhr.status < 300, status: xhr.status, data: data });
      };
      xhr.onerror = function () {
        reject(new Error('网络传输中断'));
      };
      xhr.send(file);
    });
  }

  // ==================== 文件导入（支持文件 / 嵌套文件夹 / macOS .app 应用程序拖入） ====================
  function uploadFileList(entriesOrFiles, explicitBaseFolderId) {
    if (!entriesOrFiles || entriesOrFiles.length === 0) return;
    var baseFolderId = explicitBaseFolderId !== undefined
      ? explicitBaseFolderId
      : (state.folderPage && state.folderPage.kind === 'custom' ? state.folderPage.id : '');

    var droppedAppNames = [];
    var entries = [];
    entriesOrFiles.forEach(function (x) {
      if (x && x.isAppDrop && x.appName) {
        droppedAppNames.push(x.appName);
      } else if (x && x.file) {
        if (x.file.name && /\.(app|lnk|exe)$/i.test(x.file.name)) droppedAppNames.push(x.file.name);
        else entries.push(x);
      } else if (x) {
        if (x.name && /\.(app|lnk|exe)$/i.test(x.name)) droppedAppNames.push(x.name);
        else entries.push({ file: x, relDir: '' });
      }
    });

    if (droppedAppNames.length > 0 && entries.length === 0) {
      apiJson('/api/import-apps', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ appNames: droppedAppNames, folderId: baseFolderId || null })
      }).then(function (data) {
        var imp = (data.imported || []).length;
        var skip = (data.skipped || []).length;
        var errs = (data.errors || []).length;
        if (imp > 0) {
          var names = data.imported.map(function (a) { return '「' + a.name + '」'; }).slice(0, 3).join('、');
          toast('已导入应用程序 ' + names + '，点击即可直接启动', 'success');
        } else if (skip > 0) {
          toast('该应用程序已在库中（已跳过重复）', 'info');
        } else if (errs > 0) {
          toast('导入应用失败：' + (data.errors[0].error || '未找到该应用'), 'error');
        }
        return loadData();
      }).catch(function (err) {
        toast('导入应用失败：' + err.message, 'error');
      });
      return;
    }

    if (droppedAppNames.length > 0) {
      apiJson('/api/import-apps', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ appNames: droppedAppNames, folderId: baseFolderId || null })
      }).then(function (data) {
        var imp = (data.imported || []).length;
        if (imp > 0) toast('同时已导入 ' + imp + ' 个应用程序，点击即可启动', 'success');
      }).catch(function () {});
    }

    if (entries.length === 0) return;

    var total = entries.length;
    var totalBytes = 0;
    entries.forEach(function (e) { totalBytes += Math.max(1, (e.file && e.file.size) || 1); });

    var done = 0;
    var completedBytes = 0;
    var importedCount = 0;
    var linkedCount = 0;
    var skippedCount = 0;
    var failedCount = 0;
    var createdDirs = {};
    var startedAt = Date.now();

    state.uploadFxActive = true;
    uploadFxDismissed = false;

    var firstFile = entries[0].file;
    var firstSizeStr = formatSize(firstFile.size) + (total > 1 ? (' · 1 / ' + total) : '');
    updateUploadFxProgress({
      ext: formatUploadExtBadge(firstFile.name),
      title: firstFile.name,
      sub: firstSizeStr,
      statusText: 'Uploading...',
      percent: 6
    });
    showProgress('准备导入 ' + total + ' 个文件…', 0, total);

    var chain = Promise.resolve();
    entries.forEach(function (entry, idx) {
      var file = entry.file;
      var relDir = entry.relDir || '';
      var fileWeight = Math.max(1, file.size || 1);
      chain = chain.then(function () {
        var displayName = relDir ? (relDir + '/' + file.name) : file.name;
        var subLine = formatSize(file.size) + (total > 1 ? (' · ' + (idx + 1) + ' / ' + total) : '');
        var basePct = Math.max(8, Math.round((completedBytes / totalBytes) * 96));
        updateUploadFxProgress({
          ext: formatUploadExtBadge(file.name),
          title: file.name,
          sub: subLine,
          statusText: 'Uploading...',
          percent: basePct
        });
        showProgress('正在导入：' + displayName, done, total);

        var headers = {
          'X-File-Name': encodeURIComponent(file.name),
          'Content-Type': 'application/octet-stream'
        };
        if (relDir) {
          headers['X-Folder-Path'] = encodeURIComponent(relDir);
          createdDirs[relDir] = true;
        }
        if (baseFolderId) {
          headers['X-Folder-Id'] = baseFolderId;
        }

        return postFileWithProgress(file, headers, function (loaded, fTotal) {
          var frac = fTotal > 0 ? Math.min(1, loaded / fTotal) : 1;
          var curPct = Math.max(basePct, Math.min(98, Math.round(((completedBytes + fileWeight * frac) / totalBytes) * 98)));
          updateUploadFxProgress({
            ext: formatUploadExtBadge(file.name),
            title: file.name,
            sub: subLine,
            statusText: 'Uploading...',
            percent: curPct
          });
        }).then(function (res) {
          var data = res.data;
          if (!res.ok || !data || !data.ok) {
            failedCount++;
            toast('导入失败：' + file.name + '（' + ((data && data.error) || res.status) + '）', 'error');
          } else if (data.skipped) {
            skippedCount++;
          } else {
            importedCount++;
            if (data.localLinked) linkedCount++;
          }
        }).catch(function (err) {
          failedCount++;
          toast('导入异常：' + file.name + '（' + err.message + '）', 'error');
        }).finally(function () {
          done++;
          completedBytes += fileWeight;
          var donePct = Math.min(99, Math.round((completedBytes / totalBytes) * 99));
          updateUploadFxProgress({
            ext: formatUploadExtBadge(file.name),
            title: file.name,
            sub: subLine,
            statusText: done < total ? 'Uploading...' : '正在完成入库…',
            percent: donePct
          });
          showProgress('正在导入：' + displayName, done, total);
        });
      });
    });

    chain.then(function () {
      hideProgress();
      var elapsed = Date.now() - startedAt;
      var minVisualDelay = Math.max(0, 480 - elapsed);
      var dirCount = Object.keys(createdDirs).length;
      var msgParts = [];
      if (importedCount > 0) {
        var extraInfo = [];
        if (dirCount > 0) extraInfo.push('保留 ' + dirCount + ' 个嵌套目录');
        if (linkedCount > 0) extraInfo.push('已关联 ' + linkedCount + ' 个电脑原文件双向同步');
        msgParts.push('成功导入 ' + importedCount + ' 个' + (extraInfo.length ? ('（' + extraInfo.join('，') + '）') : ''));
      }
      if (skippedCount > 0) msgParts.push('跳过重复 ' + skippedCount + ' 个');
      if (failedCount > 0) msgParts.push('失败 ' + failedCount + ' 个');
      var summaryTxt = importedCount > 0
        ? ('上传完成 · 已导入 ' + importedCount + ' 个文件')
        : (skippedCount > 0 ? '文件已存在（自动跳过）' : '处理完成');

      setTimeout(function () {
        finishUploadFx(summaryTxt);
        toast(msgParts.join('，') || '未导入新文件', failedCount > 0 ? 'error' : (importedCount > 0 ? 'success' : 'info'));
      }, minVisualDelay);
      return loadData();
    });
  }

  function readAllDirectoryEntries(dirReader) {
    return new Promise(function (resolve, reject) {
      var entries = [];
      function readBatch() {
        dirReader.readEntries(function (batch) {
          if (!batch.length) resolve(entries);
          else {
            entries = entries.concat(Array.prototype.slice.call(batch));
            readBatch();
          }
        }, reject);
      }
      readBatch();
    });
  }

  function traverseEntry(entry, relDir) {
    var prefix = relDir || '';
    return new Promise(function (resolve) {
      if (entry.isFile) {
        entry.file(function (file) {
          resolve(file.name.indexOf('.') === 0 ? [] : [{ file: file, relDir: prefix }]);
        }, function () { resolve([]); });
      } else if (entry.isDirectory) {
        if (entry.name.indexOf('.') === 0) return resolve([]);
        // macOS .app 应用程序包：禁止递归内部 Contents/，直接作为应用程序快捷方式导入
        if (/\.app$/i.test(entry.name)) {
          return resolve([{ isAppDrop: true, appName: entry.name }]);
        }
        var nextDir = prefix ? (prefix + '/' + entry.name) : entry.name;
        var reader = entry.createReader();
        readAllDirectoryEntries(reader).then(function (children) {
          return Promise.all(children.map(function (ch) { return traverseEntry(ch, nextDir); }));
        }).then(function (nested) {
          var flat = [];
          nested.forEach(function (arr) { flat = flat.concat(arr); });
          resolve(flat);
        }).catch(function () { resolve([]); });
      } else {
        resolve([]);
      }
    });
  }

  function extractDroppedFiles(dataTransfer) {
    var items = dataTransfer.items;
    if (items && items.length && typeof items[0].webkitGetAsEntry === 'function') {
      var tasks = [];
      for (var i = 0; i < items.length; i++) {
        var entry = items[i].webkitGetAsEntry();
        if (entry) tasks.push(traverseEntry(entry, ''));
      }
      return Promise.all(tasks).then(function (lists) {
        var flat = [];
        lists.forEach(function (arr) { flat = flat.concat(arr); });
        return flat;
      });
    }
    return Promise.resolve(Array.prototype.slice.call(dataTransfer.files || []).map(function (f) {
      return { file: f, relDir: '' };
    }));
  }

  // ==================== 新建/编辑嵌套文件夹弹窗（按名称实时智能生成图标与风格） ====================
  function renderFolderLivePreview() {
    if (!els.folderLivePreview) return;
    var raw = (els.folderNameInput.value || '').trim();
    var displayName = raw ? (raw.split('/').filter(Boolean).pop() || raw) : '未命名文件夹';
    var theme = resolveFolderVisualTheme(displayName);
    var rgb = hexToRgbStr(theme.color);
    state.folderModalColor = theme.color;
    els.folderLivePreview.innerHTML =
      '<div class="folder-live-stage-wrap">' +
        renderNested3DFolder({ name: displayName, color: theme.color }, [], { count: 0, size: 0, latestAt: Date.now() }) +
      '</div>' +
      '<div class="folder-live-meta">' +
        '<div class="folder-live-name">' + escapeHtml(displayName) + '</div>' +
        '<div class="folder-live-tag-row">' +
          '<span class="folder-live-chip" style="color:' + theme.color + ';background:rgba(' + rgb + ',0.16);border-color:rgba(' + rgb + ',0.38)">' + escapeHtml(theme.badge) + '</span>' +
          '<span class="folder-live-chip" style="color:#c5cad8;background:rgba(255,255,255,0.05)">' + escapeHtml(theme.label) + '</span>' +
        '</div>' +
        '<div class="folder-live-desc">系统已根据名称语义自动匹配专属图标、材质纹理与点缀色，无需手动选色。</div>' +
      '</div>';
  }

  function openCreateFolderModal(parentId) {
    state.folderModalMode = 'create';
    state.folderModalParentId = parentId || null;
    state.folderModalEditId = null;
    els.folderModalTitle.textContent = parentId ? '新建子文件夹' : '新建文件夹';
    els.btnConfirmFolderModal.textContent = '创建';
    var parentPath = parentId ? getFolderAncestors(parentId).map(function (a) { return a.name; }).join(' / ') : '根目录';
    els.folderParentPill.textContent = '父级位置：' + parentPath;
    els.folderNameInput.value = '';
    renderFolderLivePreview();
    els.folderModal.classList.remove('hidden');
    syncModalBodyState();
    setTimeout(function () { els.folderNameInput.focus(); }, 30);
  }

  function openRenameFolderModal(folderId) {
    var fld = getFolderById(folderId);
    if (!fld) return;
    state.folderModalMode = 'rename';
    state.folderModalParentId = fld.parentId || null;
    state.folderModalEditId = fld.id;
    els.folderModalTitle.textContent = '编辑文件夹';
    els.btnConfirmFolderModal.textContent = '保存';
    var parentPath = fld.parentId ? getFolderAncestors(fld.parentId).map(function (a) { return a.name; }).join(' / ') : '根目录';
    els.folderParentPill.textContent = '所属目录：' + parentPath;
    els.folderNameInput.value = fld.name;
    renderFolderLivePreview();
    els.folderModal.classList.remove('hidden');
    syncModalBodyState();
    setTimeout(function () {
      els.folderNameInput.focus();
      els.folderNameInput.select();
    }, 30);
  }

  function closeFolderModal() {
    els.folderModal.classList.add('hidden');
    syncModalBodyState();
  }

  function confirmFolderModal() {
    var rawName = els.folderNameInput.value.trim();
    if (!rawName) return toast('请输入文件夹名称', 'error');

    if (state.folderModalMode === 'rename' && state.folderModalEditId) {
      apiJson('/api/folders/rename?id=' + encodeURIComponent(state.folderModalEditId), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ name: rawName, color: state.folderModalColor })
      }).then(function (data) {
        state.folders = data.folders || state.folders;
        if (state.folderPage && state.folderPage.kind === 'custom' && state.folderPage.id === state.folderModalEditId) {
          state.folderPage.name = data.folder.name;
        }
        closeFolderModal();
        toast('已更新文件夹「' + data.folder.name + '」', 'success');
        renderAll();
      }).catch(function (err) {
        toast('保存失败：' + err.message, 'error');
      });
      return;
    }

    var body = rawName.indexOf('/') !== -1
      ? { path: rawName, parentId: state.folderModalParentId }
      : { name: rawName, parentId: state.folderModalParentId, color: state.folderModalColor };

    apiJson('/api/folders', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body)
    }).then(function (data) {
      state.folders = data.folders || state.folders;
      closeFolderModal();
      toast('已创建文件夹「' + data.folder.name + '」', 'success');
      if (!els.moveModal.classList.contains('hidden')) {
        state.moveSelectedFolderId = data.folder.id;
        renderMoveFolderList();
      }
      renderAll();
    }).catch(function (err) {
      toast('创建失败：' + err.message, 'error');
    });
  }

  function deleteCustomFolder(folderId) {
    var fld = getFolderById(folderId);
    if (!fld) return;
    openConfirm(
      '删除文件夹「' + fld.name + '」？',
      '仅删除该虚拟目录节点，目录内的文件与子文件夹将自动安全上移到上级目录，绝不删除任何文件。',
      '删除文件夹',
      function () {
        closeConfirm();
        apiJson('/api/folders/delete?id=' + encodeURIComponent(folderId), { method: 'POST' }).then(function (data) {
          state.folders = data.folders || [];
          if (state.customFolderId === folderId) {
            if (fld.parentId) enterFolderPage('custom', fld.parentId);
            else exitFolderPage();
          }
          toast('已删除文件夹「' + fld.name + '」（文件已保留）', 'info');
          return loadData();
        }).catch(function (err) {
          toast('删除失败：' + err.message, 'error');
        });
      }
    );
  }

  function toggleFolderStar(folderId) {
    var fld = getFolderById(folderId);
    if (!fld) return;
    var nextStar = !fld.starred;
    apiJson('/api/folders/rename?id=' + encodeURIComponent(folderId), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ starred: nextStar })
    }).then(function (data) {
      state.folders = data.folders || state.folders;
      toast(nextStar ? ('已收藏文件夹「' + fld.name + '」') : ('已取消收藏文件夹「' + fld.name + '」'), nextStar ? 'success' : 'info');
      renderAll();
    }).catch(function (err) {
      toast('更新文件夹收藏状态失败：' + err.message, 'error');
    });
  }

  function canMoveFolderTo(srcFolderId, destParentId) {
    if (!srcFolderId) return false;
    var dest = destParentId || null;
    if (dest === srcFolderId) return false;
    if (dest) {
      var subtree = getSubtreeFolderIdSet(srcFolderId);
      if (subtree[dest]) return false;
    }
    return true;
  }

  function moveCustomFolder(srcFolderId, destParentId) {
    var src = getFolderById(srcFolderId);
    if (!src) return;
    var nextParent = destParentId || null;
    if ((src.parentId || null) === nextParent) {
      toast('文件夹「' + src.name + '」已在该目录下', 'info');
      return;
    }
    if (!canMoveFolderTo(srcFolderId, nextParent)) {
      toast('不能将文件夹移动到自身或其子文件夹内', 'error');
      return;
    }
    apiJson('/api/folders/move?id=' + encodeURIComponent(srcFolderId), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ parentId: nextParent })
    }).then(function (data) {
      state.folders = data.folders || state.folders;
      if (nextParent) {
        state.expandedFolders[nextParent] = true;
      }
      var dest = nextParent ? getFolderById(nextParent) : null;
      toast('已将文件夹「' + src.name + '」移动到「' + (dest ? dest.name : '根目录') + '」', 'success');
      renderAll();
    }).catch(function (err) {
      toast('移动文件夹失败：' + err.message, 'error');
    });
  }

  function renderMoveFolderList() {
    var isFolderMode = state.moveMode === 'folder';
    var forbidden = isFolderMode && state.moveFolderId ? getSubtreeFolderIdSet(state.moveFolderId) : {};
    var rootLabel = isFolderMode ? '根目录（作为顶层我的文件夹）' : '根目录（不归属自定义文件夹）';
    var rows = [
      '<button class="move-folder-opt' + (state.moveSelectedFolderId === null ? ' active' : '') + '" type="button" data-move-dest="">' +
        miniFolderSvg('#71717a', '其他', 16) +
        '<span>' + rootLabel + '</span>' +
      '</button>'
    ];
    function walk(parentId, depth) {
      getChildFolders(parentId).forEach(function (f) {
        var isBlocked = !!forbidden[f.id];
        var act = (!isBlocked && state.moveSelectedFolderId === f.id) ? ' active' : '';
        var disCls = isBlocked ? ' disabled' : '';
        rows.push(
          '<button class="move-folder-opt' + act + disCls + '" type="button" data-move-dest="' + escapeHtml(f.id) + '"' + (isBlocked ? ' disabled' : '') + ' style="padding-left:' + (10 + depth * 18) + 'px">' +
            miniFolderSvg(f.color || '#818cf8', f.name, 16) +
            '<span>' + escapeHtml(f.name) + '</span>' +
            (isBlocked ? '<span class="move-folder-disabled-hint">不可选</span>' : '') +
          '</button>'
        );
        walk(f.id, depth + 1);
      });
    }
    walk(null, 1);
    els.moveFolderList.innerHTML = rows.join('');
  }

  function openMoveModal(ids) {
    if (!ids || !ids.length) return;
    state.moveMode = 'files';
    state.moveFolderId = null;
    state.moveTargetIds = ids.slice();
    state.moveSelectedFolderId = state.customFolderId || null;
    var titleEl = els.moveModal.querySelector('.modal-title');
    if (titleEl) titleEl.textContent = '移动到文件夹';
    els.moveSummary.textContent = '将选中的 ' + ids.length + ' 个文件移动到：';
    renderMoveFolderList();
    els.moveModal.classList.remove('hidden');
    syncModalBodyState();
  }

  function openMoveFolderModal(folderId) {
    var fld = getFolderById(folderId);
    if (!fld) return;
    state.moveMode = 'folder';
    state.moveFolderId = fld.id;
    state.moveTargetIds = [];
    state.moveSelectedFolderId = fld.parentId || null;
    var titleEl = els.moveModal.querySelector('.modal-title');
    if (titleEl) titleEl.textContent = '移动文件夹';
    els.moveSummary.textContent = '将文件夹「' + fld.name + '」移动到目标目录（可移入其他文件夹或根目录）：';
    renderMoveFolderList();
    els.moveModal.classList.remove('hidden');
    syncModalBodyState();
  }

  function closeMoveModal() {
    els.moveModal.classList.add('hidden');
    syncModalBodyState();
  }

  function confirmMoveFiles() {
    if (state.moveMode === 'folder' && state.moveFolderId) {
      var fid = state.moveFolderId;
      var destParent = state.moveSelectedFolderId || null;
      closeMoveModal();
      moveCustomFolder(fid, destParent);
      return;
    }
    apiJson('/api/move', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ids: state.moveTargetIds, folderId: state.moveSelectedFolderId })
    }).then(function (data) {
      var dest = state.moveSelectedFolderId ? getFolderById(state.moveSelectedFolderId) : null;
      closeMoveModal();
      toast('已移动 ' + data.moved + ' 个文件到「' + (dest ? dest.name : '根目录') + '」', 'success');
      return loadData();
    }).catch(function (err) {
      toast('移动失败：' + err.message, 'error');
    });
  }

  // ==================== 从桌面 / 本机应用程序导入弹窗 ====================
  state.desktopModalTab = 'desktop';
  state.macApps = [];
  state.macAppsSelected = {};

  function setDesktopModalTab(tab) {
    state.desktopModalTab = tab === 'apps' ? 'apps' : 'desktop';
    if (els.desktopModeTabs) {
      var appsTabBtn = els.desktopModeTabs.querySelector('[data-desktop-tab="apps"]');
      if (appsTabBtn) {
        appsTabBtn.textContent = isWindowsHost() ? '本机应用程序（桌面 / 开始菜单）' : '本机应用程序（/Applications）';
      }
      els.desktopModeTabs.querySelectorAll('[data-desktop-tab]').forEach(function (btn) {
        btn.classList.toggle('active', btn.getAttribute('data-desktop-tab') === state.desktopModalTab);
      });
    }
    if (els.desktopModalTitle) {
      els.desktopModalTitle.textContent = state.desktopModalTab === 'apps'
        ? '导入本机应用程序（点击启动 & 收藏）'
        : '从桌面导入（文件只读复制 · 应用轻量关联）';
    }
    if (els.desktopModalSub) {
      els.desktopModalSub.textContent = state.desktopModalTab === 'apps'
        ? (isWindowsHost()
          ? '扫描桌面与开始菜单中的 Windows 应用（.lnk / .exe），自动归入「应用程序」文件夹并提取原生图标。'
          : '扫描桌面、/Applications 与系统应用，自动归入「应用程序」文件夹并提取原生图标，不占用磁盘空间。')
        : '支持桌面文件与本机应用程序（自动归入「应用程序」文件夹，绝不复制或改动原应用）。';
    }
    if (els.desktopFilterInput) {
      els.desktopFilterInput.placeholder = state.desktopModalTab === 'apps'
        ? '搜索本机应用名（如 微信、Chrome、钉钉、Cursor…）'
        : '按文件名、应用名或路径过滤桌面项…';
    }
    if (state.desktopModalTab === 'apps') {
      if (state.macApps.length === 0) fetchMacAppsList();
      else renderDesktopList();
    } else {
      renderDesktopList();
    }
  }

  function openDesktopModal(initialTab) {
    els.desktopModal.classList.remove('hidden');
    syncModalBodyState();
    state.desktopSelected = {};
    state.macAppsSelected = {};
    state.desktopFilter = '';
    els.desktopFilterInput.value = '';
    setDesktopModalTab(initialTab || 'desktop');
    if (state.desktopModalTab === 'apps') {
      fetchMacAppsList();
    } else {
      fetchDesktopList();
    }
  }

  function closeDesktopModal() {
    els.desktopModal.classList.add('hidden');
    syncModalBodyState();
  }

  function fetchDesktopList() {
    els.desktopList.innerHTML = '<div class="loading-state-inline"><span class="spinner-sm"></span><span>正在读取 ~/Desktop 文件与应用…</span></div>';
    apiJson('/api/desktop').then(function (data) {
      state.desktopFiles = data.files || [];
      if (state.desktopModalTab === 'desktop') renderDesktopList();
    }).catch(function (err) {
      els.desktopList.innerHTML = '<div class="confirm-message">读取桌面失败：' + escapeHtml(err.message) + '</div>';
    });
  }

  function fetchMacAppsList() {
    els.desktopList.innerHTML = '<div class="loading-state-inline"><span class="spinner-sm"></span><span>正在扫描本机应用程序…</span></div>';
    apiJson('/api/apps').then(function (data) {
      state.macApps = data.apps || [];
      if (state.desktopModalTab === 'apps') renderDesktopList();
    }).catch(function (err) {
      els.desktopList.innerHTML = '<div class="confirm-message">扫描本机应用失败：' + escapeHtml(err.message) + '</div>';
    });
  }

  function renderDesktopList() {
    var kw = state.desktopFilter.trim().toLowerCase();

    if (state.desktopModalTab === 'apps') {
      var apps = state.macApps.filter(function (a) {
        if (!kw) return true;
        return a.name.toLowerCase().indexOf(kw) !== -1 || a.sourceLabel.toLowerCase().indexOf(kw) !== -1 || a.appPath.toLowerCase().indexOf(kw) !== -1;
      });
      if (apps.length === 0) {
        els.desktopList.innerHTML = '<div class="confirm-message">未找到匹配的本机应用程序</div>';
        updateDesktopFooter();
        return;
      }
      els.desktopList.innerHTML = apps.map(function (a) {
        var checked = state.macAppsSelected[a.appPath] ? ' checked' : '';
        var disabled = a.imported ? ' disabled' : '';
        var cls = a.imported ? 'desktop-row imported' : 'desktop-row';
        return (
          '<label class="' + cls + '">' +
            '<input type="checkbox" data-app-path="' + escapeHtml(a.appPath) + '"' + checked + disabled + ' />' +
            '<div class="desktop-row-info">' +
              '<div class="desktop-row-name">' + escapeHtml(a.name) + '</div>' +
              '<div class="desktop-row-meta">' + escapeHtml(a.sourceLabel) + ' · ' + escapeHtml(a.appPath) + '</div>' +
            '</div>' +
            '<span class="desktop-app-pill">应用</span>' +
            (a.imported ? '<span class="imported-tag">已导入</span>' : '') +
          '</label>'
        );
      }).join('');
      updateDesktopFooter();
      return;
    }

    var rows = state.desktopFiles.filter(function (f) {
      if (!kw) return true;
      return f.rel.toLowerCase().indexOf(kw) !== -1 || f.category.toLowerCase().indexOf(kw) !== -1;
    });

    if (rows.length === 0) {
      els.desktopList.innerHTML = '<div class="confirm-message">未找到匹配的桌面文件或应用</div>';
      updateDesktopFooter();
      return;
    }

    els.desktopList.innerHTML = rows.map(function (f) {
      var checked = state.desktopSelected[f.rel] ? ' checked' : '';
      var disabled = f.imported ? ' disabled' : '';
      var cls = f.imported ? 'desktop-row imported' : 'desktop-row';
      var isApp = f.kind === 'app' || f.ext === 'app';
      var meta = isApp
        ? ('应用程序 · 轻量关联（不复制体积）')
        : (escapeHtml(f.category) + ' · ' + formatSize(f.size) + ' · ' + formatTime(f.mtime));
      return (
        '<label class="' + cls + '">' +
          '<input type="checkbox" data-rel="' + escapeHtml(f.rel) + '"' + checked + disabled + ' />' +
          '<div class="desktop-row-info">' +
            '<div class="desktop-row-name">' + escapeHtml(f.rel) + '</div>' +
            '<div class="desktop-row-meta">' + meta + '</div>' +
          '</div>' +
          (isApp ? '<span class="desktop-app-pill">应用</span>' : '') +
          (f.imported ? '<span class="imported-tag">已导入</span>' : '') +
        '</label>'
      );
    }).join('');
    updateDesktopFooter();
  }

  function updateDesktopFooter() {
    if (state.desktopModalTab === 'apps') {
      var paths = Object.keys(state.macAppsSelected).filter(function (k) { return state.macAppsSelected[k]; });
      els.desktopSelectedInfo.textContent = '已勾选 ' + paths.length + ' 个应用程序';
      els.btnConfirmDesktop.textContent = '导入选中应用';
      els.btnConfirmDesktop.disabled = paths.length === 0;
      return;
    }
    var rels = Object.keys(state.desktopSelected).filter(function (k) { return state.desktopSelected[k]; });
    els.desktopSelectedInfo.textContent = '已勾选 ' + rels.length + ' 项';
    els.btnConfirmDesktop.textContent = '导入选中项';
    els.btnConfirmDesktop.disabled = rels.length === 0;
  }

  function confirmDesktopImport() {
    if (state.desktopModalTab === 'apps') {
      var appPaths = Object.keys(state.macAppsSelected).filter(function (k) { return state.macAppsSelected[k]; });
      if (appPaths.length === 0) return;
      els.btnConfirmDesktop.disabled = true;
      els.btnConfirmDesktop.textContent = '正在导入应用…';
      apiJson('/api/import-apps', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          appPaths: appPaths,
          folderId: (state.folderPage && state.folderPage.kind === 'custom') ? state.folderPage.id : null
        })
      }).then(function (data) {
        var imp = (data.imported || []).length;
        var skip = (data.skipped || []).length;
        var errs = (data.errors || []).length;
        var msg = '应用导入完成：成功 ' + imp + ' 个（点击即可启动）';
        if (skip > 0) msg += '，跳过重复 ' + skip + ' 个';
        if (errs > 0) msg += '，失败 ' + errs + ' 个';
        toast(msg, errs > 0 ? 'error' : 'success');
        closeDesktopModal();
        return loadData();
      }).catch(function (err) {
        toast('导入应用失败：' + err.message, 'error');
      }).finally(function () {
        updateDesktopFooter();
      });
      return;
    }

    var rels = Object.keys(state.desktopSelected).filter(function (k) { return state.desktopSelected[k]; });
    if (rels.length === 0) return;
    els.btnConfirmDesktop.disabled = true;
    els.btnConfirmDesktop.textContent = '正在导入…';
    showProgress('正在从桌面导入 ' + rels.length + ' 项…', 0, rels.length);

    apiJson('/api/import-desktop', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        rels: rels,
        folderId: (state.folderPage && state.folderPage.kind === 'custom') ? state.folderPage.id : null
      })
    }).then(function (data) {
      var imp = (data.imported || []).length;
      var skip = (data.skipped || []).length;
      var errs = (data.errors || []).length;
      var msg = '桌面导入完成：成功 ' + imp + ' 项';
      if (skip > 0) msg += '，跳过重复 ' + skip + ' 项';
      if (errs > 0) msg += '，失败 ' + errs + ' 项';
      toast(msg, errs > 0 ? 'error' : 'success');
      closeDesktopModal();
      return loadData();
    }).catch(function (err) {
      toast('从桌面导入失败：' + err.message, 'error');
    }).finally(function () {
      hideProgress();
      updateDesktopFooter();
    });
  }

  // ==================== 预览、编辑器、版本历史 ====================
  function getPreviewIndex() {
    for (var i = 0; i < state.filtered.length; i++) {
      if (state.filtered[i].id === state.previewId) return i;
    }
    return -1;
  }

  function guardUnsaved(onProceed) {
    if (!state.editMode || !state.editorDirty) {
      onProceed();
      return;
    }
    openConfirm(
      '有未保存的改动',
      '当前编辑器中有尚未保存的修改。若继续操作，未保存的内容将丢失。确定要放弃这些改动吗？',
      '放弃改动',
      function () {
        state.editorDirty = false;
        closeConfirm();
        onProceed();
      }
    );
  }

  function updateEditorStats() {
    var val = els.editorTextarea.value;
    var chars = val.length;
    var lines = val ? val.split('\n').length : 1;
    var bytes = utf8ByteLength(val);
    var dirty = val !== state.editorOriginal;
    state.editorDirty = dirty;

    els.editorCharCount.textContent = chars + ' 字符';
    els.editorLineCount.textContent = lines + ' 行';
    els.editorByteCount.textContent = formatSize(bytes) + ' / 4 MB';

    var overLimit = bytes > MAX_EDIT_BYTES;
    els.editorByteCount.classList.toggle('status-over', overLimit);
    els.editorDirtyBadge.classList.toggle('hidden', !dirty);

    if (overLimit) {
      els.editorDirtyStatus.textContent = '超出 4MB 上限，无法保存';
      els.editorDirtyStatus.className = 'status-over';
      els.btnPreviewSave.disabled = true;
    } else if (dirty) {
      els.editorDirtyStatus.textContent = '● 有未保存改动';
      els.editorDirtyStatus.className = 'status-dirty';
      els.btnPreviewSave.disabled = state.saving;
    } else {
      els.editorDirtyStatus.textContent = '已同步';
      els.editorDirtyStatus.className = 'status-clean';
      els.btnPreviewSave.disabled = state.saving;
    }
  }

  function updatePreviewHeaderUI(item) {
    var idx = getPreviewIndex();
    els.previewTitle.textContent = item.name;
    els.previewPosition.textContent = idx >= 0 ? ((idx + 1) + ' / ' + state.filtered.length) : '1 / 1';
    els.btnPrevFile.disabled = idx <= 0;
    els.btnNextFile.disabled = idx < 0 || idx >= state.filtered.length - 1;

    var isTrashed = !!item.trashed;
    var canEdit = !!(item.editable || item.xlsxEditable) && !isTrashed;
    var hasVersions = !!(item.editable || item.xlsxEditable);

    els.btnPreviewEdit.textContent = item.xlsxEditable ? '编辑表格' : '编辑';
    els.btnPreviewEdit.classList.toggle('hidden', !canEdit || state.editMode);
    els.btnPreviewSave.classList.toggle('hidden', !state.editMode);
    els.btnPreviewCancelEdit.classList.toggle('hidden', !state.editMode);
    els.editorDirtyBadge.classList.toggle('hidden', !(state.editMode && state.editorDirty));

    els.btnPreviewVersions.classList.toggle('hidden', !hasVersions);
    els.btnPreviewVersions.textContent = '版本 ' + (item.versions || 1);
    els.btnPreviewVersions.classList.toggle('active-toggle', state.versionsOpen);

    els.btnPreviewStar.textContent = item.starred ? '★' : '☆';
    els.btnPreviewStar.title = item.starred ? '取消收藏' : '收藏';

    els.btnPreviewRename.classList.toggle('hidden', isTrashed);
    els.btnPreviewSync.classList.toggle('hidden', isTrashed);
    els.btnPreviewTrash.classList.toggle('hidden', isTrashed);
    els.btnPreviewRestore.classList.toggle('hidden', !isTrashed);
    els.btnPreviewPurge.classList.toggle('hidden', !isTrashed);

    var linkedBadge = item.localDisplayPath
      ? '<span class="meta-sync-pill" title="已开启实时双向同步：' + escapeHtml(item.localDisplayPath) + '">● 双向同步：' + escapeHtml(item.localDisplayPath) + '</span>'
      : '';
    var syncedInfo = item.syncedAt
      ? '<span>上次同步：' + formatTime(item.syncedAt) + '</span>'
      : '';
    var noteInfo = item.note ? '<span>备注：' + escapeHtml(item.note) + '</span>' : '';

    els.previewMetaBar.innerHTML =
      '<span>分类：' + escapeHtml(item.category) + '</span>' +
      '<span>体积：' + formatSize(item.size) + '</span>' +
      '<span>修改：' + formatTime(item.updatedAt || item.createdAt) + '</span>' +
      '<span>来源：' + (item.from === 'desktop' ? '桌面 (' + escapeHtml(item.srcPath || item.name) + ')' : '本地导入') + '</span>' +
      (item.tags && item.tags.length ? '<span>标签：' + escapeHtml(item.tags.join('、')) + '</span>' : '') +
      linkedBadge +
      syncedInfo +
      noteInfo;
  }

  function openPreview(id, forceOpen) {
    var doOpen = function () {
      var item = findItemById(id);
      if (!item) return;

      // macOS 应用程序点击直接启动
      if (isAppItem(item)) {
        openWithSystem(item.id);
        return;
      }

      state.previewId = id;
      state.editMode = false;
      state.xlsxEditMode = false;
      state.xlsxSheets = [];
      state.xlsxEditsMap = {};
      state.editorOriginal = '';
      state.editorDirty = false;
      state.viewingVersion = null;
      els.editorContainer.classList.add('hidden');
      els.previewBody.classList.remove('hidden');
      els.versionBanner.classList.add('hidden');
      els.metaEditorPanel.classList.add('hidden');

      if (!item.editable && !item.xlsxEditable) {
        state.versionsOpen = false;
        els.versionsPanel.classList.add('hidden');
      }

      els.previewModal.classList.remove('hidden');
      syncModalBodyState();
      updatePreviewHeaderUI(item);
      renderPreviewContent(item);
      loadPreviewRelations(item);

      if (state.versionsOpen && item.editable) {
        loadVersions(item.id);
      }
    };

    if (forceOpen) doOpen();
    else guardUnsaved(doOpen);
  }

  // ==================== 测试文档链路映射（测试计划 ↔ 测试点 ↔ 测试用例 ↔ 测试报告） ====================
  var STAGE_STYLE_MAP = {
    '测试计划': { color: '#38bdf8', rgb: '56, 189, 248', step: '①' },
    '测试点':   { color: '#c084fc', rgb: '192, 132, 252', step: '②' },
    '测试用例': { color: '#22c55e', rgb: '34, 197, 94', step: '③' },
    '测试报告': { color: '#f59e0b', rgb: '245, 158, 11', step: '④' },
    '相关文件': { color: '#94a3b8', rgb: '148, 163, 184', step: '●' }
  };

  function closeRelationsPopover() {
    if (els.relationsPopover) els.relationsPopover.classList.add('hidden');
  }

  function renderPreviewRelationsBar(rel) {
    state.previewRelations = rel;
    closeRelationsPopover();
    if (!rel || (!rel.stage && !rel.totalLinked && !rel.suiteKey)) {
      els.previewRelationsBar.classList.add('hidden');
      return;
    }

    els.previewRelationsBar.classList.remove('hidden');
    if (rel.suiteKey) {
      els.relationsSuitePill.textContent = '批次：' + rel.suiteKey;
      els.relationsSuitePill.classList.remove('hidden');
    } else if (rel.inferredSuiteKey) {
      els.relationsSuitePill.textContent = '主题：' + rel.inferredSuiteKey;
      els.relationsSuitePill.classList.remove('hidden');
    } else {
      els.relationsSuitePill.classList.add('hidden');
    }

    var stages = ['测试计划', '测试点', '测试用例', '测试报告'];
    var parts = [];
    stages.forEach(function (st, idx) {
      var stMeta = STAGE_STYLE_MAP[st];
      var list = (rel.chain && rel.chain[st]) || [];
      var isCurrent = rel.stage === st;
      var cls = 'rel-node-btn' + (isCurrent ? ' is-current' : (list.length > 0 ? ' has-links' : ' is-empty'));
      var badge = isCurrent
        ? (list.length > 0 ? '<span class="rel-node-cnt">当前 +' + list.length + '</span>' : '<span class="rel-node-cnt">当前</span>')
        : (list.length > 0 ? '<span class="rel-node-cnt">' + list.length + '</span>' : '<span style="opacity:.6">暂无</span>');
      var tip = isCurrent
        ? (list.length > 0 ? '点击查看同阶段其他 ' + list.length + ' 个关联文件' : '当前正在查看此阶段文档')
        : (list.length === 1 ? '点击直达：' + list[0].name : (list.length > 1 ? '点击选择跳转（' + list.length + ' 个关联文档）' : '点击关联一个' + st));
      parts.push(
        '<button class="' + cls + '" type="button" data-rel-stage="' + st + '" title="' + escapeHtml(tip) +
          '" style="--rel-color:' + stMeta.color + ';--rel-rgb:' + stMeta.rgb + '">' +
          '<span class="rel-node-dot"></span>' +
          '<span>' + stMeta.step + ' ' + st + '</span>' +
          badge +
        '</button>'
      );
      if (idx < stages.length - 1) parts.push('<span class="rel-arrow">→</span>');
    });

    var extra = (rel.chain && rel.chain['相关文件']) || [];
    if (extra.length > 0) {
      parts.push('<span class="rel-arrow">·</span>');
      parts.push(
        '<button class="rel-node-btn has-links" type="button" data-rel-stage="相关文件" style="--rel-color:#94a3b8;--rel-rgb:148,163,184">' +
          '<span class="rel-node-dot"></span><span>相关文件</span><span class="rel-node-cnt">' + extra.length + '</span>' +
        '</button>'
      );
    }

    els.relationsPipeline.innerHTML = parts.join('');
  }

  function loadPreviewRelations(item) {
    if (!item) return;
    closeRelationsPopover();
    apiJson('/api/relations?id=' + encodeURIComponent(item.id)).then(function (data) {
      if (state.previewId !== item.id) return;
      renderPreviewRelationsBar(data);
    }).catch(function () {
      els.previewRelationsBar.classList.add('hidden');
    });
  }

  function showStageRelationsPopover(stage) {
    var rel = state.previewRelations;
    if (!rel || !rel.chain) return;
    var list = rel.chain[stage] || [];
    if (list.length === 0) {
      openLinkModal(stage);
      return;
    }
    if (list.length === 1 && rel.stage !== stage) {
      openPreview(list[0].id);
      return;
    }
    els.relationsPopover.innerHTML =
      '<div class="rel-pop-head"><span>关联的「' + escapeHtml(stage) + '」（' + list.length + ' 个）</span>' +
      '<button class="section-action" type="button" data-pop-manage="' + escapeHtml(stage) + '">+ 添加关联</button></div>' +
      list.map(function (it) {
        return (
          '<button class="rel-pop-item" type="button" data-rel-jump="' + escapeHtml(it.id) + '">' +
            '<div class="rel-pop-info">' +
              '<div class="rel-pop-name" title="' + escapeHtml(it.name) + '">' + escapeHtml(it.name) + '</div>' +
              '<div class="rel-pop-reason">' + escapeHtml(it.reason) + ' · ' + formatSize(it.size) + '</div>' +
            '</div>' +
            '<span class="rel-pop-jump">定位打开 ↗</span>' +
          '</button>'
        );
      }).join('');
    els.relationsPopover.classList.remove('hidden');
  }

  function openLinkModal(prefillStage) {
    var item = findItemById(state.previewId);
    if (!item) return;
    closeRelationsPopover();
    state.linkModalKeyword = prefillStage && prefillStage !== '相关文件' ? prefillStage : '';
    els.linkSearchInput.value = state.linkModalKeyword;
    els.linkModalSubtitle.textContent = '当前文件：' + item.name;
    var rel = state.previewRelations;
    els.linkSuiteInput.value = (rel && rel.suiteKey) || item.suiteKey || '';

    // 推荐已有批次 + 当前文件智能推断批次
    var suggestions = [];
    if (rel && rel.inferredSuiteKey && (!rel.suiteKey || rel.suiteKey !== rel.inferredSuiteKey)) {
      suggestions.push(rel.inferredSuiteKey);
    }
    if (rel && Array.isArray(rel.existingSuites)) {
      rel.existingSuites.forEach(function (s) {
        if (suggestions.indexOf(s) === -1) suggestions.push(s);
      });
    }
    els.linkSuiteSuggestions.innerHTML = suggestions.length
      ? '<span style="font-size:11px;color:#6e7382">快速填入批次：</span>' +
        suggestions.slice(0, 8).map(function (s) {
          return '<button class="suite-chip-btn" type="button" data-pick-suite="' + escapeHtml(s) + '">' + escapeHtml(s) + '</button>';
        }).join('')
      : '<span style="font-size:11px;color:#6e7382">提示：给同一批产生的测试计划/测试点/测试用例/测试报告填相同批次名，即可自动互通。</span>';

    renderLinkCandidatesList();
    els.linkModal.classList.remove('hidden');
    syncModalBodyState();
  }

  function openOrganizeModal(scope, folderId) {
    state.organizeScope = scope === 'folder' ? 'folder' : 'all-media';
    state.organizeFolderId = folderId || null;
    state.organizeMode = 'format-attr';
    if (state.organizeScope === 'folder') {
      var f = getFolderById(folderId);
      els.organizeModalTitle.textContent = '智能分类建夹 · ' + (f ? f.name : '当前目录');
      els.organizeModalSub.textContent = '按文件格式（MP3/WAV/JPG/PNG/MP4）与男声/女声（男性/女性）在当前目录内自动创建子文件夹。';
    } else {
      els.organizeModalTitle.textContent = '一键智能归类测试素材';
      els.organizeModalSub.textContent = '基于库内已有音频、图片、视频自动分类建夹，主目录严格保持为：测试音频、测试图片、测试视频。';
    }
    els.organizeModeList.querySelectorAll('[data-organize-mode]').forEach(function (btn) {
      btn.classList.toggle('active', btn.getAttribute('data-organize-mode') === state.organizeMode);
    });
    els.organizeModal.classList.remove('hidden');
    syncModalBodyState();
  }

  function closeOrganizeModal() {
    els.organizeModal.classList.add('hidden');
    syncModalBodyState();
  }

  async function submitAutoOrganize() {
    els.btnConfirmOrganizeModal.disabled = true;
    els.btnConfirmOrganizeModal.textContent = '分类中…';
    try {
      var payload = {
        scope: state.organizeScope,
        mode: state.organizeMode
      };
      if (state.organizeScope === 'folder') {
        payload.folderId = state.organizeFolderId;
      }
      var res = await apiJson('/api/folders/auto-organize', {
        method: 'POST',
        body: payload
      });
      closeOrganizeModal();
      await loadAll(false);
      toast('已完成智能分类：整理 ' + res.organizedFiles + ' 个文件' + (res.prunedFolders ? ('，清理 ' + res.prunedFolders + ' 个空目录') : ''), 'success');
    } catch (err) {
      toast('智能分类失败：' + err.message, 'error');
    } finally {
      els.btnConfirmOrganizeModal.disabled = false;
      els.btnConfirmOrganizeModal.textContent = '立即分类';
    }
  }

  function closeLinkModal() {
    els.linkModal.classList.add('hidden');
    syncModalBodyState();
  }

  function renderLinkCandidatesList() {
    var curItem = findItemById(state.previewId);
    if (!curItem) return;
    var kw = state.linkModalKeyword.trim().toLowerCase();
    var rel = state.previewRelations;
    var relMap = {};
    if (rel && rel.chain) {
      Object.keys(rel.chain).forEach(function (k) {
        (rel.chain[k] || []).forEach(function (x) { relMap[x.id] = x; });
      });
    }

    var candidates = state.files.filter(function (f) {
      if (f.id === curItem.id) return false;
      if (!kw) return true;
      var hay = [f.name || '', f.testStage || '', f.category || '', f.suiteKey || '', (f.tags || []).join(' '), f.note || ''].join(' ').toLowerCase();
      return hay.indexOf(kw) !== -1;
    }).sort(function (a, b) {
      var aLinked = relMap[a.id] ? 1 : 0;
      var bLinked = relMap[b.id] ? 1 : 0;
      if (aLinked !== bLinked) return bLinked - aLinked;
      var aTest = a.testStage ? 1 : 0;
      var bTest = b.testStage ? 1 : 0;
      if (aTest !== bTest) return bTest - aTest;
      return (b.updatedAt || 0) - (a.updatedAt || 0);
    });

    var linkedCnt = Object.keys(relMap).length;
    els.linkModalSummary.textContent = '当前已映射到 ' + linkedCnt + ' 个关联文件';

    if (candidates.length === 0) {
      els.linkCandidatesList.innerHTML = '<div class="confirm-message">未找到匹配的候选文件</div>';
      return;
    }

    els.linkCandidatesList.innerHTML = candidates.slice(0, 80).map(function (f) {
      var info = relMap[f.id];
      var isManual = info && info.isManual;
      var stage = f.testStage || f.category || '其他';
      var stMeta = STAGE_STYLE_MAP[stage] || STAGE_STYLE_MAP['相关文件'];
      var reasonHtml = info ? (' · ' + escapeHtml(info.reason)) : '';
      var btnHtml = isManual
        ? '<button class="btn btn-ghost btn-xs danger-text" type="button" data-link-toggle="' + escapeHtml(f.id) + '" data-link-act="remove">取消关联</button>'
        : '<button class="btn btn-secondary btn-xs" type="button" data-link-toggle="' + escapeHtml(f.id) + '" data-link-act="add">' + (info ? '固定关联' : '+ 建立关联') + '</button>';
      return (
        '<div class="link-cand-row' + (info ? ' is-linked' : '') + '">' +
          '<span class="link-stage-tag" style="--rel-color:' + stMeta.color + ';--rel-rgb:' + stMeta.rgb + '">' + escapeHtml(stage) + '</span>' +
          '<div class="desktop-row-info">' +
            '<div class="desktop-row-name" title="' + escapeHtml(f.name) + '">' + escapeHtml(f.name) + '</div>' +
            '<div class="desktop-row-meta">' + formatSize(f.size) + ' · ' + formatRelativeTime(f.updatedAt || f.createdAt) + reasonHtml + '</div>' +
          '</div>' +
          btnHtml +
        '</div>'
      );
    }).join('');
  }

  function renderFallbackCard(item, customDesc) {
    var ext = (item.ext || '').toLowerCase();
    els.previewBody.innerHTML =
      '<div class="preview-fallback">' +
        '<div class="preview-fallback-icon">' + fileTypeIconSvg(item.category) + '</div>' +
        '<div style="font-weight:550;font-size:15px">' + escapeHtml(item.name) + '</div>' +
        '<div style="color:var(--text-secondary);font-size:13px">' +
          escapeHtml(customDesc || ('该格式（.' + (ext || '未知') + '）暂不支持内联预览，可调用系统默认应用打开。')) +
        '</div>' +
        '<div style="display:flex;gap:8px;margin-top:6px">' +
          '<button class="btn btn-primary" id="fallback-open-btn" type="button">用系统应用打开</button>' +
          '<button class="btn btn-secondary" id="fallback-reveal-btn" type="button">在访达中显示</button>' +
        '</div>' +
      '</div>';

    document.getElementById('fallback-open-btn').addEventListener('click', function () {
      openWithSystem(item.id);
    });
    document.getElementById('fallback-reveal-btn').addEventListener('click', function () {
      revealInFinder(item.id);
    });
  }

  function renderPreviewContent(item) {
    var ext = (item.ext || '').toLowerCase();
    var contentUrl = '/api/content?id=' + encodeURIComponent(item.id) + '&t=' + (item.updatedAt || 0);

    if (IMAGE_EXTS[ext]) {
      els.previewBody.innerHTML = '<img class="preview-image" src="' + contentUrl + '" alt="' + escapeHtml(item.name) + '" />';
      return;
    }

    if (VIDEO_EXTS[ext]) {
      els.previewBody.innerHTML = '<video class="preview-video" controls preload="metadata" src="' + contentUrl + '"></video>';
      return;
    }

    if (AUDIO_EXTS[ext]) {
      els.previewBody.innerHTML =
        '<div class="preview-audio-wrap">' +
          '<div class="preview-fallback-icon">' + fileTypeIconSvg('音频') + '</div>' +
          '<div style="font-weight:550">' + escapeHtml(item.name) + '</div>' +
          '<audio controls preload="metadata" src="' + contentUrl + '"></audio>' +
        '</div>';
      return;
    }

    if (ext === 'pdf') {
      els.previewBody.innerHTML = '<iframe class="preview-pdf" src="' + contentUrl + '" title="' + escapeHtml(item.name) + '"></iframe>';
      return;
    }

    // HTML / HTM：直接内联渲染页面（不限制 4MB，支持测试报告大图/图表，并可切换源码或新标签页全屏）
    if (HTML_EXTS[ext]) {
      renderHtmlViewer(item, contentUrl);
      return;
    }

    if (QL_NATIVE_PREVIEW_EXTS[ext]) {
      renderNativeOfficeViewer(item, contentUrl);
      return;
    }

    if (MD_EXTS[ext] || item.editable) {
      if (item.size > MAX_EDIT_BYTES) {
        renderFallbackCard(item, '文件超过 4MB 上限（' + formatSize(item.size) + '），请改用本地编辑器打开。');
        return;
      }

      els.previewBody.innerHTML = '<div class="loading-state-inline"><span class="spinner-sm"></span><span>正在加载文件内容…</span></div>';
      fetch(contentUrl).then(function (r) {
        if (!r.ok) throw new Error('读取失败 (' + r.status + ')');
        return r.text();
      }).then(function (text) {
        if (state.previewId !== item.id || state.editMode || state.viewingVersion !== null) return;
        renderTextOrMarkdown(item, text);
      }).catch(function (err) {
        els.previewBody.innerHTML = '<div class="confirm-message">加载失败：' + escapeHtml(err.message) + '</div>';
      });
      return;
    }

    renderFallbackCard(item);
  }

  // 客户端 WPS 纯白表格 / Word 白纸独立 HTML 构建器（保证 CSV/Excel/Word 无论后端是否重启，原样式与新标签页全屏 100% 可用！）
  function buildClientWpsSpreadsheetHtml(title, sheets) {
    var safeSheets = (sheets && sheets.length) ? sheets : [{ name: 'Sheet1', rows: [['（空表）']], colCount: 1 }];
    var sheetsJson = JSON.stringify(safeSheets).replace(/</g, '\\u003c');
    return (
      '<!DOCTYPE html><html lang="zh-CN"><head><meta charset="UTF-8" /><title>' + escapeHtml(title) + ' - WPS 原样式</title>' +
      '<style>' +
        '*{box-sizing:border-box;margin:0;padding:0}' +
        'html,body{height:100%;font-family:-apple-system,BlinkMacSystemFont,"PingFang SC","Helvetica Neue",sans-serif;background:#f3f5f8;color:#1f2329;overflow:hidden;display:flex;flex-direction:column}' +
        '.wps-fx{height:34px;background:#fff;border-bottom:1px solid #d8dee6;display:flex;align-items:center;padding:0 12px;gap:10px;flex-shrink:0;font-size:12.5px}' +
        '.wps-coord{min-width:58px;height:22px;padding:0 8px;border:1px solid #d0d7de;border-radius:4px;background:#f8fafc;color:#334155;font-family:ui-monospace,Menlo,monospace;font-size:11.5px;display:inline-flex;align-items:center;justify-content:center;font-weight:600}' +
        '.wps-fx-badge{color:#107c41;font-style:italic;font-weight:700;font-family:Georgia,serif;font-size:13px;padding:0 4px}' +
        '.wps-fx-val{flex:1;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;color:#1f2329}' +
        '.wps-grid-wrap{flex:1;overflow:auto;background:#fff}' +
        'table{border-collapse:separate;border-spacing:0;width:max-content;min-width:100%;font-size:13px;font-variant-numeric:tabular-nums}' +
        'th,td{border-right:1px solid #e1e5ec;border-bottom:1px solid #e1e5ec;padding:6px 11px;text-align:left;vertical-align:middle;max-width:380px;white-space:pre-wrap;word-break:break-word}' +
        'thead th{position:sticky;top:0;z-index:4;background:#f4f6f9;color:#475569;font-weight:600;font-size:11.5px;text-align:center;border-bottom:1px solid #cbd5e1;height:28px;user-select:none}' +
        '.rn{position:sticky;left:0;z-index:3;width:46px;min-width:46px;text-align:center;background:#f4f6f9;color:#64748b;font-family:ui-monospace,Menlo,monospace;font-size:11.5px;border-right:1px solid #cbd5e1;user-select:none}' +
        'thead th.rn{z-index:6;background:#edf0f5}' +
        'tbody tr:first-child td:not(.rn){background:#f8fafc;font-weight:600;color:#0f172a}' +
        'tbody tr:hover td:not(.rn){background:#f5f9ff}' +
        'td.sel{outline:2px solid #107c41;outline-offset:-2px;background:#edf9f2 !important}' +
        '.wps-bar{height:34px;background:#eef1f5;border-top:1px solid #d5dbe3;display:flex;align-items:center;justify-content:space-between;padding:0 12px;gap:12px;flex-shrink:0}' +
        '.wps-tabs{display:flex;align-items:center;gap:4px;overflow-x:auto;height:100%}' +
        '.wps-tab{border:none;background:transparent;color:#475569;font-size:12px;padding:0 14px;height:27px;margin-top:4px;border-radius:6px 6px 0 0;cursor:pointer;font-weight:500}' +
        '.wps-tab.active{background:#fff;color:#107c41;font-weight:600;border:1px solid #d5dbe3;border-bottom:2px solid #107c41}' +
        '.wps-stat{font-size:11.5px;color:#64748b;font-family:ui-monospace,Menlo,monospace;white-space:nowrap}' +
      '</style></head><body>' +
      '<div class="wps-fx"><span id="coord" class="wps-coord">A1</span><span class="wps-fx-badge">fx</span><span id="fxval" class="wps-fx-val"></span></div>' +
      '<div class="wps-grid-wrap" id="wrap"></div>' +
      '<div class="wps-bar"><div class="wps-tabs" id="tabs"></div><div class="wps-stat" id="stat"></div></div>' +
      '<script>' +
        'var SHEETS=' + sheetsJson + ';var active=0;' +
        'function colName(i){var n=i+1,s="";while(n>0){var r=(n-1)%26;s=String.fromCharCode(65+r)+s;n=Math.floor((n-1)/26);}return s;}' +
        'function esc(s){return String(s==null?"":s).replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;");}' +
        'function render(){var sh=SHEETS[active]||SHEETS[0],rows=sh.rows||[],cols=sh.colCount||(rows[0]?rows[0].length:1);' +
        'document.getElementById("tabs").innerHTML=SHEETS.map(function(s,i){return "<button class=\\"wps-tab"+(i===active?" active":"")+"\\" data-i=\\""+i+"\\">"+esc(s.name)+"</button>";}).join("");' +
        'var h="<table><thead><tr><th class=\\"rn\\"></th>";for(var c=0;c<cols;c++)h+="<th>"+colName(c)+"</th>";h+="</tr></thead><tbody>";' +
        'for(var r=0;r<rows.length;r++){h+="<tr><td class=\\"rn\\">"+(r+1)+"</td>";for(var c2=0;c2<cols;c2++){var v=rows[r][c2]==null?"":rows[r][c2];h+="<td data-r=\\""+(r+1)+"\\" data-c=\\""+colName(c2)+"\\">"+esc(v)+"</td>";}h+="</tr>";}' +
        'h+="</tbody></table>";document.getElementById("wrap").innerHTML=h;document.getElementById("stat").textContent="共 "+rows.length+" 行 × "+cols+" 列";' +
        'var first=document.querySelector("tbody td:not(.rn)");if(first){first.classList.add("sel");document.getElementById("coord").textContent="A1";document.getElementById("fxval").textContent=first.textContent;}}' +
        'document.getElementById("tabs").addEventListener("click",function(e){var b=e.target.closest(".wps-tab");if(!b)return;active=Number(b.getAttribute("data-i"))||0;render();});' +
        'document.getElementById("wrap").addEventListener("click",function(e){var td=e.target.closest("td:not(.rn)");if(!td)return;document.querySelectorAll("td.sel").forEach(function(x){x.classList.remove("sel");});td.classList.add("sel");document.getElementById("coord").textContent=td.getAttribute("data-c")+td.getAttribute("data-r");document.getElementById("fxval").textContent=td.textContent;});' +
        'render();' +
      '<\/script></body></html>'
    );
  }

  function renderNativeOfficeViewer(item, contentUrl) {
    var ext = (item.ext || '').toLowerCase();
    var qlUrl = '/api/ql-preview/' + encodeURIComponent(item.id) + '/Preview.html?t=' + (item.updatedAt || 0);
    var canDataMode = !!(ext === 'xlsx' || ext === 'xlsm' || ext === 'csv' || ext === 'tsv' || ext === 'docx' || ext === 'doc' || ext === 'rtf' || ext === 'odt' || ext === 'pptx');

    els.previewBody.innerHTML =
      '<div class="html-viewer">' +
        '<div class="html-toolbar">' +
          '<div class="html-toolbar-left">' +
            '<div class="view-mode-switch">' +
              '<button id="office-mode-native" class="mode-btn active" type="button">原文件样式</button>' +
              (canDataMode ? '<button id="office-mode-data" class="mode-btn" type="button">暗黑数据筛选</button>' : '') +
            '</div>' +
            '<span class="sheet-stats">' + escapeHtml(item.ext.toUpperCase()) + ' · ' + formatSize(item.size) + '</span>' +
          '</div>' +
          '<div class="html-toolbar-right">' +
            '<button id="office-open-newtab" class="btn btn-ghost" type="button">新标签页全屏 ↗</button>' +
          '</div>' +
        '</div>' +
        '<div id="office-stage" class="html-stage" style="background:#141416"></div>' +
      '</div>';

    var btnNative = document.getElementById('office-mode-native');
    var btnData = document.getElementById('office-mode-data');
    var btnNewTab = document.getElementById('office-open-newtab');
    var stage = document.getElementById('office-stage');
    var curMode = 'native';
    var readyNativeUrl = null;
    var readyBlobHtml = null;

    function fetchSheetsPromise() {
      if (CSV_EXTS[ext]) {
        return fetch(contentUrl).then(function (r) {
          if (!r.ok) throw new Error('读取失败');
          return r.text();
        }).then(function (text) {
          return { kind: 'xlsx', sheets: parseDelimitedText(text, ext === 'tsv' ? '\t' : ',') };
        });
      }
      return apiJson('/api/office-preview?id=' + encodeURIComponent(item.id) + '&t=' + (item.updatedAt || 0));
    }

    function loadDataView() {
      curMode = 'data';
      btnNative.classList.remove('active');
      if (btnData) btnData.classList.add('active');
      stage.style.background = '#111113';
      stage.style.padding = '12px';
      stage.innerHTML = '<div class="loading-state-inline"><span class="spinner-sm"></span><span>正在解析数据视图…</span></div>';

      fetchSheetsPromise().then(function (data) {
        if (state.previewId !== item.id || curMode !== 'data') return;
        var prevBody = els.previewBody;
        els.previewBody = stage;
        if (data.kind === 'xlsx') renderSpreadsheetViewer(data.sheets);
        else if (data.kind === 'docx') renderDocxViewer(data.blocks);
        else if (data.kind === 'pptx') renderPptxViewer(data.slides);
        else renderFallbackCard(item);
        els.previewBody = prevBody;
      }).catch(function (err) {
        if (state.previewId !== item.id || curMode !== 'data') return;
        stage.innerHTML = '<div class="confirm-message" style="margin:auto">解析失败：' + escapeHtml(err.message) + '</div>';
      });
    }

    function renderClientWpsFallback() {
      return fetchSheetsPromise().then(function (data) {
        if (state.previewId !== item.id || curMode !== 'native') return;
        if (data.kind === 'xlsx' && data.sheets) {
          readyBlobHtml = buildClientWpsSpreadsheetHtml(item.name, data.sheets);
          stage.style.background = '#ffffff';
          stage.style.padding = '0';
          var iframe = document.createElement('iframe');
          iframe.className = 'html-iframe';
          iframe.title = item.name;
          iframe.srcdoc = readyBlobHtml;
          stage.innerHTML = '';
          stage.appendChild(iframe);
        } else {
          loadDataView();
        }
      }).catch(function () {
        if (state.previewId !== item.id || curMode !== 'native') return;
        if (canDataMode) loadDataView();
        else renderFallbackCard(item);
      });
    }

    function loadNativeView() {
      curMode = 'native';
      btnNative.classList.add('active');
      if (btnData) btnData.classList.remove('active');
      stage.style.padding = '0';
      stage.style.background = '#141416';
      stage.innerHTML = '<div class="loading-state-inline"><span class="spinner-sm"></span><span>正在加载 WPS / 原文件样式…</span></div>';

      fetch(qlUrl).then(function (res) {
        if (!res.ok) throw new Error('QL unavailable');
        if (state.previewId !== item.id || curMode !== 'native') return;
        readyNativeUrl = qlUrl;
        stage.style.background = '#ffffff';
        stage.innerHTML = '<iframe class="html-iframe" src="' + qlUrl + '" title="' + escapeHtml(item.name) + '"></iframe>';
      }).catch(function () {
        if (state.previewId !== item.id || curMode !== 'native') return;
        // 即使后端未重启或 QuickLook 不支持，直接在原样式模式下渲染 WPS 纯白表格（绝不跳回暗黑模式！）
        renderClientWpsFallback();
      });
    }

    btnNewTab.addEventListener('click', function () {
      if (readyNativeUrl) {
        window.open(readyNativeUrl, '_blank', 'noopener,noreferrer');
        return;
      }
      if (readyBlobHtml) {
        var url = URL.createObjectURL(new Blob([readyBlobHtml], { type: 'text/html;charset=utf-8' }));
        window.open(url, '_blank', 'noopener,noreferrer');
        return;
      }
      // 尚未加载完原样式时动态生成 WPS 全屏页打开
      fetchSheetsPromise().then(function (data) {
        if (data.kind === 'xlsx' && data.sheets) {
          readyBlobHtml = buildClientWpsSpreadsheetHtml(item.name, data.sheets);
          var url2 = URL.createObjectURL(new Blob([readyBlobHtml], { type: 'text/html;charset=utf-8' }));
          window.open(url2, '_blank', 'noopener,noreferrer');
        } else {
          window.open(contentUrl, '_blank', 'noopener,noreferrer');
        }
      }).catch(function () {
        window.open(contentUrl, '_blank', 'noopener,noreferrer');
      });
    });

    btnNative.addEventListener('click', loadNativeView);
    if (btnData) btnData.addEventListener('click', loadDataView);
    loadNativeView();
  }

  function renderHtmlViewer(item, contentUrl) {
    var mode = 'page';
    els.previewBody.innerHTML =
      '<div class="html-viewer">' +
        '<div class="html-toolbar">' +
          '<div class="html-toolbar-left">' +
            '<div class="view-mode-switch">' +
              '<button id="html-mode-page" class="mode-btn active" type="button">页面预览</button>' +
              '<button id="html-mode-source" class="mode-btn" type="button">查看源码</button>' +
            '</div>' +
            '<span class="sheet-stats">' + formatSize(item.size) + '</span>' +
          '</div>' +
          '<div class="html-toolbar-right">' +
            '<a class="btn btn-ghost" href="' + contentUrl + '" target="_blank" rel="noopener noreferrer" style="text-decoration:none">新标签页打开 ↗</a>' +
          '</div>' +
        '</div>' +
        '<div id="html-stage" class="html-stage"></div>' +
      '</div>';

    var btnPage = document.getElementById('html-mode-page');
    var btnSource = document.getElementById('html-mode-source');
    var stage = document.getElementById('html-stage');

    function showPage() {
      mode = 'page';
      btnPage.classList.add('active');
      btnSource.classList.remove('active');
      stage.classList.remove('source-mode');
      stage.innerHTML =
        '<iframe class="html-iframe" src="' + contentUrl + '" title="' + escapeHtml(item.name) +
        '" sandbox="allow-scripts allow-same-origin allow-forms allow-popups"></iframe>';
    }

    function showSource() {
      mode = 'source';
      btnPage.classList.remove('active');
      btnSource.classList.add('active');
      stage.classList.add('source-mode');
      if (item.size > MAX_EDIT_BYTES) {
        stage.innerHTML = '<div class="confirm-message" style="margin:auto">该 HTML 文件超过 4MB（' + formatSize(item.size) + '），请直接查看「页面预览」或点击右上角「系统打开」查看源码。</div>';
        return;
      }
      stage.innerHTML = '<div class="loading-state-inline"><span class="spinner-sm"></span><span>正在加载源码…</span></div>';
      fetch(contentUrl).then(function (r) {
        if (!r.ok) throw new Error('读取失败 (' + r.status + ')');
        return r.text();
      }).then(function (text) {
        if (state.previewId !== item.id || mode !== 'source') return;
        stage.innerHTML = '<pre class="preview-code"><code>' + escapeHtml(text) + '</code></pre>';
      }).catch(function (err) {
        stage.innerHTML = '<div class="confirm-message" style="margin:auto">加载源码失败：' + escapeHtml(err.message) + '</div>';
      });
    }

    btnPage.addEventListener('click', showPage);
    btnSource.addEventListener('click', showSource);
    showPage();
  }

  function renderTextOrMarkdown(item, text) {
    var ext = (item.ext || '').toLowerCase();
    if (MD_EXTS[ext]) {
      els.previewBody.innerHTML = '<article class="preview-markdown">' + renderMarkdown(text) + '</article>';
    } else if (CSV_EXTS[ext]) {
      var delim = ext === 'tsv' ? '\t' : ',';
      renderSpreadsheetViewer(parseDelimitedText(text, delim));
    } else {
      els.previewBody.innerHTML = '<pre class="preview-code"><code>' + escapeHtml(text) + '</code></pre>';
    }
  }

  function updateXlsxEditStatus() {
    var editCount = Object.keys(state.xlsxEditsMap).length;
    state.editorDirty = editCount > 0;
    els.editorDirtyBadge.classList.toggle('hidden', !state.editorDirty);
    els.btnPreviewSave.disabled = state.saving;
    var counter = document.getElementById('xlsx-edit-counter');
    if (counter) {
      counter.textContent = editCount > 0 ? ('已修改 ' + editCount + ' 个单元格（⌘S 保存并同步电脑）') : '单击任意单元格即可直接修改 · Tab / Enter 切换';
      counter.classList.toggle('is-dirty', editCount > 0);
    }
  }

  function renderXlsxEditor(item, sheets) {
    state.xlsxSheets = (sheets || []).map(function (sh) {
      var rows = (sh.rows || []).map(function (r) { return r.slice(); });
      var rowNums = Array.isArray(sh.rowNums) && sh.rowNums.length === rows.length
        ? sh.rowNums.slice()
        : rows.map(function (_, i) { return i + 1; });
      return {
        name: sh.name || 'Sheet1',
        target: sh.target || '',
        rows: rows,
        rowNums: rowNums,
        colCount: Math.max(1, sh.colCount || 1),
        totalRows: sh.totalRows || rows.length,
        truncated: !!sh.truncated
      };
    });

    if (state.xlsxSheets.length === 0) {
      state.xlsxSheets = [{ name: 'Sheet1', target: '', rows: [['']], rowNums: [1], colCount: 1, totalRows: 1, truncated: false }];
    }

    var activeIdx = 0;
    var filterKw = '';

    els.previewBody.innerHTML =
      '<div class="sheet-viewer xlsx-editor-viewer">' +
        '<div class="sheet-toolbar xlsx-editor-toolbar">' +
          '<div class="sheet-tabs" id="sheet-tabs"></div>' +
          '<div class="sheet-tools-right">' +
            '<button id="btn-xlsx-add-row" class="btn btn-secondary btn-xs" type="button">+ 新增一行</button>' +
            '<input id="sheet-filter-input" class="sheet-filter-input" type="text" placeholder="筛选行内容…" />' +
            '<span id="xlsx-edit-counter" class="xlsx-edit-counter">单击任意单元格即可直接修改 · Tab / Enter 切换</span>' +
          '</div>' +
        '</div>' +
        '<div class="sheet-grid-wrap" id="sheet-grid-wrap"></div>' +
      '</div>';

    var tabsEl = document.getElementById('sheet-tabs');
    var filterEl = document.getElementById('sheet-filter-input');
    var gridEl = document.getElementById('sheet-grid-wrap');
    var btnAddRow = document.getElementById('btn-xlsx-add-row');

    function sheetHasEdits(sIdx) {
      var prefix = sIdx + ':';
      return Object.keys(state.xlsxEditsMap).some(function (k) { return k.indexOf(prefix) === 0; });
    }

    function drawTabs() {
      tabsEl.innerHTML = state.xlsxSheets.map(function (sh, idx) {
        var dot = sheetHasEdits(idx) ? '<span class="xlsx-tab-dot"></span>' : '';
        return '<button class="sheet-tab' + (idx === activeIdx ? ' active' : '') + '" data-sheet-idx="' + idx + '" type="button">' +
          escapeHtml(sh.name) + dot + '</button>';
      }).join('');
    }

    function drawGrid() {
      var sh = state.xlsxSheets[activeIdx];
      var rows = sh.rows || [];
      var rowNums = sh.rowNums || [];
      var colCount = sh.colCount || 1;
      var kw = filterKw.trim().toLowerCase();

      var matched = [];
      for (var r = 0; r < rows.length; r++) {
        var excelRow = rowNums[r] || (r + 1);
        if (!kw || r === 0) {
          matched.push({ rIdx: r, excelRow: excelRow, cells: rows[r] });
        } else {
          var hit = rows[r].some(function (cell) {
            return String(cell || '').toLowerCase().indexOf(kw) !== -1;
          });
          if (hit) matched.push({ rIdx: r, excelRow: excelRow, cells: rows[r] });
        }
      }

      var thead = '<thead><tr><th class="row-num-col">#</th>';
      for (var c = 0; c < colCount; c++) thead += '<th>' + indexToExcelCol(c) + '</th>';
      thead += '</tr></thead>';

      var tbody = '<tbody>';
      matched.forEach(function (entry) {
        tbody += '<tr><td class="row-num-col">' + entry.excelRow + '</td>';
        for (var c = 0; c < colCount; c++) {
          var key = activeIdx + ':' + entry.excelRow + ':' + c;
          var edited = state.xlsxEditsMap[key];
          var val = edited ? edited.value : (entry.cells[c] == null ? '' : String(entry.cells[c]));
          var dirtyCls = edited ? ' cell-dirty' : '';
          tbody +=
            '<td class="xlsx-edit-cell' + dirtyCls + '" contenteditable="true" spellcheck="false"' +
              ' data-ridx="' + entry.rIdx + '"' +
              ' data-erow="' + entry.excelRow + '"' +
              ' data-col="' + c + '">' +
              escapeHtml(val) +
            '</td>';
        }
        tbody += '</tr>';
      });
      tbody += '</tbody>';

      gridEl.innerHTML = '<table class="sheet-table sheet-table-editable">' + thead + tbody + '</table>';
      updateXlsxEditStatus();
    }

    gridEl.addEventListener('input', function (e) {
      var td = e.target.closest('.xlsx-edit-cell');
      if (!td) return;
      var rIdx = Number(td.getAttribute('data-ridx'));
      var excelRow = Number(td.getAttribute('data-erow'));
      var colIdx = Number(td.getAttribute('data-col'));
      var sh = state.xlsxSheets[activeIdx];
      var origVal = (sh.rows[rIdx] && sh.rows[rIdx][colIdx] != null) ? String(sh.rows[rIdx][colIdx]) : '';
      var newVal = td.textContent;
      var key = activeIdx + ':' + excelRow + ':' + colIdx;

      if (newVal === origVal) {
        delete state.xlsxEditsMap[key];
        td.classList.remove('cell-dirty');
      } else {
        state.xlsxEditsMap[key] = {
          sheetIndex: activeIdx,
          rowNum: excelRow,
          colIdx: colIdx,
          value: newVal
        };
        td.classList.add('cell-dirty');
      }
      drawTabs();
      updateXlsxEditStatus();
    });

    gridEl.addEventListener('keydown', function (e) {
      var td = e.target.closest('.xlsx-edit-cell');
      if (!td) return;
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 's') {
        e.preventDefault();
        saveCurrentEdit();
        return;
      }
      if (e.key === 'Enter' && !e.shiftKey) {
        e.preventDefault();
        var col = td.getAttribute('data-col');
        var nextTr = td.parentElement && td.parentElement.nextElementSibling;
        if (nextTr) {
          var below = nextTr.querySelector('.xlsx-edit-cell[data-col="' + col + '"]');
          if (below) below.focus();
        }
      }
    });

    btnAddRow.addEventListener('click', function () {
      var sh = state.xlsxSheets[activeIdx];
      var lastNum = sh.rowNums.length ? sh.rowNums[sh.rowNums.length - 1] : 0;
      var nextRowNum = lastNum + 1;
      var blankRow = new Array(sh.colCount);
      for (var c = 0; c < sh.colCount; c++) blankRow[c] = '';
      sh.rows.push(blankRow);
      sh.rowNums.push(nextRowNum);
      sh.totalRows = (sh.totalRows || 0) + 1;
      filterKw = '';
      filterEl.value = '';
      drawGrid();
      var lastCell = gridEl.querySelector('tbody tr:last-child .xlsx-edit-cell[data-col="0"]');
      if (lastCell) {
        lastCell.scrollIntoView({ behavior: 'smooth', block: 'center' });
        lastCell.focus();
      }
    });

    tabsEl.addEventListener('click', function (e) {
      var btn = e.target.closest('[data-sheet-idx]');
      if (!btn) return;
      activeIdx = Number(btn.getAttribute('data-sheet-idx'));
      drawTabs();
      drawGrid();
    });

    filterEl.addEventListener('input', function () {
      filterKw = filterEl.value;
      drawGrid();
    });

    drawTabs();
    drawGrid();
  }

  function enterEditMode() {
    var item = findItemById(state.previewId);
    if (!item || (!item.editable && !item.xlsxEditable)) return;

    if (item.xlsxEditable) {
      if (item.size > 20 * 1024 * 1024) {
        toast('表格超过 20MB 在线编辑上限，请用系统应用打开编辑', 'error');
        return;
      }
      state.viewingVersion = null;
      els.versionBanner.classList.add('hidden');
      els.btnPreviewEdit.disabled = true;
      els.previewBody.innerHTML = '<div class="loading-state-inline"><span class="spinner-sm"></span><span>正在进入表格在线编辑模式…</span></div>';

      apiJson('/api/office-preview?id=' + encodeURIComponent(item.id) + '&t=' + Date.now()).then(function (data) {
        if (state.previewId !== item.id) return;
        state.editMode = true;
        state.xlsxEditMode = true;
        state.xlsxEditsMap = {};
        state.editorDirty = false;
        els.editorContainer.classList.add('hidden');
        els.previewBody.classList.remove('hidden');
        updatePreviewHeaderUI(item);
        renderXlsxEditor(item, data.sheets || []);
      }).catch(function (err) {
        toast('进入表格编辑失败：' + err.message, 'error');
        renderPreviewContent(item);
      }).finally(function () {
        els.btnPreviewEdit.disabled = false;
      });
      return;
    }

    if (item.size > MAX_EDIT_BYTES) {
      toast('单文件编辑上限为 4MB，请改用本地编辑器打开', 'error');
      return;
    }

    state.viewingVersion = null;
    els.versionBanner.classList.add('hidden');
    els.btnPreviewEdit.disabled = true;

    var contentUrl = '/api/content?id=' + encodeURIComponent(item.id) + '&t=' + Date.now();
    fetch(contentUrl).then(function (r) {
      if (!r.ok) throw new Error('读取文本失败 (' + r.status + ')');
      return r.text();
    }).then(function (text) {
      if (state.previewId !== item.id) return;
      state.editMode = true;
      state.xlsxEditMode = false;
      state.editorOriginal = text;
      state.editorDirty = false;
      els.editorTextarea.value = text;
      els.previewBody.classList.add('hidden');
      els.editorContainer.classList.remove('hidden');
      updatePreviewHeaderUI(item);
      updateEditorStats();
      els.editorTextarea.focus();
    }).catch(function (err) {
      toast('进入编辑失败：' + err.message, 'error');
    }).finally(function () {
      els.btnPreviewEdit.disabled = false;
    });
  }

  function exitEditMode() {
    guardUnsaved(function () {
      var item = findItemById(state.previewId);
      state.editMode = false;
      state.xlsxEditMode = false;
      state.xlsxEditsMap = {};
      state.editorDirty = false;
      els.editorContainer.classList.add('hidden');
      els.previewBody.classList.remove('hidden');
      if (item) {
        updatePreviewHeaderUI(item);
        renderPreviewContent(item);
      }
    });
  }

  function saveCurrentEdit() {
    if (!state.editMode || !state.previewId || state.saving) return;

    if (state.xlsxEditMode) {
      var edits = Object.keys(state.xlsxEditsMap).map(function (k) { return state.xlsxEditsMap[k]; });
      if (edits.length === 0) {
        toast('表格内容未发生变化，未生成新版本', 'info');
        return;
      }
      state.saving = true;
      els.btnPreviewSave.disabled = true;
      els.btnPreviewSave.textContent = '保存中…';

      apiJson('/api/save-xlsx?id=' + encodeURIComponent(state.previewId), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ edits: edits })
      }).then(function (data) {
        state.xlsxEditsMap = {};
        state.editorDirty = false;
        if (data.item) replaceItemInState(data.item);

        if (data.unchanged) {
          toast('表格内容未发生变化，未生成新版本', 'info');
        } else if (data.syncedDesktop) {
          toast('表格已保存为 v' + data.version + ' · 电脑端文件已同步' + (data.syncedPath ? ('（' + data.syncedPath + '）') : ''), 'success');
        } else {
          toast('表格已保存，生成 v' + data.version + '（未匹配到电脑原文件）', 'success');
        }

        var cur = findItemById(state.previewId);
        if (cur) {
          updatePreviewHeaderUI(cur);
          if (Array.isArray(data.sheets)) renderXlsxEditor(cur, data.sheets);
        }
        renderAll();
        if (state.versionsOpen) loadVersions(state.previewId);
      }).catch(function (err) {
        toast('保存表格失败：' + err.message, 'error');
      }).finally(function () {
        state.saving = false;
        els.btnPreviewSave.textContent = '保存 ⌘S';
        updateXlsxEditStatus();
      });
      return;
    }

    var content = els.editorTextarea.value;
    if (utf8ByteLength(content) > MAX_EDIT_BYTES) {
      toast('单文件上限 4MB，请删减内容或改用本地编辑器', 'error');
      return;
    }

    state.saving = true;
    els.btnPreviewSave.disabled = true;
    els.btnPreviewSave.textContent = '保存中…';

    apiJson('/api/save?id=' + encodeURIComponent(state.previewId), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ content: content })
    }).then(function (data) {
      state.editorOriginal = content;
      state.editorDirty = false;
      if (data.item) replaceItemInState(data.item);

      if (data.unchanged) {
        toast('内容未发生变化，未生成新版本', 'info');
      } else if (data.syncedDesktop) {
        toast('已保存为 v' + data.version + ' · 电脑端文件已同步' + (data.syncedPath ? ('（' + data.syncedPath + '）') : ''), 'success');
      } else {
        toast('已保存，生成 v' + data.version + '（未匹配到电脑原文件）', 'success');
      }

      var cur = findItemById(state.previewId);
      if (cur) updatePreviewHeaderUI(cur);
      updateEditorStats();
      renderAll();
      if (state.versionsOpen) loadVersions(state.previewId);
    }).catch(function (err) {
      toast('保存失败：' + err.message, 'error');
    }).finally(function () {
      state.saving = false;
      els.btnPreviewSave.textContent = '保存 ⌘S';
      updateEditorStats();
    });
  }

  // ==================== 版本历史抽屉 ====================
  function toggleVersionsPanel() {
    var item = findItemById(state.previewId);
    if (!item || (!item.editable && !item.xlsxEditable)) return;
    state.versionsOpen = !state.versionsOpen;
    els.versionsPanel.classList.toggle('hidden', !state.versionsOpen);
    els.btnPreviewVersions.classList.toggle('active-toggle', state.versionsOpen);
    if (state.versionsOpen) {
      loadVersions(item.id);
    }
  }

  function loadVersions(id) {
    els.versionsList.innerHTML = '<div class="loading-state-inline"><span class="spinner-sm"></span><span>加载版本历史…</span></div>';
    apiJson('/api/versions?id=' + encodeURIComponent(id)).then(function (data) {
      if (state.previewId !== id) return;
      state.versionsList = data.versions || [];
      renderVersionsList();
    }).catch(function (err) {
      els.versionsList.innerHTML = '<div class="confirm-message">加载失败：' + escapeHtml(err.message) + '</div>';
    });
  }

  function renderVersionsList() {
    if (state.versionsList.length === 0) {
      els.versionsList.innerHTML = '<div class="confirm-message">暂无版本记录</div>';
      return;
    }

    var curItem = findItemById(state.previewId);
    var isXlsxItem = !!(curItem && curItem.xlsxEditable);
    els.versionsList.innerHTML = state.versionsList.map(function (v) {
      var isViewing = state.viewingVersion === v.v || (state.viewingVersion === null && v.isCurrent);
      var pills = '';
      if (v.isCurrent) pills += '<span class="version-current-pill">当前</span>';
      if (v.revertedFrom) pills += '<span class="version-reverted-pill">还原自 v' + v.revertedFrom + '</span>';

      return (
        '<div class="version-card' + (isViewing ? ' viewing' : '') + '">' +
          '<div class="version-card-top">' +
            '<span class="version-num">v' + v.v + '</span>' +
            '<div style="display:flex;gap:4px">' + pills + '</div>' +
          '</div>' +
          '<div class="version-card-meta">' + formatTime(v.at) + ' · ' + formatSize(v.size) + '</div>' +
          '<div class="version-card-actions">' +
            (!isXlsxItem ? '<button class="btn btn-ghost" data-view-v="' + v.v + '" type="button">' + (v.isCurrent ? '查看当前' : '查看内容') + '</button>' : '') +
            (!v.isCurrent ? '<button class="btn btn-primary btn-sm" data-revert-v="' + v.v + '" type="button">还原</button>' : '') +
          '</div>' +
        '</div>'
      );
    }).join('');
  }

  function viewHistoricalVersion(vNum) {
    guardUnsaved(function () {
      var item = findItemById(state.previewId);
      if (!item) return;

      if (vNum === item.versions) {
        backToLatestVersion();
        return;
      }

      state.editMode = false;
      state.editorDirty = false;
      state.viewingVersion = vNum;
      els.editorContainer.classList.add('hidden');
      els.previewBody.classList.remove('hidden');
      els.versionBanner.classList.remove('hidden');
      els.versionBannerText.textContent = '正在查看历史版本 v' + vNum + '（只读）';
      updatePreviewHeaderUI(item);
      renderVersionsList();

      els.previewBody.innerHTML = '<div class="loading-state-inline"><span class="spinner-sm"></span><span>正在读取 v' + vNum + ' 内容…</span></div>';
      apiJson('/api/version-content?id=' + encodeURIComponent(item.id) + '&v=' + vNum).then(function (data) {
        if (state.previewId !== item.id || state.viewingVersion !== vNum) return;
        renderTextOrMarkdown(item, data.content);
      }).catch(function (err) {
        els.previewBody.innerHTML = '<div class="confirm-message">读取历史版本失败：' + escapeHtml(err.message) + '</div>';
      });
    });
  }

  function backToLatestVersion() {
    var item = findItemById(state.previewId);
    if (!item) return;
    state.viewingVersion = null;
    els.versionBanner.classList.add('hidden');
    updatePreviewHeaderUI(item);
    renderVersionsList();
    renderPreviewContent(item);
  }

  function revertToVersion(vNum) {
    guardUnsaved(function () {
      var item = findItemById(state.previewId);
      if (!item) return;

      openConfirm(
        '确认还原到 v' + vNum + '？',
        '还原将先把当前内容保留在历史版本中，再把 v' + vNum + ' 的内容写入并生成新版本 v' + ((item.versions || 1) + 1) + '，任何历史版本都不会丢失。',
        '确认还原',
        function () {
          closeConfirm();
          apiJson('/api/revert?id=' + encodeURIComponent(item.id), {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ v: vNum })
          }).then(function (data) {
            if (data.item) replaceItemInState(data.item);
            state.viewingVersion = null;
            state.editMode = false;
            state.editorDirty = false;
            els.versionBanner.classList.add('hidden');
            els.editorContainer.classList.add('hidden');
            els.previewBody.classList.remove('hidden');

            toast(
              '已还原至 v' + vNum + '（新版本 v' + data.version + '）' + (data.syncedDesktop ? ' · 电脑端文件已同步' : ''),
              'success'
            );
            var cur = findItemById(item.id);
            if (cur) {
              state.xlsxEditMode = false;
              state.xlsxEditsMap = {};
              updatePreviewHeaderUI(cur);
              if (data.isSpreadsheet) {
                renderPreviewContent(cur);
              } else {
                renderTextOrMarkdown(cur, data.content);
              }
            }
            renderAll();
            loadVersions(item.id);
          }).catch(function (err) {
            toast('还原失败：' + err.message, 'error');
          });
        }
      );
    });
  }

  function releasePreviewMediaMemory() {
    if (!els.previewBody) return;
    els.previewBody.querySelectorAll('video, audio').forEach(function (media) {
      try {
        media.pause();
        media.removeAttribute('src');
        media.load();
      } catch (_) {}
    });
    els.previewBody.querySelectorAll('iframe').forEach(function (frame) {
      try { frame.src = 'about:blank'; } catch (_) {}
    });
    els.previewBody.querySelectorAll('img').forEach(function (img) {
      try { img.removeAttribute('src'); } catch (_) {}
    });
  }

  function closePreview() {
    guardUnsaved(function () {
      state.previewId = null;
      state.editMode = false;
      state.editorDirty = false;
      state.viewingVersion = null;
      state.versionsOpen = false;
      releasePreviewMediaMemory();
      els.previewBody.innerHTML = '';
      els.editorContainer.classList.add('hidden');
      els.versionsPanel.classList.add('hidden');
      els.versionBanner.classList.add('hidden');
      els.metaEditorPanel.classList.add('hidden');
      els.previewModal.classList.add('hidden');
      syncModalBodyState();
      if (standalonePreviewId) {
        var wh = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.vaultWindow;
        if (wh) {
          try { wh.postMessage('close-standalone'); } catch (_) {}
        }
      }
    });
  }

  // ==================== 标签/备注、重命名、同步到桌面 ====================
  function toggleMetaEditor() {
    var item = findItemById(state.previewId);
    if (!item) return;
    var willShow = els.metaEditorPanel.classList.contains('hidden');
    if (willShow) {
      els.metaTagsInput.value = (item.tags || []).join(', ');
      els.metaNoteInput.value = item.note || '';
      els.metaEditorPanel.classList.remove('hidden');
      els.metaTagsInput.focus();
    } else {
      els.metaEditorPanel.classList.add('hidden');
    }
  }

  function saveMetaEditor() {
    var item = findItemById(state.previewId);
    if (!item) return;
    var rawTags = els.metaTagsInput.value.split(/[,，\s]+/).map(function (s) { return s.trim(); }).filter(Boolean);
    var note = els.metaNoteInput.value.trim();

    els.btnSaveMeta.disabled = true;
    apiJson('/api/meta?id=' + encodeURIComponent(item.id), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ tags: rawTags, note: note })
    }).then(function (data) {
      replaceItemInState(data.item);
      els.metaEditorPanel.classList.add('hidden');
      updatePreviewHeaderUI(data.item);
      renderAll();
      toast('已更新标签与备注', 'success');
    }).catch(function (err) {
      toast('保存属性失败：' + err.message, 'error');
    }).finally(function () {
      els.btnSaveMeta.disabled = false;
    });
  }

  function openRenameModal(id) {
    var item = findItemById(id);
    if (!item) return;
    state.renameTargetId = id;
    var ext = item.ext || '';
    var base = ext && item.name.toLowerCase().endsWith('.' + ext.toLowerCase())
      ? item.name.slice(0, -(ext.length + 1))
      : item.name;

    els.renameInput.value = base;
    if (ext) {
      els.renameExtSuffix.textContent = '.' + ext;
      els.renameExtSuffix.classList.remove('hidden');
    } else {
      els.renameExtSuffix.textContent = '';
      els.renameExtSuffix.classList.add('hidden');
    }
    els.renameModal.classList.remove('hidden');
    syncModalBodyState();
    setTimeout(function () {
      els.renameInput.focus();
      els.renameInput.select();
    }, 30);
  }

  function closeRenameModal() {
    state.renameTargetId = null;
    els.renameModal.classList.add('hidden');
    syncModalBodyState();
  }

  function confirmRename() {
    var id = state.renameTargetId;
    var name = els.renameInput.value.trim();
    if (!id || !name) {
      toast('文件名不能为空', 'error');
      return;
    }
    els.btnConfirmRename.disabled = true;
    apiJson('/api/rename?id=' + encodeURIComponent(id), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ name: name })
    }).then(function (data) {
      replaceItemInState(data.item);
      closeRenameModal();
      renderAll();
      if (state.previewId === id) updatePreviewHeaderUI(data.item);
      toast(
        '已重命名为：' + data.item.name + (data.syncedDesktop ? ' · 电脑端文件已同步' : ''),
        'success'
      );
    }).catch(function (err) {
      toast('重命名失败：' + err.message, 'error');
    }).finally(function () {
      els.btnConfirmRename.disabled = false;
    });
  }

  function openSyncModal(ids) {
    if (!ids || ids.length === 0) return;
    state.syncTargetIds = ids.slice();
    els.syncSummary.textContent = '将把 ' + ids.length + ' 个文件的独立副本复制到 ~/Desktop。';
    els.syncDirInput.value = '';
    els.syncModal.classList.remove('hidden');
    syncModalBodyState();
    setTimeout(function () { els.syncDirInput.focus(); }, 30);
  }

  function closeSyncModal() {
    state.syncTargetIds = [];
    els.syncModal.classList.add('hidden');
    syncModalBodyState();
  }

  function confirmSyncToDesktop() {
    var ids = state.syncTargetIds.slice();
    if (ids.length === 0) return;
    var dir = els.syncDirInput.value.trim();
    els.btnConfirmSync.disabled = true;
    els.btnConfirmSync.textContent = '同步中…';

    apiJson('/api/sync-to-desktop', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ids: ids, dir: dir })
    }).then(function (data) {
      var renamedCount = (data.results || []).filter(function (r) { return r.renamed; }).length;
      var msg = '已同步 ' + data.count + ' 个文件到桌面';
      if (dir) msg += '/' + dir;
      if (renamedCount > 0) msg += '（其中 ' + renamedCount + ' 个同名文件已自动加日期后缀）';
      toast(msg, 'success');
      closeSyncModal();
      return loadData().then(function () {
        if (state.previewId) {
          var cur = findItemById(state.previewId);
          if (cur) updatePreviewHeaderUI(cur);
        }
      });
    }).catch(function (err) {
      toast('同步失败：' + err.message, 'error');
    }).finally(function () {
      els.btnConfirmSync.disabled = false;
      els.btnConfirmSync.textContent = '立即同步';
    });
  }

  // ==================== 回收站、批量操作、系统打开 ====================
  function moveToTrash(ids) {
    if (!ids || ids.length === 0) return;
    apiJson('/api/trash', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ids: ids })
    }).then(function (data) {
      toast('已将 ' + data.count + ' 个文件移入回收站', 'info');
      if (state.previewId && ids.indexOf(state.previewId) !== -1) {
        state.editorDirty = false;
        closePreview();
      }
      ids.forEach(function (id) { delete state.selectedIds[id]; });
      return loadData();
    }).catch(function (err) {
      toast('移入回收站失败：' + err.message, 'error');
    });
  }

  function restoreFromTrash(ids) {
    if (!ids || ids.length === 0) return;
    apiJson('/api/restore', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ids: ids })
    }).then(function (data) {
      toast('已恢复 ' + data.count + ' 个文件', 'success');
      if (state.previewId && ids.indexOf(state.previewId) !== -1) {
        closePreview();
      }
      ids.forEach(function (id) { delete state.selectedIds[id]; });
      return loadData();
    }).catch(function (err) {
      toast('恢复失败：' + err.message, 'error');
    });
  }

  function purgeItems(ids) {
    if (!ids || ids.length === 0) return;
    openConfirm(
      '确认彻底删除？',
      '将从应用库（vault-store/）永久删除所选 ' + ids.length + ' 个文件及其全部历史版本，无法恢复。您的桌面原文件不受影响。',
      '彻底删除',
      function () {
        closeConfirm();
        apiJson('/api/purge', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ ids: ids })
        }).then(function (data) {
          toast('已彻底删除 ' + data.count + ' 个文件', 'success');
          if (state.previewId && ids.indexOf(state.previewId) !== -1) {
            state.editorDirty = false;
            closePreview();
          }
          ids.forEach(function (id) { delete state.selectedIds[id]; });
          return loadData();
        }).catch(function (err) {
          toast('彻底删除失败：' + err.message, 'error');
        });
      }
    );
  }

  function batchSetStar(ids, starred) {
    if (!ids || ids.length === 0) return;
    Promise.all(ids.map(function (id) {
      return apiJson('/api/meta?id=' + encodeURIComponent(id), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ starred: starred })
      });
    })).then(function () {
      toast(starred ? ('已收藏 ' + ids.length + ' 个文件') : ('已取消收藏 ' + ids.length + ' 个文件'), 'success');
      return loadData();
    }).catch(function (err) {
      toast('批量更新收藏失败：' + err.message, 'error');
    });
  }

  function openWithSystem(id) {
    var item = findItemById(id);
    var isApp = isAppItem(item);
    apiJson('/api/open', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ id: id })
    }).then(function () {
      toast(isApp ? ('正在启动「' + (item ? item.name : '应用程序') + '」…') : '已调用系统应用打开', 'success');
    }).catch(function (err) {
      toast((isApp ? '启动应用失败：' : '打开失败：') + err.message, 'error');
    });
  }

  function revealInFinder(id) {
    apiJson('/api/reveal', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ id: id })
    }).then(function () {
      toast('已在访达中定位', 'info');
    }).catch(function (err) {
      toast('定位失败：' + err.message, 'error');
    });
  }

  function toggleStar(id, triggerBtn) {
    var item = findItemById(id);
    if (!item) return;
    if (triggerBtn) {
      triggerBtn.classList.remove('pop');
      void triggerBtn.offsetWidth;
      triggerBtn.classList.add('pop');
    }
    var nextStar = !item.starred;
    apiJson('/api/meta?id=' + encodeURIComponent(id), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ starred: nextStar })
    }).then(function (data) {
      replaceItemInState(data.item);
      renderAll();
      if (state.previewId === id) updatePreviewHeaderUI(data.item);
      toast(data.item.starred ? '已加入收藏' : '已取消收藏', 'info');
    }).catch(function (err) {
      toast('更新收藏失败：' + err.message, 'error');
    });
  }

  // ==================== 导出 CSV 清单（UTF-8 BOM） ====================
  function exportCsv() {
    var list = state.files;
    if (list.length === 0) {
      toast('文件库为空，没有可导出的清单', 'info');
      return;
    }
    function csvCell(val) {
      var s = String(val == null ? '' : val);
      if (/[",\r\n]/.test(s)) return '"' + s.replace(/"/g, '""') + '"';
      return s;
    }
    var rows = [['文件名', '扩展名', '分类', '体积(字节)', '来源', '收藏', '版本数', '标签', '备注', '添加时间', '修改时间']];
    list.forEach(function (f) {
      rows.push([
        f.name, f.ext, f.category, f.size,
        f.from === 'desktop' ? '桌面' : '上传',
        f.starred ? '是' : '否',
        f.versions || 1,
        (f.tags || []).join('; '),
        f.note || '',
        formatTime(f.createdAt),
        formatTime(f.updatedAt)
      ]);
    });
    var csvText = '\uFEFF' + rows.map(function (r) { return r.map(csvCell).join(','); }).join('\r\n');
    var blob = new Blob([csvText], { type: 'text/csv;charset=utf-8;' });
    var url = URL.createObjectURL(blob);
    var a = document.createElement('a');
    a.href = url;
    a.download = 'vault-library-' + new Date().toISOString().slice(0, 10) + '.csv';
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
    URL.revokeObjectURL(url);
    toast('已导出 CSV 清单（共 ' + list.length + ' 条）', 'success');
  }

  // ==================== 全屏背景模糊 Spotlight 搜索工作台 ====================
  function openSearchModal(initialText) {
    els.searchModal.classList.remove('hidden');
    syncModalBodyState();
    var q = typeof initialText === 'string' ? initialText : state.search;
    els.spotlightInput.value = q || '';
    els.btnSpotlightClear.classList.toggle('hidden', !els.spotlightInput.value);
    state.spotlightActiveIdx = 0;
    renderSpotlightResults();
    setTimeout(function () {
      els.spotlightInput.focus();
      els.spotlightInput.select();
    }, 20);
  }

  function closeSearchModal() {
    els.searchModal.classList.add('hidden');
    syncModalBodyState();
  }

  function spotlightNavIconSvg(kind) {
    if (kind === 'all') return '<svg width="16" height="16" viewBox="0 0 16 16" fill="none"><path d="M2.5 7.2L8 2.6l5.5 4.6V13a1 1 0 01-1 1h-3v-3.4a1 1 0 00-1-1h-1a1 1 0 00-1 1V14h-3a1 1 0 01-1-1V7.2z" stroke="currentColor" stroke-width="1.35" stroke-linejoin="round"/></svg>';
    if (kind === 'recent') return '<svg width="16" height="16" viewBox="0 0 16 16" fill="none"><circle cx="8" cy="8" r="5.6" stroke="currentColor" stroke-width="1.35"/><path d="M8 4.9V8l2.1 1.5" stroke="currentColor" stroke-width="1.35" stroke-linecap="round"/></svg>';
    if (kind === 'starred') return '<svg width="16" height="16" viewBox="0 0 16 16" fill="none"><path d="M8 2.4l1.7 3.45 3.8.55-2.75 2.68.65 3.8L8 11.1l-3.4 1.78.65-3.8L2.5 6.4l3.8-.55L8 2.4z" stroke="#f5b942" stroke-width="1.3" stroke-linejoin="round"/></svg>';
    if (kind === 'edited') return '<svg width="16" height="16" viewBox="0 0 16 16" fill="none"><path d="M11.3 2.5a1.5 1.5 0 012.12 2.12L6.2 11.84 3 12.6l.76-3.2 7.54-6.9z" stroke="#9dc2ff" stroke-width="1.3" stroke-linejoin="round"/></svg>';
    if (kind === 'trash') return '<svg width="16" height="16" viewBox="0 0 16 16" fill="none"><path d="M3 4.5h10M6 4.5V3.3a.8.8 0 01.8-.8h2.4a.8.8 0 01.8.8v1.2M4.5 4.5l.6 8.3a1 1 0 001 .9h3.8a1 1 0 001-.9l.6-8.3" stroke="currentColor" stroke-width="1.3" stroke-linecap="round"/></svg>';
    if (kind === 'search') return '<svg width="16" height="16" viewBox="0 0 16 16" fill="none"><circle cx="7.2" cy="7.2" r="4.6" stroke="#7eb0ff" stroke-width="1.4"/><path d="M10.8 10.8l2.9 2.9" stroke="#7eb0ff" stroke-width="1.4" stroke-linecap="round"/></svg>';
    if (kind === 'action-import') return '<svg width="16" height="16" viewBox="0 0 16 16" fill="none"><path d="M2.8 10.2v1.6a1.5 1.5 0 001.5 1.5h7.4a1.5 1.5 0 001.5-1.5v-1.6" stroke="#7eb0ff" stroke-width="1.35" stroke-linecap="round"/><path d="M8 9.8V2.8M8 2.8L5.4 5.4M8 2.8l2.6 2.6" stroke="#7eb0ff" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/></svg>';
    if (kind === 'action-desktop') return '<svg width="16" height="16" viewBox="0 0 16 16" fill="none"><rect x="2.2" y="2.8" width="11.6" height="7.8" rx="1.6" stroke="#a5b4fc" stroke-width="1.35"/><path d="M5.6 13.2h4.8M8 10.6v2.6" stroke="#a5b4fc" stroke-width="1.35" stroke-linecap="round"/></svg>';
    if (kind === 'action-grid') return '<svg width="16" height="16" viewBox="0 0 16 16" fill="none"><rect x="2.4" y="2.4" width="4.6" height="4.6" rx="1.2" stroke="#6ee7b7" stroke-width="1.3"/><rect x="9" y="2.4" width="4.6" height="4.6" rx="1.2" stroke="#6ee7b7" stroke-width="1.3"/><rect x="2.4" y="9" width="4.6" height="4.6" rx="1.2" stroke="#6ee7b7" stroke-width="1.3"/><rect x="9" y="9" width="4.6" height="4.6" rx="1.2" stroke="#6ee7b7" stroke-width="1.3"/></svg>';
    if (kind === 'action-list') return '<svg width="16" height="16" viewBox="0 0 16 16" fill="none"><path d="M3 4.2h10M3 8h10M3 11.8h10" stroke="#6ee7b7" stroke-width="1.4" stroke-linecap="round"/></svg>';
    if (kind === 'action-export') return '<svg width="16" height="16" viewBox="0 0 16 16" fill="none"><path d="M9.4 2.6H4.8a1.8 1.8 0 00-1.8 1.8v7.2a1.8 1.8 0 001.8 1.8h6.4a1.8 1.8 0 001.8-1.8V7.2" stroke="#f5b942" stroke-width="1.35" stroke-linecap="round"/><path d="M8.6 7.4L13.2 2.8M13.2 2.8H10M13.2 2.8V6" stroke="#f5b942" stroke-width="1.35" stroke-linecap="round" stroke-linejoin="round"/></svg>';
    if (kind === 'action') return '<svg width="16" height="16" viewBox="0 0 16 16" fill="none"><path d="M8 3v10M3 8h10" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/></svg>';
    if (kind === 'tag') return '<svg width="16" height="16" viewBox="0 0 16 16" fill="none"><path d="M2.5 8.2V3.5a1 1 0 011-1h4.7l5.3 5.3a1 1 0 010 1.4l-4.3 4.3a1 1 0 01-1.4 0L2.5 8.2z" stroke="#a78bfa" stroke-width="1.3"/><circle cx="5.8" cy="5.8" r="1" fill="#a78bfa"/></svg>';
    return miniFolderSvg('#8f84f8', '其他', 17);
  }

  function buildSpotlightGroups(rawQuery) {
    var kw = (rawQuery || '').trim();
    var kwLower = kw.toLowerCase();
    var groups = [];
    var flat = [];

    function pushGroup(label, items) {
      if (!items.length) return;
      var mapped = items.map(function (it) {
        var idx = flat.length;
        flat.push(it);
        return { idx: idx, item: it };
      });
      groups.push({ label: label, entries: mapped });
    }

    var now = Date.now();
    var recentCount = 0;
    var starredCount = 0;
    var editedCount = 0;
    state.files.forEach(function (f) {
      if (now - (f.createdAt || 0) <= RECENT_MS) recentCount++;
      if (f.starred) starredCount++;
      if ((f.versions || 1) > 1) editedCount++;
    });

    if (!kw) {
      // 无关键词：展示快捷页面/视图、测试专题、快捷操作与最近文件（复刻参考图工作台列表）
      pushGroup('视图与页面', [
        { type: 'view', view: 'all', title: '全部文件', sub: '浏览文件库中的全部独立副本', icon: spotlightNavIconSvg('all'), count: state.files.length },
        { type: 'view', view: 'recent', title: '最近添加', sub: '近 7 天内导入的文件', icon: spotlightNavIconSvg('recent'), count: recentCount },
        { type: 'view', view: 'starred', title: '收藏文件', sub: '已星标的重要文档与素材', icon: spotlightNavIconSvg('starred'), count: starredCount },
        { type: 'view', view: 'edited', title: '已编辑文档', sub: '含历史版本快照的文本与代码', icon: spotlightNavIconSvg('edited'), count: editedCount },
        { type: 'view', view: 'trash', title: '回收站', sub: '可恢复或二次确认彻底删除', icon: spotlightNavIconSvg('trash'), count: state.trash.length }
      ]);

      pushGroup('测试专题分类', TEST_CATEGORIES.map(function (tc) {
        var cnt = 0;
        state.files.forEach(function (f) { if (matchesTestCategory(f, tc)) cnt++; });
        return {
          type: 'test-cat',
          testCat: tc.name,
          title: tc.name,
          sub: tc.sub,
          icon: miniFolderSvg(tc.color, tc.name, 18),
          count: cnt
        };
      }));

      pushGroup('快捷操作', [
        { type: 'action', action: 'import', title: '导入本地文件', sub: '打开文件选择器多选导入 (⌘I)', icon: spotlightNavIconSvg('action-import') },
        { type: 'action', action: 'desktop', title: '从桌面导入', sub: '只读浏览 ~/Desktop 并勾选复制副本', icon: spotlightNavIconSvg('action-desktop') },
        { type: 'action', action: 'toggle3d', title: state.displayMode === '3d' ? '切换到列表视图' : '切换到 3D 空间卡片视图', sub: '实时切换文件浏览形态', icon: spotlightNavIconSvg(state.displayMode === '3d' ? 'action-list' : 'action-grid') },
        { type: 'action', action: 'csv', title: '导出 CSV 文件清单', sub: '带 UTF-8 BOM，Excel 打开不乱码', icon: spotlightNavIconSvg('action-export') }
      ]);

      var latestFiles = state.files.slice().sort(function (a, b) {
        return (b.updatedAt || b.createdAt || 0) - (a.updatedAt || a.createdAt || 0);
      }).slice(0, 6);

      pushGroup('最近文件', latestFiles.map(function (f) {
        var hasThumb = supportsRealThumb(f);
        return {
          type: 'file',
          id: f.id,
          title: f.name,
          sub: f.category + ' · ' + formatSize(f.size) + (f.tags && f.tags.length ? ' · ' + f.tags.slice(0, 3).join(' / ') : ''),
          icon: hasThumb ? '<img src="/api/thumb?id=' + encodeURIComponent(f.id) + '&r=9&v=' + (f.updatedAt || 0) + '" alt="" />' : fileTypeIconSvg(f.category, 17),
          fallbackIcon: fileTypeIconSvg(f.category, 17)
        };
      }));
    } else {
      // 有关键词：实时匹配文件、分类、测试专题与标签
      var matchedFiles = state.files.filter(function (f) {
        var hay = [f.name || '', f.ext || '', f.category || '', (f.tags || []).join(' '), f.note || ''].join(' ').toLowerCase();
        return hay.indexOf(kwLower) !== -1;
      }).sort(function (a, b) {
        var aNameHit = (a.name || '').toLowerCase().indexOf(kwLower) !== -1 ? 1 : 0;
        var bNameHit = (b.name || '').toLowerCase().indexOf(kwLower) !== -1 ? 1 : 0;
        if (aNameHit !== bNameHit) return bNameHit - aNameHit;
        return (b.updatedAt || b.createdAt || 0) - (a.updatedAt || a.createdAt || 0);
      });

      var fileEntries = [];
      if (matchedFiles.length > 0) {
        fileEntries.push({
          type: 'apply-filter',
          query: kw,
          title: '在主列表中筛选 "' + kw + '"',
          sub: '保留高亮并查看全部 ' + matchedFiles.length + ' 条命中结果',
          icon: spotlightNavIconSvg('search'),
          count: matchedFiles.length
        });
      }

      matchedFiles.slice(0, 30).forEach(function (f) {
        var hasThumb = supportsRealThumb(f);
        fileEntries.push({
          type: 'file',
          id: f.id,
          title: f.name,
          titleHtml: highlightText(f.name, kw),
          sub: f.category + ' · ' + formatSize(f.size) + (f.tags && f.tags.length ? ' · ' + f.tags.slice(0, 4).join('、') : '') + (f.note ? ' · ' + f.note : ''),
          subHtml: highlightText(f.category + ' · ' + formatSize(f.size) + (f.tags && f.tags.length ? ' · ' + f.tags.slice(0, 4).join('、') : '') + (f.note ? ' · ' + f.note : ''), kw),
          icon: hasThumb ? '<img src="/api/thumb?id=' + encodeURIComponent(f.id) + '&r=9&v=' + (f.updatedAt || 0) + '" alt="" />' : fileTypeIconSvg(f.category, 17),
          fallbackIcon: fileTypeIconSvg(f.category, 17)
        });
      });

      pushGroup('匹配文件（' + matchedFiles.length + '）', fileEntries);

      // 匹配测试专题与文件类型分类
      var catHits = [];
      TEST_CATEGORIES.forEach(function (tc) {
        if (tc.name.toLowerCase().indexOf(kwLower) !== -1 || tc.sub.toLowerCase().indexOf(kwLower) !== -1) {
          var cnt = 0;
          state.files.forEach(function (f) { if (matchesTestCategory(f, tc)) cnt++; });
          catHits.push({ type: 'test-cat', testCat: tc.name, title: tc.name, sub: '测试专题分类 · ' + tc.sub, icon: miniFolderSvg(tc.color, tc.name, 18), count: cnt });
        }
      });
      CATEGORIES.forEach(function (c) {
        if (c.name.toLowerCase().indexOf(kwLower) !== -1 || c.sub.toLowerCase().indexOf(kwLower) !== -1) {
          var cnt = state.files.filter(function (f) { return f.category === c.name; }).length;
          catHits.push({ type: 'cat', cat: c.name, title: c.name, sub: '文件类型分类 · ' + c.sub, icon: miniFolderSvg(c.color, c.name, 18), count: cnt });
        }
      });
      buildExtStats().forEach(function (es) {
        var cleanKw = kwLower.replace(/^\.+/, '');
        if (cleanKw && (es.key.indexOf(cleanKw) !== -1 || es.meta.sub.toLowerCase().indexOf(kwLower) !== -1)) {
          catHits.push({ type: 'ext', ext: es.key, title: es.meta.displayName, sub: '按后缀名分类 · ' + es.meta.sub, icon: sidebarSemanticSvg(es.meta.emblemKey, es.meta.color, 18), count: es.count });
        }
      });
      pushGroup('匹配的分类', catHits);

      // 匹配标签
      var tagMap = {};
      state.files.forEach(function (f) {
        (f.tags || []).forEach(function (t) {
          if (t.toLowerCase().indexOf(kwLower) !== -1) tagMap[t] = (tagMap[t] || 0) + 1;
        });
      });
      var tagHits = Object.keys(tagMap).slice(0, 8).map(function (t) {
        return { type: 'tag', tag: t, title: '#' + t, sub: '按智能标签筛选文件', icon: spotlightNavIconSvg('tag'), count: tagMap[t] };
      });
      pushGroup('匹配的标签', tagHits);
    }

    return { groups: groups, flat: flat };
  }

  function renderSpotlightResults() {
    var q = els.spotlightInput.value;
    els.btnSpotlightClear.classList.toggle('hidden', !q);
    var built = buildSpotlightGroups(q);
    state.spotlightItems = built.flat;
    if (state.spotlightActiveIdx >= state.spotlightItems.length) {
      state.spotlightActiveIdx = Math.max(0, state.spotlightItems.length - 1);
    }

    els.spotlightCountMeta.textContent = q.trim()
      ? ('共 ' + state.spotlightItems.length + ' 条结果')
      : ('文件库共 ' + state.files.length + ' 个文件');

    if (built.groups.length === 0) {
      els.spotlightResults.innerHTML = '<div class="spotlight-empty">没有找到与 “' + escapeHtml(q.trim()) + '” 匹配的文件、分类或标签</div>';
      return;
    }

    els.spotlightResults.innerHTML = built.groups.map(function (g) {
      var rowsHtml = g.entries.map(function (entry) {
        var it = entry.item;
        var activeCls = entry.idx === state.spotlightActiveIdx ? ' active' : '';
        var countHtml = typeof it.count === 'number' ? '<span class="spotlight-item-count">' + it.count + '</span>' : '';
        return (
          '<button class="spotlight-item' + activeCls + '" data-sp-idx="' + entry.idx + '" type="button">' +
            '<span class="spotlight-item-icon">' + it.icon + '</span>' +
            '<span class="spotlight-item-body">' +
              '<span class="spotlight-item-title">' + (it.titleHtml || escapeHtml(it.title)) + '</span>' +
              (it.sub ? '<span class="spotlight-item-sub">' + (it.subHtml || escapeHtml(it.sub)) + '</span>' : '') +
            '</span>' +
            '<span class="spotlight-item-right">' +
              countHtml +
              '<span class="spotlight-arrow">→</span>' +
            '</span>' +
          '</button>'
        );
      }).join('');
      return '<div class="spotlight-group"><div class="spotlight-group-label">' + escapeHtml(g.label) + '</div>' + rowsHtml + '</div>';
    }).join('');

    els.spotlightResults.querySelectorAll('.spotlight-item-icon img').forEach(function (img) {
      img.addEventListener('error', function () {
        var btn = img.closest('[data-sp-idx]');
        var idx = btn ? Number(btn.getAttribute('data-sp-idx')) : -1;
        var item = state.spotlightItems[idx];
        if (img.parentNode) {
          img.parentNode.innerHTML = (item && item.fallbackIcon) || fileTypeIconSvg('其他', 17);
        }
      });
    });
  }

  function updateSpotlightActiveRow() {
    var nodes = els.spotlightResults.querySelectorAll('.spotlight-item');
    nodes.forEach(function (n) {
      var idx = Number(n.getAttribute('data-sp-idx'));
      var isAct = idx === state.spotlightActiveIdx;
      n.classList.toggle('active', isAct);
      if (isAct && typeof n.scrollIntoView === 'function') {
        n.scrollIntoView({ block: 'nearest' });
      }
    });
  }

  function executeSpotlightItem(idx) {
    var it = state.spotlightItems[idx];
    if (!it) return;
    closeSearchModal();

    if (it.type === 'file') {
      openPreview(it.id);
    } else if (it.type === 'apply-filter') {
      state.search = it.query;
      els.mainSearch.value = it.query;
      els.btnClearSearch.classList.toggle('hidden', !it.query);
      state.renderLimit = PAGE_SIZE;
      renderAll();
    } else if (it.type === 'view') {
      stopRingAutoOrbit();
      stopRingLoop();
      clearRingNodes();
      state.folderPage = null;
      state.view = it.view;
      state.category = '';
      state.extFilter = '';
      state.testCategory = '';
      state.customFolderId = '';
      state.renderLimit = PAGE_SIZE;
      renderAll();
    } else if (it.type === 'cat') {
      enterFolderPage('cat', it.cat);
    } else if (it.type === 'ext') {
      enterFolderPage('ext', it.ext);
    } else if (it.type === 'test-cat') {
      enterFolderPage('test-cat', it.testCat);
    } else if (it.type === 'tag') {
      if (state.view === 'trash') state.view = 'all';
      state.tag = it.tag;
      state.renderLimit = PAGE_SIZE;
      renderAll();
    } else if (it.type === 'action') {
      if (it.action === 'import') {
        els.filePickerInput.value = '';
        els.filePickerInput.click();
      } else if (it.action === 'desktop') {
        openDesktopModal();
      } else if (it.action === 'toggle3d') {
        state.displayMode = state.displayMode === '3d' ? 'list' : '3d';
        renderBreadcrumb();
        renderFileList();
      } else if (it.action === 'csv') {
        exportCsv();
      }
    }
  }

  // ==================== 通用确认框 ====================
  var confirmCallback = null;

  function openConfirm(title, message, okText, onConfirm) {
    els.confirmTitle.textContent = title;
    els.confirmMessage.textContent = message;
    els.btnOkConfirm.textContent = okText || '确认';
    confirmCallback = onConfirm;
    els.confirmModal.classList.remove('hidden');
    syncModalBodyState();
  }

  function closeConfirm() {
    confirmCallback = null;
    els.confirmModal.classList.add('hidden');
    syncModalBodyState();
  }

  // ==================== 列表与 3D 卡片共享交互分发 ====================
  function handleFileContainerClick(e, itemSelector) {
    var starBtn = e.target.closest('[data-star-id]');
    if (starBtn) {
      e.stopPropagation();
      toggleStar(starBtn.getAttribute('data-star-id'), starBtn);
      return;
    }

    var actionBtn = e.target.closest('[data-row-action]');
    if (actionBtn) {
      e.stopPropagation();
      var act = actionBtn.getAttribute('data-row-action');
      var actId = actionBtn.getAttribute('data-id');
      if (act === 'trash') moveToTrash([actId]);
      else if (act === 'restore') restoreFromTrash([actId]);
      else if (act === 'purge') purgeItems([actId]);
      else if (act === 'sync') openSyncModal([actId]);
      return;
    }

    var cb = e.target.closest('.row-checkbox');
    if (cb) {
      e.stopPropagation();
      var cbId = cb.getAttribute('data-check-id');
      if (cb.checked) state.selectedIds[cbId] = true;
      else delete state.selectedIds[cbId];
      state.lastSelectedId = cbId;
      syncRowSelectionClasses();
      renderBatchBar();
      return;
    }

    var node = e.target.closest(itemSelector);
    if (!node) return;
    var id = node.getAttribute('data-id');

    if (e.metaKey || e.ctrlKey) {
      e.preventDefault();
      if (state.selectedIds[id]) delete state.selectedIds[id];
      else state.selectedIds[id] = true;
      state.lastSelectedId = id;
      syncRowSelectionClasses();
      renderBatchBar();
      return;
    }

    if (e.shiftKey && state.lastSelectedId) {
      e.preventDefault();
      var idsOrder = state.filtered.map(function (f) { return f.id; });
      var a = idsOrder.indexOf(state.lastSelectedId);
      var b = idsOrder.indexOf(id);
      if (a !== -1 && b !== -1) {
        var lo = Math.min(a, b);
        var hi = Math.max(a, b);
        for (var k = lo; k <= hi; k++) state.selectedIds[idsOrder[k]] = true;
        syncRowSelectionClasses();
        renderBatchBar();
        return;
      }
    }

    openPreview(id);
  }

  // ==================== 事件绑定 ====================
  function bindEvents() {
    // 绑定 3D 陀螺仪倾斜物理与行聚光（文件夹、全部铺开卡片墙、3D 环形轮播卡片三端统一！）
    bind3DTiltPhysics(els.folderCards, '.folder-card', 11);
    bind3DTiltPhysics(els.fileGrid3d, '.card-3d', 11);
    bind3DTiltPhysics(els.ringTrack, '.ring-card-shell', 10, {
      rxProp: '--hrx',
      ryProp: '--hry',
      shouldSkip: function () { return ringDragging; }
    });
    bindRowSpotlight(els.fileList);

    // 窗口重新聚焦 + 4秒极轻量 /api/status 心跳（无变更绝不拉取 /api/library，零主线程抖动）
    function pollSyncStatusOnly() {
      if (document.visibilityState !== 'visible' || state.editMode || ringDragging || state.draggingFolderId) return;
      apiJson('/api/status').then(function (st) {
        if (!state.status) {
          loadData(true);
          return;
        }
        var changed =
          st.activeCount !== state.status.activeCount ||
          st.trashedCount !== state.status.trashedCount ||
          st.totalSize !== state.status.totalSize ||
          st.linkedDesktopCount !== state.status.linkedDesktopCount ||
          st.syncRevision !== state.status.syncRevision ||
          st.syncEventSeq !== state.status.syncEventSeq ||
          st.twoWaySyncEnabled !== state.status.twoWaySyncEnabled;
        if (changed) loadData(true);
      }).catch(function () {});
    }

    var idleHibernateTimer = null;
    function releaseIdleGpuMemory() {
      if (ambientSampleCanvas) {
        ambientSampleCanvas.width = 0;
        ambientSampleCanvas.height = 0;
        ambientSampleCanvas = null;
        ambientSampleCtx = null;
      }
      if (els.ringTrack) {
        els.ringTrack.querySelectorAll('img').forEach(function (img) {
          try { img.removeAttribute('src'); } catch (_) {}
        });
      }
      clearRingNodes();
    }

    document.addEventListener('visibilitychange', function () {
      if (document.visibilityState === 'hidden') {
        document.body.classList.add('app-hidden');
        stopRingAutoOrbit();
        stopRingLoop();
        if (ambientSampleCanvas) {
          ambientSampleCanvas.width = 0;
          ambientSampleCanvas.height = 0;
          ambientSampleCanvas = null;
          ambientSampleCtx = null;
        }
        if (idleHibernateTimer) clearTimeout(idleHibernateTimer);
        idleHibernateTimer = setTimeout(function () {
          if (document.visibilityState === 'hidden') releaseIdleGpuMemory();
        }, 20000);
      } else {
        document.body.classList.remove('app-hidden');
        if (idleHibernateTimer) { clearTimeout(idleHibernateTimer); idleHibernateTimer = null; }
        if (isRingViewActive() && state.filtered.length > 0 && Object.keys(ringCardNodes).length === 0) {
          measureRingMetrics();
          layoutRingFrame();
        }
        pollSyncStatusOnly();
      }
    });
    window.addEventListener('focus', pollSyncStatusOnly);
    setInterval(pollSyncStatusOnly, 4000);
    window.addEventListener('resize', function () {
      ringCachedVpW = 0;
      ringCachedCardW = 0;
      if (isRingViewActive()) {
        measureRingMetrics();
        layoutRingFrame();
      }
    });

    if (els.appsGroupBar) {
      els.appsGroupBar.addEventListener('click', function (e) {
        var btn = e.target.closest('[data-app-group]');
        if (!btn) return;
        state.appGroupFilter = btn.getAttribute('data-app-group') || '';
        state.ringTarget = 0;
        state.ringCurrent = 0;
        clearRingNodes();
        renderAll();
      });
    }

    // 统一三态视图切换（3D 轮播 / 卡片平铺 / 列表）
    if (els.btnModeRing) {
      els.btnModeRing.addEventListener('click', function () { setUnifiedViewMode('ring'); });
    }
    els.btnMode3d.addEventListener('click', function () { setUnifiedViewMode('3d'); });
    els.btnModeList.addEventListener('click', function () { setUnifiedViewMode('list'); });

    function applyTheme(theme) {
      var isLight = theme === 'light';
      if (isLight) {
        document.documentElement.setAttribute('data-theme', 'light');
      } else {
        document.documentElement.removeAttribute('data-theme');
      }
      if (els.themeToggleLabel) {
        els.themeToggleLabel.textContent = isLight ? '深色' : '浅色';
      }
      if (els.btnThemeToggle) {
        els.btnThemeToggle.title = isLight ? '切换到深色模式' : '切换到浅色模式';
      }
      try {
        if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.vaultWindow) {
          window.webkit.messageHandlers.vaultWindow.postMessage(isLight ? 'theme:light' : 'theme:dark');
        }
      } catch (_) {}
      try { localStorage.setItem('vault_theme', isLight ? 'light' : 'dark'); } catch (_) {}
    }

    function applySidebarCollapsed(collapsed) {
      document.body.classList.toggle('sidebar-collapsed', !!collapsed);
      if (els.btnExpandSidebar) {
        // 桌面端现已改为 72px 图标收缩导轨（侧栏自带 » 展开键），无需在顶栏重复展示展开按钮
        els.btnExpandSidebar.classList.add('hidden');
      }
      if (els.btnCollapseSidebar) {
        els.btnCollapseSidebar.title = collapsed ? '展开侧边栏 (⌘\\)' : '收起侧边栏 (⌘\\)';
      }
      try { localStorage.setItem('vault_sidebar_collapsed', collapsed ? '1' : '0'); } catch (_) {}
      setTimeout(function () {
        if (isRingViewActive()) {
          layoutRingFrame();
        }
      }, 300);
    }

    var savedTheme = 'dark';
    var savedCollapsed = false;
    try {
      savedTheme = localStorage.getItem('vault_theme') === 'light' ? 'light' : 'dark';
      savedCollapsed = localStorage.getItem('vault_sidebar_collapsed') === '1';
    } catch (_) {}
    applyTheme(savedTheme);
    applySidebarCollapsed(savedCollapsed);

    if (els.btnThemeToggle) {
      els.btnThemeToggle.addEventListener('click', function () {
        var isLight = document.documentElement.getAttribute('data-theme') === 'light';
        applyTheme(isLight ? 'dark' : 'light');
      });
    }
    if (els.btnCollapseSidebar) {
      els.btnCollapseSidebar.addEventListener('click', function () {
        applySidebarCollapsed(!document.body.classList.contains('sidebar-collapsed'));
      });
    }
    if (els.btnExpandSidebar) {
      els.btnExpandSidebar.addEventListener('click', function () {
        applySidebarCollapsed(false);
      });
    }

    els.btnOpenSidebar.addEventListener('click', function () {
      els.sidebar.classList.add('open');
      els.sidebarBackdrop.classList.remove('hidden');
    });
    els.btnCloseSidebar.addEventListener('click', closeDrawer);
    els.sidebarBackdrop.addEventListener('click', closeDrawer);

    els.sidebarSearchTrigger.addEventListener('click', function () {
      closeDrawer();
      openSearchModal();
    });

    // Spotlight 搜索弹窗事件
    els.btnCloseSearch.addEventListener('click', closeSearchModal);
    els.searchModal.addEventListener('click', function (e) {
      if (e.target === els.searchModal) closeSearchModal();
    });
    els.spotlightInput.addEventListener('input', function () {
      state.spotlightActiveIdx = 0;
      renderSpotlightResults();
    });
    els.btnSpotlightClear.addEventListener('click', function () {
      els.spotlightInput.value = '';
      state.spotlightActiveIdx = 0;
      renderSpotlightResults();
      els.spotlightInput.focus();
    });
    els.spotlightInput.addEventListener('keydown', function (e) {
      if (e.key === 'ArrowDown') {
        e.preventDefault();
        if (state.spotlightItems.length > 0) {
          state.spotlightActiveIdx = (state.spotlightActiveIdx + 1) % state.spotlightItems.length;
          updateSpotlightActiveRow();
        }
      } else if (e.key === 'ArrowUp') {
        e.preventDefault();
        if (state.spotlightItems.length > 0) {
          state.spotlightActiveIdx = (state.spotlightActiveIdx - 1 + state.spotlightItems.length) % state.spotlightItems.length;
          updateSpotlightActiveRow();
        }
      } else if (e.key === 'Enter') {
        e.preventDefault();
        if (state.spotlightItems.length > 0) {
          executeSpotlightItem(state.spotlightActiveIdx);
        }
      }
    });
    els.spotlightResults.addEventListener('click', function (e) {
      var btn = e.target.closest('[data-sp-idx]');
      if (btn) executeSpotlightItem(Number(btn.getAttribute('data-sp-idx')));
    });
    els.spotlightResults.addEventListener('mousemove', function (e) {
      var btn = e.target.closest('[data-sp-idx]');
      if (!btn) return;
      var idx = Number(btn.getAttribute('data-sp-idx'));
      if (idx !== state.spotlightActiveIdx) {
        state.spotlightActiveIdx = idx;
        els.spotlightResults.querySelectorAll('.spotlight-item').forEach(function (n) {
          n.classList.toggle('active', Number(n.getAttribute('data-sp-idx')) === idx);
        });
      }
    });

    document.querySelectorAll('.nav-item').forEach(function (btn) {
      btn.addEventListener('click', function () {
        stopRingAutoOrbit();
        stopRingLoop();
        clearRingNodes();
        state.folderPage = null;
        state.view = btn.dataset.view;
        state.folderScope = 'all';
        state.appGroupFilter = '';
        state.category = '';
        state.extFilter = '';
        state.testCategory = '';
        state.customFolderId = '';
        state.renderLimit = PAGE_SIZE;
        state.selectedIds = {};
        closeDrawer();
        renderAll();
        var scroller = document.querySelector('.content-scroll');
        if (scroller) scroller.scrollTo({ top: 0, behavior: 'smooth' });
      });
    });

    function handleCategorySelect(cat) {
      closeDrawer();
      if (state.folderPage && state.folderPage.kind === 'cat' && state.folderPage.name === cat) {
        exitFolderPage();
        return;
      }
      enterFolderPage('cat', cat);
    }
    function handleExtSelect(extKey) {
      closeDrawer();
      if (state.folderPage && state.folderPage.kind === 'ext' && state.folderPage.name === extKey) {
        exitFolderPage();
        return;
      }
      enterFolderPage('ext', extKey);
    }
    function handleTestCategorySelect(tc) {
      closeDrawer();
      if (state.folderPage && state.folderPage.kind === 'test-cat' && state.folderPage.name === tc) {
        exitFolderPage();
        return;
      }
      enterFolderPage('test-cat', tc);
    }

    // 专属文件夹详情页与 3D 环形轮播控制
    els.btnFolderBack.addEventListener('click', exitFolderPage);
    document.querySelector('.crumb-root').style.cursor = 'pointer';
    document.querySelector('.crumb-root').addEventListener('click', function () {
      if (state.folderPage) exitFolderPage();
    });
    if (els.btnFolderModeRing) els.btnFolderModeRing.addEventListener('click', function () { setFolderMode('ring'); });
    if (els.btnFolderModeSpread) els.btnFolderModeSpread.addEventListener('click', function () { setFolderMode('spread'); });
    if (els.btnFolderModeList) els.btnFolderModeList.addEventListener('click', function () { setFolderMode('list'); });
    els.btnRingPrev.addEventListener('click', function () { stepRing(-1); });
    els.btnRingNext.addEventListener('click', function () { stepRing(1); });
    els.btnDockPrev.addEventListener('click', function () { stepRing(-1); });
    els.btnDockNext.addEventListener('click', function () { stepRing(1); });
    els.btnRingOrbit.addEventListener('click', toggleRingAutoOrbit);

    // 自定义旋转速度滑块（支持点击、拖拽、键盘微调，零原生 range）
    setRingOrbitSpeed(state.ringOrbitSpeed);
    var speedDragging = false;
    function updateSpeedFromClientX(clientX) {
      var rect = els.ringSpeedSlider.getBoundingClientRect();
      if (!rect.width) return;
      var ratio = Math.max(0, Math.min(1, (clientX - rect.left) / rect.width));
      setRingOrbitSpeed(0.5 + ratio * 2.5);
    }
    els.ringSpeedSlider.addEventListener('pointerdown', function (e) {
      if (e.button !== 0) return;
      speedDragging = true;
      els.ringSpeedSlider.classList.add('dragging');
      if (els.ringSpeedSlider.setPointerCapture) {
        try { els.ringSpeedSlider.setPointerCapture(e.pointerId); } catch (_) {}
      }
      updateSpeedFromClientX(e.clientX);
    });
    els.ringSpeedSlider.addEventListener('pointermove', function (e) {
      if (!speedDragging) return;
      updateSpeedFromClientX(e.clientX);
    });
    function endSpeedDrag(e) {
      if (!speedDragging) return;
      speedDragging = false;
      els.ringSpeedSlider.classList.remove('dragging');
      if (els.ringSpeedSlider.releasePointerCapture && e && e.pointerId != null) {
        try { els.ringSpeedSlider.releasePointerCapture(e.pointerId); } catch (_) {}
      }
    }
    els.ringSpeedSlider.addEventListener('pointerup', endSpeedDrag);
    els.ringSpeedSlider.addEventListener('pointercancel', endSpeedDrag);
    els.ringSpeedSlider.addEventListener('keydown', function (e) {
      if (e.key === 'ArrowRight' || e.key === 'ArrowUp') {
        e.preventDefault();
        setRingOrbitSpeed(state.ringOrbitSpeed + 0.2);
      } else if (e.key === 'ArrowLeft' || e.key === 'ArrowDown') {
        e.preventDefault();
        setRingOrbitSpeed(state.ringOrbitSpeed - 0.2);
      }
    });

    els.btnRingOpen.addEventListener('click', function () {
      if (state.ringFocusId) openPreview(state.ringFocusId);
    });
    els.btnRingStar.addEventListener('click', function () {
      if (state.ringFocusId) toggleStar(state.ringFocusId, els.btnRingStar);
    });
    els.btnRingSync.addEventListener('click', function () {
      if (state.ringFocusId) openSyncModal([state.ringFocusId]);
    });
    els.btnRingTrash.addEventListener('click', function () {
      if (state.ringFocusId) moveToTrash([state.ringFocusId]);
    });

    // 3D 环形舞台：悬停暂停自动旋转 + 拖拽旋转 + 滚轮旋转 + 点击侧卡居中/点中心卡预览
    els.ringViewport.addEventListener('mouseenter', function () { ringPointerHovering = true; });
    els.ringViewport.addEventListener('mouseleave', function () { ringPointerHovering = false; });

    var dragStartX = 0;
    var dragStartTarget = 0;
    var dragMoved = false;
    var dragDownCard = null;
    var dragPointerId = null;

    var ringLastMoveX = 0;
    var ringLastMoveTs = 0;
    var ringDragVel = 0;

    els.ringViewport.addEventListener('pointerdown', function (e) {
      if (e.button !== 0) return;
      dragDownCard = e.target.closest('.ring-card');
      dragMoved = false;
      dragStartX = e.clientX;
      ringLastMoveX = e.clientX;
      ringLastMoveTs = performance.now();
      ringDragVel = 0;
      dragStartTarget = state.ringTarget;
      dragPointerId = e.pointerId;
      ringDragging = true;
    });

    els.ringViewport.addEventListener('pointermove', function (e) {
      if (!ringDragging || state.filtered.length <= 1) return;
      var dx = e.clientX - dragStartX;
      if (!dragMoved && Math.abs(dx) > 6) {
        dragMoved = true;
        dismissRingHint();
        els.ringViewport.classList.add('dragging');
        if (els.ringViewport.setPointerCapture && dragPointerId != null) {
          try { els.ringViewport.setPointerCapture(dragPointerId); } catch (_) {}
        }
      }
      if (dragMoved) {
        var nowTs = performance.now();
        var stepDt = Math.max(4, nowTs - ringLastMoveTs);
        var instVel = -((e.clientX - ringLastMoveX) / 145) / stepDt;
        ringDragVel = ringDragVel * 0.55 + instVel * 0.45;
        ringLastMoveX = e.clientX;
        ringLastMoveTs = nowTs;
        state.ringTarget = dragStartTarget - dx / 145;
        ensureRingLoop();
      }
    });

    function endRingDrag(e, isCancel) {
      if (!ringDragging) return;
      var wasMoved = dragMoved;
      var clickedCard = dragDownCard;
      var releaseVel = (performance.now() - ringLastMoveTs < 90) ? ringDragVel : 0;
      ringDragging = false;
      dragMoved = false;
      dragDownCard = null;
      ringDragVel = 0;
      els.ringViewport.classList.remove('dragging');
      if (els.ringViewport.releasePointerCapture && e && e.pointerId != null) {
        try { els.ringViewport.releasePointerCapture(e.pointerId); } catch (_) {}
      }
      if (wasMoved) {
        var inertia = Math.max(-2.2, Math.min(2.2, releaseVel * 135));
        state.ringTarget = Math.round(state.ringTarget + inertia);
        ensureRingLoop();
      } else if (!isCancel && clickedCard) {
        // 未拖动视为点击卡片：中央焦点卡直接打开预览，侧边卡平滑旋至中央
        var id = clickedCard.getAttribute('data-ring-id');
        var idx = Number(clickedCard.getAttribute('data-ring-idx'));
        if (clickedCard.classList.contains('is-center')) {
          if (id) openPreview(id);
        } else if (!Number.isNaN(idx)) {
          spinRingToIndex(idx);
        }
      }
    }

    els.ringViewport.addEventListener('pointerup', function (e) { endRingDrag(e, false); });
    els.ringViewport.addEventListener('pointercancel', function (e) { endRingDrag(e, true); });
    els.ringViewport.addEventListener('lostpointercapture', function (e) { endRingDrag(e, true); });
    window.addEventListener('pointerup', function (e) { if (ringDragging) endRingDrag(e, false); });

    var wheelAccum = 0;
    var wheelResetTimer = null;
    els.ringViewport.addEventListener('wheel', function (e) {
      if (!isRingViewActive() || state.filtered.length <= 1) return;
      e.preventDefault();
      var delta = Math.abs(e.deltaX) > Math.abs(e.deltaY) ? e.deltaX : e.deltaY;
      wheelAccum += delta;
      if (Math.abs(wheelAccum) >= 42) {
        stepRing(wheelAccum > 0 ? 1 : -1);
        wheelAccum = 0;
      }
      if (wheelResetTimer) clearTimeout(wheelResetTimer);
      wheelResetTimer = setTimeout(function () { wheelAccum = 0; }, 160);
    }, { passive: false });

    window.addEventListener('resize', function () {
      if (isRingViewActive()) {
        layoutRingFrame();
      }
    });
    if (els.treeRootCustom) {
      els.treeRootCustom.addEventListener('click', function (e) {
        if (e.target.closest('[data-toggle-tree]')) {
          var collapsed = els.customFolderTree.classList.toggle('collapsed');
          els.treeRootCustom.classList.toggle('collapsed', collapsed);
          updateToggleExpandFoldersBtn();
          return;
        }
        els.customFolderTree.classList.remove('collapsed');
        els.treeRootCustom.classList.remove('collapsed');
        updateToggleExpandFoldersBtn();
        setFolderScope('custom');
      });
    }
    els.treeRootAll.addEventListener('click', function (e) {
      if (e.target.closest('[data-toggle-tree]')) {
        var collapsed = els.categoryList.classList.toggle('collapsed');
        els.treeRootAll.classList.toggle('collapsed', collapsed);
        updateToggleExpandFoldersBtn();
        return;
      }
      els.categoryList.classList.remove('collapsed');
      els.treeRootAll.classList.remove('collapsed');
      updateToggleExpandFoldersBtn();
      setFolderScope('filetype');
    });
    if (els.treeRootExt) {
      els.treeRootExt.addEventListener('click', function (e) {
        if (e.target.closest('[data-toggle-tree]')) {
          var collapsed = els.extList.classList.toggle('collapsed');
          els.treeRootExt.classList.toggle('collapsed', collapsed);
          updateToggleExpandFoldersBtn();
          return;
        }
        els.extList.classList.remove('collapsed');
        els.treeRootExt.classList.remove('collapsed');
        updateToggleExpandFoldersBtn();
        setFolderScope('ext');
      });
    }
    els.treeRootTest.addEventListener('click', function (e) {
      if (e.target.closest('[data-toggle-tree]')) {
        var collapsed = els.testCatList.classList.toggle('collapsed');
        els.treeRootTest.classList.toggle('collapsed', collapsed);
        updateToggleExpandFoldersBtn();
        return;
      }
      els.testCatList.classList.remove('collapsed');
      els.treeRootTest.classList.remove('collapsed');
      updateToggleExpandFoldersBtn();
      setFolderScope('test');
    });

    if (els.folderScopeTabs) {
      els.folderScopeTabs.addEventListener('click', function (e) {
        var tab = e.target.closest('[data-folder-scope]');
        if (tab) setFolderScope(tab.getAttribute('data-folder-scope'));
      });
    }
    if (els.btnFoldersNewCustom) {
      els.btnFoldersNewCustom.addEventListener('click', function () {
        openCreateFolderModal(null);
      });
    }
    if (els.btnFoldersAutoOrganize) {
      els.btnFoldersAutoOrganize.addEventListener('click', function () {
        openOrganizeModal('all-media', null);
      });
    }
    if (els.btnHeroAutoOrganize) {
      els.btnHeroAutoOrganize.addEventListener('click', function () {
        if (state.folderPage && state.folderPage.kind === 'custom') {
          openOrganizeModal('folder', state.folderPage.id);
        }
      });
    }
    if (els.organizeModeList) {
      els.organizeModeList.addEventListener('click', function (e) {
        var btn = e.target.closest('[data-organize-mode]');
        if (!btn) return;
        state.organizeMode = btn.getAttribute('data-organize-mode');
        els.organizeModeList.querySelectorAll('[data-organize-mode]').forEach(function (n) {
          n.classList.toggle('active', n === btn);
        });
      });
    }
    if (els.btnCloseOrganizeModal) els.btnCloseOrganizeModal.addEventListener('click', closeOrganizeModal);
    if (els.btnCancelOrganizeModal) els.btnCancelOrganizeModal.addEventListener('click', closeOrganizeModal);
    if (els.btnConfirmOrganizeModal) els.btnConfirmOrganizeModal.addEventListener('click', submitAutoOrganize);
    if (els.organizeModal) {
      els.organizeModal.addEventListener('click', function (e) {
        if (e.target === els.organizeModal) closeOrganizeModal();
      });
    }

    // 统一目录树一键展开/收起（同时控制嵌套文件夹及其全部子目录 + 文件类型分类 + 按后缀名分类 + 测试专题分类）
    if (els.btnToggleExpandFolders) {
      els.btnToggleExpandFolders.addEventListener('click', function () {
        var parentIds = [];
        state.folders.forEach(function (f) {
          if (getChildFolders(f.id).length > 0) parentIds.push(f.id);
        });
        var customOpen = !!(els.customFolderTree && !els.customFolderTree.classList.contains('collapsed'));
        var catOpen = !!(els.categoryList && !els.categoryList.classList.contains('collapsed'));
        var extOpen = !!(els.extList && !els.extList.classList.contains('collapsed'));
        var testOpen = !!(els.testCatList && !els.testCatList.classList.contains('collapsed'));
        var allNestedOpen = parentIds.length === 0 || parentIds.every(function (id) { return !!state.expandedFolders[id]; });
        var allExpanded = customOpen && catOpen && extOpen && testOpen && allNestedOpen;

        if (allExpanded) {
          state.expandedFolders = {};
          if (els.customFolderTree) els.customFolderTree.classList.add('collapsed');
          if (els.treeRootCustom) els.treeRootCustom.classList.add('collapsed');
          if (els.categoryList) els.categoryList.classList.add('collapsed');
          if (els.treeRootAll) els.treeRootAll.classList.add('collapsed');
          if (els.extList) els.extList.classList.add('collapsed');
          if (els.treeRootExt) els.treeRootExt.classList.add('collapsed');
          if (els.testCatList) els.testCatList.classList.add('collapsed');
          if (els.treeRootTest) els.treeRootTest.classList.add('collapsed');
        } else {
          if (els.customFolderTree) els.customFolderTree.classList.remove('collapsed');
          if (els.treeRootCustom) els.treeRootCustom.classList.remove('collapsed');
          if (els.categoryList) els.categoryList.classList.remove('collapsed');
          if (els.treeRootAll) els.treeRootAll.classList.remove('collapsed');
          if (els.extList) els.extList.classList.remove('collapsed');
          if (els.treeRootExt) els.treeRootExt.classList.remove('collapsed');
          if (els.testCatList) els.testCatList.classList.remove('collapsed');
          if (els.treeRootTest) els.treeRootTest.classList.remove('collapsed');
          parentIds.forEach(function (id) { state.expandedFolders[id] = true; });
        }
        renderCustomFolderTree();
      });
    }
    els.btnNewRootFolder.addEventListener('click', function () {
      openCreateFolderModal(null);
    });
    els.btnResetCustomFolder.addEventListener('click', function () {
      exitFolderPage();
    });
    els.btnHeroNewSubfolder.addEventListener('click', function () {
      if (state.folderPage && state.folderPage.kind === 'custom') {
        openCreateFolderModal(state.folderPage.id);
      }
    });
    els.folderHeroName.addEventListener('click', function (e) {
      var crumb = e.target.closest('[data-jump-folder]');
      if (crumb) enterFolderPage('custom', crumb.getAttribute('data-jump-folder'));
    });
    els.folderSubfoldersGrid.addEventListener('click', function (e) {
      var btn = e.target.closest('[data-open-custom-folder]');
      if (btn) enterFolderPage('custom', btn.getAttribute('data-open-custom-folder'));
    });
    els.customFolderTree.addEventListener('click', function (e) {
      var toggleBtn = e.target.closest('[data-toggle-folder]');
      if (toggleBtn) {
        e.stopPropagation();
        var tid = toggleBtn.getAttribute('data-toggle-folder');
        if (state.expandedFolders[tid]) delete state.expandedFolders[tid];
        else state.expandedFolders[tid] = true;
        renderCustomFolderTree();
        return;
      }
      var upBtn = e.target.closest('[data-upload-to-folder]');
      if (upBtn) {
        e.stopPropagation();
        triggerPicker(upBtn.getAttribute('data-upload-to-folder'));
        return;
      }
      var addBtn = e.target.closest('[data-add-sub]');
      if (addBtn) {
        e.stopPropagation();
        openCreateFolderModal(addBtn.getAttribute('data-add-sub'));
        return;
      }
      var renBtn = e.target.closest('[data-rename-folder]');
      if (renBtn) {
        e.stopPropagation();
        openRenameFolderModal(renBtn.getAttribute('data-rename-folder'));
        return;
      }
      var delBtn = e.target.closest('[data-delete-folder]');
      if (delBtn) {
        e.stopPropagation();
        deleteCustomFolder(delBtn.getAttribute('data-delete-folder'));
        return;
      }
      var row = e.target.closest('[data-custom-folder-id]');
      if (row) {
        closeDrawer();
        enterFolderPage('custom', row.getAttribute('data-custom-folder-id'));
      }
    });
    // 支持侧栏目录树：120fps 零卡顿拖拽文件夹互相嵌套 + 拖入本地文件/文件夹
    var dragGhostEl = null;
    var activeDropEl = null;
    var activeDropCls = '';

    function setActiveDropTarget(el, cls) {
      if (activeDropEl === el && activeDropCls === cls) return;
      if (activeDropEl && activeDropCls) {
        activeDropEl.classList.remove(activeDropCls);
      }
      activeDropEl = el || null;
      activeDropCls = cls || '';
      if (activeDropEl && activeDropCls) {
        activeDropEl.classList.add(activeDropCls);
      }
    }

    function startFolderDrag(e, folderId, sourceEl) {
      if (!folderId) return;
      state.draggingFolderId = folderId;
      document.body.classList.add('is-folder-dragging');
      if (e.dataTransfer) {
        e.dataTransfer.effectAllowed = 'move';
        try {
          e.dataTransfer.setData('application/x-vault-folder', folderId);
          e.dataTransfer.setData('text/plain', 'vault-folder:' + folderId);
        } catch (_) {}
        // 使用极轻量胶囊幽灵替代重型 3D backdrop-filter 卡片截图，兼容 Chromium 与 macOS WKWebView，消除起拖卡顿
        if (typeof e.dataTransfer.setDragImage === 'function') {
          var fld = getFolderById(folderId);
          if (!dragGhostEl) {
            dragGhostEl = document.createElement('div');
            dragGhostEl.className = 'vault-drag-ghost';
            document.body.appendChild(dragGhostEl);
          }
          dragGhostEl.innerHTML =
            miniFolderSvg((fld && fld.color) || '#818cf8', (fld && fld.name) || '文件夹', 16) +
            '<span>' + escapeHtml((fld && fld.name) || '文件夹') + '</span>';
          dragGhostEl.style.transform = 'translate3d(0, 0, 0)';
          try { e.dataTransfer.setDragImage(dragGhostEl, 24, 18); } catch (_) {}
          requestAnimationFrame(function () {
            if (dragGhostEl) dragGhostEl.style.transform = 'translate3d(-9999px, -9999px, 0)';
          });
        }
      }
      if (sourceEl) sourceEl.classList.add('is-dragging-folder');
    }

    function clearFolderDragState() {
      state.draggingFolderId = null;
      document.body.classList.remove('is-folder-dragging');
      setActiveDropTarget(null, '');
      document.querySelectorAll('.is-dragging-folder').forEach(function (el) { el.classList.remove('is-dragging-folder'); });
    }

    function getDraggedFolderId(e) {
      if (state.draggingFolderId) return state.draggingFolderId;
      if (!e || !e.dataTransfer) return '';
      if (Array.prototype.indexOf.call(e.dataTransfer.types || [], 'application/x-vault-folder') === -1) return '';
      try {
        return e.dataTransfer.getData('application/x-vault-folder') || '';
      } catch (_) {
        return '';
      }
    }

    document.addEventListener('dragend', clearFolderDragState);
    window.addEventListener('blur', clearFolderDragState);

    els.customFolderTree.addEventListener('dragstart', function (e) {
      var row = e.target.closest('.nested-row[data-custom-folder-id]');
      if (!row) return;
      startFolderDrag(e, row.getAttribute('data-custom-folder-id'), row);
    });
    els.customFolderTree.addEventListener('dragover', function (e) {
      var row = e.target.closest('[data-custom-folder-id]');
      if (!row) return;
      var srcFolderId = state.draggingFolderId;
      if (srcFolderId) {
        if (!canMoveFolderTo(srcFolderId, row.getAttribute('data-custom-folder-id'))) return;
        e.preventDefault();
        e.stopPropagation();
        e.dataTransfer.dropEffect = 'move';
        setActiveDropTarget(row, 'drop-target');
        return;
      }
      if (!e.dataTransfer || Array.prototype.indexOf.call(e.dataTransfer.types || [], 'Files') === -1) return;
      e.preventDefault();
      e.stopPropagation();
      setActiveDropTarget(row, 'drop-target');
    });
    els.customFolderTree.addEventListener('dragleave', function (e) {
      var row = e.target.closest('[data-custom-folder-id]');
      if (row && row === activeDropEl && !row.contains(e.relatedTarget)) {
        setActiveDropTarget(null, '');
      }
    });
    els.customFolderTree.addEventListener('drop', function (e) {
      var row = e.target.closest('[data-custom-folder-id]');
      if (!row) return;
      e.preventDefault();
      e.stopPropagation();
      setActiveDropTarget(null, '');
      var destFolderId = row.getAttribute('data-custom-folder-id');
      var srcFolderId = getDraggedFolderId(e);
      if (srcFolderId) {
        clearFolderDragState();
        moveCustomFolder(srcFolderId, destFolderId);
        return;
      }
      state.dragDepth = 0;
      els.dropOverlay.classList.add('hidden');
      if (e.dataTransfer && Array.prototype.indexOf.call(e.dataTransfer.types || [], 'Files') !== -1) {
        extractDroppedFiles(e.dataTransfer).then(function (entries) {
          uploadFileList(entries, destFolderId);
        });
      }
    });

    // 支持把子文件夹拖到侧栏「我的文件夹」根节点，一键移回根目录
    if (els.treeRootCustom) {
      els.treeRootCustom.addEventListener('dragover', function (e) {
        if (!state.draggingFolderId) return;
        e.preventDefault();
        e.stopPropagation();
        e.dataTransfer.dropEffect = 'move';
        setActiveDropTarget(els.treeRootCustom, 'drop-target');
      });
      els.treeRootCustom.addEventListener('dragleave', function (e) {
        if (activeDropEl === els.treeRootCustom && !els.treeRootCustom.contains(e.relatedTarget)) {
          setActiveDropTarget(null, '');
        }
      });
      els.treeRootCustom.addEventListener('drop', function (e) {
        var srcFolderId = getDraggedFolderId(e);
        if (!srcFolderId) return;
        e.preventDefault();
        e.stopPropagation();
        clearFolderDragState();
        moveCustomFolder(srcFolderId, null);
      });
    }

    els.categoryList.addEventListener('click', function (e) {
      var btn = e.target.closest('.cat-item');
      if (btn) handleCategorySelect(btn.dataset.cat);
    });
    if (els.extList) {
      els.extList.addEventListener('click', function (e) {
        var btn = e.target.closest('[data-ext]');
        if (btn) handleExtSelect(btn.getAttribute('data-ext'));
      });
    }
    els.testCatList.addEventListener('click', function (e) {
      var btn = e.target.closest('[data-test-cat]');
      if (btn) handleTestCategorySelect(btn.getAttribute('data-test-cat'));
    });
    els.folderCards.addEventListener('click', function (e) {
      if (e.target.closest('[data-inline-new-folder]')) {
        openCreateFolderModal(null);
        return;
      }
      var card = e.target.closest('.folder-card');
      if (!card) return;
      if (card.hasAttribute('data-custom-folder-id')) {
        enterFolderPage('custom', card.getAttribute('data-custom-folder-id'));
      } else if (card.hasAttribute('data-ext')) {
        handleExtSelect(card.getAttribute('data-ext'));
      } else if (card.hasAttribute('data-test-cat')) {
        handleTestCategorySelect(card.getAttribute('data-test-cat'));
      } else if (card.hasAttribute('data-cat')) {
        handleCategorySelect(card.getAttribute('data-cat'));
      }
    });
    els.btnResetCategory.addEventListener('click', function () {
      if (state.folderPage && state.folderPage.kind === 'cat') exitFolderPage();
      else {
        state.category = '';
        renderAll();
      }
    });
    if (els.btnResetExt) {
      els.btnResetExt.addEventListener('click', function () {
        if (state.folderPage && state.folderPage.kind === 'ext') exitFolderPage();
        else {
          state.extFilter = '';
          renderAll();
        }
      });
    }
    els.btnResetTestCat.addEventListener('click', function () {
      if (state.folderPage && state.folderPage.kind === 'test-cat') exitFolderPage();
      else {
        state.testCategory = '';
        renderAll();
      }
    });

    els.tagCloud.addEventListener('click', function (e) {
      var toggleBtn = e.target.closest('[data-tag-toggle]');
      if (toggleBtn) {
        state.tagsExpanded = !state.tagsExpanded;
        renderSidebar();
        return;
      }
      var btn = e.target.closest('.tag-pill');
      if (!btn) return;
      var t = btn.dataset.tag;
      if (!t) return;
      state.tag = state.tag === t ? '' : t;
      state.renderLimit = PAGE_SIZE;
      state.ringTarget = 0;
      state.ringCurrent = 0;
      ringLastDockId = null;
      clearRingNodes();
      closeDrawer();
      renderAll();
    });
    els.btnResetTag.addEventListener('click', function () {
      state.tag = '';
      renderAll();
    });

    els.emptyBtnResetFilters.addEventListener('click', function () {
      state.view = 'all';
      state.category = '';
      state.extFilter = '';
      state.testCategory = '';
      state.customFolderId = '';
      state.tag = '';
      state.search = '';
      els.mainSearch.value = '';
      els.btnClearSearch.classList.add('hidden');
      renderAll();
    });

    var storageInfoTile = document.getElementById('storage-info-tile');
    if (storageInfoTile) {
      storageInfoTile.addEventListener('click', function (e) {
        if (!document.body.classList.contains('sidebar-collapsed')) return;
        e.stopPropagation();
        var sz = els.storageSize ? els.storageSize.textContent : '0 B';
        toast('当前库占用空间：' + sz + '（共 ' + state.files.length + ' 个文件）', 'info');
      });
    }

    els.btnCleanThumbs.addEventListener('click', function () {
      apiJson('/api/clean-thumbs', { method: 'POST' }).then(function (data) {
        toast('已清理 ' + data.removedCount + ' 个缩略图缓存', 'info');
      }).catch(function (err) {
        toast('清理缓存失败：' + err.message, 'error');
      });
    });

    if (els.btnTwoWaySync) {
      els.btnTwoWaySync.addEventListener('click', function () {
        var cur = !(state.status && state.status.twoWaySyncEnabled === false);
        apiJson('/api/sync-config', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ enabled: !cur })
        }).then(function (data) {
          toast(data.twoWaySyncEnabled ? '已开启桌面原文件双向实时同步' : '已暂停桌面原文件双向实时同步', 'info');
          return loadData();
        }).catch(function (err) {
          toast('切换同步状态失败：' + err.message, 'error');
        });
      });
    }

    els.mainSearch.addEventListener('click', function () {
      els.mainSearch.blur();
      openSearchModal();
    });
    els.mainSearch.addEventListener('input', function () {
      state.search = els.mainSearch.value.trim();
      els.btnClearSearch.classList.toggle('hidden', !state.search);
      state.renderLimit = PAGE_SIZE;
      renderAll();
    });
    els.btnClearSearch.addEventListener('click', function (e) {
      e.stopPropagation();
      state.search = '';
      els.mainSearch.value = '';
      els.btnClearSearch.classList.add('hidden');
      renderAll();
    });
    // 自定义黑曜石玻璃排序下拉菜单（零原生 select）
    function closeSortDropdown() {
      els.sortDropdown.classList.remove('open');
      els.sortSelectMenu.classList.add('hidden');
      els.sortSelectBtn.setAttribute('aria-expanded', 'false');
    }
    function selectSortOption(val, label) {
      state.sort = val;
      els.sortDropdown.setAttribute('data-value', val);
      els.sortSelectLabel.textContent = label;
      els.sortSelectMenu.querySelectorAll('.custom-select-option').forEach(function (opt) {
        var isAct = opt.getAttribute('data-value') === val;
        opt.classList.toggle('active', isAct);
        opt.setAttribute('aria-selected', isAct ? 'true' : 'false');
      });
      closeSortDropdown();
      renderFileList();
      if (isRingViewActive()) {
        layoutRingFrame();
      }
    }
    els.sortSelectBtn.addEventListener('click', function (e) {
      e.stopPropagation();
      var isOpen = els.sortDropdown.classList.toggle('open');
      els.sortSelectMenu.classList.toggle('hidden', !isOpen);
      els.sortSelectBtn.setAttribute('aria-expanded', isOpen ? 'true' : 'false');
    });
    els.sortSelectMenu.addEventListener('click', function (e) {
      var opt = e.target.closest('.custom-select-option');
      if (!opt) return;
      selectSortOption(opt.getAttribute('data-value'), opt.querySelector('span').textContent);
    });
    document.addEventListener('click', function (e) {
      if (els.sortDropdown.classList.contains('open') && !els.sortDropdown.contains(e.target)) {
        closeSortDropdown();
      }
    });

    function bindFolderDropTarget(container, cardSelector, idAttr) {
      if (!container) return;
      container.addEventListener('dragstart', function (e) {
        var card = e.target.closest(cardSelector);
        if (!card) return;
        startFolderDrag(e, card.getAttribute(idAttr), card);
      });
      container.addEventListener('dragover', function (e) {
        var card = e.target.closest(cardSelector);
        if (!card) return;
        var srcFolderId = state.draggingFolderId;
        if (srcFolderId) {
          if (!canMoveFolderTo(srcFolderId, card.getAttribute(idAttr))) return;
          e.preventDefault();
          e.stopPropagation();
          e.dataTransfer.dropEffect = 'move';
          setActiveDropTarget(card, 'folder-drop-active');
          return;
        }
        if (!e.dataTransfer || Array.prototype.indexOf.call(e.dataTransfer.types || [], 'Files') === -1) return;
        e.preventDefault();
        e.stopPropagation();
        e.dataTransfer.dropEffect = 'copy';
        if (!els.dropOverlay.classList.contains('hidden')) els.dropOverlay.classList.add('hidden');
        setActiveDropTarget(card, 'folder-drop-active');
      });
      container.addEventListener('dragleave', function (e) {
        var card = e.target.closest(cardSelector);
        if (card && card === activeDropEl && !card.contains(e.relatedTarget)) {
          setActiveDropTarget(null, '');
        }
      });
      container.addEventListener('drop', function (e) {
        var card = e.target.closest(cardSelector);
        if (!card) return;
        e.preventDefault();
        e.stopPropagation();
        setActiveDropTarget(null, '');
        var destId = card.getAttribute(idAttr);
        var srcFolderId = getDraggedFolderId(e);
        if (srcFolderId) {
          clearFolderDragState();
          moveCustomFolder(srcFolderId, destId);
          return;
        }
        state.dragDepth = 0;
        els.dropOverlay.classList.add('hidden');
        if (destId && e.dataTransfer && Array.prototype.indexOf.call(e.dataTransfer.types || [], 'Files') !== -1) {
          extractDroppedFiles(e.dataTransfer).then(function (entries) {
            uploadFileList(entries, destId);
          });
        }
      });
    }
    bindFolderDropTarget(els.folderCards, '.folder-card--nested', 'data-custom-folder-id');
    bindFolderDropTarget(els.folderSubfoldersGrid, '.subfolder-chip-card', 'data-open-custom-folder');

    function triggerPicker(targetFolderId) {
      state.pendingUploadFolderId = typeof targetFolderId === 'string' ? targetFolderId : undefined;
      els.filePickerInput.value = '';
      els.filePickerInput.click();
    }
    function triggerFolderPicker(targetFolderId) {
      if (!els.folderPickerInput) return;
      state.pendingUploadFolderId = typeof targetFolderId === 'string' ? targetFolderId : undefined;
      els.folderPickerInput.value = '';
      els.folderPickerInput.click();
    }
    els.btnImportFiles.addEventListener('click', function () { triggerPicker(); });
    els.btnSidebarQuickImport.addEventListener('click', function () { triggerPicker(); });
    els.emptyBtnImport.addEventListener('click', function () { triggerPicker(); });
    if (els.btnHeroUploadFiles) {
      els.btnHeroUploadFiles.addEventListener('click', function () {
        if (state.folderPage && state.folderPage.kind === 'custom') {
          triggerPicker(state.folderPage.id);
        } else {
          triggerPicker();
        }
      });
    }
    if (els.btnHeroUploadFolder) {
      els.btnHeroUploadFolder.addEventListener('click', function () {
        if (state.folderPage && state.folderPage.kind === 'custom') {
          triggerFolderPicker(state.folderPage.id);
        } else {
          triggerFolderPicker();
        }
      });
    }
    els.filePickerInput.addEventListener('change', function () {
      var files = Array.prototype.slice.call(els.filePickerInput.files || []);
      var dest = state.pendingUploadFolderId;
      state.pendingUploadFolderId = undefined;
      uploadFileList(files, dest);
    });
    if (els.folderPickerInput) {
      els.folderPickerInput.addEventListener('change', function () {
        var rawFiles = Array.prototype.slice.call(els.folderPickerInput.files || []);
        var dest = state.pendingUploadFolderId;
        state.pendingUploadFolderId = undefined;
        var entries = [];
        rawFiles.forEach(function (f) {
          if (!f || !f.name || f.name.charAt(0) === '.') return;
          var rp = String(f.webkitRelativePath || '').replace(/\\/g, '/');
          var parts = rp.split('/').filter(Boolean);
          if (parts.some(function (seg) { return seg.charAt(0) === '.'; })) return;
          parts.pop();
          entries.push({ file: f, relDir: parts.join('/') });
        });
        uploadFileList(entries, dest);
      });
    }

    if (els.btnRelinkLocal) {
      els.btnRelinkLocal.addEventListener('click', function () {
        els.btnRelinkLocal.disabled = true;
        els.btnRelinkLocal.textContent = '匹配中…';
        apiJson('/api/sync-relink', { method: 'POST', body: {} }).then(function (data) {
          toast('原文件匹配完成：本次新关联 ' + data.newlyLinked + ' 个，共 ' + data.totalLinked + ' 个文件已开启电脑双向实时同步', 'success');
          loadData(false);
        }).catch(function (err) {
          toast('匹配电脑原文件失败：' + err.message, 'error');
        }).finally(function () {
          els.btnRelinkLocal.disabled = false;
          els.btnRelinkLocal.textContent = '重检';
        });
      });
    }
    els.btnDesktopImport.addEventListener('click', function () {
      closeDrawer();
      openDesktopModal();
    });
    els.emptyBtnDesktop.addEventListener('click', function () {
      openDesktopModal(state.view === 'apps' ? 'apps' : 'desktop');
    });
    els.btnCloseDesktop.addEventListener('click', closeDesktopModal);
    els.btnCancelDesktop.addEventListener('click', closeDesktopModal);
    els.btnDesktopRefresh.addEventListener('click', function () {
      if (state.desktopModalTab === 'apps') fetchMacAppsList();
      else fetchDesktopList();
    });
    if (els.desktopModeTabs) {
      els.desktopModeTabs.addEventListener('click', function (e) {
        var btn = e.target.closest('[data-desktop-tab]');
        if (!btn) return;
        setDesktopModalTab(btn.getAttribute('data-desktop-tab'));
      });
    }
    els.desktopFilterInput.addEventListener('input', function () {
      state.desktopFilter = els.desktopFilterInput.value;
      renderDesktopList();
    });
    els.desktopList.addEventListener('change', function (e) {
      if (e.target && e.target.type === 'checkbox') {
        var appPath = e.target.getAttribute('data-app-path');
        if (appPath) {
          state.macAppsSelected[appPath] = e.target.checked;
          updateDesktopFooter();
          return;
        }
        var rel = e.target.getAttribute('data-rel');
        if (rel) {
          state.desktopSelected[rel] = e.target.checked;
          updateDesktopFooter();
        }
      }
    });
    els.btnDesktopSelectAll.addEventListener('click', function () {
      var kw = state.desktopFilter.trim().toLowerCase();
      if (state.desktopModalTab === 'apps') {
        state.macApps.forEach(function (a) {
          if (a.imported) return;
          if (kw && a.name.toLowerCase().indexOf(kw) === -1 && a.sourceLabel.toLowerCase().indexOf(kw) === -1) return;
          state.macAppsSelected[a.appPath] = true;
        });
        renderDesktopList();
        return;
      }
      state.desktopFiles.forEach(function (f) {
        if (f.imported) return;
        if (kw && f.rel.toLowerCase().indexOf(kw) === -1 && f.category.toLowerCase().indexOf(kw) === -1) return;
        state.desktopSelected[f.rel] = true;
      });
      renderDesktopList();
    });
    els.btnConfirmDesktop.addEventListener('click', confirmDesktopImport);

    els.btnExportCsv.addEventListener('click', exportCsv);
    els.btnEmptyTrash.addEventListener('click', function () {
      openConfirm(
        '确认清空回收站？',
        '将永久删除回收站中的全部 ' + state.trash.length + ' 个文件及历史版本，无法恢复。您的桌面文件不受影响。',
        '清空回收站',
        function () {
          closeConfirm();
          apiJson('/api/clear', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ scope: 'trash' })
          }).then(function (data) {
            toast('已清空回收站（共清除 ' + data.removedCount + ' 项）', 'success');
            state.selectedIds = {};
            return loadData();
          }).catch(function (err) {
            toast('清空回收站失败：' + err.message, 'error');
          });
        }
      );
    });
    els.btnClearVault.addEventListener('click', function () {
      openConfirm(
        '确认清空文件库？',
        '此操作将永久删除应用自有存储目录（vault-store/）中的全部副本与历史版本，无法恢复。您的桌面文件不受影响，不会被删除或修改。',
        '确认清空',
        function () {
          apiJson('/api/clear', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ scope: 'all' })
          }).then(function (data) {
            toast('已清空文件库（共清除 ' + data.removedCount + ' 项，桌面文件不受影响）', 'success');
            state.selectedIds = {};
            closeConfirm();
            return loadData();
          }).catch(function (err) {
            toast('清空失败：' + err.message, 'error');
          });
        }
      );
    });

    els.checkAllBox.addEventListener('change', function () {
      if (els.checkAllBox.checked) {
        state.filtered.forEach(function (f) { state.selectedIds[f.id] = true; });
      } else {
        state.selectedIds = {};
      }
      syncRowSelectionClasses();
      renderBatchBar();
    });
    els.btnBatchSelectAll.addEventListener('click', function () {
      state.filtered.forEach(function (f) { state.selectedIds[f.id] = true; });
      syncRowSelectionClasses();
      renderBatchBar();
    });
    els.btnBatchClear.addEventListener('click', clearSelection);
    els.batchActions.addEventListener('click', function (e) {
      var btn = e.target.closest('[data-batch]');
      if (!btn) return;
      var action = btn.getAttribute('data-batch');
      var ids = getSelectedIds();
      if (ids.length === 0) return;
      if (action === 'move') openMoveModal(ids);
      else if (action === 'star') batchSetStar(ids, true);
      else if (action === 'unstar') batchSetStar(ids, false);
      else if (action === 'sync') openSyncModal(ids);
      else if (action === 'trash') moveToTrash(ids);
      else if (action === 'restore') restoreFromTrash(ids);
      else if (action === 'purge') purgeItems(ids);
    });

    els.fileList.addEventListener('click', function (e) {
      handleFileContainerClick(e, '.file-row');
    });
    els.fileGrid3d.addEventListener('click', function (e) {
      handleFileContainerClick(e, '.card-3d');
    });

    els.btnLoadMore.addEventListener('click', function () {
      state.renderLimit += PAGE_SIZE;
      renderFileList();
    });

    els.btnClosePreview.addEventListener('click', closePreview);
    els.previewModal.addEventListener('click', function (e) {
      if (e.target === els.previewModal) closePreview();
    });
    els.btnPrevFile.addEventListener('click', function () {
      var idx = getPreviewIndex();
      if (idx > 0) openPreview(state.filtered[idx - 1].id);
    });
    els.btnNextFile.addEventListener('click', function () {
      var idx = getPreviewIndex();
      if (idx >= 0 && idx < state.filtered.length - 1) openPreview(state.filtered[idx + 1].id);
    });
    els.btnPreviewEdit.addEventListener('click', enterEditMode);
    els.btnPreviewSave.addEventListener('click', saveCurrentEdit);
    els.btnPreviewCancelEdit.addEventListener('click', exitEditMode);
    els.btnPreviewVersions.addEventListener('click', toggleVersionsPanel);
    els.btnCloseVersions.addEventListener('click', function () {
      state.versionsOpen = false;
      els.versionsPanel.classList.add('hidden');
      els.btnPreviewVersions.classList.remove('active-toggle');
    });
    els.btnPreviewMetaToggle.addEventListener('click', toggleMetaEditor);
    if (els.btnPreviewLinks) {
      els.btnPreviewLinks.addEventListener('click', function () { openLinkModal(''); });
    }
    if (els.btnRelationsManage) {
      els.btnRelationsManage.addEventListener('click', function () { openLinkModal(''); });
    }
    if (els.relationsPipeline) {
      els.relationsPipeline.addEventListener('click', function (e) {
        var btn = e.target.closest('[data-rel-stage]');
        if (!btn) return;
        e.stopPropagation();
        showStageRelationsPopover(btn.getAttribute('data-rel-stage'));
      });
    }
    if (els.relationsPopover) {
      els.relationsPopover.addEventListener('click', function (e) {
        var jump = e.target.closest('[data-rel-jump]');
        if (jump) {
          closeRelationsPopover();
          openPreview(jump.getAttribute('data-rel-jump'));
          return;
        }
        var mg = e.target.closest('[data-pop-manage]');
        if (mg) {
          openLinkModal(mg.getAttribute('data-pop-manage'));
        }
      });
    }
    document.addEventListener('click', function (e) {
      if (els.relationsPopover && !els.relationsPopover.classList.contains('hidden')) {
        if (!els.previewRelationsBar.contains(e.target)) closeRelationsPopover();
      }
    });

    // 关联管理弹窗事件
    els.btnCloseLinkModal.addEventListener('click', closeLinkModal);
    els.btnDoneLinkModal.addEventListener('click', closeLinkModal);
    els.linkSuiteSuggestions.addEventListener('click', function (e) {
      var chip = e.target.closest('[data-pick-suite]');
      if (chip) {
        els.linkSuiteInput.value = chip.getAttribute('data-pick-suite');
        els.linkSuiteInput.focus();
      }
    });
    els.btnSaveLinkSuite.addEventListener('click', function () {
      if (!state.previewId) return;
      var suiteKey = els.linkSuiteInput.value.trim();
      apiJson('/api/meta?id=' + encodeURIComponent(state.previewId), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ suiteKey: suiteKey })
      }).then(function (data) {
        replaceItemInState(data.item);
        toast(suiteKey ? ('已归入批次「' + suiteKey + '」') : '已清空批次标识', 'success');
        return apiJson('/api/relations?id=' + encodeURIComponent(state.previewId));
      }).then(function (rel) {
        renderPreviewRelationsBar(rel);
        renderLinkCandidatesList();
      }).catch(function (err) {
        toast('保存批次失败：' + err.message, 'error');
      });
    });
    els.linkSearchInput.addEventListener('input', function () {
      state.linkModalKeyword = els.linkSearchInput.value;
      renderLinkCandidatesList();
    });
    els.linkCandidatesList.addEventListener('click', function (e) {
      var btn = e.target.closest('[data-link-toggle]');
      if (!btn || !state.previewId) return;
      var targetId = btn.getAttribute('data-link-toggle');
      var action = btn.getAttribute('data-link-act') || 'add';
      apiJson('/api/links', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ sourceId: state.previewId, targetId: targetId, action: action })
      }).then(function (data) {
        renderPreviewRelationsBar(data.relations);
        renderLinkCandidatesList();
        toast(action === 'add' ? '已建立双向文件映射' : '已取消关联', 'success');
        loadData(true);
      }).catch(function (err) {
        toast('关联操作失败：' + err.message, 'error');
      });
    });
    els.btnSaveMeta.addEventListener('click', saveMetaEditor);
    els.btnCloseMeta.addEventListener('click', function () {
      els.metaEditorPanel.classList.add('hidden');
    });
    els.btnPreviewRename.addEventListener('click', function () {
      if (state.previewId) openRenameModal(state.previewId);
    });
    if (els.btnPreviewMove) {
      els.btnPreviewMove.addEventListener('click', function () {
        if (state.previewId) openMoveModal([state.previewId]);
      });
    }
    els.btnPreviewSync.addEventListener('click', function () {
      if (state.previewId) openSyncModal([state.previewId]);
    });
    els.btnPreviewStar.addEventListener('click', function () {
      if (state.previewId) toggleStar(state.previewId, els.btnPreviewStar);
    });
    els.btnPreviewOpen.addEventListener('click', function () {
      if (state.previewId) openWithSystem(state.previewId);
    });
    els.btnPreviewReveal.addEventListener('click', function () {
      if (state.previewId) revealInFinder(state.previewId);
    });
    els.btnPreviewTrash.addEventListener('click', function () {
      if (state.previewId) moveToTrash([state.previewId]);
    });
    els.btnPreviewRestore.addEventListener('click', function () {
      if (state.previewId) restoreFromTrash([state.previewId]);
    });
    els.btnPreviewPurge.addEventListener('click', function () {
      if (state.previewId) purgeItems([state.previewId]);
    });

    els.versionsList.addEventListener('click', function (e) {
      var viewBtn = e.target.closest('[data-view-v]');
      if (viewBtn) {
        viewHistoricalVersion(Number(viewBtn.getAttribute('data-view-v')));
        return;
      }
      var revBtn = e.target.closest('[data-revert-v]');
      if (revBtn) {
        revertToVersion(Number(revBtn.getAttribute('data-revert-v')));
      }
    });
    els.btnVersionBackLatest.addEventListener('click', backToLatestVersion);
    els.btnVersionRevertCurrent.addEventListener('click', function () {
      if (state.viewingVersion !== null) revertToVersion(state.viewingVersion);
    });

    els.editorTextarea.addEventListener('input', updateEditorStats);
    els.editorTextarea.addEventListener('keydown', function (e) {
      if (e.key === 'Tab') {
        e.preventDefault();
        var ta = els.editorTextarea;
        var start = ta.selectionStart;
        var end = ta.selectionEnd;
        var val = ta.value;
        ta.value = val.slice(0, start) + '  ' + val.slice(end);
        ta.selectionStart = ta.selectionEnd = start + 2;
        updateEditorStats();
      }
    });

    els.btnCloseSync.addEventListener('click', closeSyncModal);
    els.btnCancelSync.addEventListener('click', closeSyncModal);
    els.btnConfirmSync.addEventListener('click', confirmSyncToDesktop);
    els.syncDirInput.addEventListener('keydown', function (e) {
      if (e.key === 'Enter') confirmSyncToDesktop();
    });

    els.btnCloseRename.addEventListener('click', closeRenameModal);
    els.btnCancelRename.addEventListener('click', closeRenameModal);
    els.btnConfirmRename.addEventListener('click', confirmRename);
    els.renameInput.addEventListener('keydown', function (e) {
      if (e.key === 'Enter') confirmRename();
    });

    els.btnCloseFolderModal.addEventListener('click', closeFolderModal);
    els.btnCancelFolderModal.addEventListener('click', closeFolderModal);
    els.btnConfirmFolderModal.addEventListener('click', confirmFolderModal);
    els.folderNameInput.addEventListener('input', renderFolderLivePreview);
    els.folderNameInput.addEventListener('keydown', function (e) {
      if (e.key === 'Enter') confirmFolderModal();
    });

    els.btnCloseMoveModal.addEventListener('click', closeMoveModal);
    els.btnCancelMoveModal.addEventListener('click', closeMoveModal);
    els.btnConfirmMoveModal.addEventListener('click', confirmMoveFiles);
    els.btnMoveNewFolder.addEventListener('click', function () {
      openCreateFolderModal(state.moveSelectedFolderId);
    });
    els.moveFolderList.addEventListener('click', function (e) {
      var opt = e.target.closest('[data-move-dest]');
      if (!opt) return;
      var dest = opt.getAttribute('data-move-dest');
      state.moveSelectedFolderId = dest || null;
      renderMoveFolderList();
    });

    els.btnCloseConfirm.addEventListener('click', closeConfirm);
    els.btnCancelConfirm.addEventListener('click', closeConfirm);
    els.btnOkConfirm.addEventListener('click', function () {
      if (typeof confirmCallback === 'function') confirmCallback();
    });

    // ==================== 自定义毛玻璃右键菜单（支持全部文件与文件夹快捷操作） ====================
    var ctxState = { kind: null, payload: null, targetEl: null };

    function closeContextMenu() {
      if (ctxState.targetEl) {
        ctxState.targetEl.classList.remove('ctx-target-highlight');
        ctxState.targetEl = null;
      }
      ctxState.kind = null;
      ctxState.payload = null;
      if (els.contextMenu) {
        els.contextMenu.classList.add('hidden');
        els.contextMenu.innerHTML = '';
      }
    }

    function ctxIconSvg(name) {
      switch (name) {
        case 'eye':
          return '<svg width="14.5" height="14.5" viewBox="0 0 16 16" fill="none"><path d="M1.8 8s2.4-4 6.2-4 6.2 4 6.2 4-2.4 4-6.2 4-6.2-4-6.2-4z" stroke="currentColor" stroke-width="1.35" stroke-linejoin="round"/><circle cx="8" cy="8" r="1.9" stroke="currentColor" stroke-width="1.35"/></svg>';
        case 'folder-open':
          return '<svg width="14.5" height="14.5" viewBox="0 0 16 16" fill="none"><path d="M2 4.5A1.3 1.3 0 013.3 3.2h2.8l1.3 1.3h5.3A1.3 1.3 0 0114 5.8v5.9a1.3 1.3 0 01-1.3 1.3H3.3A1.3 1.3 0 012 11.7V4.5z" stroke="currentColor" stroke-width="1.35" stroke-linejoin="round"/></svg>';
        case 'star':
          return '<svg width="14.5" height="14.5" viewBox="0 0 16 16" fill="none"><path d="M8 2.2l1.75 3.55 3.92.57-2.83 2.76.67 3.9L8 11.12 4.5 12.98l.67-3.9L2.33 6.32l3.92-.57L8 2.2z" stroke="currentColor" stroke-width="1.35" stroke-linejoin="round"/></svg>';
        case 'star-fill':
          return '<svg width="14.5" height="14.5" viewBox="0 0 16 16" fill="none"><path d="M8 2.2l1.75 3.55 3.92.57-2.83 2.76.67 3.9L8 11.12 4.5 12.98l.67-3.9L2.33 6.32l3.92-.57L8 2.2z" fill="currentColor" stroke="currentColor" stroke-width="1.1" stroke-linejoin="round"/></svg>';
        case 'rename':
          return '<svg width="14.5" height="14.5" viewBox="0 0 16 16" fill="none"><path d="M11.2 2.6l2.2 2.2-7.8 7.8-2.8.6.6-2.8 7.8-7.8z" stroke="currentColor" stroke-width="1.35" stroke-linejoin="round"/><path d="M9.6 4.2l2.2 2.2" stroke="currentColor" stroke-width="1.3"/></svg>';
        case 'move':
          return '<svg width="14.5" height="14.5" viewBox="0 0 16 16" fill="none"><path d="M2 4.8A1.3 1.3 0 013.3 3.5h2.7l1.3 1.3h5.4A1.3 1.3 0 0114 6.1v5.6a1.3 1.3 0 01-1.3 1.3H3.3A1.3 1.3 0 012 11.7V4.8z" stroke="currentColor" stroke-width="1.3"/><path d="M6.2 8.7h3.8m0 0L8.5 7.2M10 8.7l-1.5 1.5" stroke="currentColor" stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round"/></svg>';
        case 'upload':
          return '<svg width="14.5" height="14.5" viewBox="0 0 16 16" fill="none"><path d="M8 11V3.3m0 0L5.1 6.2M8 3.3l2.9 2.9M2.8 11.5v1a1.2 1.2 0 001.2 1.2h8a1.2 1.2 0 001.2-1.2v-1" stroke="currentColor" stroke-width="1.35" stroke-linecap="round" stroke-linejoin="round"/></svg>';
        case 'folder-plus':
          return '<svg width="14.5" height="14.5" viewBox="0 0 16 16" fill="none"><path d="M2 4.8A1.3 1.3 0 013.3 3.5h2.7l1.3 1.3h5.4A1.3 1.3 0 0114 6.1v5.6a1.3 1.3 0 01-1.3 1.3H3.3A1.3 1.3 0 012 11.7V4.8z" stroke="currentColor" stroke-width="1.3"/><path d="M8 7v3.6M6.2 8.8h3.6" stroke="currentColor" stroke-width="1.35" stroke-linecap="round"/></svg>';
        case 'external':
          return '<svg width="14.5" height="14.5" viewBox="0 0 16 16" fill="none"><path d="M6.8 3.2H3.6A1.3 1.3 0 002.3 4.5v7.9a1.3 1.3 0 001.3 1.3h7.9a1.3 1.3 0 001.3-1.3V9.2" stroke="currentColor" stroke-width="1.35" stroke-linecap="round"/><path d="M9.4 2.5h4.1v4.1M13.3 2.7L7.5 8.5" stroke="currentColor" stroke-width="1.35" stroke-linecap="round" stroke-linejoin="round"/></svg>';
        case 'finder':
          return '<svg width="14.5" height="14.5" viewBox="0 0 16 16" fill="none"><circle cx="7.2" cy="7.2" r="4.5" stroke="currentColor" stroke-width="1.35"/><path d="M10.7 10.7l3 3" stroke="currentColor" stroke-width="1.4" stroke-linecap="round"/></svg>';
        case 'sync':
          return '<svg width="14.5" height="14.5" viewBox="0 0 16 16" fill="none"><path d="M8 2.8v6.8m0 0L5.3 6.9M8 9.6l2.7-2.7M2.8 11.4v1.1a1.1 1.1 0 001.1 1.1h8.2a1.1 1.1 0 001.1-1.1v-1.1" stroke="currentColor" stroke-width="1.35" stroke-linecap="round" stroke-linejoin="round"/></svg>';
        case 'restore':
          return '<svg width="14.5" height="14.5" viewBox="0 0 16 16" fill="none"><path d="M3.2 7.5A4.8 4.8 0 118 12.8a4.7 4.7 0 01-3.3-1.35" stroke="currentColor" stroke-width="1.4" stroke-linecap="round"/><path d="M3.2 4.2v3.3h3.3" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/></svg>';
        case 'trash':
          return '<svg width="14.5" height="14.5" viewBox="0 0 16 16" fill="none"><path d="M3 4.5h10M6 4.5V3.3a.8.8 0 01.8-.8h2.4a.8.8 0 01.8.8v1.2M4.5 4.5l.6 8.3a1 1 0 001 .9h3.8a1 1 0 001-.9l.6-8.3" stroke="currentColor" stroke-width="1.35" stroke-linecap="round" stroke-linejoin="round"/></svg>';
        default:
          return '<svg width="14.5" height="14.5" viewBox="0 0 16 16" fill="none"><circle cx="8" cy="8" r="2.2" fill="currentColor"/></svg>';
      }
    }

    function getVirtualFolderFileIds(kind, key) {
      var list = [];
      if (kind === 'cat') {
        state.files.forEach(function (f) { if (f.category === key) list.push(f); });
      } else if (kind === 'ext') {
        state.files.forEach(function (f) { if (getFileExtKey(f) === key) list.push(f); });
      } else if (kind === 'test') {
        var tc = TEST_CATEGORIES.find(function (t) { return t.name === key; });
        if (tc) {
          state.files.forEach(function (f) { if (matchesTestCategory(f, tc)) list.push(f); });
        }
      }
      return list;
    }

    function openContextMenu(x, y, config, targetEl) {
      if (!els.contextMenu) return;
      closeContextMenu();
      ctxState.kind = config.kind;
      ctxState.payload = config.payload;
      ctxState.targetEl = targetEl || null;
      if (ctxState.targetEl) ctxState.targetEl.classList.add('ctx-target-highlight');

      var headerHtml =
        '<div class="ctx-header">' +
          '<span class="ctx-header-icon">' + config.headerIcon + '</span>' +
          '<div class="ctx-header-meta">' +
            '<div class="ctx-header-title" title="' + escapeHtml(config.title) + '">' + escapeHtml(config.title) + '</div>' +
            '<div class="ctx-header-sub">' + escapeHtml(config.sub) + '</div>' +
          '</div>' +
        '</div>';

      var itemsHtml = config.items.map(function (it) {
        if (it.sep) return '<div class="ctx-sep" role="separator"></div>';
        var cls = 'ctx-item' + (it.cls ? (' ' + it.cls) : '');
        return (
          '<button class="' + cls + '" type="button" role="menuitem" data-ctx-action="' + escapeHtml(it.action) + '">' +
            '<span class="ctx-item-left">' +
              '<span class="ctx-item-icon">' + ctxIconSvg(it.icon) + '</span>' +
              '<span class="ctx-item-label">' + escapeHtml(it.label) + '</span>' +
            '</span>' +
            (it.hint ? ('<span class="ctx-item-hint">' + escapeHtml(it.hint) + '</span>') : '') +
          '</button>'
        );
      }).join('');

      els.contextMenu.innerHTML = headerHtml + itemsHtml;
      els.contextMenu.classList.remove('hidden');

      var rect = els.contextMenu.getBoundingClientRect();
      var pad = 10;
      var posX = x;
      var posY = y;
      if (posX + rect.width + pad > window.innerWidth) {
        posX = Math.max(pad, window.innerWidth - rect.width - pad);
      }
      if (posY + rect.height + pad > window.innerHeight) {
        posY = Math.max(pad, window.innerHeight - rect.height - pad);
      }
      els.contextMenu.style.left = Math.round(posX) + 'px';
      els.contextMenu.style.top = Math.round(posY) + 'px';
    }

    document.addEventListener('contextmenu', function (e) {
      if (!els.contextMenu) return;
      // 忽略输入框/编辑器/弹窗内右键（保留浏览器原生复制粘贴）
      if (e.target.closest('input, textarea, [contenteditable="true"], .modal-window, #vault-context-menu')) {
        closeContextMenu();
        return;
      }

      // 1) 文件项：3D 轮播卡片 / 卡片平铺 / 列表行
      var fileEl = e.target.closest('.ring-card[data-ring-id], .card-3d[data-id], .file-row[data-id]');
      if (fileEl) {
        var fileId = fileEl.getAttribute('data-ring-id') || fileEl.getAttribute('data-id');
        var item = findItemById(fileId);
        if (!item) return;
        e.preventDefault();
        var isTrash = state.view === 'trash' || !!item.deletedAt;
        var selIds = getSelectedIds();
        var isMulti = selIds.length > 1 && !!state.selectedIds[fileId];

        if (isMulti) {
          var selItems = selIds.map(findItemById).filter(Boolean);
          var allStarred = selItems.length > 0 && selItems.every(function (f) { return !!f.starred; });
          openContextMenu(e.clientX, e.clientY, {
            kind: 'files-batch',
            payload: { ids: selIds, isTrash: isTrash, allStarred: allStarred },
            headerIcon: ctxIconSvg('folder-open'),
            title: '已选中 ' + selIds.length + ' 个文件',
            sub: isTrash ? '回收站批量操作' : '批量快捷操作',
            items: isTrash
              ? [
                  { action: 'batch-restore', icon: 'restore', label: '恢复选中文件 (' + selIds.length + ')', cls: 'success' },
                  { sep: true },
                  { action: 'batch-purge', icon: 'trash', label: '彻底删除 (' + selIds.length + ')', cls: 'danger' }
                ]
              : [
                  { action: allStarred ? 'batch-unstar' : 'batch-star', icon: allStarred ? 'star-fill' : 'star', label: allStarred ? '取消全部收藏' : '全部加入收藏', cls: allStarred ? 'is-starred' : '' },
                  { action: 'batch-move', icon: 'move', label: '移动到文件夹…' },
                  { action: 'batch-sync', icon: 'sync', label: '同步到桌面' },
                  { sep: true },
                  { action: 'batch-trash', icon: 'trash', label: '移入回收站 (' + selIds.length + ')', cls: 'danger', hint: 'Del' }
                ]
          }, fileEl);
          return;
        }

        var revealLabel = isWindowsHost() ? '在资源管理器中显示' : '在访达中显示';
        var isAppCtx = isAppItem(item);
        var extUpper = isAppCtx ? 'APP' : ((item.ext || '').replace(/^\./, '').toUpperCase() || 'FILE');
        var fileSub = isAppCtx
          ? ('应用程序' + (item.appVersion ? (' · v' + item.appVersion) : '') + (item.starred ? ' · ★ 已收藏' : ''))
          : (extUpper + ' · ' + formatSize(item.size || 0) + (item.starred ? ' · ★ 已收藏' : ''));
        openContextMenu(e.clientX, e.clientY, {
          kind: 'file',
          payload: { id: item.id, isTrash: isTrash },
          headerIcon: ctxIconSvg(item.starred ? 'star-fill' : (isAppCtx ? 'external' : 'eye')),
          title: item.name,
          sub: isTrash ? ('回收站 · ' + (isAppCtx ? '应用程序' : formatSize(item.size || 0))) : fileSub,
          items: isTrash
            ? [
                { action: 'file-restore', icon: 'restore', label: isAppCtx ? '恢复应用' : '恢复文件', cls: 'success' },
                { sep: true },
                { action: 'file-purge', icon: 'trash', label: '彻底移除', cls: 'danger' }
              ]
            : (isAppCtx
              ? [
                  { action: 'file-open-sys', icon: 'external', label: '启动应用', hint: 'Enter' },
                  { action: 'file-star', icon: item.starred ? 'star-fill' : 'star', label: item.starred ? '取消收藏' : '收藏应用', cls: item.starred ? 'is-starred' : '' },
                  { action: 'file-rename', icon: 'rename', label: '重命名' },
                  { action: 'file-move', icon: 'move', label: '移动到文件夹…' },
                  { sep: true },
                  { action: 'file-reveal', icon: 'finder', label: revealLabel },
                  { sep: true },
                  { action: 'file-trash', icon: 'trash', label: '移入回收站', cls: 'danger', hint: 'Del' }
                ]
              : [
                  { action: 'file-preview', icon: 'eye', label: '打开预览', hint: 'Enter' },
                  { action: 'file-star', icon: item.starred ? 'star-fill' : 'star', label: item.starred ? '取消收藏' : '收藏文件', cls: item.starred ? 'is-starred' : '' },
                  { action: 'file-rename', icon: 'rename', label: '重命名' },
                  { action: 'file-move', icon: 'move', label: '移动到文件夹…' },
                  { sep: true },
                  { action: 'file-open-sys', icon: 'external', label: '系统默认打开' },
                  { action: 'file-reveal', icon: 'finder', label: revealLabel },
                  { action: 'file-sync', icon: 'sync', label: '同步到桌面' },
                  { sep: true },
                  { action: 'file-trash', icon: 'trash', label: '移入回收站', cls: 'danger', hint: 'Del' }
                ])
        }, fileEl);
        return;
      }

      // 2) 自定义嵌套文件夹：首页 3D 卡片 / 侧边栏目录树 / 详情页子文件夹卡片
      var customFolderEl = e.target.closest('.folder-card[data-custom-folder-id], .nested-row[data-custom-folder-id], .subfolder-chip-card[data-open-custom-folder]');
      if (customFolderEl) {
        var folderId = customFolderEl.getAttribute('data-custom-folder-id') || customFolderEl.getAttribute('data-open-custom-folder');
        var fld = getFolderById(folderId);
        if (!fld) return;
        e.preventDefault();
        var fCnt = countFilesInFolderSubtree(fld.id);
        var fKids = getChildFolders(fld.id).length;
        var fSub = fCnt + ' 个文件' + (fKids > 0 ? (' · ' + fKids + ' 个子文件夹') : ' · 自建目录') + (fld.starred ? ' · ★ 已收藏' : '');
        openContextMenu(e.clientX, e.clientY, {
          kind: 'custom-folder',
          payload: { folderId: fld.id },
          headerIcon: miniFolderSvg(fld.color || '#818cf8', fld.name, 16),
          title: fld.name,
          sub: fSub,
          items: [
            { action: 'folder-open', icon: 'folder-open', label: '打开文件夹', hint: 'Enter' },
            { action: 'folder-star', icon: fld.starred ? 'star-fill' : 'star', label: fld.starred ? '取消收藏' : '收藏文件夹', cls: fld.starred ? 'is-starred' : '' },
            { action: 'folder-rename', icon: 'rename', label: '重命名文件夹' },
            { action: 'folder-move', icon: 'move', label: '移动到其他文件夹…' },
            { sep: true },
            { action: 'folder-upload-files', icon: 'upload', label: '上传文件到此目录' },
            { action: 'folder-upload-dir', icon: 'folder-open', label: '上传本地文件夹到此目录' },
            { action: 'folder-new-sub', icon: 'folder-plus', label: '新建子文件夹' },
            { sep: true },
            { action: 'folder-delete', icon: 'trash', label: '删除文件夹', cls: 'danger' }
          ]
        }, customFolderEl);
        return;
      }

      // 3) 自动归类虚拟文件夹：文件类型 / 按后缀名 / 测试专题（首页 3D 卡片 + 侧边栏）
      var virtualEl = e.target.closest('.folder-card[data-cat], .folder-card[data-ext], .folder-card[data-test-cat], .cat-item[data-cat], .cat-item[data-ext], .cat-item[data-test-cat]');
      if (virtualEl) {
        var vKind = virtualEl.hasAttribute('data-cat') ? 'cat' : (virtualEl.hasAttribute('data-ext') ? 'ext' : 'test');
        var vKey = virtualEl.getAttribute(vKind === 'cat' ? 'data-cat' : (vKind === 'ext' ? 'data-ext' : 'data-test-cat'));
        if (!vKey) return;
        e.preventDefault();
        var vFiles = getVirtualFolderFileIds(vKind, vKey);
        var vIds = vFiles.map(function (f) { return f.id; });
        var vAllStarred = vFiles.length > 0 && vFiles.every(function (f) { return !!f.starred; });
        var vTitle = vKind === 'ext' ? (getExtMeta(vKey).displayName) : vKey;
        var vTypeLabel = vKind === 'cat' ? '文件类型自动归类' : (vKind === 'ext' ? '后缀名自动归类' : '测试专题自动归类');
        var vItems = [
          { action: 'vfolder-open', icon: 'folder-open', label: '打开 3D 空间', hint: 'Enter' }
        ];
        if (vIds.length > 0) {
          vItems.push({
            action: vAllStarred ? 'vfolder-unstar-all' : 'vfolder-star-all',
            icon: vAllStarred ? 'star-fill' : 'star',
            label: vAllStarred ? ('取消全部收藏 (' + vIds.length + ')') : ('收藏此分类文件 (' + vIds.length + ')'),
            cls: vAllStarred ? 'is-starred' : ''
          });
          vItems.push({ action: 'vfolder-sync-all', icon: 'sync', label: '同步此分类到桌面' });
        }
        vItems.push({ sep: true });
        vItems.push({ action: 'vfolder-import', icon: 'upload', label: '导入文件到此库' });

        openContextMenu(e.clientX, e.clientY, {
          kind: 'virtual-folder',
          payload: { vKind: vKind, vKey: vKey, ids: vIds },
          headerIcon: ctxIconSvg('folder-open'),
          title: vTitle,
          sub: vIds.length + ' 个文件 · ' + vTypeLabel,
          items: vItems
        }, virtualEl);
        return;
      }

      closeContextMenu();
    });

    if (els.contextMenu) {
      els.contextMenu.addEventListener('click', function (e) {
        var btn = e.target.closest('[data-ctx-action]');
        if (!btn) return;
        e.stopPropagation();
        var action = btn.getAttribute('data-ctx-action');
        var payload = ctxState.payload || {};
        closeContextMenu();

        if (action === 'file-preview') openPreview(payload.id, true);
        else if (action === 'file-star') toggleStar(payload.id);
        else if (action === 'file-rename') openRenameModal(payload.id);
        else if (action === 'file-move') openMoveModal([payload.id]);
        else if (action === 'file-open-sys') openWithSystem(payload.id);
        else if (action === 'file-reveal') revealInFinder(payload.id);
        else if (action === 'file-sync') openSyncModal([payload.id]);
        else if (action === 'file-trash') moveToTrash([payload.id]);
        else if (action === 'file-restore') restoreFromTrash([payload.id]);
        else if (action === 'file-purge') purgeItems([payload.id]);
        else if (action === 'batch-star') batchSetStar(payload.ids, true);
        else if (action === 'batch-unstar') batchSetStar(payload.ids, false);
        else if (action === 'batch-move') openMoveModal(payload.ids);
        else if (action === 'batch-sync') openSyncModal(payload.ids);
        else if (action === 'batch-trash') moveToTrash(payload.ids);
        else if (action === 'batch-restore') restoreFromTrash(payload.ids);
        else if (action === 'batch-purge') purgeItems(payload.ids);
        else if (action === 'folder-open') enterFolderPage('custom', payload.folderId);
        else if (action === 'folder-star') toggleFolderStar(payload.folderId);
        else if (action === 'folder-rename') openRenameFolderModal(payload.folderId);
        else if (action === 'folder-move') openMoveFolderModal(payload.folderId);
        else if (action === 'folder-upload-files') triggerPicker(payload.folderId);
        else if (action === 'folder-upload-dir') triggerFolderPicker(payload.folderId);
        else if (action === 'folder-new-sub') openCreateFolderModal(payload.folderId);
        else if (action === 'folder-delete') deleteCustomFolder(payload.folderId);
        else if (action === 'vfolder-open') {
          if (payload.vKind === 'cat') handleCategorySelect(payload.vKey);
          else if (payload.vKind === 'ext') handleExtSelect(payload.vKey);
          else handleTestCategorySelect(payload.vKey);
        }
        else if (action === 'vfolder-star-all') batchSetStar(payload.ids, true);
        else if (action === 'vfolder-unstar-all') batchSetStar(payload.ids, false);
        else if (action === 'vfolder-sync-all') openSyncModal(payload.ids);
        else if (action === 'vfolder-import') triggerPicker();
      });
    }

    document.addEventListener('pointerdown', function (e) {
      if (els.contextMenu && !els.contextMenu.classList.contains('hidden')) {
        if (!els.contextMenu.contains(e.target)) closeContextMenu();
      }
    });
    window.addEventListener('resize', closeContextMenu);
    window.addEventListener('blur', closeContextMenu);
    var mainScrollerForCtx = document.querySelector('.content-scroll');
    if (mainScrollerForCtx) mainScrollerForCtx.addEventListener('scroll', closeContextMenu, { passive: true });
    if (els.sidebar) els.sidebar.addEventListener('scroll', closeContextMenu, { passive: true });

    document.addEventListener('keydown', function (e) {
      var mod = e.metaKey || e.ctrlKey;
      var keyLower = (e.key || '').toLowerCase();

      if (mod && keyLower === 's') {
        if (state.editMode && !els.previewModal.classList.contains('hidden')) {
          e.preventDefault();
          saveCurrentEdit();
        }
        return;
      }

      if (e.key === 'Escape') {
        if (els.contextMenu && !els.contextMenu.classList.contains('hidden')) return closeContextMenu();
        if (els.sortDropdown.classList.contains('open')) return closeSortDropdown();
        if (!els.confirmModal.classList.contains('hidden')) return closeConfirm();
        if (!els.linkModal.classList.contains('hidden')) return closeLinkModal();
        if (els.organizeModal && !els.organizeModal.classList.contains('hidden')) return closeOrganizeModal();
        if (!els.folderModal.classList.contains('hidden')) return closeFolderModal();
        if (!els.moveModal.classList.contains('hidden')) return closeMoveModal();
        if (!els.renameModal.classList.contains('hidden')) return closeRenameModal();
        if (!els.syncModal.classList.contains('hidden')) return closeSyncModal();
        if (!els.searchModal.classList.contains('hidden')) return closeSearchModal();
        if (!els.desktopModal.classList.contains('hidden')) return closeDesktopModal();
        if (!els.previewModal.classList.contains('hidden')) return closePreview();
        if (getSelectedIds().length > 0) return clearSelection();
        if (state.search) {
          state.search = '';
          els.mainSearch.value = '';
          els.btnClearSearch.classList.add('hidden');
          renderAll();
          return;
        }
        if (state.folderPage) return exitFolderPage();
        return;
      }

      // ⌘K 随时呼出/关闭全屏模糊搜索工作台
      if (mod && keyLower === 'k') {
        e.preventDefault();
        if (!els.searchModal.classList.contains('hidden')) {
          closeSearchModal();
        } else {
          openSearchModal();
        }
        return;
      }

      if (!els.searchModal.classList.contains('hidden')) {
        return;
      }

      if (!els.previewModal.classList.contains('hidden')) {
        if (!isEditableTarget(e.target) && !state.editMode) {
          if (e.key === 'ArrowLeft') {
            var prevIdx = getPreviewIndex();
            if (prevIdx > 0) openPreview(state.filtered[prevIdx - 1].id);
          } else if (e.key === 'ArrowRight') {
            var nextIdx = getPreviewIndex();
            if (nextIdx >= 0 && nextIdx < state.filtered.length - 1) openPreview(state.filtered[nextIdx + 1].id);
          }
        }
        return;
      }

      var anyModalOpen =
        !els.desktopModal.classList.contains('hidden') ||
        !els.syncModal.classList.contains('hidden') ||
        !els.renameModal.classList.contains('hidden') ||
        !els.folderModal.classList.contains('hidden') ||
        !els.moveModal.classList.contains('hidden') ||
        !els.linkModal.classList.contains('hidden') ||
        !els.confirmModal.classList.contains('hidden');
      if (anyModalOpen) return;

      if (mod && e.key === '\\') {
        e.preventDefault();
        applySidebarCollapsed(!document.body.classList.contains('sidebar-collapsed'));
        return;
      }

      if (mod && keyLower === 'i') {
        e.preventDefault();
        triggerPicker();
        return;
      }

      if (isEditableTarget(e.target)) return;

      // 3D 环形轮播下，← → 左右键直接旋转圆环
      if (isRingViewActive() && state.filtered.length > 1) {
        if (e.key === 'ArrowLeft') {
          e.preventDefault();
          stepRing(-1);
          return;
        }
        if (e.key === 'ArrowRight') {
          e.preventDefault();
          stepRing(1);
          return;
        }
      }

      if (mod && keyLower === 'a') {
        e.preventDefault();
        state.filtered.forEach(function (f) { state.selectedIds[f.id] = true; });
        syncRowSelectionClasses();
        renderBatchBar();
        return;
      }

      if (e.key === 'Delete' || e.key === 'Backspace') {
        var sel = getSelectedIds();
        if (sel.length > 0) {
          e.preventDefault();
          if (state.view === 'trash') purgeItems(sel);
          else moveToTrash(sel);
        }
      }
    });

    window.addEventListener('beforeunload', function (e) {
      if (state.editMode && state.editorDirty) {
        e.preventDefault();
        e.returnValue = '';
      }
    });

    if (els.btnUploadFxClose) {
      els.btnUploadFxClose.addEventListener('click', function () {
        uploadFxDismissed = true;
        els.dropOverlay.classList.remove('is-uploading', 'is-done', 'is-dragging');
        els.dropOverlay.classList.add('hidden');
      });
    }

    window.addEventListener('dragenter', function (e) {
      if (state.draggingFolderId) return;
      if (!e.dataTransfer || Array.prototype.indexOf.call(e.dataTransfer.types || [], 'Files') === -1) return;
      e.preventDefault();
      state.dragDepth++;
      if (state.dragDepth === 1) {
        if (state.folderPage && state.folderPage.kind === 'custom') {
          var fullPath = getFolderAncestors(state.folderPage.id).map(function (a) { return a.name; }).join(' / ');
          showUploadFxDrag('释放以导入到「' + (fullPath || state.folderPage.name) + '」', '支持同时拖入文件或整个嵌套文件夹，自动保留目录结构');
        } else {
          showUploadFxDrag('释放以导入到 Vault 文件库', '支持单文件、多文件与嵌套文件夹拖拽导入（原文件不受影响）');
        }
      }
    });
    window.addEventListener('dragover', function (e) {
      if (state.draggingFolderId) return;
      if (!e.dataTransfer || Array.prototype.indexOf.call(e.dataTransfer.types || [], 'Files') === -1) return;
      e.preventDefault();
    });
    window.addEventListener('dragleave', function (e) {
      if (state.draggingFolderId) return;
      if (state.dragDepth > 0) state.dragDepth--;
      if (state.dragDepth === 0) hideUploadFxDrag();
    });
    window.addEventListener('dragend', function () {
      if (state.draggingFolderId) clearFolderDragState();
      if (state.dragDepth > 0) {
        state.dragDepth = 0;
        hideUploadFxDrag();
      }
    });
    window.addEventListener('drop', function (e) {
      e.preventDefault();
      state.dragDepth = 0;
      hideUploadFxDrag();
      if (state.draggingFolderId) {
        clearFolderDragState();
        return;
      }
      if (!e.dataTransfer) return;
      extractDroppedFiles(e.dataTransfer).then(function (files) {
        uploadFileList(files);
      });
    });
  }

  // ==================== Apple 宣传片大片级开屏动画控制器 ====================
  var splashState = { active: false, raf: 0, timers: [] };

  function runVaultSplash(forcePlay) {
    var overlay = document.getElementById('vault-splash');
    if (!overlay) return;
    var qs = window.location.search || '';
    var forcedByUrl = /[?&](app|splash)=1\b/.test(qs);
    var alreadyShown = false;
    try { alreadyShown = sessionStorage.getItem('vault_splash_shown') === '1'; } catch (_) {}

    if (!forcePlay && !forcedByUrl && alreadyShown) {
      overlay.classList.add('hidden');
      document.documentElement.classList.remove('splash-active');
      return;
    }

    try { sessionStorage.setItem('vault_splash_shown', '1'); } catch (_) {}

    stopSplashInternal(true);
    splashState.active = true;
    document.documentElement.classList.add('splash-active');
    overlay.classList.remove('hidden', 'is-exiting');
    overlay.setAttribute('aria-hidden', 'false');

    // 重播时重装舞台与光学层以重新播放全部 Apple Keynote 级关键帧
    if (forcePlay) {
      ['.vsp-anamorphic-flare', '.vsp-horizon-beam', '.vsp-cinema-stage'].forEach(function (sel) {
        var el = overlay.querySelector(sel);
        if (el) {
          var clone = el.cloneNode(true);
          el.parentNode.replaceChild(clone, el);
        }
      });
    }

    var textEl = document.getElementById('splash-status-text');
    var canvas = document.getElementById('vsp-cinema-canvas');

    // Apple Event 级体积天幕流光与柔和呼吸光弧（纯 60/120fps Canvas，零噪点零廉价粒子）
    if (canvas && canvas.getContext) {
      var ctx = canvas.getContext('2d');
      var dpr = Math.min(window.devicePixelRatio || 1, 2);
      var w = window.innerWidth;
      var h = window.innerHeight;
      canvas.width = Math.floor(w * dpr);
      canvas.height = Math.floor(h * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

      var isLight = document.documentElement.getAttribute('data-theme') === 'light';
      var startTs = performance.now();
      var renderCinema = function (now) {
        if (!splashState.active) return;
        var t = (now - startTs) / 1000;
        var bloom = Math.min(1, t / 0.95);
        var easeBloom = 1 - Math.pow(1 - bloom, 3);
        ctx.clearRect(0, 0, w, h);

        var cx = w * 0.5;
        var cy = h * 0.41;
        var driftX = Math.sin(t * 0.7) * Math.min(72, w * 0.05);
        var driftY = Math.cos(t * 0.55) * 18;
        var maxR = Math.max(w, h) * 0.68;

        // 主体积顶光（铂金银白 + 极克制钛冷蓝光幕）
        var mainGrad = ctx.createRadialGradient(
          cx + driftX * 0.45, cy + driftY, 16,
          cx, cy, maxR * (0.62 + easeBloom * 0.24)
        );
        if (isLight) {
          mainGrad.addColorStop(0, 'rgba(15, 23, 42, ' + (0.055 * easeBloom).toFixed(4) + ')');
          mainGrad.addColorStop(0.38, 'rgba(100, 116, 139, ' + (0.032 * easeBloom).toFixed(4) + ')');
          mainGrad.addColorStop(1, 'rgba(251, 251, 253, 0)');
        } else {
          mainGrad.addColorStop(0, 'rgba(226, 232, 240, ' + (0.145 * easeBloom).toFixed(4) + ')');
          mainGrad.addColorStop(0.26, 'rgba(148, 163, 184, ' + (0.075 * easeBloom).toFixed(4) + ')');
          mainGrad.addColorStop(0.56, 'rgba(99, 102, 241, ' + (0.032 * easeBloom).toFixed(4) + ')');
          mainGrad.addColorStop(1, 'rgba(0, 0, 0, 0)');
        }
        ctx.fillStyle = mainGrad;
        ctx.fillRect(0, 0, w, h);

        // 缓慢滑过的 Apple 硬件大片式广角光带
        var sweepProg = Math.min(1, Math.max(0, (t - 0.15) / 2.2));
        var sweepX = w * (0.18 + sweepProg * 0.64);
        var sheenGrad = ctx.createRadialGradient(
          sweepX, cy - h * 0.08, 8,
          sweepX, cy, maxR * 0.44
        );
        var sheenAlpha = Math.sin(sweepProg * Math.PI) * (isLight ? 0.045 : 0.085);
        if (sheenAlpha > 0.002) {
          sheenGrad.addColorStop(0, isLight
            ? ('rgba(51, 65, 85, ' + sheenAlpha.toFixed(4) + ')')
            : ('rgba(255, 255, 255, ' + sheenAlpha.toFixed(4) + ')'));
          sheenGrad.addColorStop(1, 'rgba(0, 0, 0, 0)');
          ctx.fillStyle = sheenGrad;
          ctx.fillRect(0, 0, w, h);
        }

        splashState.raf = requestAnimationFrame(renderCinema);
      };
      splashState.raf = requestAnimationFrame(renderCinema);
    }

    // 实时同步库文件数量到 Keynote 副标（使用真实 state.files 计数）
    var metaTimer = setTimeout(function () {
      if (!splashState.active || !textEl) return;
      var liveCount = (state.files && state.files.length) ? state.files.length : 0;
      if (liveCount > 0) {
        textEl.textContent = liveCount + ' 个本地资产 · 空间文件库已就绪';
      }
    }, 980);
    splashState.timers.push(metaTimer);

    // 约 2.75 秒后执行极顺滑镜头推进转场进入工作区
    var exitTimer = setTimeout(finishVaultSplash, 2750);
    splashState.timers.push(exitTimer);

    var onSkipClick = function () { finishVaultSplash(); };
    var onSkipKey = function (ev) {
      if (ev.key === 'Escape' || ev.key === ' ' || ev.key === 'Enter') {
        finishVaultSplash();
      }
    };
    overlay.onclick = onSkipClick;
    window.addEventListener('keydown', onSkipKey, { once: true });
    splashState.cleanupKey = function () { window.removeEventListener('keydown', onSkipKey); };
  }

  function stopSplashInternal(silent) {
    splashState.active = false;
    if (splashState.raf) { cancelAnimationFrame(splashState.raf); splashState.raf = 0; }
    if (splashState.timers && splashState.timers.length) {
      splashState.timers.forEach(function (t) { clearTimeout(t); });
      splashState.timers = [];
    }
    if (splashState.cleanupKey) {
      splashState.cleanupKey();
      splashState.cleanupKey = null;
    }
    if (!silent) {
      document.documentElement.classList.remove('splash-active');
    }
  }

  function finishVaultSplash() {
    var overlay = document.getElementById('vault-splash');
    if (!overlay || overlay.classList.contains('is-exiting') || overlay.classList.contains('hidden')) return;
    stopSplashInternal(false);
    overlay.classList.add('is-exiting');
    var appShell = document.getElementById('app');
    if (appShell) {
      appShell.classList.remove('splash-entering');
      void appShell.offsetWidth;
      appShell.classList.add('splash-entering');
    }
    setTimeout(function () {
      overlay.classList.add('hidden');
      overlay.classList.remove('is-exiting');
      if (appShell) appShell.classList.remove('splash-entering');
      // 立即释放全屏 Retina Canvas 后备缓冲（省下约 15–20MB GPU/RAM）
      var splashCanvas = document.getElementById('vsp-cinema-canvas');
      if (splashCanvas) {
        splashCanvas.width = 0;
        splashCanvas.height = 0;
      }
    }, 720);
  }

  // 点击左上角 VF 徽章可随时重播科技开屏动画
  var brandBadgeEl = document.querySelector('.brand-badge');
  if (brandBadgeEl) {
    brandBadgeEl.title = '点击重播启动开屏动画';
    brandBadgeEl.addEventListener('click', function () {
      runVaultSplash(true);
    });
  }

  // ==================== macOS 无外框桌面窗口拖拽与双击缩放桥接 ====================
  (function initMacWindowBridge() {
    var handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.vaultWindow;
    if (!handler) return;
    document.documentElement.classList.add('mac-app');

    function isInteractiveEl(node) {
      return !!(node && node.closest && node.closest('button, a, input, textarea, select, [role="button"], .custom-select, .search-box, .brand-badge'));
    }

    // 顶部 44px 交通灯与悬浮侧栏上方空白带 + 主顶栏空白区 + 独立预览窗标题栏：按住拖动窗口，双击缩放最大化
    document.addEventListener('mousedown', function (e) {
      if (e.button !== 0 || isInteractiveEl(e.target)) return;
      var inTopbar = e.target && e.target.closest && e.target.closest('.topbar');
      var inTopStrip = e.clientY <= 44;
      var inStandaloneHeader = standalonePreviewId && e.target && e.target.closest && e.target.closest('#preview-modal .modal-header');
      if (inTopbar || inTopStrip || inStandaloneHeader) {
        try { handler.postMessage('drag'); } catch (_) {}
      }
    });

    document.addEventListener('dblclick', function (e) {
      if (isInteractiveEl(e.target)) return;
      var inTopbar = e.target && e.target.closest && e.target.closest('.topbar');
      var inTopStrip = e.clientY <= 44;
      var inStandaloneHeader = standalonePreviewId && e.target && e.target.closest && e.target.closest('#preview-modal .modal-header');
      if (inTopbar || inTopStrip || inStandaloneHeader) {
        try { handler.postMessage('zoom'); } catch (_) {}
      }
    });
  })();

  // ==================== 独立单文件预览模式（从桌面小组件/菜单栏直达 Vault 预览页，不打开 3D 主界面） ====================
  var standalonePreviewId = '';
  try {
    standalonePreviewId = (new URLSearchParams(window.location.search).get('standalonePreview') || '').trim();
  } catch (_) {}
  if (standalonePreviewId) {
    document.documentElement.classList.add('vault-standalone-preview');
  }

  window.vaultOpenStandalonePreview = function (targetId) {
    if (!targetId) return;
    standalonePreviewId = String(targetId);
    document.documentElement.classList.add('vault-standalone-preview');
    var existing = findItemById(standalonePreviewId);
    if (existing) {
      openPreview(standalonePreviewId, true);
    } else {
      loadData(true).then(function () {
        openPreview(standalonePreviewId, true);
      });
    }
  };

  // ==================== 启动初始化 ====================
  if (!standalonePreviewId) {
    runVaultSplash(false);
  }
  bindEvents();
  loadData();
})();
