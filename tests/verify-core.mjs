#!/usr/bin/env node
/**
 * 礼记·人情簿（HarmonyOS NEXT API 12+）零依赖自动化验证脚本
 * 1. 工程配置、资源引用（$string/$color/$media/$profile）、页面路由与卡片路径完整性校验
 * 2. 全部 .ets 文件相对路径、大小写敏感及循环依赖检查
 * 3. ArkTS 严格模式静态规则审计（禁 any/unknown/解构/for..in/对象展开/delete/catch 类型标注 等）
 * 4. 编译并运行核心纯业务 .ets 模块（农历、中文大写金额、SHA-256、JSON/CSV 编解码、统计引擎）单元测试
 */

import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ROOT = path.resolve(__dirname, '..');
const ENTRY_MAIN = path.join(ROOT, 'entry', 'src', 'main');
const ETS_ROOT = path.join(ENTRY_MAIN, 'ets');

let passedChecks = 0;
const failures = [];

function check(name, fn) {
  try {
    fn();
    passedChecks++;
    console.log(`  [PASS] ${name}`);
  } catch (err) {
    failures.push({ name, error: err instanceof Error ? err.message : String(err) });
    console.error(`  [FAIL] ${name}: ${err instanceof Error ? err.message : String(err)}`);
  }
}

function readJson5(filePath) {
  const raw = fs.readFileSync(filePath, 'utf8');
  // Strip single-line and multi-line comments outside strings carefully
  const cleaned = raw
    .replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/(^|\s)\/\/.*$/gm, '$1')
    .replace(/,\s*([}\]])/g, '$1');
  return JSON.parse(cleaned);
}

function walkFiles(dir, extFilter) {
  const results = [];
  if (!fs.existsSync(dir)) {
    return results;
  }
  const entries = fs.readdirSync(dir, { withFileTypes: true });
  for (const entry of entries) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      results.push(...walkFiles(full, extFilter));
    } else if (!extFilter || extFilter.some((ext) => entry.name.endsWith(ext))) {
      results.push(full);
    }
  }
  return results;
}

console.log('\n=== 1. HarmonyOS NEXT 工程配置与资源完整性校验 ===');

const jsonFiles = [
  'build-profile.json5',
  'oh-package.json5',
  'code-linter.json5',
  'hvigor/hvigor-config.json5',
  'AppScope/app.json5',
  'AppScope/resources/base/element/string.json',
  'AppScope/resources/base/media/layered_image.json',
  'entry/build-profile.json5',
  'entry/oh-package.json5',
  'entry/src/main/module.json5',
  'entry/src/main/resources/base/element/color.json',
  'entry/src/main/resources/base/element/string.json',
  'entry/src/main/resources/base/media/layered_image.json',
  'entry/src/main/resources/base/profile/main_pages.json',
  'entry/src/main/resources/base/profile/form_config.json',
  'entry/src/main/resources/base/profile/backup_config.json',
  'entry/src/ohosTest/module.json5'
];

const parsedConfigs = new Map();
for (const rel of jsonFiles) {
  check(`JSON/JSON5 语法合法: ${rel}`, () => {
    const full = path.join(ROOT, rel);
    assert.ok(fs.existsSync(full), `文件不存在: ${rel}`);
    parsedConfigs.set(rel, readJson5(full));
  });
}

check('AppScope 与 entry 资源引用全部存在 ($string/$color/$media/$profile)', () => {
  const appStrings = new Set(parsedConfigs.get('AppScope/resources/base/element/string.json').string.map((x) => x.name));
  const entryStrings = new Set(parsedConfigs.get('entry/src/main/resources/base/element/string.json').string.map((x) => x.name));
  const entryColors = new Set(parsedConfigs.get('entry/src/main/resources/base/element/color.json').color.map((x) => x.name));

  const appMediaDir = path.join(ROOT, 'AppScope/resources/base/media');
  const entryMediaDir = path.join(ENTRY_MAIN, 'resources/base/media');
  const entryProfileDir = path.join(ENTRY_MAIN, 'resources/base/profile');

  const mediaBasenames = new Set([
    ...fs.readdirSync(appMediaDir).map((f) => path.parse(f).name),
    ...fs.readdirSync(entryMediaDir).map((f) => path.parse(f).name)
  ]);
  const profileBasenames = new Set(
    fs.readdirSync(entryProfileDir).map((f) => path.parse(f).name)
  );

  const checkRef = (ref, scope) => {
    if (typeof ref !== 'string' || !ref.startsWith('$')) return;
    const [kind, name] = ref.slice(1).split(':');
    if (kind === 'string') {
      const ok = scope === 'app' ? appStrings.has(name) : (entryStrings.has(name) || appStrings.has(name));
      assert.ok(ok, `未定义的字符串资源: ${ref}`);
    } else if (kind === 'color') {
      assert.ok(entryColors.has(name), `未定义的颜色资源: ${ref}`);
    } else if (kind === 'media') {
      assert.ok(mediaBasenames.has(name), `未定义的媒体资源: ${ref}`);
    } else if (kind === 'profile') {
      assert.ok(profileBasenames.has(name), `未定义的 profile 资源: ${ref}`);
    }
  };

  const scanObj = (obj, scope) => {
    if (typeof obj === 'string') checkRef(obj, scope);
    else if (Array.isArray(obj)) obj.forEach((v) => scanObj(v, scope));
    else if (obj && typeof obj === 'object') Object.values(obj).forEach((v) => scanObj(v, scope));
  };

  scanObj(parsedConfigs.get('AppScope/app.json5'), 'app');
  scanObj(parsedConfigs.get('entry/src/main/module.json5'), 'entry');
  scanObj(parsedConfigs.get('entry/src/main/resources/base/profile/form_config.json'), 'entry');
});

check('module.json5 Ability / ExtensionAbility 源码文件与 main_pages.json 全部匹配', () => {
  const mod = parsedConfigs.get('entry/src/main/module.json5').module;
  for (const ab of mod.abilities) {
    const abs = path.resolve(ENTRY_MAIN, ab.srcEntry);
    assert.ok(fs.existsSync(abs), `Ability 文件缺失: ${ab.srcEntry}`);
  }
  for (const ext of mod.extensionAbilities) {
    const abs = path.resolve(ENTRY_MAIN, ext.srcEntry);
    assert.ok(fs.existsSync(abs), `ExtensionAbility 文件缺失: ${ext.srcEntry}`);
  }
  const pages = parsedConfigs.get('entry/src/main/resources/base/profile/main_pages.json').src;
  for (const p of pages) {
    const abs = path.join(ETS_ROOT, `${p}.ets`);
    assert.ok(fs.existsSync(abs), `main_pages.json 声明的页面不存在: ${p}.ets`);
  }
  const forms = parsedConfigs.get('entry/src/main/resources/base/profile/form_config.json').forms;
  for (const f of forms) {
    const abs = path.resolve(ENTRY_MAIN, f.src);
    assert.ok(fs.existsSync(abs), `form_config.json 声明的卡片文件不存在: ${f.src}`);
  }
});

console.log('\n=== 2. ArkTS 模块依赖、路由与严格模式静态审计 ===');

const allEtsFiles = walkFiles(path.join(ROOT, 'entry', 'src'), ['.ets']);
const mainPagesSet = new Set(parsedConfigs.get('entry/src/main/resources/base/profile/main_pages.json').src);

check(`扫描全部 ${allEtsFiles.length} 个 .ets 文件的相对导入与大小写一致性`, () => {
  const importRegex = /from\s+['"](\.[^'"]+)['"]/g;
  const graph = new Map();

  for (const file of allEtsFiles) {
    const content = fs.readFileSync(file, 'utf8');
    const deps = [];
    let match;
    while ((match = importRegex.exec(content)) !== null) {
      const spec = match[1];
      const base = path.resolve(path.dirname(file), spec);
      const target = base.endsWith('.ets') ? base : `${base}.ets`;
      assert.ok(fs.existsSync(target), `导入路径不存在: ${path.relative(ROOT, file)} -> ${spec}`);
      // Verify exact filename casing
      const actualNames = fs.readdirSync(path.dirname(target));
      assert.ok(
        actualNames.includes(path.basename(target)),
        `导入大小写不匹配: ${path.relative(ROOT, file)} -> ${spec}`
      );
      deps.push(target);
    }
    graph.set(file, deps);
  }

  // Cycle detection via DFS
  const visiting = new Set();
  const visited = new Set();
  const dfs = (node, trail) => {
    if (visiting.has(node)) {
      throw new Error(`发现循环依赖: ${[...trail, node].map((n) => path.relative(ROOT, n)).join(' -> ')}`);
    }
    if (visited.has(node)) return;
    visiting.add(node);
    for (const next of graph.get(node) || []) {
      dfs(next, [...trail, node]);
    }
    visiting.delete(node);
    visited.add(node);
  };
  for (const file of allEtsFiles) {
    dfs(file, []);
  }
});

check('全部页面路由跳转（UiHelper.pushUrl / router.pushUrl）均已在 main_pages.json 注册', () => {
  const routerRegex = /(?:url:\s*|UiHelper\.pushUrl\(\s*[^,]+,\s*)['"](pages\/[^'"]+)['"]/g;
  let routeCount = 0;
  for (const file of allEtsFiles) {
    const content = fs.readFileSync(file, 'utf8');
    let m;
    while ((m = routerRegex.exec(content)) !== null) {
      routeCount++;
      assert.ok(
        mainPagesSet.has(m[1]),
        `页面未在 main_pages.json 中注册: ${m[1]} (引用于 ${path.relative(ROOT, file)})`
      );
    }
  }
  assert.ok(routeCount >= 10, `预期至少扫描到 10 处页面路由跳转，实际 ${routeCount}`);
});

check('ArkTS 严格模式语法规则静态审计（禁 any/unknown/var/delete/解构/对象展开/catch 显式类型/@ts-ignore）', () => {
  const bannedRules = [
    { name: 'arkts-no-any', regex: /:\s*any\b|\bas\s+any\b|<any>/ },
    { name: 'arkts-no-unknown', regex: /:\s*unknown\b|\bas\s+unknown\b|<unknown>/ },
    { name: 'arkts-no-var', regex: /\bvar\s+\w+/ },
    { name: 'arkts-no-delete', regex: /\bdelete\s+[A-Za-z_]/ },
    { name: 'arkts-no-for-in', regex: /\bfor\s*\([^)]*\bin\b/ },
    { name: 'arkts-no-ts-suppress', regex: /@ts-ignore|@ts-nocheck|@ts-expect-error/ },
    { name: 'arkts-no-typed-catch', regex: /\bcatch\s*\(\s*\w+\s*:/ },
    { name: 'arkts-no-destructure-decl', regex: /\b(?:const|let)\s*(?:\{[^}]+\}|\[[^\]]+\])\s*=/ },
    { name: 'arkts-no-obj-spread', regex: /\{\s*\.\.\.\w+/ },
    { name: 'arkts-no-untyped-obj-literal', regex: /\b(?:const|let)\s+\w+\s*=\s*\{/ },
    { name: 'arkts-no-untyped-empty-arr', regex: /\b(?:const|let)\s+\w+\s*=\s*\[\s*\]/ }
  ];

  const violations = [];
  for (const file of allEtsFiles) {
    const lines = fs.readFileSync(file, 'utf8').split('\n');
    for (let idx = 0; idx < lines.length; idx++) {
      const stripped = lines[idx].replace(/\/\/.*$/, '');
      if (stripped.trim().startsWith('*') || stripped.trim().startsWith('/*')) continue;
      for (const rule of bannedRules) {
        if (rule.regex.test(stripped)) {
          violations.push(`${path.relative(ROOT, file)}:${idx + 1} [${rule.name}] ${stripped.trim()}`);
        }
      }
    }
  }
  assert.equal(violations.length, 0, `存在 ArkTS 严格模式违规:\n${violations.join('\n')}`);
});

check('GiftWidgetCard.ets 遵循 ArkTS 服务卡片隔离约束（无外部模块导入、强类型 postCardAction 参数）', () => {
  const cardPath = path.join(ETS_ROOT, 'widget/pages/GiftWidgetCard.ets');
  const content = fs.readFileSync(cardPath, 'utf8');
  assert.ok(!/^\s*import\s+/m.test(content), 'GiftWidgetCard.ets 不应导入外部模块，确保桌面卡片沙箱安全');
  assert.ok(content.includes('postCardAction'), 'GiftWidgetCard.ets 应支持 postCardAction 交互');
  assert.ok(
    !/postCardAction\s*\(\s*this\s*,\s*\{/.test(content),
    'postCardAction 不应直接传入无类型对象字面量（会触发 arkts-no-untyped-obj-literals）'
  );
});

check('GiftBackupExtensionAbility 注册配置与隔离进程约束完整（手机克隆/系统云备份安全合规）', () => {
  const mod = parsedConfigs.get('entry/src/main/module.json5').module;
  const backupExt = (mod.extensionAbilities || []).find((e) => e.name === 'GiftBackupExtensionAbility');
  assert.ok(backupExt, 'module.json5 缺少 GiftBackupExtensionAbility 注册');
  assert.equal(backupExt.type, 'backup', 'GiftBackupExtensionAbility type 必须为 backup');
  assert.equal(backupExt.exported, false, 'GiftBackupExtensionAbility exported 应为 false');
  const meta = (backupExt.metadata || []).find((m) => m.name === 'ohos.extension.backup');
  assert.ok(meta && meta.resource === '$profile:backup_config', '缺少 ohos.extension.backup -> $profile:backup_config 元数据');

  const backupCfg = parsedConfigs.get('entry/src/main/resources/base/profile/backup_config.json');
  assert.equal(backupCfg.allowToBackupRestore, true, 'backup_config.json allowToBackupRestore 必须为 true');

  const srcPath = path.join(ETS_ROOT, 'entrybackupability/GiftBackupExtensionAbility.ets');
  const content = fs.readFileSync(srcPath, 'utf8');
  assert.ok(/extends\s+BackupExtensionAbility\b/.test(content), '必须继承 BackupExtensionAbility');
  assert.ok(/async\s+onBackupEx\s*\(/.test(content), '必须实现 async onBackupEx');
  assert.ok(/async\s+onRestoreEx\s*\(/.test(content), '必须实现 async onRestoreEx');
  assert.ok(content.includes("type: 'ErrorInfo'"), 'onBackupEx/onRestoreEx 必须返回结构化 ErrorInfo JSON');

  const forbiddenKits = [
    '@kit.BackgroundTasksKit',
    'reminderAgentManager',
    '@kit.UserAuthenticationKit',
    '@kit.FormKit',
    '@kit.ArkUI',
    '@kit.NotificationKit'
  ];
  for (const kit of forbiddenKits) {
    assert.ok(!content.includes(kit), `GiftBackupExtensionAbility 禁止依赖隔离进程黑名单模块: ${kit}`);
  }
});

check('全部 @Entry 组件 build() 仅包含单一根容器（禁止顶层 if/ForEach）', () => {
  const allowedRoots = new Set(['Column', 'Row', 'Stack', 'Flex', 'RelativeContainer', 'Navigation', 'Scroll', 'List']);
  const badEntries = [];
  for (const file of allEtsFiles) {
    const content = fs.readFileSync(file, 'utf8');
    if (!/@Entry\b/.test(content)) continue;
    const buildMatch = /\bbuild\s*\(\s*\)\s*\{\s*(?:\/\/[^\n]*\n\s*|\/\*[\s\S]*?\*\/\s*)*([A-Za-z_]\w*)/.exec(content);
    if (!buildMatch || !allowedRoots.has(buildMatch[1])) {
      badEntries.push(`${path.relative(ROOT, file)} -> 顶层节点为 ${buildMatch ? buildMatch[1] : '<未识别>'}`);
    }
  }
  assert.equal(badEntries.length, 0, `@Entry 组件 build() 根节点必须为单一容器:\n${badEntries.join('\n')}`);
});

check('全部 @Component struct 属性名不与 CustomComponent/CommonAttribute 内置方法冲突（防 10505001 错误）', () => {
  const reservedNames = new Set([
    'direction', 'width', 'height', 'size', 'padding', 'margin', 'opacity', 'scale', 'rotate',
    'offset', 'position', 'visibility', 'enabled', 'id', 'key', 'zIndex', 'backgroundColor',
    'border', 'borderRadius', 'clip', 'mask', 'shadow', 'stateStyles', 'transition', 'animation',
    'align', 'alignSelf', 'layoutWeight', 'constraintSize', 'focusable', 'hitTestBehavior',
    'aspectRatio', 'flexGrow', 'flexShrink', 'flexBasis', 'displayPriority', 'backgroundImage',
    'linearGradient', 'radialGradient', 'blur', 'backdropBlur', 'gesture', 'priorityGesture',
    'parallelGesture', 'onClick', 'onTouch', 'onAppear', 'onDisappear', 'onAreaChange',
    'getUIContext', 'getUniqueId'
  ]);
  const collisions = [];
  for (const file of allEtsFiles) {
    const content = fs.readFileSync(file, 'utf8');
    if (!/@Component\b/.test(content)) continue;
    const structMatch = /struct\s+(\w+)\s*\{/.exec(content);
    if (!structMatch) continue;
    const structName = structMatch[1];
    const bodyStart = structMatch.index + structMatch[0].length;
    const bodyLines = content.slice(bodyStart).split('\n');
    let depth = 1;
    for (let i = 0; i < bodyLines.length; i++) {
      const rawLine = bodyLines[i];
      const line = rawLine.replace(/\/\/.*$/, '').trim();
      if (depth === 1 && line.length > 0) {
        // Match struct field declarations at top brace depth (decorated or plain fields, excluding methods)
        const fieldMatch = /^(?:(?:@\w+(?:\([^)]*\))?\s+)*(?:private\s+|public\s+|protected\s+)?(?:readonly\s+)?)([A-Za-z_]\w*)\s*(?:\?|\s*:\s*[^(=]+|\s*=)/.exec(line);
        if (fieldMatch && !/^(?:aboutToAppear|aboutToDisappear|onPageShow|onPageHide|build|if|for|while|return)\b/.test(line)) {
          const propName = fieldMatch[1];
          if (reservedNames.has(propName)) {
            collisions.push(`${path.relative(ROOT, file)} (${structName}.${propName}): 与 CustomComponent/CommonAttribute 同名`);
          }
        }
      }
      for (const ch of line) {
        if (ch === '{') depth++;
        else if (ch === '}') depth--;
      }
      if (depth <= 0) break;
    }
  }
  assert.equal(collisions.length, 0, `发现 @Component 属性名与 CustomComponent 冲突:\n${collisions.join('\n')}`);
});

check('ArkTS 严格空值校验、异常安全与 API 18+ UIContext 规范审计（零废弃全局 UI 调用）', () => {
  const issues = [];
  for (const file of allEtsFiles) {
    const rel = path.relative(ROOT, file);
    const content = fs.readFileSync(file, 'utf8');
    const codeOnly = content.replace(/\/\/.*$/gm, '').replace(/\/\*[\s\S]*?\*\//g, '');
    // Check for Object | undefined compared with null (TS2367 under strictNullChecks)
    if (/const\s+(\w+)\s*:\s*Object\s*\|\s*undefined\s*=[\s\S]{0,160}\1\s*[!=]==\s*null/.test(codeOnly)) {
      issues.push(`${rel}: 存在 Object | undefined 与 null 直接比较（可能触发 strictNullChecks TS2367）`);
    }
    // Check for non-nullable Object parameter compared with null
    if (/\(\s*(\w+)\s*:\s*Object\s*\)[\s\S]{0,160}\1\s*[!=]==\s*null/.test(codeOnly)) {
      issues.push(`${rel}: 存在非空 Object 参数与 null 比较（应声明为 Object | null）`);
    }
    // Check that UI pages/views route via UIContext-based UiHelper rather than deprecated global APIs
    if (!rel.endsWith('UiHelper.ets')) {
      if (/\b(?:router|promptAction)\.(?:pushUrl|replaceUrl|back|getParams|showToast)\b/.test(codeOnly)) {
        issues.push(`${rel}: 直接调用已废弃全局 router/promptAction，应通过 UiHelper(this.getUIContext(), ...)`);
      }
      if (/\bAlertDialog\.show\s*\(/.test(codeOnly)) {
        issues.push(`${rel}: 直接调用已废弃 AlertDialog.show，应改用 UiHelper.showConfirmDialog(this.getUIContext(), ...)`);
      }
      if (/\bDatePickerDialog\.show\s*\(/.test(codeOnly) || /\bshowDatePickerDialog\s*\(/.test(codeOnly) || /\bUiHelper\.showDatePicker\s*\(/.test(codeOnly)) {
        issues.push(`${rel}: 存在滚轮日期选择器调用，应统一使用卡片式 LunarDatePickerDialog`);
      }
      if (/\bgetContext\s*\(/.test(codeOnly)) {
        issues.push(`${rel}: 直接调用已废弃 getContext()，应改用 UiHelper.getAbilityContext(this.getUIContext())`);
      }
      // Verify every UiHelper method call supplies UIContext as its first argument
      const uiHelperCallRegex = /UiHelper\.(showToast|pushUrl|back|getParams|showConfirmDialog|getAbilityContext|terminateAbility)\(\s*([^)]*)/g;
      let hm;
      while ((hm = uiHelperCallRegex.exec(codeOnly)) !== null) {
        const argPreview = hm[2].trim();
        if (argPreview.length === 0 || /^['"`]/.test(argPreview)) {
          issues.push(`${rel}: UiHelper.${hm[1]} 缺少首参 this.getUIContext()`);
        }
      }
    }
  }
  // Ensure module.json5 deviceTypes excludes 2in1 (avoids setWindowSystemBarProperties unavailable-to-2in1 warning)
  const mainDevices = parsedConfigs.get('entry/src/main/module.json5').module.deviceTypes || [];
  if (mainDevices.includes('2in1')) {
    issues.push('entry/src/main/module.json5: deviceTypes 包含 2in1，会导致 setWindowSystemBarProperties 告警');
  }
  assert.equal(issues.length, 0, `发现编译安全/废弃 API 隐患:\n${issues.join('\n')}`);
});

check('全部 .ets 文件无未使用的命名导入（CodeLinter 零告警）', () => {
  const unused = [];
  for (const file of allEtsFiles) {
    const content = fs.readFileSync(file, 'utf8');
    const importRegex = /import\s+\{([^}]+)\}\s+from\s+['"][^'"]+['"]/g;
    let m;
    while ((m = importRegex.exec(content)) !== null) {
      const names = m[1].split(',').map((s) => s.trim()).filter(Boolean).map((s) => {
        const parts = s.split(/\s+as\s+/);
        return parts[parts.length - 1].trim();
      });
      const body = content.slice(m.index + m[0].length);
      for (const name of names) {
        if (!new RegExp(`\\b${name}\\b`).test(body)) {
          unused.push(`${path.relative(ROOT, file)} -> ${name}`);
        }
      }
    }
  }
  assert.equal(unused.length, 0, `存在未使用导入:\n${unused.join('\n')}`);
});

const uiDirs = ['components', 'pages', 'views', 'widget'];
const allUiEtsFiles = uiDirs.flatMap((d) => walkFiles(path.join(ETS_ROOT, d), ['.ets']));

check(`ArkUI 排版安全静态检查（扫描 ${allUiEtsFiles.length} 个 UI 文件：禁止负边距热区裁切、禁止空格占位对齐）`, () => {
  const issues = [];
  for (const file of allUiEtsFiles) {
    const lines = fs.readFileSync(file, 'utf8').split('\n');
    for (let idx = 0; idx < lines.length; idx++) {
      const line = lines[idx].replace(/\/\/.*$/, '');
      if (/\.\s*margin\s*\(\s*-\d+/.test(line) || /\.\s*margin\s*\(\s*\{[^}]*(?:top|bottom|left|right)\s*:\s*-\d+/.test(line)) {
        issues.push(`${path.relative(ROOT, file)}:${idx + 1} 使用负边距可能导致 ArkUI 触控热区被父容器裁切: ${line.trim()}`);
      }
      if (/Text\s*\(\s*['"]\s{3,}['"]\s*\)/.test(line)) {
        issues.push(`${path.relative(ROOT, file)}:${idx + 1} 使用空白字符串占位对齐顶栏/布局: ${line.trim()}`);
      }
    }
  }
  assert.equal(issues.length, 0, `发现 ArkUI 排版隐患:\n${issues.join('\n')}`);
});

check(`ArkUI 点击层级静态审计（扫描 ${allUiEtsFiles.length} 个 UI 文件：全局零嵌套 .onClick 冲突）`, () => {
  const nestedClicks = [];

  const stripCommentsAndStrings = (src) => {
    let out = '';
    let i = 0;
    while (i < src.length) {
      const ch = src[i];
      const next = src[i + 1];
      if (ch === '/' && next === '/') {
        while (i < src.length && src[i] !== '\n') {
          out += ' ';
          i++;
        }
      } else if (ch === '/' && next === '*') {
        out += '  ';
        i += 2;
        while (i < src.length && !(src[i] === '*' && src[i + 1] === '/')) {
          out += src[i] === '\n' ? '\n' : ' ';
          i++;
        }
        if (i < src.length) {
          out += '  ';
          i += 2;
        }
      } else if (ch === "'" || ch === '"' || ch === '`') {
        const quote = ch;
        out += ' ';
        i++;
        while (i < src.length && src[i] !== quote) {
          if (src[i] === '\\' && i + 1 < src.length) {
            out += '  ';
            i += 2;
          } else {
            out += src[i] === '\n' ? '\n' : ' ';
            i++;
          }
        }
        if (i < src.length) {
          out += ' ';
          i++;
        }
      } else {
        out += ch;
        i++;
      }
    }
    return out;
  };

  // Scan chained modifiers right after a closing `}`: `.prop(...).onClick(...)`
  const scanTrailingChainForOnClick = (code, startIdx) => {
    let i = startIdx;
    const len = code.length;
    while (i < len) {
      while (i < len && /\s/.test(code[i])) i++;
      if (code[i] !== '.') break;
      i++; // skip '.'
      while (i < len && /\s/.test(code[i])) i++;
      const identStart = i;
      while (i < len && /[A-Za-z0-9_$]/.test(code[i])) i++;
      const ident = code.slice(identStart, i);
      while (i < len && /\s/.test(code[i])) i++;
      if (ident === 'onClick' && code[i] === '(') {
        return { found: true, offset: identStart };
      }
      if (code[i] !== '(') break;
      // Skip balanced (...) for this modifier call
      let depth = 0;
      while (i < len) {
        if (code[i] === '(') depth++;
        else if (code[i] === ')') {
          depth--;
          if (depth === 0) {
            i++;
            break;
          }
        }
        i++;
      }
    }
    return { found: false, offset: -1 };
  };

  for (const file of allUiEtsFiles) {
    const raw = fs.readFileSync(file, 'utf8');
    const clean = stripCommentsAndStrings(raw);

    // Pre-scan @Builder methods that contain `.onClick(`
    const clickableBuilders = new Set();
    const builderRegex = /@Builder\s+(\w+)\s*\(/g;
    let bm;
    while ((bm = builderRegex.exec(clean)) !== null) {
      const bName = bm[1];
      let braceIdx = clean.indexOf('{', bm.index);
      if (braceIdx === -1) continue;
      let d = 0;
      let endIdx = braceIdx;
      for (let k = braceIdx; k < clean.length; k++) {
        if (clean[k] === '{') d++;
        else if (clean[k] === '}') {
          d--;
          if (d === 0) {
            endIdx = k;
            break;
          }
        }
      }
      if (/\.\s*onClick\s*\(/.test(clean.slice(braceIdx, endIdx + 1))) {
        clickableBuilders.add(bName);
      }
    }

    // Track brace stack across the file to detect container `.onClick(` wrapping inner `.onClick(`
    const lineOf = (offset) => clean.slice(0, offset).split('\n').length;
    const stack = [];
    let i = 0;
    while (i < clean.length) {
      const ch = clean[i];
      if (ch === '{') {
        stack.push({ hasInnerClick: false, openOffset: i });
        i++;
      } else if (ch === '}') {
        const frame = stack.pop();
        const chain = scanTrailingChainForOnClick(clean, i + 1);
        if (frame) {
          if (chain.found) {
            if (frame.hasInnerClick) {
              nestedClicks.push(
                `${path.relative(ROOT, file)}:${lineOf(chain.offset)} 外层容器绑定了 .onClick()，但其内部子节点已包含独立 .onClick()（起始块第 ${lineOf(frame.openOffset)} 行）`
              );
            }
            if (stack.length > 0) {
              stack[stack.length - 1].hasInnerClick = true;
            }
          } else if (frame.hasInnerClick && stack.length > 0) {
            stack[stack.length - 1].hasInnerClick = true;
          }
        }
        i++;
      } else if (ch === '.' && /^\.\s*onClick\s*\(/.test(clean.slice(i, i + 20))) {
        // Leaf or standalone .onClick() inside current open block
        if (stack.length > 0) {
          stack[stack.length - 1].hasInnerClick = true;
        }
        i++;
      } else if (
        clickableBuilders.size > 0 &&
        clean.slice(i, i + 5) === 'this.'
      ) {
        const callMatch = /^this\.(\w+)\s*\(/.exec(clean.slice(i, i + 64));
        if (callMatch && clickableBuilders.has(callMatch[1]) && stack.length > 0) {
          stack[stack.length - 1].hasInnerClick = true;
        }
        i++;
      } else {
        i++;
      }
    }
  }

  assert.equal(nestedClicks.length, 0, `存在嵌套 .onClick() 点击冲突:\n${nestedClicks.join('\n')}`);
});

check('主框架悬浮按钮、隐私锁与首次启动隐私政策弹窗层级配置正确（Stack 独立层 + zIndex + 背景拦截）', () => {
  const indexSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/Index.ets'), 'utf8');
  assert.ok(indexSrc.includes('Stack({ alignContent: Alignment.Bottom })'), 'Index 根容器应使用 Stack 承载悬浮记账按钮');
  assert.ok(/\.zIndex\(\s*10\s*\)/.test(indexSrc), '中央悬浮记一笔按钮应设置独立 zIndex 层级');
  assert.ok(/\.zIndex\(\s*100\s*\)/.test(indexSrc), 'PrivacyLockOverlay 应置于 zIndex(100) 层级');
  assert.ok(/\.zIndex\(\s*200\s*\)/.test(indexSrc), 'PrivacyConsentOverlay 应置于最高 zIndex(200) 层级');
  assert.ok(
    indexSrc.includes('APP_STORAGE_PRIVACY_CONSENTED') && indexSrc.includes('PrivacyConsentOverlay'),
    'Index 必须在首次启动时弹出 PrivacyConsentOverlay（华为应用市场审核指南 7.5 项）'
  );

  const lockSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/PrivacyLockOverlay.ets'), 'utf8');
  assert.ok(lockSrc.includes('.onClick(() => {'), 'PrivacyLockOverlay 应具备底层触摸拦截，防止点击穿透');

  const consentSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/PrivacyConsentOverlay.ets'), 'utf8');
  assert.ok(
    consentSrc.includes('.onClick(() => {') &&
    consentSrc.includes("Span('《隐私政策与用户协议》')") &&
    consentSrc.includes('pages/AppInfoPage') &&
    consentSrc.includes('UiHelper.terminateAbility(this.getUIContext())') &&
    consentSrc.includes('acceptPrivacyConsent') &&
    consentSrc.includes('不同意并退出') &&
    consentSrc.includes('同意并继续'),
    'PrivacyConsentOverlay 必须具备遮罩拦截、正文内嵌可点击高亮协议、离线阅读、不同意退出与同意持久化闭环'
  );

  // 华为应用市场审核指南 §7.11：必须提供「撤回隐私政策同意」便捷入口
  const appInfoSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/AppInfoPage.ets'), 'utf8');
  assert.ok(
    appInfoSrc.includes('撤回隐私政策同意') &&
    appInfoSrc.includes('revokePrivacyConsent') &&
    appInfoSrc.includes('UiHelper.terminateAbility(this.getUIContext())'),
    'AppInfoPage 必须提供「撤回隐私政策同意」入口（审核指南 7.11 项）'
  );

  // 全页面隐私锁全覆盖（避免停留在子页面退后台再返回时绕过隐私锁）
  const lockedSubPages = [
    'pages/RecordEditorPage.ets',
    'pages/GiftBookDetailPage.ets',
    'pages/ContactDetailPage.ets',
    'pages/ReminderEditorPage.ets',
    'pages/PendingRepayPage.ets',
    'pages/BackupPrivacyPage.ets',
    'pages/AppInfoPage.ets'
  ];
  for (const relPage of lockedSubPages) {
    const pSrc = fs.readFileSync(path.join(ETS_ROOT, relPage), 'utf8');
    assert.ok(
      pSrc.includes('PrivacyLockOverlay') && pSrc.includes('onBackPress(): boolean'),
      `${relPage} 必须挂载 PrivacyLockOverlay 与 onBackPress 锁屏防返回穿透`
    );
  }

  // 多窗 / 折叠屏 / 平板 Canvas 尺寸变化重绘与服务卡片浅色显式声明
  const barSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/BarTrendChart.ets'), 'utf8');
  const ringSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/RingChartView.ets'), 'utf8');
  assert.ok(barSrc.includes('.onAreaChange(') && ringSrc.includes('.onAreaChange('), 'Canvas 图表必须监听 onAreaChange 以适配多窗/折叠屏/平板');

  const formCfg = parsedConfigs.get('entry/src/main/resources/base/profile/form_config.json');
  assert.equal(formCfg.forms[0].colorMode, 'light', 'form_config.json 应显式声明 colorMode=light 防止深色模式反色');
});

check('自定义组件入参属性校验（全量 17 个自定义组件零非法属性）', () => {
  const allowedProps = {
    PrivacyMaskText: new Set(['amount', 'mode', 'textFontSize', 'minTextFontSize', 'textColor', 'textFontWeight']),
    SealBadge: new Set(['sealText', 'accentColor', 'badgeSize', 'filled']),
    EmptyStateView: new Set(['sealChar', 'title', 'subtitle', 'actionLabel', 'onAction']),
    PendingRepayListView: new Set(['showEmptyBackAction', 'bottomSafePadding']),
    CategoryGridSelector: new Set(['selectedCategory', 'onSelect']),
    LunarDatePickerDialog: new Set(['dialogTitle', 'minYear', 'maxYear', 'seedDate', 'openTick', 'onConfirm']),
    GiftBookManagerView: new Set(['toggleFormTick', 'autoCreateOnAppear', 'bottomSafePadding', 'onFormVisibleChange']),
    GiftRecordRow: new Set(['record', 'bookTitle', 'onRowClick', 'onToggleRepay']),
    RingChartView: new Set(['items', 'centerTitle', 'centerTotal']),
    BarTrendChart: new Set(['months']),
    ContactsView: new Set(['showTitleHeader', 'bottomSafePadding']),
    AnalyticsView: new Set(['showTitleHeader', 'bottomSafePadding']),
    MineProfileView: new Set(['refreshTick']),
    SettingsToggleRow: new Set(['iconRes', 'iconBg', 'iconColor', 'rowTitle', 'rowSubtitle', 'isOn', 'accentColor', 'topPad', 'bottomPad', 'onToggle']),
    SettingsActionRow: new Set(['iconRes', 'iconBg', 'iconColor', 'rowTitle', 'rowSubtitle', 'trailingText', 'trailingColor', 'trailingSize', 'trailingMedium', 'topPad', 'bottomPad', 'onTap']),
    PrivacyLockOverlay: new Set(['onUnlocked']),
    PrivacyConsentOverlay: new Set(['onAccepted'])
  };
  const badProps = [];
  for (const file of allUiEtsFiles) {
    const content = fs.readFileSync(file, 'utf8');
    for (const [compName, propSet] of Object.entries(allowedProps)) {
      const regex = new RegExp(`\\b${compName}\\s*\\(\\s*\\{([\\s\\S]*?)\\}\\s*\\)`, 'g');
      let m;
      while ((m = regex.exec(content)) !== null) {
        const body = m[1];
        const keyRegex = /(?:^|,)\s*([A-Za-z_]\w*)\s*:/gm;
        let km;
        while ((km = keyRegex.exec(body)) !== null) {
          if (!propSet.has(km[1])) {
            badProps.push(`${path.relative(ROOT, file)}: ${compName} 传入未声明属性 ${km[1]}`);
          }
        }
      }
    }
  }
  assert.equal(badProps.length, 0, `自定义组件入参属性不合法:\n${badProps.join('\n')}`);
});

check('重构组件功能接线、交互控件层级、@Builder 响应性与防误锁标志闭环校验', () => {
  // 1. 禁止 Button/Toggle/TextInput 等交互控件被包裹在外层 .onClick 容器内
  const stripCS = (src) => {
    let out = '';
    let i = 0;
    while (i < src.length) {
      const c = src[i];
      const n = src[i + 1];
      if (c === '/' && n === '/') {
        while (i < src.length && src[i] !== '\n') { out += ' '; i++; }
      } else if (c === '/' && n === '*') {
        out += '  '; i += 2;
        while (i < src.length && !(src[i] === '*' && src[i + 1] === '/')) {
          out += src[i] === '\n' ? '\n' : ' ';
          i++;
        }
        if (i < src.length) { out += '  '; i += 2; }
      } else if (c === "'" || c === '"' || c === '`') {
        const q = c; out += ' '; i++;
        while (i < src.length && src[i] !== q) {
          if (src[i] === '\\' && i + 1 < src.length) { out += '  '; i += 2; }
          else { out += src[i] === '\n' ? '\n' : ' '; i++; }
        }
        if (i < src.length) { out += ' '; i++; }
      } else {
        out += c; i++;
      }
    }
    return out;
  };
  const scanOnClick = (code, startIdx) => {
    let i = startIdx;
    while (i < code.length) {
      while (i < code.length && /\s/.test(code[i])) i++;
      if (code[i] !== '.') break;
      i++;
      while (i < code.length && /\s/.test(code[i])) i++;
      const s = i;
      while (i < code.length && /[A-Za-z0-9_$]/.test(code[i])) i++;
      const id = code.slice(s, i);
      while (i < code.length && /\s/.test(code[i])) i++;
      if (id === 'onClick' && code[i] === '(') return s;
      if (code[i] !== '(') break;
      let d = 0;
      while (i < code.length) {
        if (code[i] === '(') d++;
        else if (code[i] === ')') { d--; if (d === 0) { i++; break; } }
        i++;
      }
    }
    return -1;
  };
  const ctrlViolations = [];
  for (const file of allUiEtsFiles) {
    const clean = stripCS(fs.readFileSync(file, 'utf8'));
    const lineOf = (o) => clean.slice(0, o).split('\n').length;
    const stack = [];
    for (let i = 0; i < clean.length; i++) {
      if (clean[i] === '{') stack.push({ hasCtrl: false, ctrls: [] });
      else if (clean[i] === '}') {
        const fr = stack.pop();
        const oc = scanOnClick(clean, i + 1);
        if (fr && oc >= 0 && fr.hasCtrl) {
          ctrlViolations.push(`${path.relative(ROOT, file)}:${lineOf(oc)} 外层 .onClick 包裹了 [${fr.ctrls.join(',')}]`);
        }
        if (fr && fr.hasCtrl && stack.length > 0) {
          stack[stack.length - 1].hasCtrl = true;
          stack[stack.length - 1].ctrls.push(...fr.ctrls);
        }
      } else if (stack.length > 0 && /[BTCS]/.test(clean[i])) {
        const m = /^(Button|Toggle|TextInput|TextArea|Search|Checkbox|Radio|Slider)\s*\(/.exec(clean.slice(i, i + 15));
        if (m && !/[A-Za-z0-9_$.]/.test(clean[i - 1] || '')) {
          stack[stack.length - 1].hasCtrl = true;
          stack[stack.length - 1].ctrls.push(`${m[1]}@${lineOf(i)}`);
        }
      }
    }
  }
  assert.equal(ctrlViolations.length, 0, `发现交互控件嵌套于 .onClick 容器:\n${ctrlViolations.join('\n')}`);

  // 2. 全部设置 suppress_next_relock=true 的页面/视图必须在成功(.then)与失败(.catch)双分支重置为 false
  for (const rel of ['views/MineProfileView.ets', 'pages/GiftBookDetailPage.ets', 'pages/ReminderEditorPage.ets']) {
    const src = fs.readFileSync(path.join(ETS_ROOT, rel), 'utf8');
    const setTrueCount = (src.match(/setOrCreate\('suppress_next_relock',\s*true\)/g) || []).length;
    const setFalseCount = (src.match(/setOrCreate\('suppress_next_relock',\s*false\)/g) || []).length;
    assert.ok(setTrueCount > 0 && setFalseCount >= setTrueCount * 2, `${rel} 的 suppress_next_relock 必须在每个 .then 与 .catch 中配对重置为 false（true=${setTrueCount}, false=${setFalseCount}）`);
  }

  // 3. MineProfileView 14 行组件接线与 @Prop 响应式校验
  const mineSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/MineProfileView.ets'), 'utf8');
  assert.equal((mineSrc.match(/SettingsToggleRow\(\{/g) || []).length, 3, 'MineProfileView 应挂载 3 个响应式 SettingsToggleRow');
  assert.equal((mineSrc.match(/SettingsActionRow\(\{/g) || []).length, 11, 'MineProfileView 应挂载 11 个响应式 SettingsActionRow（卡片1共1个、卡片2共6个、卡片3共4个）');
  const expectedMineHandlers = [
    'this.handleToggleAppLock(isOn)',
    'this.handleToggleBiometric(isOn)',
    'setAmountMasked(isOn)',
    'this.showPinSetup = !this.showPinSetup',
    "UiHelper.pushUrl(this.getUIContext(), 'pages/BackupPrivacyPage')",
    'this.handleExportJson()',
    'this.showJsonRestoreOptions = !this.showJsonRestoreOptions',
    'this.handleImportCsv()',
    'this.handleExportCsv()',
    'this.confirmClearAll()',
    "this.openAppInfo('changelog')",
    "this.openAppInfo('help')",
    "this.openAppInfo('privacy')",
    "this.openAppInfo('permissions')"
  ];
  for (const h of expectedMineHandlers) {
    assert.ok(mineSrc.includes(h), `MineProfileView 缺少行回调接线: ${h}`);
  }
  assert.ok(mineSrc.includes('struct SettingsToggleRow') && mineSrc.includes('@Prop isOn: boolean'), 'SettingsToggleRow 必须使用 @Prop 保障开关响应式刷新');
  assert.ok(mineSrc.includes('struct SettingsActionRow') && mineSrc.includes('@Prop trailingText: string'), 'SettingsActionRow 必须使用 @Prop 保障文本与主题色响应式刷新');
  assert.ok(mineSrc.includes('this.filePickerBusy') && mineSrc.includes('this.biometricAuthBusy'), 'MineProfileView 必须防抖并发文件选择器与生物识别验证');

  // 4. LedgerHomeView SegmentTab 必须通过 this.getSegmentCount 读取角标，禁止动态值参数冻结
  const homeSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/LedgerHomeView.ets'), 'utf8');
  assert.ok(
    /SegmentTab\(index:\s*number,\s*label:\s*string\)/.test(homeSrc) &&
    homeSrc.includes('this.getSegmentCount(index)'),
    'LedgerHomeView SegmentTab 必须直接通过 this.getSegmentCount(index) 读取角标以确保真机刷新'
  );
  assert.ok(homeSrc.includes('yr_${y}_${this.themeId}_${this.selectedYear === y ? 1 : 0}'), 'LedgerHomeView YearPill ForEach 键必须包含选中态');
  assert.ok(homeSrc.includes('this.bookTitleMap.get(rec.bookId)'), 'LedgerHomeView 礼金行 ForEach 键必须包含所属礼簿名称');

  // 5. PrivacyConsentOverlay 内嵌 Span 严禁调用非 BaseSpan 的 accessibilityText（API 12 编译约束），完整按钮 Row 携带 accessibilityText
  const consentSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/PrivacyConsentOverlay.ets'), 'utf8');
  const spanBlockMatch = consentSrc.match(/Span\('《隐私政策与用户协议》'\)[\s\S]*?\.onClick\(/);
  assert.ok(spanBlockMatch !== null, 'PrivacyConsentOverlay 必须保留内嵌可点击《隐私政策与用户协议》Span');
  assert.ok(!spanBlockMatch[0].includes('.accessibilityText('), 'Span 不继承 CommonMethod，禁止调用 accessibilityText（避免 API 12 编译报错）');
  assert.ok(
    consentSrc.includes(".accessibilityText('打开隐私政策与用户协议')"),
    'PrivacyConsentOverlay 完整阅读协议 Row 按钮必须配置 accessibilityText'
  );

  // 5b. Wave 10 华为规范回归守卫：form_config 定时刷新生效、RdbHelper 并发串行事务、JSON 恢复重置系统提醒 ID、脱敏同步重调度提醒
  const formCfgCheck = parsedConfigs.get('entry/src/main/resources/base/profile/form_config.json');
  assert.equal(formCfgCheck.forms[0].updateDuration, 0, 'form_config.json 同时配置 scheduledUpdateTime 时应将 updateDuration 设为 0 以免定时刷新被忽略');
  const wave10RdbSrc = fs.readFileSync(path.join(ETS_ROOT, 'database/RdbHelper.ets'), 'utf8');
  assert.ok(wave10RdbSrc.includes('initPromise') && wave10RdbSrc.includes('txChain'), 'RdbHelper 必须具备 init 去重与 runInTransaction 串行队列');
  const wave10AppStateSrc = fs.readFileSync(path.join(ETS_ROOT, 'service/AppStateService.ets'), 'utf8');
  assert.ok(wave10AppStateSrc.includes('rescheduleActiveRemindersForPrivacy'), 'AppStateService.setAmountMasked 必须同步脱敏重调度已注册系统提醒');
  assert.ok(
    wave10AppStateSrc.includes('payload.reminders[i].systemReminderId = -1;'),
    'AppStateService.importJsonBackup 必须重置恢复提醒的 systemReminderId 为 -1'
  );

  // 6. CalendarProfileView 图例复用与滑动翻月手势阈值检查
  const calSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/CalendarProfileView.ets'), 'utf8');
  assert.equal((calSrc.match(/this\.LegendDot\(/g) || []).length, 3, 'CalendarProfileView 应复用 3 处 LegendDot 图例');
  assert.ok(calSrc.includes('PanGesture({ direction: PanDirection.Horizontal, distance: 12 })'), 'CalendarProfileView PanGesture 应保持 distance: 12 防止吞掉单格点击');

  // 7. Wave 1-5 全量走查修复回归守卫（防连点、防误弹双页、隐私脱敏提醒、原子转记账、ForEach 键值完整性、窄屏/横屏自适应、Button API 规范）
  const remEdSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/ReminderEditorPage.ets'), 'utf8');
  assert.ok(remEdSrc.includes('@State saving: boolean = false') && remEdSrc.includes('if (this.saving || this.deleting)'), 'ReminderEditorPage 必须防重复保存与并发删除');
  assert.ok(remEdSrc.includes('this.deleting = true') && remEdSrc.includes('amt > 0 && rounded < 0.01'), 'ReminderEditorPage 必须防删除连点并拦截极小值预算');
  const wave5RecEdSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/RecordEditorPage.ets'), 'utf8');
  assert.ok(wave5RecEdSrc.includes('if (this.saving || this.deleting)') && wave5RecEdSrc.includes('this.deleting = true'), 'RecordEditorPage 必须防重复保存与删除连点');
  const ctDetSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/ContactDetailPage.ets'), 'utf8');
  assert.ok(ctDetSrc.includes('@State saving: boolean = false') && ctDetSrc.includes('if (this.saving || this.deleting)') && ctDetSrc.includes('this.contactId = saved.id'), 'ContactDetailPage 必须防重复保存/删除并同步新档案 ID');
  const bmSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/GiftBookManagerView.ets'), 'utf8');
  assert.ok(bmSrc.includes('@State saving: boolean = false') && bmSrc.includes('if (this.saving)'), 'GiftBookManagerView 必须防重复创建礼簿');
  const bkDetSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/GiftBookDetailPage.ets'), 'utf8');
  assert.ok(bkDetSrc.includes('this.filePickerBusy || this.deleting || this.book.id.length === 0') && bkDetSrc.includes('if (this.book.id.length === 0 || this.deleting || this.filePickerBusy)') && bkDetSrc.includes('this.deleting = true'), 'GiftBookDetailPage 必须防并发导出、空 ID 与删除互斥连点');
  const wave5RemSyncSrc = fs.readFileSync(path.join(ETS_ROOT, 'service/ReminderSyncService.ets'), 'utf8');
  assert.ok(wave5RemSyncSrc.includes('privacyMasked: boolean = false') && wave5RemSyncSrc.includes('FormatUtil.formatAmount(event.plannedAmount, privacyMasked)'), 'ReminderSyncService 必须支持金额隐私脱敏');
  const wave5AppStateSrc = fs.readFileSync(path.join(ETS_ROOT, 'service/AppStateService.ets'), 'utf8');
  assert.ok(wave5AppStateSrc.includes('scheduleSystemReminder(entity, abilityContext, masked)'), 'AppStateService.saveReminder 必须传递 amountMasked');
  assert.ok(wave5AppStateSrc.includes('prepareAndUpsertRecordInTx(rec)'), 'AppStateService.convertReminderToRecord 必须在单事务内原子完成');
  assert.ok(calSrc.includes('this.convertingIds.has(item.id) || this.markingDoneIds.has(item.id)') && calSrc.includes('this.markingDoneIds.has(item.id) || this.convertingIds.has(item.id)'), 'CalendarProfileView 标记已办与转记账必须互斥防竞态');
  assert.ok(calSrc.includes(".accessibilityText('上一月')") && calSrc.includes(".accessibilityText('下一月')"), 'CalendarProfileView 翻页箭头必须具备无障碍朗读标签');
  const wave5ConsentSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/PrivacyConsentOverlay.ets'), 'utf8');
  assert.ok(wave5ConsentSrc.includes("maxHeight: '92%'") && wave5ConsentSrc.includes('.enabled(!this.isSubmitting)'), 'PrivacyConsentOverlay 必须横屏防裁切并禁用提交中按钮');
  const wave5DpSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/LunarDatePickerDialog.ets'), 'utf8');
  assert.ok(wave5DpSrc.includes("maxHeight: '92%'") && wave5DpSrc.includes(".accessibilityText('上一月')"), 'LunarDatePickerDialog 必须横屏防裁切并具备箭头无障碍标签');
  const wave5AppInfoSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/AppInfoPage.ets'), 'utf8');
  assert.ok(wave5AppInfoSrc.includes(".border({ width: 1, color: '#F0D0CD' })\n                  .borderRadius(10)"), 'AppInfoPage 撤回同意 Button 的 borderRadius 必须位于 border 之后');
  assert.ok(wave5AppInfoSrc.includes('系统剪贴板（仅写入）') && wave5AppInfoSrc.includes('RecordBookforSocialGift-Giving/issues'), 'AppInfoPage 必须与 docs/privacy.html 同步剪贴板声明与反馈入口 URL');
  const wave6WidgetSyncSrc = fs.readFileSync(path.join(ETS_ROOT, 'service/WidgetSyncService.ets'), 'utf8');
  const wave6FormAbilitySrc = fs.readFileSync(path.join(ETS_ROOT, 'entryformability/GiftWidgetFormAbility.ets'), 'utf8');
  assert.ok(!wave6WidgetSyncSrc.includes('16501002') && !wave6FormAbilitySrc.includes('16501002'), 'FormKit 16501002 表示卡片数量达上限，不得当作失效 ID 删除');
  const wave6IndexSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/Index.ets'), 'utf8');
  const wave6CalSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/CalendarProfileView.ets'), 'utf8');
  assert.ok(wave6IndexSrc.includes('CalendarProfileView({\n              refreshTick: this.pageShowTick'), 'Index 必须向 CalendarProfileView 传递 refreshTick 以支持跨零点刷新');
  assert.ok(wave6CalSrc.includes('onRefreshTickChanged') && wave6CalSrc.includes('DateUtil.todayStr() !== this.todayStr'), 'CalendarProfileView 仅在跨零点日期变化时刷新');
  const wave6WidgetCardSrc = fs.readFileSync(path.join(ETS_ROOT, 'widget/pages/GiftWidgetCard.ets'), 'utf8');
  assert.ok(wave6WidgetCardSrc.includes('Text(this.yearLabel)\n                .layoutWeight(1)'), 'GiftWidgetCard yearLabel 必须支持弹性收缩防大字体截断');
  const wave6RdbSrc = fs.readFileSync(path.join(ETS_ROOT, 'database/RdbHelper.ets'), 'utf8');
  assert.ok(wave6RdbSrc.includes('SQL_IDENTIFIER_RE') && wave6RdbSrc.includes('assertSafeIdentifier'), 'RdbHelper 必须校验 PRAGMA/ALTER TABLE 标识符安全');
  assert.ok(wave6RdbSrc.includes('SQL_CREATE_WIDGET_FORMS') && wave6RdbSrc.includes('SQL_CREATE_SHARED_SETTINGS') && wave6RdbSrc.includes('isInitialized()'), 'RdbHelper 必须建表 widget_forms/shared_settings 并暴露 isInitialized()');
  const wave7PrivSrc = fs.readFileSync(path.join(ETS_ROOT, 'service/PrivacyService.ets'), 'utf8');
  assert.ok(wave7PrivSrc.includes('TABLE_WIDGET_FORMS') && wave7PrivSrc.includes('TABLE_SHARED_SETTINGS') && wave7PrivSrc.includes('getSharedAmountMasked()'), 'PrivacyService 必须通过 SQLite 同步跨进程卡片状态与脱敏开关');
  assert.ok(wave6FormAbilitySrc.includes('RdbHelper.getInstance().init(this.context)') && wave6FormAbilitySrc.includes('getSharedAmountMasked()'), 'GiftWidgetFormAbility 必须在 onRemoveForm 初始化 RDB 并读取跨进程脱敏开关');
  const wave7BackupExtSrc = fs.readFileSync(path.join(ETS_ROOT, 'entrybackupability/GiftBackupExtensionAbility.ets'), 'utf8');
  assert.ok(wave7BackupExtSrc.includes('clearWidgetFormsTable()') && wave7BackupExtSrc.includes('TABLE_WIDGET_FORMS'), 'GiftBackupExtensionAbility 恢复时必须清理 SQLite widget_forms');
  for (const rel of ['pages/ContactDetailPage.ets', 'pages/RecordEditorPage.ets', 'pages/ReminderEditorPage.ets']) {
    const src = fs.readFileSync(path.join(ETS_ROOT, rel), 'utf8');
    assert.ok(src.includes('@State deleting: boolean = false;') && src.includes('!this.saving && !this.deleting'), `${rel} 必须将 deleting 声明为 @State 并联动保存/删除禁用态`);
  }
  const wave7MineSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/MineProfileView.ets'), 'utf8');
  const wave7BmSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/GiftBookManagerView.ets'), 'utf8');
  assert.ok(wave7MineSrc.includes(".accessibilityText('关闭提示')"), 'MineProfileView 关闭符号按钮必须有 accessibilityText');
  assert.ok(wave7BmSrc.includes('封面色 ${cov.label}'), 'GiftBookManagerView 封面色块必须有 accessibilityText');
  assert.ok(wave6CalSrc.includes('点击收起年月选择') && wave6CalSrc.includes('点击展开年月选择'), 'CalendarProfileView 年月选择器开关必须有 accessibilityText');
  assert.ok(wave5AppStateSrc.includes('private initPromise') && wave5AppStateSrc.includes('totalEntities === 0'), 'AppStateService 必须对并发 init 去重并拒绝空 JSON 覆盖恢复');
  // 校验全仓 TextInput/TextArea 均配置 .maxLength(...)
  const uncappedInputs = [];
  for (const file of allEtsFiles) {
    const content = fs.readFileSync(file, 'utf8');
    const matches = [...content.matchAll(/\b(TextInput|TextArea)\(/g)];
    for (const m of matches) {
      const slice = content.slice(m.index, m.index + 500);
      if (!slice.includes('.maxLength(')) {
        uncappedInputs.push(`${path.relative(ROOT, file)}:${m[1]}`);
      }
    }
  }
  assert.equal(uncappedInputs.length, 0, `存在未设置 .maxLength() 的输入框: ${uncappedInputs.join(', ')}`);
  const pendListSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/PendingRepayListView.ets'), 'utf8');
  assert.ok(pendListSrc.includes('this.togglingIds.has(rec.id)') && /if \(this\.filteredRecords\.length === 0\)\s*\{\s*Scroll\(\)/.test(pendListSrc), 'PendingRepayListView 必须防连点切换且空状态可滚动');
  const contactsSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/ContactsView.ets'), 'utf8');
  assert.ok(contactsSrc.includes('rel_${rel}_${this.themeId}_${this.selectedRelation === rel ? 1 : 0}'), 'ContactsView 关系筛选胶囊 ForEach 键必须包含选中态');
  assert.ok(!contactsSrc.includes('.constraintSize({ maxWidth: 74 })'), 'ContactsView 底部收/送金额不得硬编码 maxWidth: 74 导致 360vp 裁切');
  assert.ok(contactsSrc.includes('${item.totalReceived}_${item.totalGiven}'), 'ContactsView 亲友卡片 ForEach 键必须包含收/送总额');
  const analyticsSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/AnalyticsView.ets'), 'utf8');
  assert.ok(analyticsSrc.includes('ay_${y}_${this.themeId}_${this.selectedYear === y ? 1 : 0}'), 'AnalyticsView 年度胶囊 ForEach 键必须包含选中态');
  assert.ok(analyticsSrc.includes('Math.round(cat.ratio * 10000)'), 'AnalyticsView 分类占比 ForEach 键必须包含比例值');
  assert.ok(analyticsSrc.includes('${index}_${rank.contactId}'), 'AnalyticsView 排行榜 ForEach 键必须包含名次索引');
  const recEdSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/RecordEditorPage.ets'), 'utf8');
  assert.ok(recEdSrc.includes('if (val !== this.contactName)'), 'RecordEditorPage 姓名 onChange 仅在值变化时清空 contactId');
  const pendPageSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/PendingRepayPage.ets'), 'utf8');
  assert.ok(pendPageSrc.includes('.height(52)') && pendPageSrc.includes('ThemeColors.PAPER_CARD'), 'PendingRepayPage 顶栏应与其他二级页样式统一');
  const ringSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/RingChartView.ets'), 'utf8');
  assert.ok(ringSrc.includes('if (radius <= 0)') && ringSrc.includes('Number.isFinite(seg.ratio)'), 'RingChartView 必须校验半径与比例有效性');
  const barSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/BarTrendChart.ets'), 'utf8');
  assert.ok(barSrc.includes('if (chartW <= 0 || chartH <= 0)'), 'BarTrendChart 必须校验绘图区正尺寸');
  const rdbSrc = fs.readFileSync(path.join(ETS_ROOT, 'database/RdbHelper.ets'), 'utf8');
  assert.ok(rdbSrc.includes('if (nameIdx < 0)'), 'RdbHelper hasColumnOnStore 必须校验列索引非负');
  const remSyncSrc = fs.readFileSync(path.join(ETS_ROOT, 'service/ReminderSyncService.ets'), 'utf8');
  assert.ok(!remSyncSrc.includes('targetMinute = 59;'), 'ReminderSyncService 不得在午夜临界回退到过去时间 23:59:00');
  const appStateSrc = fs.readFileSync(path.join(ETS_ROOT, 'service/AppStateService.ets'), 'utf8');
  assert.ok(appStateSrc.includes('cancelSystemReminder(sysId)'), 'AppStateService saveReminder 写库失败时必须回滚取消已发布的系统提醒');
  const privSvcSrc = fs.readFileSync(path.join(ETS_ROOT, 'service/PrivacyService.ets'), 'utf8');
  assert.ok(privSvcSrc.indexOf('await this.prefs.flush();', privSvcSrc.indexOf('async setPinCode')) < privSvcSrc.indexOf('this.cachedSettings.pinHash = hash;'), 'PrivacyService setPinCode 必须在 flush 成功后才更新内存缓存');
  const formAbSrc = fs.readFileSync(path.join(ETS_ROOT, 'entryformability/GiftWidgetFormAbility.ets'), 'utf8');
  assert.ok(formAbSrc.includes('err.code === 16501001') && !formAbSrc.includes('16501002'), 'GiftWidgetFormAbility 应仅在 16501001 时清理失效卡片 formId');
  const lockOvSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/PrivacyLockOverlay.ets'), 'utf8');
  assert.ok(lockOvSrc.includes('this.biometricBusy'), 'PrivacyLockOverlay 必须防止并发生物识别拉起');
  assert.ok(calSrc.includes('this.convertingIds.has(item.id)') && calSrc.includes('this.markingDoneIds.has(item.id)'), 'CalendarProfileView 一键转记账与标记已办必须防连点');
  assert.ok(recEdSrc.includes("this.saving ? '正在保存...'"), 'RecordEditorPage 底部保存按钮应联动 saving 禁用态');
});

check('表单排版、卡片日期选择、四栏导航（礼簿/日程/统计/我的）、去重与最新备份展示校验', () => {
  const recordSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/RecordEditorPage.ets'), 'utf8');
  assert.ok(!recordSrc.includes('recentContacts'), 'RecordEditorPage 应已移除往来亲友常用名条');
  assert.ok(recordSrc.includes('CategoryGridSelector'), 'RecordEditorPage 人情事由应使用自适应 CategoryGridSelector');

  const datePickerHosts = [
    'pages/RecordEditorPage.ets',
    'pages/ReminderEditorPage.ets',
    'components/GiftBookManagerView.ets'
  ];
  for (const rel of datePickerHosts) {
    const src = fs.readFileSync(path.join(ETS_ROOT, rel), 'utf8');
    assert.ok(src.includes('LunarDatePickerDialog'), `${rel} 应使用卡片式 LunarDatePickerDialog`);
    assert.ok(src.includes('maskColor: ThemeColors.DIALOG_MASK'), `${rel} 的日期选择弹窗应配置深色遮罩 maskColor 以区分前景与底页`);
    assert.ok(src.includes('aboutToDisappear()') && src.includes('datePickerController.close()'), `${rel} 应在 aboutToDisappear 中关闭并释放 datePickerController`);
  }

  const calViewSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/CalendarProfileView.ets'), 'utf8');
  assert.ok(!calViewSrc.includes('LunarDatePickerDialog'), 'CalendarProfileView 本身已是月历页，不应再弹出套娃式 LunarDatePickerDialog');
  assert.ok(!calViewSrc.includes('CustomDialogController'), 'CalendarProfileView 不应存在冗余的日期选择弹窗控制器');
  assert.ok(
    calViewSrc.includes('showYearMonthPicker') &&
    calViewSrc.includes('shiftCalendarMonth(-12)') &&
    calViewSrc.includes('shiftCalendarMonth(12)') &&
    calViewSrc.includes('selectYearMonth') &&
    calViewSrc.includes('getEventMonthsInYear'),
    'CalendarProfileView 应在页内直接提供跨年/跨月与 4×3 月份直选功能'
  );

  const pickerSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/LunarDatePickerDialog.ets'), 'utf8');
  assert.ok(pickerSrc.includes('ThemeColors.JADE') && pickerSrc.includes('ThemeColors.JADE_DARK'), 'LunarDatePickerDialog 应采用黛青松墨配色以区分表单日期选择与朱砂日历');
  assert.ok(!pickerSrc.includes('ThemeColors.VERMILION'), 'LunarDatePickerDialog 不应与日程底页共用朱砂红主色造成视觉混淆');

  const rowSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/GiftRecordRow.ets'), 'utf8');
  assert.ok(rowSrc.includes('this.getCategory().softBg'), 'GiftRecordRow 事由徽章应使用各事由语义底色 softBg');

  const catGridSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/CategoryGridSelector.ets'), 'utf8');
  assert.ok(catGridSrc.includes('cat.softBg') && catGridSrc.includes('cat.color'), 'CategoryGridSelector 选中态应匹配事由自身语义色（奠仪为素雅灰）');

  const indexSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/Index.ets'), 'utf8');
  const homeNavIdx = indexSrc.indexOf("this.NavTabItem(0, $r('sys.symbol.doc_text'), $r('sys.symbol.doc_text_fill'), '礼簿')");
  const calendarNavIdx = indexSrc.indexOf("this.NavTabItem(1, $r('sys.symbol.calendar'), $r('sys.symbol.calendar_fill'), '日程')");
  const analyticsNavIdx = indexSrc.indexOf("this.NavTabItem(2, $r('sys.symbol.data_proportion'), $r('sys.symbol.data_proportion'), '统计')");
  const mineNavIdx = indexSrc.indexOf("this.NavTabItem(3, $r('sys.symbol.person'), $r('sys.symbol.person_fill'), '我的')");
  assert.ok(
    homeNavIdx > 0 && calendarNavIdx > homeNavIdx && analyticsNavIdx > calendarNavIdx && mineNavIdx > analyticsNavIdx,
    'Index 底部导航应为「礼簿 / 日程 / 统计 / 我的」且使用鸿蒙原生 SymbolGlyph 图标'
  );
  assert.ok(indexSrc.includes("SymbolGlyph($r('sys.symbol.plus'))"), 'Index 中央悬浮按钮应使用圆形 + 原生矢量图标');
  assert.ok(/target === 'calendar'\)\s*\{\s*this\.currentTab = 1;/.test(indexSrc), '服务卡片 calendar 路由应指向 tab 1（日程）');
  assert.ok(/target === 'analytics'\)\s*\{\s*this\.currentTab = 2;/.test(indexSrc), '服务卡片 analytics 路由应指向 tab 2（统计）');
  assert.ok(/target === 'mine'\)\s*\{\s*this\.currentTab = 3;/.test(indexSrc), 'mine 路由应指向 tab 3（我的）');

  const homeSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/LedgerHomeView.ets'), 'utf8');
  assert.ok(
    homeSrc.includes('GiftBookManagerView') && homeSrc.includes('ContactsView'),
    'LedgerHomeView 应合并「往来明细 / 礼簿管理 / 亲友档案」并内置礼簿管理组件'
  );
  assert.ok(!homeSrc.includes('pages/AnalyticsPage') && !homeSrc.includes('pages/BackupPrivacyPage'), 'LedgerHomeView 顶栏不应包含与底部导航重复的统计/设置入口');

  const mineSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/MineProfileView.ets'), 'utf8');
  assert.ok(!mineSrc.includes('账本与统计') && !mineSrc.includes('收礼礼簿管理') && !mineSrc.includes('人情统计看板'), 'MineProfileView 应已彻底移除截图中的重复「账本与统计」模块');
  assert.ok(!mineSrc.includes('币种') && !mineSrc.includes('汇率') && !mineSrc.includes('支付宝'), 'MineProfileView 不应引入已排除的多币种与微信/支付宝账单功能');
  assert.ok(
    mineSrc.includes('LatestBackupInfo') &&
    mineSrc.includes('最新备份') &&
    mineSrc.includes('ThemePalettes') &&
    mineSrc.includes('handleExportJson') &&
    mineSrc.includes('handleImportCsv') &&
    mineSrc.includes('confirmClearAll') &&
    mineSrc.includes('IndentedDivider') &&
    mineSrc.includes('pages/AppInfoPage') &&
    mineSrc.includes('HarmonyOS 5.0.0 (API 12)'),
    'MineProfileView 应具备扁平化操作、主题切换、最新备份日期、缩进分割线、合规关于入口与极简技术注脚'
  );

  const infoSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/AppInfoPage.ets'), 'utf8');
  assert.ok(
    infoSrc.includes('ohos.permission.ACCESS_BIOMETRIC') &&
    infoSrc.includes('ohos.permission.PUBLISH_AGENT_REMINDER') &&
    infoSrc.includes('复制脱敏诊断信息'),
    'AppInfoPage 应完整涵盖隐私政策、权限清单、版本日志与脱敏诊断复制功能'
  );

  const backupPageSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/BackupPrivacyPage.ets'), 'utf8');
  assert.ok(
    backupPageSrc.includes('LatestBackupInfo') &&
    backupPageSrc.includes('lastSystemBackupAt') &&
    backupPageSrc.includes('刷新系统备份状态') &&
    backupPageSrc.includes('ThemePalettes'),
    'BackupPrivacyPage 应聚焦展示最新备份日期、系统云备份/恢复状态与主题联动'
  );
  assert.ok(
    !backupPageSrc.includes('handleExportJson') &&
    !backupPageSrc.includes('handleSavePin') &&
    !backupPageSrc.includes('confirmClearAll') &&
    !backupPageSrc.includes('鸿蒙桌面服务卡片已就绪'),
    'BackupPrivacyPage 不应重复实现已扁平化归入「我的」页的隐私锁、JSON/CSV 导出或清空逻辑'
  );

  // 校验 PrivacyLockOverlay 严格遵守生物识别开关，禁止绕过 biometricEnabled
  const lockSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/PrivacyLockOverlay.ets'), 'utf8');
  assert.ok(!lockSrc.includes('isBiometricSupported'), 'PrivacyLockOverlay 不得在关闭生物识别开关时通过 isBiometricSupported 绕过');

  // 校验 main_pages.json 中不存在无任何引用的孤立页面
  const allMainEtsText = allEtsFiles.map((f) => fs.readFileSync(f, 'utf8')).join('\n');
  for (const pagePath of mainPagesSet) {
    assert.ok(allMainEtsText.includes(pagePath), `main_pages.json 中存在未被引用的孤立页面: ${pagePath}`);
  }

  // 校验全仓所有 $r('sys.symbol.xxx') 均属于已核验的 HarmonyOS API 12 官方系统图标集合
  const verifiedSymbols = new Set([
    'doc_text', 'doc_text_fill', 'calendar', 'calendar_fill', 'data_proportion',
    'person', 'person_fill', 'plus', 'paintpalette_fill', 'key_shield_fill',
    'touchid', 'key_fill', 'eye', 'eye_slash', 'icloud', 'externaldrive_fill',
    'arrow_counterclockwise_clock', 'download', 'upload', 'trash',
    'arrow_up_circle', 'ellipsis_message', 'checkmark_shield_fill',
    'list_bullet_square', 'square_fill_grid_2x2'
  ]);
  const badSymbols = [];
  for (const file of allEtsFiles) {
    const content = fs.readFileSync(file, 'utf8');
    const symRegex = /\$r\(\s*['"]sys\.symbol\.([A-Za-z0-9_]+)['"]\s*\)/g;
    let m;
    while ((m = symRegex.exec(content)) !== null) {
      if (!verifiedSymbols.has(m[1])) {
        badSymbols.push(`${path.relative(ROOT, file)}: 未核验的系统图标 sys.symbol.${m[1]}`);
      }
    }
  }
  assert.equal(badSymbols.length, 0, `存在未核验的 sys.symbol 图标资源:\n${badSymbols.join('\n')}`);

  const wordingHits = [];
  for (const file of allEtsFiles) {
    const content = fs.readFileSync(file, 'utf8');
    if (content.includes('喜事')) {
      wordingHits.push(path.relative(ROOT, file));
    }
  }
  const strJson = fs.readFileSync(path.join(ROOT, 'entry/src/main/resources/base/element/string.json'), 'utf8');
  if (strJson.includes('喜事')) {
    wordingHits.push('entry/src/main/resources/base/element/string.json');
  }
  assert.equal(wordingHits.length, 0, `以下文件仍存在单一「喜事」文案（应兼顾红白事）:\n${wordingHits.join('\n')}`);
});

check('Wave 11 全尺寸手机屏幕、大字号、折叠屏/平板与软键盘响应式适配门禁', () => {
  const entryAbilitySrc = fs.readFileSync(path.join(ETS_ROOT, 'entryability/EntryAbility.ets'), 'utf8');
  assert.ok(
    entryAbilitySrc.includes('KeyboardAvoidMode') &&
    entryAbilitySrc.includes('setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)'),
    'EntryAbility 必须启用 KeyboardAvoidMode.RESIZE 防止软键盘遮挡表单输入与底部按钮'
  );

  const themeSrc = fs.readFileSync(path.join(ETS_ROOT, 'constants/ThemeConstants.ets'), 'utf8');
  assert.ok(themeSrc.includes('MAX_CONTENT_WIDTH: number = 680'), 'ThemeConstants 应统一声明 MAX_CONTENT_WIDTH');

  const maxWidthHosts = [
    'pages/Index.ets',
    'pages/RecordEditorPage.ets',
    'pages/ReminderEditorPage.ets',
    'pages/BatchImportPage.ets',
    'pages/GiftBookDetailPage.ets',
    'pages/ContactDetailPage.ets',
    'pages/PendingRepayPage.ets',
    'pages/BackupPrivacyPage.ets',
    'pages/AppInfoPage.ets',
    'views/LedgerHomeView.ets',
    'views/ContactsView.ets',
    'views/AnalyticsView.ets',
    'views/CalendarProfileView.ets',
    'views/MineProfileView.ets',
    'components/GiftBookManagerView.ets',
    'components/PendingRepayListView.ets'
  ];
  for (const rel of maxWidthHosts) {
    const src = fs.readFileSync(path.join(ETS_ROOT, rel), 'utf8');
    assert.ok(src.includes('LayoutConstants.MAX_CONTENT_WIDTH'), `${rel} 必须使用 LayoutConstants.MAX_CONTENT_WIDTH 居中限宽`);
    if (rel !== 'pages/Index.ets' && rel !== 'pages/PendingRepayPage.ets') {
      assert.ok(src.includes('.align(Alignment.Top)'), `${rel} 的 Scroll 容器应设置 .align(Alignment.Top) 避免平板/横屏短内容垂直居中漂浮`);
    }
  }

  // 严禁姓名栏继续硬编码易引发 320vp 窄屏碰撞的 maxWidth
  const contactsSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/ContactsView.ets'), 'utf8');
  const contactNameBlock = contactsSrc.match(/Text\(item\.contact\.name\)[\s\S]*?\.flexShrink\(1\)/);
  assert.ok(contactNameBlock !== null && !contactNameBlock[0].includes('maxWidth: 104'), 'ContactsView 姓名不得硬编码 maxWidth: 104');
  assert.ok(contactsSrc.includes("Text('收TA礼')") && contactsSrc.includes('minTextFontSize: 10'), 'ContactsView 收/送金额应支持上下排版与自动缩字防截断');

  const recordRowSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/GiftRecordRow.ets'), 'utf8');
  assert.ok(!recordRowSrc.includes('constraintSize({ maxWidth: 112 })'), 'GiftRecordRow 姓名不得硬编码 maxWidth: 112');
  assert.ok(recordRowSrc.includes('maxWidth: 128') && recordRowSrc.includes('minTextFontSize: 11'), 'GiftRecordRow 右侧金额列应限宽并启用自动缩字');

  const analyticsSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/AnalyticsView.ets'), 'utf8');
  assert.ok(!analyticsSrc.includes('constraintSize({ maxWidth: 118 })'), 'AnalyticsView 排行姓名不得硬编码 maxWidth: 118');
  assert.ok(analyticsSrc.includes('minTextFontSize: 10'), 'AnalyticsView KPI 卡片金额应启用自动缩字适配 320vp');

  const contactDetailSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/ContactDetailPage.ets'), 'utf8');
  assert.ok(!contactDetailSrc.includes('constraintSize({ maxWidth: 150 })'), 'ContactDetailPage 姓名不得硬编码 maxWidth: 150');

  // 礼簿封面卡不得写死 height(144) 以防大字号裁切
  const bmSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/GiftBookManagerView.ets'), 'utf8');
  assert.ok(
    bmSrc.includes('ItemAlign.Stretch') && bmSrc.includes('constraintSize({ minHeight: 144 })') && bmSrc.includes('wrap: FlexWrap.Wrap'),
    'GiftBookManagerView 封面卡应使用 Stretch + minHeight 防大字号裁切，封面色块应支持自动换行'
  );

  // 事由网格与日期网格大字号自适应
  const catGridSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/CategoryGridSelector.ets'), 'utf8');
  assert.ok(catGridSrc.includes('.minFontSize(10)') && catGridSrc.includes('minHeight: 38'), 'CategoryGridSelector 必须支持 320vp 与大字号缩放');

  const pickerSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/LunarDatePickerDialog.ets'), 'utf8');
  assert.ok(pickerSrc.includes('minHeight: 42') && pickerSrc.includes('.minFontSize(12)'), 'LunarDatePickerDialog 必须支持窄屏年月标题与大字号日期格自适应');

  const calSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/CalendarProfileView.ets'), 'utf8');
  assert.ok(calSrc.includes('minHeight: 50') && calSrc.includes('minHeight: 44') && calSrc.includes('wrap: FlexWrap.Wrap'), 'CalendarProfileView 月历格与当日事项抬头应适配窄屏与大字号');

  // 待还人情列表双层兄弟布局防 320vp 碰撞
  const pendSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/PendingRepayListView.ets'), 'utf8');
  assert.ok(pendSrc.includes('minTextFontSize: 11') && pendSrc.includes("Button('已还')") && pendSrc.includes("Button('去回礼')"), 'PendingRepayListView 应采用双层防挤压排版并支持金额自动缩字');

  // 隐私锁键盘与桌面服务卡片缩放保护
  const lockSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/PrivacyLockOverlay.ets'), 'utf8');
  assert.ok(lockSrc.includes('maxWidth: 304') && lockSrc.includes('minWidth: 52, maxWidth: 78'), 'PrivacyLockOverlay 数字键盘应适配窄悬浮窗至平板');

  const widgetSrc = fs.readFileSync(path.join(ETS_ROOT, 'widget/pages/GiftWidgetCard.ets'), 'utf8');
  assert.ok(widgetSrc.includes('.minFontSize(13)') && widgetSrc.includes('.minFontSize(10)'), 'GiftWidgetCard 金额应支持自适应缩字防裁切');

  const recordEdSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/RecordEditorPage.ets'), 'utf8');
  assert.ok(recordEdSrc.includes('wrap: FlexWrap.Wrap'), 'RecordEditorPage 亲友联想栏应支持窄屏自动换行');

  const batchSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/BatchImportPage.ets'), 'utf8');
  assert.ok(batchSrc.includes('wrap: FlexWrap.Wrap'), 'BatchImportPage 解析汇总栏应支持窄屏自动换行');

  const bookDetailSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/GiftBookDetailPage.ets'), 'utf8');
  assert.ok(bookDetailSrc.includes('wrap: FlexWrap.Wrap'), 'GiftBookDetailPage 快捷工具栏应支持大字号/窄屏自动换行');

  const backupSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/BackupPrivacyPage.ets'), 'utf8');
  assert.ok(backupSrc.includes('.minFontSize(13)'), 'BackupPrivacyPage 长标题应支持窄屏自适应缩字');

  // 核验所有 .minFontSize(...) 均 >= 10（满足华为视觉规范最小字号要求）
  const smallMinFonts = [];
  for (const file of allUiEtsFiles) {
    const content = fs.readFileSync(file, 'utf8');
    const regex = /(?:\.minFontSize\(|minFontSize:\s*|minTextFontSize:\s*)(\d+(?:\.\d+)?)/g;
    let m;
    while ((m = regex.exec(content)) !== null) {
      const val = Number.parseFloat(m[1]);
      if (val > 0 && val < 10) {
        smallMinFonts.push(`${path.relative(ROOT, file)}: minFontSize=${val}`);
      }
    }
  }
  assert.equal(smallMinFonts.length, 0, `存在低于 10fp 的 minFontSize:\n${smallMinFonts.join('\n')}`);
});

check('Wave 12 华为对比度(>=4.5:1)、弹性滚动、无障碍朗读、返回键与子页顶栏大字号合规门禁', () => {
  const lum = (hex) => {
    const h = hex.replace('#', '');
    const rgb = [0, 2, 4].map((i) => {
      const c = Number.parseInt(h.slice(i, i + 2), 16) / 255;
      return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
    });
    return 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2];
  };
  const contrastRatio = (fg, bg) => {
    const l1 = Math.max(lum(fg), lum(bg));
    const l2 = Math.min(lum(fg), lum(bg));
    return (l1 + 0.05) / (l2 + 0.05);
  };

  const themeSrc = fs.readFileSync(path.join(ETS_ROOT, 'constants/ThemeConstants.ets'), 'utf8');
  const getColor = (name) => {
    const m = themeSrc.match(new RegExp(`static readonly ${name}: string = '(#[0-9A-Fa-f]{6})'`));
    assert.ok(m, `未找到 ThemeColors.${name}`);
    return m[1];
  };
  const pairs = [
    ['INK_MUTED on PAPER_BG', getColor('INK_MUTED'), getColor('PAPER_BG')],
    ['INK_MUTED on PAPER_SURFACE', getColor('INK_MUTED'), getColor('PAPER_SURFACE')],
    ['INK_MUTED on PAPER_CARD', getColor('INK_MUTED'), getColor('PAPER_CARD')],
    ['GOLD_DARK on GOLD_SOFT', getColor('GOLD_DARK'), getColor('GOLD_SOFT')],
    ['AMBER on AMBER_SOFT', getColor('AMBER'), getColor('AMBER_SOFT')],
    ['WHITE on AMBER', '#FFFFFF', getColor('AMBER')],
    ['JADE on JADE_SOFT', getColor('JADE'), getColor('JADE_SOFT')],
    ['VERMILION on VERMILION_SOFT', getColor('VERMILION'), getColor('VERMILION_SOFT')]
  ];
  for (const [desc, fg, bg] of pairs) {
    assert.ok(contrastRatio(fg, bg) >= 4.5, `${desc} 对比度不足 4.5:1 (${contrastRatio(fg, bg).toFixed(2)})`);
  }

  const paletteMatches = [...themeSrc.matchAll(/new ThemePalette\('[^']+',\s*'[^']+',\s*'(#[0-9A-Fa-f]{6})'/g)];
  assert.equal(paletteMatches.length, 4);
  for (const pm of paletteMatches) {
    assert.ok(contrastRatio('#FFFFFF', pm[1]) >= 4.5, `主题色 ${pm[1]} 白字对比度不足 4.5:1`);
  }

  const appConstSrc = fs.readFileSync(path.join(ETS_ROOT, 'constants/AppConstants.ets'), 'utf8');
  const catMatches = [...appConstSrc.matchAll(/new CategoryOption\('([^']+)',\s*'[^']+',\s*'[^']+',\s*'(#[0-9A-Fa-f]{6})',[^,]+,\s*'(#[0-9A-Fa-f]{6})'\)/g)];
  assert.ok(catMatches.length >= 11);
  for (const cm of catMatches) {
    assert.ok(contrastRatio(cm[2], cm[3]) >= 4.5, `事由 ${cm[1]} (${cm[2]} on ${cm[3]}) 对比度不足 4.5:1`);
  }

  const idxSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/Index.ets'), 'utf8');
  assert.ok(idxSrc.includes('onBackPress(): boolean'), 'Index 应支持子 Tab 返回至首页礼簿');
  assert.ok(idxSrc.includes("accessibilityText('记一笔人情往来')"), 'Index 中央悬浮按钮应配备无障碍朗读标签');

  const bookMgrSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/GiftBookManagerView.ets'), 'utf8');
  assert.ok(bookMgrSrc.includes('.constraintSize({ minHeight: 144 })\n              .justifyContent(FlexAlign.SpaceBetween)'), 'GiftBookManagerView 右侧栏应使用 minHeight+SpaceBetween 替代不定高 layoutWeight');

  const subpages = [
    'pages/PendingRepayPage.ets',
    'pages/BackupPrivacyPage.ets',
    'pages/AppInfoPage.ets',
    'pages/ContactDetailPage.ets',
    'pages/GiftBookDetailPage.ets',
    'pages/BatchImportPage.ets',
    'pages/RecordEditorPage.ets',
    'pages/ReminderEditorPage.ets'
  ];
  for (const sp of subpages) {
    const src = fs.readFileSync(path.join(ETS_ROOT, sp), 'utf8');
    assert.ok(src.includes('.minFontSize(11)'), `${sp} 顶栏侧边按钮应支持大字号自适应缩字`);
    if (sp !== 'pages/PendingRepayPage.ets') {
      assert.ok(src.includes('.edgeEffect(EdgeEffect.Spring)'), `${sp} 主滚动容器应开启 Spring 回弹`);
    }
  }

  const ringSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/RingChartView.ets'), 'utf8');
  const barSrc = fs.readFileSync(path.join(ETS_ROOT, 'components/BarTrendChart.ets'), 'utf8');
  assert.ok(ringSrc.includes('.accessibilityText(') && barSrc.includes('.accessibilityText('), '图表 Canvas 应配备无障碍朗读描述');

  const widgetSrc2 = fs.readFileSync(path.join(ETS_ROOT, 'widget/pages/GiftWidgetCard.ets'), 'utf8');
  assert.ok(!widgetSrc2.includes('#B8FFFFFF') && !widgetSrc2.includes('#A8FFFFFF') && !widgetSrc2.includes('#C87A19'), '桌面服务卡片不应保留低对比度文字色');

  const scrollChecked = [
    'views/LedgerHomeView.ets',
    'views/ContactsView.ets',
    'views/AnalyticsView.ets',
    'views/CalendarProfileView.ets',
    'views/MineProfileView.ets',
    'components/GiftBookManagerView.ets',
    'components/PendingRepayListView.ets'
  ];
  for (const sv of scrollChecked) {
    const src = fs.readFileSync(path.join(ETS_ROOT, sv), 'utf8');
    assert.ok(src.includes('.edgeEffect(EdgeEffect.Spring)'), `${sv} 应开启 Spring 回弹动画`);
  }
});

check('版本更新零丢数配置、数据库迁移与原子快照保护门禁', () => {
  const appCfg = parsedConfigs.get('AppScope/app.json5').app;
  assert.equal(appCfg.bundleName, 'com.antigeneeal.giftbook', 'bundleName 不可变更，否则覆盖更新将无法继承原应用沙箱数据');
  assert.ok(typeof appCfg.versionCode === 'number' && appCfg.versionCode >= 1000000, 'versionCode 必须单调递增且 >= 1000000');

  const backupCfg = parsedConfigs.get('entry/src/main/resources/base/profile/backup_config.json');
  assert.equal(backupCfg.allowToBackupRestore, true, 'backup_config.json 必须保持 allowToBackupRestore=true');

  const constSrc = fs.readFileSync(path.join(ETS_ROOT, 'constants/AppConstants.ets'), 'utf8');
  assert.ok(constSrc.includes("DB_NAME: string = 'liji_giftbook.db'"), 'DB_NAME 不可变更');
  assert.ok(constSrc.includes("PREFS_NAME: string = 'liji_giftbook_prefs'"), 'PREFS_NAME 不可变更');
  assert.ok(
    constSrc.includes(`APP_VERSION_CODE: number = ${appCfg.versionCode}`),
    'AppConstants.APP_VERSION_CODE 必须与 AppScope/app.json5 versionCode 保持一致'
  );
  assert.ok(
    constSrc.includes(`APP_VERSION_NAME: string = '${appCfg.versionName}'`),
    'AppConstants.APP_VERSION_NAME 必须与 AppScope/app.json5 versionName 保持一致'
  );

  const rdbSrc = fs.readFileSync(path.join(ETS_ROOT, 'database/RdbHelper.ets'), 'utf8');
  const rdbCodeOnly = rdbSrc
    .replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/\/\/.*$/gm, '');
  assert.ok(!/DROP\s+TABLE/i.test(rdbCodeOnly), 'RdbHelper 严禁出现 DROP TABLE 破坏性建表语句');
  assert.ok(!/allowRebuild\s*:\s*true/.test(rdbCodeOnly), 'RdbHelper 严禁开启 allowRebuild: true 导致异常重建清库');
  assert.ok(
    rdbSrc.includes('ensureSchemaUpToDate') &&
    rdbSrc.includes('runInTransaction') &&
    rdbSrc.includes('addColumnIfMissing') &&
    rdbSrc.includes('PRE_UPGRADE_RDB_BACKUP_NAME') &&
    rdbSrc.includes('rdb.beginTransaction()') &&
    rdbSrc.includes('rdb.commit()') &&
    rdbSrc.includes('rdb.rollBack()'),
    'RdbHelper 必须具备版本化增量迁移、升级前自动备份、事务回滚与跨版本恢复校验'
  );

  const safeFileSrc = fs.readFileSync(path.join(ETS_ROOT, 'utils/SafeFileUtil.ets'), 'utf8');
  assert.ok(
    safeFileSrc.includes('renameSync') && safeFileSrc.includes('.tmp'),
    'SafeFileUtil 必须采用临时文件 + 原子重命名机制避免快照被截断损坏'
  );
  assert.ok(
    !safeFileSrc.includes('@kit.ArkUI') && !safeFileSrc.includes('@kit.FormKit'),
    'SafeFileUtil 必须保持隔离进程兼容，禁止引入 ArkUI/FormKit'
  );
});

check('正式上架发布就绪门禁（零演示数据/调试日志、最小权限、脱敏日志、合规 PNG 图标与混淆规则安全）', () => {
  const mainEtsFiles = walkFiles(ETS_ROOT, ['.ets']);
  const forbiddenDemoTokens = [
    'seedSampleData',
    'createSeedContact',
    'createSeedRecord',
    'handleSeedSample',
    'clearAllDataWithoutSeed',
    'PREF_KEY_SAMPLE_SEEDED',
    'sampleSeeded',
    'setSampleSeeded',
    'book_demo_',
    'ct_demo_',
    'rec_demo_',
    'rem_demo_',
    '载入示例体验数据',
    '示例数据已载入',
    '林致远',
    '苏晚晴',
    '陈明德',
    '周景行',
    '顾清欢',
    '沈砚白'
  ];
  const releaseViolations = [];
  for (const file of mainEtsFiles) {
    const rel = path.relative(ROOT, file);
    const content = fs.readFileSync(file, 'utf8');
    for (const token of forbiddenDemoTokens) {
      if (content.includes(token)) {
        releaseViolations.push(`${rel}: 残留演示/示例标识符或文案 "${token}"`);
      }
    }
    const codeOnly = content.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/.*$/gm, '');
    if (/\bconsole\.(?:log|warn|error|debug|info)\s*\(/.test(codeOnly)) {
      releaseViolations.push(`${rel}: 存在 console.* 调试输出，应统一使用脱敏 Logger`);
    }
  }

  // 确认发布日志不向 public hilog 打印用户隐私标题或导出路径
  const reminderSyncSrc = fs.readFileSync(path.join(ETS_ROOT, 'service/ReminderSyncService.ets'), 'utf8');
  if (/Logger\.\w+\([^)]*event\.title/.test(reminderSyncSrc)) {
    releaseViolations.push('ReminderSyncService.ets: Logger 输出包含用户 event.title 隐私内容');
  }
  const backupSvcSrc = fs.readFileSync(path.join(ETS_ROOT, 'service/BackupService.ets'), 'utf8');
  if (/Logger\.\w+\([^)]*targetUri/.test(backupSvcSrc)) {
    releaseViolations.push('BackupService.ets: Logger 输出包含导出文件路径 targetUri');
  }

  // 确认权限声明符合纯离线最小必要原则
  const modPerms = (parsedConfigs.get('entry/src/main/module.json5').module.requestPermissions || []).map((p) => p.name);
  if (modPerms.includes('ohos.permission.INTERNET')) {
    releaseViolations.push('module.json5: 不应声明网络权限 ohos.permission.INTERNET');
  }
  assert.deepEqual(
    modPerms.slice().sort(),
    ['ohos.permission.ACCESS_BIOMETRIC', 'ohos.permission.PUBLISH_AGENT_REMINDER'],
    'module.json5 权限清单必须严格收敛为生物识别与后台代理提醒两项'
  );

  // 确认 obfuscation-rules.txt 存在且不破坏 JSON/卡片/路由属性名
  const obfPath = path.join(ROOT, 'entry/obfuscation-rules.txt');
  assert.ok(fs.existsSync(obfPath), '缺少 entry/obfuscation-rules.txt');
  const obfContent = fs.readFileSync(obfPath, 'utf8').replace(/#.*$/gm, '');
  if (obfContent.includes('-enable-property-obfuscation') || obfContent.includes('-enable-filename-obfuscation')) {
    releaseViolations.push('entry/obfuscation-rules.txt: 启用 property/filename 混淆将破坏 JSON 备份模型、卡片键名与页面路由');
  }

  // 校验桌面图标为 512×512 PNG，启动图标符合华为 @performance/start-window-icon-check（<= 256×256 PNG，且 AppScope 与 entry 一致）
  const iconSpecs = [
    ['AppScope/resources/base/media/background.png', 512],
    ['AppScope/resources/base/media/foreground.png', 512],
    ['AppScope/resources/base/media/startIcon.png', 256],
    ['entry/src/main/resources/base/media/background.png', 512],
    ['entry/src/main/resources/base/media/foreground.png', 512],
    ['entry/src/main/resources/base/media/startIcon.png', 256]
  ];
  for (const [relPng, expectedSize] of iconSpecs) {
    const absPng = path.join(ROOT, relPng);
    assert.ok(fs.existsSync(absPng), `缺少上架图标资源: ${relPng}`);
    const buf = fs.readFileSync(absPng);
    assert.ok(
      buf.length >= 24 &&
      buf[0] === 0x89 && buf[1] === 0x50 && buf[2] === 0x4E && buf[3] === 0x47,
      `图标不是合法 PNG 文件: ${relPng}`
    );
    const width = buf.readUInt32BE(16);
    const height = buf.readUInt32BE(20);
    assert.ok(width === expectedSize && height === expectedSize, `图标尺寸应为 ${expectedSize}×${expectedSize}，实际 ${width}×${height}: ${relPng}`);
  }
  const appStartIcon = fs.readFileSync(path.join(ROOT, 'AppScope/resources/base/media/startIcon.png'));
  const entryStartIcon = fs.readFileSync(path.join(ROOT, 'entry/src/main/resources/base/media/startIcon.png'));
  assert.ok(appStartIcon.equals(entryStartIcon), 'AppScope 与 entry 的 startIcon.png 必须保持一致，避免启动页显示旧版图标');

  // 校验关键写库/删库 Promise 均具备 .catch() 异常处理，避免真机未捕获异常
  for (const [rel, methodName] of [
    ['pages/ContactDetailPage.ets', 'deleteContact'],
    ['pages/GiftBookDetailPage.ets', 'deleteBook'],
    ['pages/ReminderEditorPage.ets', 'deleteReminder'],
    ['views/MineProfileView.ets', 'clearAllData'],
    ['views/LedgerHomeView.ets', 'toggleRepayStatus'],
    ['pages/ContactDetailPage.ets', 'toggleRepayStatus'],
    ['pages/GiftBookDetailPage.ets', 'toggleRepayStatus'],
    ['pages/AppInfoPage.ets', 'revokePrivacyConsent']
  ]) {
    const s = fs.readFileSync(path.join(ETS_ROOT, rel), 'utf8');
    const idx = s.indexOf(`.${methodName}(`);
    assert.ok(idx >= 0 && s.slice(idx, idx + 600).includes('.catch('), `${rel} 调用 ${methodName} 必须包含 .catch() 错误处理`);
  }

  // 校验输入键盘类型与隐私前置门禁（4 位数字 PIN 用 NUMBER_PASSWORD、电话用 PhoneNumber、未同意隐私政策前不调用 userAuth）
  const mineSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/MineProfileView.ets'), 'utf8');
  assert.ok(
    mineSrc.includes('settings.privacyConsentAccepted ? privacy.isBiometricSupported() : false'),
    'MineProfileView.refreshAll 必须在隐私政策已同意后才调用 isBiometricSupported()'
  );
  assert.ok(!mineSrc.includes('InputType.Password'), 'MineProfileView 的 4 位数字 PIN 不应使用全键盘 InputType.Password');
  assert.equal(
    (mineSrc.match(/InputType\.NUMBER_PASSWORD/g) || []).length,
    2,
    'MineProfileView 的新密码与确认密码输入框应均为 InputType.NUMBER_PASSWORD'
  );
  assert.ok(mineSrc.includes('this.pinSaving') && mineSrc.includes('.enabled(!this.pinSaving)'), 'MineProfileView 保存隐私密码应具备防连点状态锁');
  const contactDetailSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/ContactDetailPage.ets'), 'utf8');
  assert.ok(
    contactDetailSrc.includes("TextInput({ placeholder: '联系电话（选填）'") && contactDetailSrc.includes('InputType.PhoneNumber'),
    'ContactDetailPage 联系电话输入框应使用 InputType.PhoneNumber'
  );

  // 校验年度筛选防滞留重置、详情页还礼防连点与长文案省略防溢出
  const ledgerSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/LedgerHomeView.ets'), 'utf8');
  assert.ok(ledgerSrc.includes('!this.availableYears.includes(this.selectedYear)'), 'LedgerHomeView 删除旧年份最后一条记录后应重置 selectedYear');
  const analyticsSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/AnalyticsView.ets'), 'utf8');
  assert.ok(analyticsSrc.includes('!this.availableYears.includes(this.selectedYear)'), 'AnalyticsView 删除旧年份最后一条记录后应重置 selectedYear');
  const bookDetailSrc = fs.readFileSync(path.join(ETS_ROOT, 'pages/GiftBookDetailPage.ets'), 'utf8');
  assert.ok(bookDetailSrc.includes('this.filePickerBusy || this.deleting || this.book.id.length === 0'), 'GiftBookDetailPage 导出 CSV 应拦截空 book.id 与删除中状态');
  assert.ok(bookDetailSrc.includes('this.togglingIds.has(item.id)'), 'GiftBookDetailPage 还礼切换应具备防连点保护');
  assert.ok(contactDetailSrc.includes('this.togglingIds.has(item.id)'), 'ContactDetailPage 还礼切换应具备防连点保护');
  const calendarSrc = fs.readFileSync(path.join(ETS_ROOT, 'views/CalendarProfileView.ets'), 'utf8');
  assert.ok(calendarSrc.includes("Text('即将到来的人情提醒')") && calendarSrc.includes('.flexShrink(1)'), 'CalendarProfileView 提醒标题栏应具备 flexShrink/Ellipsis 防溢出');
  assert.ok((mineSrc.match(/\.textOverflow\(\{ overflow: TextOverflow\.Ellipsis \}\)/g) || []).length >= 3, 'MineProfileView 设置行标题与副标题应配置 Ellipsis');

  // 校验 AppGallery Connect 1024×1024 无透明通道商店主图标
  const storeIconRel = 'release_assets/app_icon_1024x1024.png';
  const storeIconAbs = path.join(ROOT, storeIconRel);
  assert.ok(fs.existsSync(storeIconAbs), `缺少 1024×1024 上架商店图标: ${storeIconRel}`);
  const storeBuf = fs.readFileSync(storeIconAbs);
  assert.ok(
    storeBuf.length >= 26 &&
    storeBuf.length < 2 * 1024 * 1024 &&
    storeBuf[0] === 0x89 && storeBuf[1] === 0x50 && storeBuf[2] === 0x4E && storeBuf[3] === 0x47,
    `商店图标不是合法 PNG 或超过 2MB: ${storeIconRel}`
  );
  const storeW = storeBuf.readUInt32BE(16);
  const storeH = storeBuf.readUInt32BE(20);
  const storeColorType = storeBuf[25]; // PNG color type 2 = truecolor RGB (no alpha)
  assert.ok(storeW === 1024 && storeH === 1024, `商店图标尺寸必须为 1024×1024，实际 ${storeW}×${storeH}`);
  assert.equal(storeColorType, 2, `商店图标应为无透明通道 RGB PNG (colorType=2)，实际 ${storeColorType}`);

  assert.equal(releaseViolations.length, 0, `上架发布门禁未通过:\n${releaseViolations.join('\n')}`);
});

console.log('\n=== 3. 核心业务 .ets 模块真实代码单元测试 ===');

const pureModules = [
  'constants/ThemeConstants.ets',
  'constants/AppConstants.ets',
  'model/GiftBook.ets',
  'model/GiftRecord.ets',
  'model/Contact.ets',
  'model/ReminderEvent.ets',
  'model/StatisticsModel.ets',
  'model/SettingsModel.ets',
  'utils/DateUtil.ets',
  'utils/FormatUtil.ets',
  'utils/CryptoUtil.ets',
  'utils/BackupCodec.ets',
  'utils/AnalyticsEngine.ets',
  'utils/CalendarHelper.ets',
  'utils/GiftTextParser.ets'
];

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'liji-arkts-test-'));
try {
  for (const rel of pureModules) {
    const srcPath = path.join(ETS_ROOT, rel);
    const dstPath = path.join(tmpDir, rel.replace(/\.ets$/, '.ts'));
    fs.mkdirSync(path.dirname(dstPath), { recursive: true });
    const raw = fs.readFileSync(srcPath, 'utf8');
    // Append .ts to relative ESM imports for Node native TypeScript execution
    const rewritten = raw.replace(/(from\s+['"])(\.[^'"]+)(['"])/g, '$1$2.ts$3');
    fs.writeFileSync(dstPath, rewritten, 'utf8');
  }

  const runnerScript = `
import assert from 'node:assert/strict';
import { AppConstants, GiftDirection, ReminderStatus, RepayStatus } from './constants/AppConstants.ts';
import { ThemePalettes } from './constants/ThemeConstants.ts';
import { Contact } from './model/Contact.ts';
import { GiftBook } from './model/GiftBook.ts';
import { GiftRecord, RecordFilter } from './model/GiftRecord.ts';
import { ReminderEvent } from './model/ReminderEvent.ts';
import { BackupPayload, LatestBackupInfo, PrivacySettings } from './model/SettingsModel.ts';
import { AnalyticsEngine } from './utils/AnalyticsEngine.ts';
import { BackupCodec } from './utils/BackupCodec.ts';
import { CalendarHelper } from './utils/CalendarHelper.ts';
import { CryptoUtil } from './utils/CryptoUtil.ts';
import { DateUtil } from './utils/DateUtil.ts';
import { FormatUtil } from './utils/FormatUtil.ts';
import { GiftTextParser } from './utils/GiftTextParser.ts';

function run(label, fn) {
  fn();
  console.log('  [PASS] ' + label);
}

run('农历转换：2024/2025/2026 春节、中秋、闰月与干支生肖准确', () => {
  const cny2024 = DateUtil.solarToLunar('2024-02-10');
  assert.equal(cny2024.shortText, '正月初一');
  assert.equal(cny2024.ganZhiYear, '甲辰年');
  assert.equal(cny2024.zodiac, '龙');
  assert.equal(cny2024.festival, '春节');

  const cny2025 = DateUtil.solarToLunar('2025-01-29');
  assert.equal(cny2025.shortText, '正月初一');
  assert.equal(cny2025.ganZhiYear, '乙巳年');
  assert.equal(cny2025.zodiac, '蛇');

  // 2025 闰六月初一为 2025-07-25，以及闰月后月份不得重复进入闰月（Wave 7 回归）
  assert.equal(DateUtil.solarToLunar('2025-07-24').shortText, '六月三十');
  const leap2025 = DateUtil.solarToLunar('2025-07-25');
  assert.equal(leap2025.isLeap, true);
  assert.equal(leap2025.shortText, '闰六月初一');
  assert.equal(DateUtil.solarToLunar('2025-08-22').shortText, '闰六月廿九');
  const afterLeap2025 = DateUtil.solarToLunar('2025-08-23');
  assert.equal(afterLeap2025.isLeap, false);
  assert.equal(afterLeap2025.shortText, '七月初一');
  const midAutumn2025 = DateUtil.solarToLunar('2025-10-06');
  assert.equal(midAutumn2025.isLeap, false);
  assert.equal(midAutumn2025.shortText, '八月十五');
  assert.equal(midAutumn2025.festival, '中秋节');
  assert.equal(DateUtil.solarToLunar('2025-12-31').shortText, '冬月十二');
  assert.equal(DateUtil.solarToLunar('2012-06-19').shortText, '五月初一');
  assert.equal(DateUtil.solarToLunar('2018-02-15').shortText, '腊月三十');
  assert.equal(DateUtil.solarToLunar('2026-12-25').shortText, '冬月十七');
  assert.equal(DateUtil.solarToLunar('2027-02-05').shortText, '腊月廿九');
  assert.equal(DateUtil.solarToLunar('2027-02-06').shortText, '正月初一');
  assert.equal(DateUtil.solarToLunar('2027-02-06').festival, '春节');
  assert.equal(DateUtil.solarToLunar('2029-02-12').shortText, '腊月廿九');
  assert.equal(DateUtil.solarToLunar('2030-02-02').shortText, '腊月三十');
  assert.equal(DateUtil.solarToLunar('2030-02-03').shortText, '正月初一');
  assert.equal(DateUtil.solarToLunar('2099-12-31').shortText, '冬月二十');

  const cny2026 = DateUtil.solarToLunar('2026-02-17');
  assert.equal(cny2026.shortText, '正月初一');
  assert.equal(cny2026.ganZhiYear, '丙午年');
  assert.equal(cny2026.zodiac, '马');

  const midAutumn2026 = DateUtil.solarToLunar('2026-09-25');
  assert.equal(midAutumn2026.shortText, '八月十五');
  assert.equal(midAutumn2026.festival, '中秋节');

  // 1900-01-31 至 2100-12-31 全区间单调性与闰月唯一性校验
  let prevKey = '';
  const leapMonthsSeen = new Set<string>();
  let prevIsLeap = false;
  let prevYearMonth = '';
  for (let t = Date.UTC(1900, 0, 31); t <= Date.UTC(2100, 11, 31); t += 86400000) {
    const dt = new Date(t);
    const iso = dt.getUTCFullYear() + '-' + String(dt.getUTCMonth() + 1).padStart(2, '0') + '-' + String(dt.getUTCDate()).padStart(2, '0');
    const info = DateUtil.solarToLunar(iso);
    assert.ok(info.lunarMonth >= 1 && info.lunarMonth <= 12, iso + ' 月份越界: ' + info.lunarMonth);
    assert.ok(info.lunarDay >= 1 && info.lunarDay <= 30, iso + ' 日期越界: ' + info.lunarDay);
    const ymKey = info.lunarYear + '-' + (info.isLeap ? 'L' : 'N') + '-' + info.lunarMonth;
    if (ymKey !== prevYearMonth) {
      assert.equal(info.lunarDay, 1, iso + ' 月份切换首日必须为初一，实得 ' + info.shortText);
      if (info.isLeap) {
        assert.equal(leapMonthsSeen.has(String(info.lunarYear)), false, iso + ' 同一年份不得重复出现闰月');
        leapMonthsSeen.add(String(info.lunarYear));
      }
      prevYearMonth = ymKey;
    }
    const curKey = ymKey + '-' + String(info.lunarDay).padStart(2, '0');
    assert.notEqual(curKey, prevKey, iso + ' 农历日期重复');
    prevKey = curKey;
    prevIsLeap = info.isLeap;
  }
  assert.equal(prevIsLeap, false);

  assert.equal(DateUtil.daysBetween('2026-12-19', '2026-12-28'), 9);
  assert.equal(DateUtil.addDays('2026-12-19', 12), '2026-12-31');
  assert.equal(DateUtil.isValidDateString('2026-02-29'), false);
  assert.equal(DateUtil.isValidDateString('2024-02-29'), true);
  assert.equal(DateUtil.formatTimestamp(0), '');
  assert.equal(DateUtil.formatTimestamp(-100), '');
  assert.equal(DateUtil.formatTimestamp(Number.NaN), '');
  assert.equal(DateUtil.formatTimestamp(new Date(2026, 4, 18, 9, 5).getTime()), '2026-05-18 09:05');
});

run('金额格式化、隐私脱敏与传统礼簿中文大写金额准确', () => {
  assert.equal(FormatUtil.formatAmount(1200, false), '¥1,200');
  assert.equal(FormatUtil.formatAmount(1288.5, false), '¥1,288.50');
  assert.equal(FormatUtil.formatAmount(1200, true), '¥ ****');
  assert.equal(FormatUtil.formatSignedAmount(600, GiftDirection.RECEIVE, false), '+¥600');
  assert.equal(FormatUtil.formatSignedAmount(600, GiftDirection.GIVE, false), '-¥600');
  assert.equal(FormatUtil.formatNetBalance(500, false), '+¥500');
  assert.equal(FormatUtil.formatNetBalance(-300, false), '-¥300');

  assert.equal(FormatUtil.toChineseCapitalAmount(0), '零元整');
  assert.equal(FormatUtil.toChineseCapitalAmount(0.5), '伍角');
  assert.equal(FormatUtil.toChineseCapitalAmount(0.09), '玖分');
  assert.equal(FormatUtil.toChineseCapitalAmount(200), '贰佰元整');
  assert.equal(FormatUtil.toChineseCapitalAmount(600), '陆佰元整');
  assert.equal(FormatUtil.toChineseCapitalAmount(1005), '壹仟零伍元整');
  assert.equal(FormatUtil.toChineseCapitalAmount(1288.5), '壹仟贰佰捌拾捌元伍角');
  assert.equal(FormatUtil.toChineseCapitalAmount(10000), '壹万元整');
  assert.equal(FormatUtil.toChineseCapitalAmount(10086.09), '壹万零捌拾陆元零玖分');
  assert.equal(FormatUtil.toChineseCapitalAmount(100500), '壹拾万零伍佰元整');
  assert.equal(FormatUtil.toChineseCapitalAmount(102000), '壹拾万零贰仟元整');
  assert.equal(FormatUtil.toChineseCapitalAmount(100000001), '壹亿零壹元整');
});

run('纯 ArkTS SHA-256 符合 NIST 标准向量且加盐 PIN 校验准确', () => {
  assert.equal(
    CryptoUtil.sha256Hex(''),
    'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'
  );
  assert.equal(
    CryptoUtil.sha256Hex('abc'),
    'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
  );
  const salt = '0123456789abcdef';
  assert.equal(CryptoUtil.generateChallengeBytes(16).length, 16);
  const hash = CryptoUtil.hashPin('6888', salt);
  assert.equal(CryptoUtil.verifyPin('6888', salt, hash), true);
  assert.equal(CryptoUtil.verifyPin('6889', salt, hash), false);
});

run('JSON 全量备份与带 UTF-8 BOM 的 RFC 4180 CSV 编解码往返一致', () => {
  const book = new GiftBook();
  book.id = 'book_1';
  book.title = '新婚答谢喜宴';
  book.category = '婚礼';
  book.eventDate = '2026-05-18';
  book.lunarDate = DateUtil.toLunarText(book.eventDate);

  const contact = new Contact();
  contact.id = 'ct_1';
  contact.name = '林致远';
  contact.relationGroup = '同事';

  const rec = new GiftRecord();
  rec.id = 'rec_1';
  rec.direction = GiftDirection.RECEIVE;
  rec.bookId = book.id;
  rec.contactId = contact.id;
  rec.contactName = '林致远';
  rec.relationGroup = '同事';
  rec.category = '婚礼';
  rec.amount = 1000;
  rec.eventDate = '2026-05-18';
  rec.lunarDate = DateUtil.toLunarText(rec.eventDate);
  rec.repayStatus = RepayStatus.PENDING;
  rec.note = '备注含逗号,引号"与换行\\n测试';

  const rem = new ReminderEvent();
  rem.id = 'rem_1';
  rem.title = '致远乔迁宴';
  rem.contactName = '林致远';
  rem.eventDate = '2026-12-28';
  rem.lunarDate = DateUtil.toLunarText(rem.eventDate);
  rem.plannedAmount = 1000;
  rem.status = ReminderStatus.UPCOMING;

  const payload = new BackupPayload();
  payload.books = [book];
  payload.contacts = [contact];
  payload.records = [rec];
  payload.reminders = [rem];

  const json = BackupCodec.encodeBackupJson(payload);
  const decoded = BackupCodec.decodeBackupJson(json);
  assert.equal(decoded.books.length, 1);
  assert.equal(decoded.contacts.length, 1);
  assert.equal(decoded.records.length, 1);
  assert.equal(decoded.reminders.length, 1);
  assert.equal(decoded.records[0].note, rec.note);
  assert.equal(decoded.records[0].repayStatus, RepayStatus.PENDING);

  const csv = BackupCodec.encodeRecordsToCsv([rec], [book]);
  assert.ok(csv.startsWith('\\uFEFF'), 'CSV 必须包含 UTF-8 BOM 以防 Excel 中文乱码');
  const parsedCsv = BackupCodec.parseRecordsFromCsv(csv);
  assert.equal(parsedCsv.records.length, 1);
  assert.equal(parsedCsv.skippedRows, 0);
  assert.equal(parsedCsv.records[0].contactName, '林致远');
  assert.equal(parsedCsv.records[0].direction, GiftDirection.RECEIVE);
  assert.equal(parsedCsv.records[0].repayStatus, RepayStatus.PENDING);
  assert.equal(parsedCsv.records[0].note, rec.note);

  // 合并 CR / LF 分支后的换行兼容性回归：CRLF、LF、纯 CR 与空行
  const crlfCsv = csv.replace(/\\r?\\n/g, '\\r\\n') + '\\r\\n\\r\\n';
  const lfCsv = csv.replace(/\\r\\n/g, '\\n') + '\\n\\n';
  const crOnlyCsv = [
    '公历日期,农历日期,类型,亲友姓名,关系,事由,金额,所属礼簿,还礼状态,备注',
    '2026-06-01,四月十六,随礼,陈嘉宁,朋友,婚礼,800,,无,"含,逗号""与引号"',
    '',
    '2026-06-02,四月十七,收礼,周子轩,同学,乔迁,600,乔迁礼簿,待还礼,CR结尾'
  ].join('\\r');
  assert.equal(BackupCodec.parseRecordsFromCsv(crlfCsv).records.length, 1);
  assert.equal(BackupCodec.parseRecordsFromCsv(lfCsv).records.length, 1);
  const parsedCr = BackupCodec.parseRecordsFromCsv(crOnlyCsv);
  assert.equal(parsedCr.records.length, 2, '纯 CR 换行 CSV 应完整解析全部记录并跳过空行');
  assert.equal(parsedCr.records[0].note, '含,逗号"与引号');
  assert.equal(parsedCr.records[1].repayStatus, RepayStatus.PENDING);
  assert.equal(parsedCr.bookTitles.get(parsedCr.records[1].id), '乔迁礼簿');

  assert.throws(() => BackupCodec.decodeBackupJson('   '), /为空/);
  assert.throws(() => BackupCodec.decodeBackupJson('[]'), /有效的 JSON 对象/);
  assert.throws(() => BackupCodec.decodeBackupJson('{corrupt json'), /格式无效/);

  // 跨版本前后向兼容：旧版缺省可选字段/空 id 与未来新版多出未知字段均可安全解析不丢数
  const crossVersionJson = JSON.stringify({
    schemaVersion: 99,
    futureField: 'ignored-safely',
    books: [{ id: '', title: '旧版兼容礼簿', eventDate: '2025-10-01' }],
    contacts: [{ id: '   ', name: '李明轩' }],
    records: [{ id: '', contactName: '李明轩', amount: 666, direction: 'GIVE', extraTag: 'v99' }],
    reminders: [{ id: '', title: '乔迁聚餐', eventDate: '2026-11-11' }]
  });
  const crossDecoded = BackupCodec.decodeBackupJson(crossVersionJson);
  assert.equal(crossDecoded.schemaVersion, 99);
  assert.equal(crossDecoded.books.length, 1);
  assert.ok(crossDecoded.books[0].id.length > 0, '空 id 应自动补齐合法主键');
  assert.equal(crossDecoded.contacts.length, 1);
  assert.ok(crossDecoded.contacts[0].id.length > 0);
  assert.equal(crossDecoded.records.length, 1);
  assert.equal(crossDecoded.records[0].amount, 666);
  assert.ok(crossDecoded.records[0].id.length > 0);
  assert.equal(crossDecoded.reminders.length, 1);
  assert.ok(crossDecoded.reminders[0].id.length > 0);
});

run('AnalyticsEngine 统计汇总、礼簿聚合、分类占比、月度趋势与桌面卡片快照准确', () => {
  const b1 = new GiftBook();
  b1.id = 'b1';
  b1.title = '婚礼礼簿';
  b1.category = '婚礼';
  b1.eventDate = '2026-05-18';

  const c1 = new Contact();
  c1.id = 'c1';
  c1.name = '苏晚晴';
  c1.relationGroup = '同学';

  const c2 = new Contact();
  c2.id = 'c2';
  c2.name = '周景行';
  c2.relationGroup = '朋友';

  const mkRec = (id, dir, bookId, ct, cat, amount, date, repay) => {
    const r = new GiftRecord();
    r.id = id;
    r.direction = dir;
    r.bookId = bookId;
    r.contactId = ct.id;
    r.contactName = ct.name;
    r.relationGroup = ct.relationGroup;
    r.category = cat;
    r.amount = amount;
    r.eventDate = date;
    r.lunarDate = DateUtil.toLunarText(date);
    r.repayStatus = repay;
    return r;
  };

  const records = [
    mkRec('r1', GiftDirection.RECEIVE, 'b1', c1, '婚礼', 1200, '2026-05-18', RepayStatus.PENDING),
    mkRec('r2', GiftDirection.RECEIVE, 'b1', c2, '婚礼', 800, '2026-05-18', RepayStatus.NONE),
    mkRec('r3', GiftDirection.GIVE, '', c1, '满月', 1000, '2026-08-12', RepayStatus.NONE),
    mkRec('r4', GiftDirection.GIVE, '', c2, '乔迁', 500, '2025-11-02', RepayStatus.NONE)
  ];

  const ov2026 = AnalyticsEngine.computeOverview(records, 2026);
  assert.equal(ov2026.totalReceived, 2000);
  assert.equal(ov2026.totalGiven, 1000);
  assert.equal(ov2026.netBalance, 1000);
  assert.equal(ov2026.pendingRepayCount, 1);
  assert.equal(ov2026.pendingRepayAmount, 1200);

  const booksSum = AnalyticsEngine.computeBookSummaries([b1], records);
  assert.equal(booksSum[0].totalAmount, 2000);
  assert.equal(booksSum[0].recordCount, 2);
  assert.equal(booksSum[0].maxAmount, 1200);
  assert.equal(booksSum[0].avgAmount, 1000);

  const cats = AnalyticsEngine.computeCategoryBreakdown(records, 'ALL', 2026);
  assert.equal(cats.length, 2);
  assert.equal(cats[0].category, '婚礼');
  const ratioSum = cats.reduce((acc, x) => acc + x.ratio, 0);
  assert.ok(Math.abs(ratioSum - 1.0) < 0.0001);

  const trend = AnalyticsEngine.computeMonthlyTrend(records, 2026);
  assert.equal(trend.length, 12);
  assert.equal(trend[4].received, 2000); // May
  assert.equal(trend[7].given, 1000);    // August

  const contactSums = AnalyticsEngine.computeContactSummaries([c1, c2], records);
  assert.equal(contactSums[0].contact.name, '苏晚晴'); // Pending repay prioritized first
  assert.equal(contactSums[0].netBalance, 200);

  const filter = new RecordFilter();
  filter.onlyPendingRepay = true;
  assert.equal(AnalyticsEngine.filterRecords(records, filter).length, 1);

  const rem = new ReminderEvent();
  rem.id = 'rem1';
  rem.title = '好友周岁宴';
  rem.eventDate = '2026-12-26';
  rem.lunarDate = DateUtil.toLunarText(rem.eventDate);
  rem.status = ReminderStatus.UPCOMING;

  const snapOpen = AnalyticsEngine.buildWidgetSnapshot(records, [rem], false, '2026-12-19');
  assert.equal(snapOpen.receivedText, '¥2,000');
  assert.equal(snapOpen.givenText, '¥1,000');
  assert.equal(snapOpen.netText, '+¥1,000');
  assert.equal(snapOpen.nextEventTitle, '好友周岁宴');
  assert.equal(snapOpen.nextEventDaysText, '还有 7 天');

  const snapMasked = AnalyticsEngine.buildWidgetSnapshot(records, [rem], true, '2026-12-19');
  assert.equal(snapMasked.receivedText, '¥ ****');
  assert.equal(snapMasked.netText, '¥ ****');

  assert.equal(AppConstants.getCategoryOption('婚礼').sealChar, '囍');
});

run('CalendarHelper 月历翻月、月末日期对齐、农历节日与有事日期多维标记准确', () => {
  assert.equal(DateUtil.getDaysInMonth(2024, 2), 29);
  assert.equal(DateUtil.getDaysInMonth(2026, 2), 28);
  assert.equal(DateUtil.getWeekdayLabel('2026-12-19'), '星期六');

  const nextJan = DateUtil.shiftMonth(2026, 12, 1);
  assert.equal(nextJan.year, 2027);
  assert.equal(nextJan.month, 1);
  const prevDec = DateUtil.shiftMonth(2026, 1, -1);
  assert.equal(prevDec.year, 2025);
  assert.equal(prevDec.month, 12);
  assert.equal(DateUtil.clampDayOfMonth(2026, 2, 31), '2026-02-28');
  assert.equal(DateUtil.clampDayOfMonth(2024, 2, 31), '2024-02-29');

  const remUpcoming = new ReminderEvent();
  remUpcoming.id = 'cr_1';
  remUpcoming.title = '大年初一拜年宴';
  remUpcoming.eventDate = '2026-02-17';
  remUpcoming.status = ReminderStatus.UPCOMING;

  const remDone = new ReminderEvent();
  remDone.id = 'cr_2';
  remDone.title = '元宵已办聚会';
  remDone.eventDate = '2026-02-20';
  remDone.status = ReminderStatus.DONE;

  const rec1 = new GiftRecord();
  rec1.id = 'cg_1';
  rec1.direction = GiftDirection.GIVE;
  rec1.contactName = '周景行';
  rec1.amount = 600;
  rec1.eventDate = '2026-02-17';

  const bk1 = new GiftBook();
  bk1.id = 'cb_1';
  bk1.title = '乔迁礼簿';
  bk1.eventDate = '2026-02-25';

  const cells = CalendarHelper.buildMonthGrid(2026, 2, '2026-02-17', [remUpcoming, remDone], [rec1], [bk1]);
  assert.equal(cells.length % 7, 0);
  const weeks = CalendarHelper.buildMonthWeeks(cells);
  assert.equal(weeks.length * 7, cells.length);

  const cnyCell = cells.find((c) => c.dateStr === '2026-02-17');
  assert.ok(cnyCell);
  assert.equal(cnyCell.isToday, true);
  assert.equal(cnyCell.isFestival, true);
  assert.equal(cnyCell.lunarLabel, '春节');
  assert.equal(cnyCell.hasReminder, true);
  assert.equal(cnyCell.hasRecord, true);
  assert.equal(cnyCell.eventCount, 2);

  const doneCell = cells.find((c) => c.dateStr === '2026-02-20');
  assert.ok(doneCell);
  assert.equal(doneCell.hasReminder, false);
  assert.equal(doneCell.hasDoneReminder, true);

  const bookCell = cells.find((c) => c.dateStr === '2026-02-25');
  assert.ok(bookCell);
  assert.equal(bookCell.hasRecord, true);
  assert.equal(bookCell.eventCount, 1);

  const emptyCell = cells.find((c) => c.dateStr === '2026-02-10');
  assert.ok(emptyCell);
  assert.equal(emptyCell.eventCount, 0);

  const summary = CalendarHelper.computeMonthSummary(2026, 2, [remUpcoming, remDone], [rec1], [bk1]);
  assert.equal(summary.eventDaysCount, 3);
  assert.equal(summary.upcomingReminderCount, 1);
  assert.equal(summary.recordCount, 1);

  assert.equal(CalendarHelper.filterRemindersByDate([remUpcoming, remDone], '2026-02-17').length, 1);
  assert.equal(CalendarHelper.filterRecordsByDate([rec1], '2026-02-17').length, 1);
  assert.equal(CalendarHelper.filterBooksByDate([bk1], '2026-02-25').length, 1);

  const remOct = new ReminderEvent();
  remOct.id = 'cr_3';
  remOct.title = '十月婚礼提醒';
  remOct.eventDate = '2026-10-03';
  remOct.status = ReminderStatus.UPCOMING;

  const recPrevYear = new GiftRecord();
  recPrevYear.id = 'cg_prev';
  recPrevYear.direction = GiftDirection.RECEIVE;
  recPrevYear.contactName = '去年往来';
  recPrevYear.amount = 500;
  recPrevYear.eventDate = '2025-07-15';

  assert.deepEqual(
    CalendarHelper.getEventMonthsInYear(2026, [remUpcoming, remDone, remOct], [rec1, recPrevYear], [bk1]),
    [2, 10]
  );
  assert.deepEqual(
    CalendarHelper.getEventMonthsInYear(2025, [remUpcoming, remDone, remOct], [rec1, recPrevYear], [bk1]),
    [7]
  );
  assert.deepEqual(
    CalendarHelper.getEventMonthsInYear(2027, [remUpcoming, remDone, remOct], [rec1, recPrevYear], [bk1]),
    []
  );
});

run('大数据量待还人情备忘筛选、动态事由分组、多维排序与汇总准确', () => {
  const bulk = [];
  const cats = ['婚礼', '婚礼', '乔迁', '满月'];
  for (let i = 0; i < 40; i++) {
    const r = new GiftRecord();
    r.id = 'bp_' + i;
    r.direction = GiftDirection.RECEIVE;
    r.contactName = i === 15 ? '张大伟' : ('宾客' + i);
    r.relationGroup = i % 2 === 0 ? '亲戚' : '同事';
    r.category = cats[i % cats.length];
    r.amount = (i + 1) * 100;
    r.eventDate = DateUtil.addDays('2026-01-01', i * 3);
    r.repayStatus = i < 36 ? RepayStatus.PENDING : RepayStatus.REPAID;
    r.note = i === 15 ? '婚礼主桌随礼' : '';
    bulk.push(r);
  }

  const summary = AnalyticsEngine.computePendingRepaySummary(bulk);
  assert.equal(summary.count, 36);
  assert.equal(summary.totalAmount, (36 * 37 / 2) * 100);

  const chips = AnalyticsEngine.buildPendingCategoryChips(bulk);
  assert.equal(chips[0].key, 'ALL');
  assert.equal(chips[0].count, 36);
  assert.equal(chips[1].key, '婚礼');
  assert.equal(chips[1].count, 18);

  const byAmount = AnalyticsEngine.filterAndSortPendingRepay(bulk, '', 'ALL', 'amount_desc');
  assert.equal(byAmount.length, 36);
  assert.equal(byAmount[0].amount, 3600);
  assert.equal(byAmount[35].amount, 100);

  const byOldest = AnalyticsEngine.filterAndSortPendingRepay(bulk, '', 'ALL', 'date_asc');
  assert.equal(byOldest[0].eventDate, '2026-01-01');

  const onlyWedding = AnalyticsEngine.filterAndSortPendingRepay(bulk, '', '婚礼', 'date_desc');
  assert.equal(onlyWedding.length, 18);

  const searchHit = AnalyticsEngine.filterAndSortPendingRepay(bulk, '主桌', 'ALL', 'date_desc');
  assert.equal(searchHit.length, 1);
  assert.equal(searchHit[0].contactName, '张大伟');
});

run('响应式网格分行工具与红白事默认文案断言正确', () => {
  const catRows = AppConstants.chunkCategories(4);
  assert.equal(catRows.length, 3);
  assert.equal(catRows[0].length, 4);
  assert.equal(catRows[1].length, 4);
  assert.equal(catRows[2].length, 3);
  assert.deepEqual(AppConstants.buildSpacerIndices(catRows[2].length, 4), [0]);
  assert.deepEqual(AppConstants.buildSpacerIndices(4, 4), []);

  const relRows = AppConstants.chunkStrings(AppConstants.RELATION_GROUPS, 4);
  assert.equal(relRows.length, 2);
  assert.equal(relRows[0].length, 4);
  assert.equal(relRows[1].length, 3);

  const amtRows = AppConstants.chunkNumbers(AppConstants.PRESET_AMOUNTS, 4);
  assert.equal(amtRows.length, 2);
  assert.equal(amtRows[0].length, 4);
  assert.equal(amtRows[1].length, 4);

  const emptyWidget = AnalyticsEngine.buildWidgetSnapshot([], [], false, '2026-12-19');
  assert.equal(emptyWidget.nextEventTitle, '近期暂无日程提醒');
  assert.ok(!emptyWidget.nextEventTitle.includes('喜事'));

  assert.equal(AppConstants.getCategoryOption('婚礼').softBg, '#FDF0EE');
  assert.equal(AppConstants.getCategoryOption('奠仪').softBg, '#EEF0F2');
  assert.notEqual(AppConstants.getCategoryOption('奠仪').softBg, AppConstants.getCategoryOption('婚礼').softBg);
});

run('LatestBackupInfo 准确解析系统云备份与手动 JSON/CSV 备份的最新时间与渠道', () => {
  const emptySettings = new PrivacySettings();
  const noneInfo = LatestBackupInfo.resolve(emptySettings);
  assert.equal(noneInfo.hasBackup, false);
  assert.equal(noneInfo.timestamp, 0);

  const sysOnly = new PrivacySettings();
  sysOnly.lastSystemBackupAt = 1766000000000;
  const sysInfo = LatestBackupInfo.resolve(sysOnly);
  assert.equal(sysInfo.hasBackup, true);
  assert.equal(sysInfo.timestamp, 1766000000000);
  assert.equal(sysInfo.channelLabel, '系统云备份 / 手机克隆');

  const jsonNewer = new PrivacySettings();
  jsonNewer.lastSystemBackupAt = 1766000000000;
  jsonNewer.lastManualBackupAt = 1766100000000;
  jsonNewer.lastManualBackupType = 'JSON';
  const jsonInfo = LatestBackupInfo.resolve(jsonNewer);
  assert.equal(jsonInfo.hasBackup, true);
  assert.equal(jsonInfo.timestamp, 1766100000000);
  assert.equal(jsonInfo.channelLabel, 'JSON 离线备份');

  const csvNewer = new PrivacySettings();
  csvNewer.lastManualBackupAt = 1766200000000;
  csvNewer.lastManualBackupType = 'CSV';
  const csvInfo = LatestBackupInfo.resolve(csvNewer);
  assert.equal(csvInfo.hasBackup, true);
  assert.equal(csvInfo.timestamp, 1766200000000);
  assert.equal(csvInfo.channelLabel, 'CSV 表格导出');
});

run('ThemePalettes 4 套新中式主题配色解析、默认色与回退策略准确', () => {
  assert.equal(ThemePalettes.ALL.length, 4);
  const vermilion = ThemePalettes.get('vermilion');
  assert.equal(vermilion.id, 'vermilion');
  assert.equal(vermilion.name, '朱砂印红');
  assert.equal(vermilion.primary, '#B82925');

  const jade = ThemePalettes.get('jade');
  assert.equal(jade.id, 'jade');
  assert.equal(jade.name, '黛青松墨');
  assert.notEqual(jade.primary, vermilion.primary);
  assert.notEqual(jade.primaryDark, vermilion.primaryDark);

  const gold = ThemePalettes.get('gold');
  assert.equal(gold.name, '鎏金雅褐');

  const slate = ThemePalettes.get('slate');
  assert.equal(slate.name, '素雅玄墨');

  const fallback = ThemePalettes.get('non_existent_theme');
  assert.equal(fallback.id, 'vermilion');
  assert.equal(ThemePalettes.get('').id, 'vermilion');
});

run('Wave 4 边界修复：FormatUtil 负零消去、CSV Infinity 拒绝与尾空行忽略、空事由待还筛选一致', () => {
  assert.equal(FormatUtil.formatAmount(-0.0001, false), '¥0');
  assert.equal(FormatUtil.formatNetBalance(-0.004, false), '¥0');
  assert.equal(FormatUtil.formatAmount(-0.01, false), '-¥0.01');
  assert.equal(FormatUtil.formatAmount(NaN, false), '¥0');

  const csvWithEdgeRows = [
    '日期,农历,类型,姓名,关系,事由,金额,礼簿名称,还礼状态,备注',
    '2026-05-01,三月十五,收礼,陈实,朋友,婚礼,Infinity,,待还礼,非法无穷大',
    '2026-05-02,三月十六,收礼,林岚,同事,婚礼,600,,待还礼,合法记录',
    '   '
  ].join('\\n');
  const parsed = BackupCodec.parseRecordsFromCsv(csvWithEdgeRows);
  assert.equal(parsed.records.length, 1);
  assert.equal(parsed.records[0].contactName, '林岚');
  assert.equal(parsed.skippedRows, 1);

  const emptyCatRec = new GiftRecord();
  emptyCatRec.id = 'r_empty_cat';
  emptyCatRec.direction = GiftDirection.RECEIVE;
  emptyCatRec.contactName = '无事由亲友';
  emptyCatRec.category = '';
  emptyCatRec.amount = 200;
  emptyCatRec.eventDate = '2026-05-03';
  emptyCatRec.repayStatus = RepayStatus.PENDING;
  const chips = AnalyticsEngine.buildPendingCategoryChips([emptyCatRec]);
  assert.equal(chips.length, 2);
  assert.equal(chips[1].key, '其他');
  const matched = AnalyticsEngine.filterAndSortPendingRepay([emptyCatRec], '', '其他', 'date_desc');
  assert.equal(matched.length, 1);
  assert.equal(matched[0].id, 'r_empty_cat');
});

run('深度审计回归：严格 ISO 日期、CSV 千分位/极小值/脏数据、JSON 金额边界与孤立代理项哈希', () => {
  assert.equal(DateUtil.isValidDateString('2026-05-01'), true);
  assert.equal(DateUtil.isValidDateString('2026-5-1'), false);
  assert.equal(DateUtil.isValidDateString('2026-05-01abc'), false);
  assert.equal(DateUtil.isValidDateString('2026-05-01\\n'), true); // trimmed
  assert.equal(DateUtil.isValidDateString('2024-02-29'), true);
  assert.equal(DateUtil.isValidDateString('2026-02-29'), false);

  const csvEdge = [
    '日期,农历,类型,姓名,关系,事由,金额,礼簿名称,还礼状态,备注',
    '2026-05-01,三月十五,收礼,张三,朋友,婚礼,"1,200.00",,待还礼,Excel千分位',
    '2026-05-02,三月十六,收礼,李四,朋友,婚礼,0.001,,待还礼,极小值舍零',
    '2026-05-03,三月十七,收礼,王五,朋友,婚礼,100abc,,待还礼,脏字符',
    '2026-05-04,三月十八,收礼,赵六,朋友,婚礼,1000000000000,,待还礼,超限金额'
  ].join('\\n');
  const parsed = BackupCodec.parseRecordsFromCsv(csvEdge);
  assert.equal(parsed.records.length, 1);
  assert.equal(parsed.records[0].contactName, '张三');
  assert.equal(parsed.records[0].amount, 1200);
  assert.equal(parsed.skippedRows, 3);

  const jsonSubCent = BackupCodec.decodeBackupJson(JSON.stringify({
    records: [
      { id: 'r_tiny', contactName: '甲', amount: 0.001, direction: 'GIVE', eventDate: '2026-05-01' },
      { id: 'r_huge', contactName: '乙', amount: 1e12, direction: 'GIVE', eventDate: '2026-05-01' },
      { id: 'r_ok', contactName: '丙', amount: 666.66, direction: 'RECEIVE', eventDate: '2026-05-02' }
    ]
  }));
  assert.equal(jsonSubCent.records.length, 1);
  assert.equal(jsonSubCent.records[0].id, 'r_ok');

  // 孤立高位代理项（含末尾）与孤立低位代理项均应安全替换而不抛出
  const loneHash = CryptoUtil.sha256Hex('测试\\uD800文本');
  const trailingHighHash = CryptoUtil.sha256Hex('末尾\\uD800');
  const loneLowHash = CryptoUtil.sha256Hex('低位\\uDC00文本');
  assert.equal(loneHash.length, 64);
  assert.equal(trailingHighHash.length, 64);
  assert.equal(loneLowHash.length, 64);
  assert.equal(loneHash, CryptoUtil.sha256Hex('测试\\uFFFD文本'));
  assert.equal(trailingHighHash, CryptoUtil.sha256Hex('末尾\\uFFFD'));
  assert.equal(loneLowHash, CryptoUtil.sha256Hex('低位\\uFFFD文本'));
  assert.equal(CryptoUtil.verifyPin('2580', 'salt_a', CryptoUtil.hashPin('2580', 'salt_a')), true);
  assert.equal(CryptoUtil.verifyPin('2581', 'salt_a', CryptoUtil.hashPin('2580', 'salt_a')), false);

  // 生僻字/Emoji 代理对首字头像不得截断为半个代理项
  assert.equal(FormatUtil.getAvatarChar('𠮷先生'), '𠮷');
  assert.equal(FormatUtil.getAvatarChar('🌸小李'), '🌸');
  assert.equal(FormatUtil.getAvatarChar('   '), '友');

  // CSV 无效日期回退到今天时应重算农历而非沿用过期农历文本
  const staleLunarCsv = [
    '日期,农历,类型,姓名,关系,事由,金额,礼簿名称,还礼状态,备注',
    'invalid-date,陈年农历,随礼,陈某,朋友,婚礼,500,,无,回退测试'
  ].join('\\n');
  const staleParsed = BackupCodec.parseRecordsFromCsv(staleLunarCsv);
  assert.equal(staleParsed.records.length, 1);
  assert.equal(staleParsed.records[0].eventDate, DateUtil.todayStr());
  assert.equal(staleParsed.records[0].lunarDate, DateUtil.toLunarText(DateUtil.todayStr()));

  // JSON 备份中 book/reminder 日期去空白、封面色回退、预算舍入与提前天数封顶
  const remBounds = BackupCodec.decodeBackupJson(JSON.stringify({
    books: [{ id: 'b_trim', title: '测试簿', eventDate: ' 2026-06-18 ', lunarDate: '陈旧农历', coverColor: '   ' }],
    reminders: [
      { id: 'rm_cap', title: '封顶测试', contactName: ' 张三 ', eventDate: ' 2026-07-01 ', plannedAmount: 1e20, advanceDays: 9999 },
      { id: 'rm_tiny', title: '极小预算', eventDate: 'bad-date', lunarDate: '旧农历', plannedAmount: 0.001, advanceDays: -5 },
      { id: 'rm_ok', title: '正常预算', eventDate: '2026-08-08', plannedAmount: 888.886, advanceDays: 7 }
    ]
  }));
  assert.equal(remBounds.books[0].eventDate, '2026-06-18');
  assert.equal(remBounds.books[0].coverColor, '#B82925');
  assert.equal(remBounds.reminders[0].contactName, '张三');
  assert.equal(remBounds.reminders[0].eventDate, '2026-07-01');
  assert.equal(remBounds.reminders[0].plannedAmount, 0);
  assert.equal(remBounds.reminders[0].advanceDays, 365);
  assert.equal(remBounds.reminders[1].plannedAmount, 0);
  assert.equal(remBounds.reminders[1].advanceDays, 0);
  assert.equal(remBounds.reminders[1].lunarDate, DateUtil.toLunarText(DateUtil.todayStr()));
  assert.equal(remBounds.reminders[2].plannedAmount, 888.89);

  // Wave 6: 批量导入同毫秒 generateId 单调序号零碰撞（20000 次紧循环）
  const idSet = new Set<string>();
  for (let i = 0; i < 20000; i++) {
    idSet.add(DateUtil.generateId('rec'));
  }
  assert.equal(idSet.size, 20000, 'DateUtil.generateId 紧循环 20000 次必须零碰撞');
});

run('Wave 8：批量文本解析、明细/亲友排序、历史往来参考、输入联想与对账汇总文案', () => {
  // 1. 批量文本解析（空格/逗号/千分位/编号前缀/紧凑写法/无效行跳过）
  const raw = [
    '1. 张三 600',
    '李四，1,200，同事，婚礼，老同学',
    '王五: ¥800元 亲戚 现金',
    '赵六500',
    '无效行没有金额',
    '钱七 -100',
    '12345 200',
    '',
    '周八 2000 乔迁'
  ].join('\\n');
  const parsed = GiftTextParser.parseBatchText(raw, GiftDirection.RECEIVE, '朋友', '满月', '2026-10-01', 'book_1');
  assert.equal(parsed.items.length, 5, '应精确识别 5 笔有效记录');
  assert.equal(parsed.skipped.length, 3, '应跳过 3 行无效数据');
  assert.equal(parsed.items[0].contactName, '张三');
  assert.equal(parsed.items[0].amount, 600);
  assert.equal(parsed.items[0].relationGroup, '朋友');
  assert.equal(parsed.items[0].category, '满月');
  assert.equal(parsed.items[0].bookId, 'book_1');
  assert.equal(parsed.items[1].contactName, '李四');
  assert.equal(parsed.items[1].amount, 1200);
  assert.equal(parsed.items[1].relationGroup, '同事');
  assert.equal(parsed.items[1].category, '婚礼');
  assert.equal(parsed.items[1].note, '老同学');
  assert.equal(parsed.items[2].contactName, '王五');
  assert.equal(parsed.items[2].amount, 800);
  assert.equal(parsed.items[2].relationGroup, '亲戚');
  assert.equal(parsed.items[2].note, '现金');
  assert.equal(parsed.items[3].contactName, '赵六');
  assert.equal(parsed.items[3].amount, 500);
  assert.equal(parsed.items[4].category, '乔迁');

  // 随礼模式不得挂接 bookId
  const giveParsed = GiftTextParser.parseBatchText('孙九 300', GiftDirection.GIVE, '朋友', '婚礼', '2026-10-01', 'book_1');
  assert.equal(giveParsed.items[0].bookId, '', '随礼模式必须清空 bookId');

  // 2. 明细排序（date_desc / date_asc / amount_desc / amount_asc）
  const r1 = new GiftRecord();
  r1.id = 'r1'; r1.contactName = '张三'; r1.direction = GiftDirection.RECEIVE; r1.relationGroup = '朋友';
  r1.category = '婚礼'; r1.amount = 600; r1.eventDate = '2026-05-01'; r1.createdAt = 10;
  const r2 = new GiftRecord();
  r2.id = 'r2'; r2.contactName = '张三'; r2.direction = GiftDirection.GIVE; r2.relationGroup = '朋友';
  r2.category = '乔迁'; r2.amount = 1000; r2.eventDate = '2026-09-01'; r2.createdAt = 20;
  const r3 = new GiftRecord();
  r3.id = 'r3'; r3.contactName = '张伟'; r3.direction = GiftDirection.RECEIVE; r3.relationGroup = '同事';
  r3.category = '满月'; r3.amount = 300; r3.eventDate = '2026-07-01'; r3.createdAt = 30;
  const all = [r1, r2, r3];

  const fAmtDesc = new RecordFilter(); fAmtDesc.sortMode = 'amount_desc';
  assert.deepEqual(AnalyticsEngine.filterRecords(all, fAmtDesc).map((x) => x.id), ['r2', 'r1', 'r3']);
  const fAmtAsc = new RecordFilter(); fAmtAsc.sortMode = 'amount_asc';
  assert.deepEqual(AnalyticsEngine.filterRecords(all, fAmtAsc).map((x) => x.id), ['r3', 'r1', 'r2']);
  const fDateAsc = new RecordFilter(); fDateAsc.sortMode = 'date_asc';
  assert.deepEqual(AnalyticsEngine.filterRecords(all, fDateAsc).map((x) => x.id), ['r1', 'r3', 'r2']);
  const fDateDesc = new RecordFilter(); fDateDesc.sortMode = 'date_desc';
  assert.deepEqual(AnalyticsEngine.filterRecords(all, fDateDesc).map((x) => x.id), ['r2', 'r3', 'r1']);

  // 3. 亲友排序（net_desc / net_asc / total_desc / recent_desc）
  const cSums = AnalyticsEngine.computeContactSummaries([], all);
  assert.equal(AnalyticsEngine.sortContactSummaries(cSums, 'net_desc')[0].contact.name, '张伟');
  assert.equal(AnalyticsEngine.sortContactSummaries(cSums, 'net_asc')[0].contact.name, '张三');
  assert.equal(AnalyticsEngine.sortContactSummaries(cSums, 'total_desc')[0].contact.name, '张三');
  assert.equal(AnalyticsEngine.sortContactSummaries(cSums, 'recent_desc')[0].contact.name, '张三');

  // 4. 记账历史往来参考（含 excludeRecordId）与仅输入时触发的联想建议
  const hint = AnalyticsEngine.getContactHistoryHint(all, '张三', '');
  assert.ok(hint !== null);
  assert.equal(hint.totalReceived, 600);
  assert.equal(hint.totalGiven, 1000);
  assert.equal(hint.netBalance, -400);
  assert.equal(hint.recordCount, 2);
  assert.equal(hint.lastEventDate, '2026-09-01');
  assert.equal(hint.lastAmount, 1000);
  assert.equal(AnalyticsEngine.getContactHistoryHint(all, '张三', 'r2')?.recordCount, 1);
  assert.equal(AnalyticsEngine.getContactHistoryHint(all, '不存在', ''), null);

  assert.deepEqual(AnalyticsEngine.suggestContactNames([], all, '', 3), [], '空输入不得返回静态常用名');
  assert.deepEqual(AnalyticsEngine.suggestContactNames([], all, '张', 3), ['张三', '张伟']);
  assert.deepEqual(AnalyticsEngine.suggestContactNames([], all, '张三', 3), [], '已精确匹配时不应再提示自身');

  // 5. 礼簿对账汇总纯文本（明文与脱敏双模式）
  const plainSummary = FormatUtil.buildBookShareSummary('婚礼答谢礼簿', '婚礼', '2026-05-01', '三月十五', [r1, r3], false);
  assert.ok(plainSummary.includes('¥900') && plainSummary.includes('玖佰元整') && plainSummary.includes('张三') && plainSummary.includes('张伟'));
  const maskedSummary = FormatUtil.buildBookShareSummary('婚礼答谢礼簿', '婚礼', '2026-05-01', '三月十五', [r1, r3], true);
  assert.ok(!maskedSummary.includes('600') && !maskedSummary.includes('900') && maskedSummary.includes('¥ ****'));
});
`;

  const runnerPath = path.join(tmpDir, 'run-tests.ts');
  fs.writeFileSync(runnerPath, runnerScript, 'utf8');

  try {
    const out = execFileSync(process.execPath, ['--experimental-transform-types', runnerPath], {
      cwd: tmpDir,
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'pipe']
    });
    process.stdout.write(out);
    passedChecks += 13;
  } catch (err) {
    const stderr = err.stderr ? err.stderr.toString() : '';
    const stdout = err.stdout ? err.stdout.toString() : '';
    if (stdout) process.stdout.write(stdout);
    failures.push({ name: '核心纯业务模块测试执行', error: stderr || String(err) });
    console.error(`  [FAIL] 核心纯业务模块测试执行:\n${stderr}`);
  }
} finally {
  fs.rmSync(tmpDir, { recursive: true, force: true });
}

console.log(`\n========================================`);
console.log(`校验完成：通过 ${passedChecks} 项，失败 ${failures.length} 项`);
console.log(`========================================\n`);

if (failures.length > 0) {
  process.exit(1);
}
