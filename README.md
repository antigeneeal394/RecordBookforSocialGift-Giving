# 礼记 · 人情簿（HarmonyOS NEXT 原生版）

基于 **HarmonyOS NEXT (API 12+ / Stage 模型 / ArkTS + ArkUI)** 打造的**新中式礼簿风**人情往来礼金本，采用朱砂红、宣纸白、鎏金与黛青视觉体系，全本地 `RelationalStore` 关系型数据库持久化存储，隐私安全不上云。

---

## 核心功能模块

1. **礼簿首页（往来明细 / 礼簿管理 / 亲友档案）**
   - 支持按红白事创建专题收礼礼簿（如婚礼、满月、乔迁、寿宴、奠仪等），内置多套新中式线装封面配色。
   - 快捷录入单笔随礼支出或收礼入账，内置 `200 / 300 / 500 / 600 / 800 / 1000 / 2000 / 5000` 常用金额胶囊、卡片式公农历日期选择与 4 列自适应事由印章网格。
   - 实时展示**传统礼簿中文大写金额**（如 `1288.5` → `壹仟贰佰捌拾捌元伍角`）与**1900–2100 年高精度公农历自动换算**。
   - 记账时自动匹配或创建亲友档案，按 `亲戚 / 朋友 / 同事 / 同学 / 邻里 / 长辈 / 其他` 分组聚合双向收支与净差额，支持 `待还礼 / 已还礼` 一键切换。

2. **日程与待办（人情日历 / 待还备忘）**
   - 内置页内跨年/跨月翻动与 4×3 有事月份直选农历月历，有事日期自动圆点标记。
   - 接入 `@kit.BackgroundTasksKit` (`reminderAgentManager`)，按设定提前天数调度系统日历代理提醒，支持日程卡片**一键转记账**。
   - 平级切换「待还备忘」，支持海量待还记录搜索、动态事由筛选与多维排序。

3. **统计分析看板（原生 Canvas 图表，零三方库）**
   - 支持按年度或全部历史维度切换，实时汇总收礼、随礼与人情净结余。
   - 内置原生 ArkUI `Canvas` 绘制的**事由分类占比圆环图**与**月度收支双柱趋势图**。
   - 自动生成**亲友往来排行 Top 8**，点击直达亲友详情档案。

4. **我的：隐私安全、系统云备份与多主题**
   - **四套新中式雅色主题**：朱砂印红、黛青松墨、鎏金雅褐、素雅玄墨，全应用实时联动。
   - **隐私保护**：金额一键脱敏为 `¥ ****`、4 位 PIN 码（加盐 SHA-256 本地存储）与 `@kit.UserAuthenticationKit` 人脸/指纹生物识别解锁，切回后台自动落锁。
   - **鸿蒙原生系统备份 & 离线备份**：接入 `BackupExtensionAbility`（支持华为手机克隆 + 系统整机云备份），并支持 JSON 全量备份与带 UTF-8 BOM 的 CSV 导出/导入，自动展示最新备份日期。
   - **版本更新零丢数保护**：内置版本化增量数据库迁移、升级前自动备份、事务原子回滚、降级保护与本地原子快照自愈机制。

5. **鸿蒙桌面服务卡片（2×2 & 2×4）**
   - 基于 `@kit.FormKit` (`FormExtensionAbility`) 实现 2×2 紧凑卡片与 2×4 新中式双栏卡片。
   - 实时同步本年人情收支与近期日程倒计时，支持从桌面一键拉起“记随礼 / 记收礼”编辑页。

---

## 工程目录结构

```text
RecordBookforSocialGift-Giving/
├── AppScope/                             # 应用全局配置与 512×512 新中式分层图标
├── build-profile.json5                   # HarmonyOS 5.0.0(12) 构建配置
├── oh-package.json5                      # ohpm 工程依赖配置
├── hvigor/hvigor-config.json5            # Hvigor 5.0.0 构建工具配置
├── entry/
│   └── src/
│       ├── main/
│       │   ├── module.json5              # EntryAbility、FormExtensionAbility、BackupExtensionAbility 与权限声明
│       │   ├── resources/                # 色彩/文案/路由/卡片/备份配置及分层图标资源
│       │   └── ets/
│       │       ├── entryability/         # EntryAbility（数据库初始化、卡片深链路由、隐私落锁）
│       │       ├── entryformability/     # GiftWidgetFormAbility（桌面服务卡片生命周期）
│       │       ├── entrybackupability/   # GiftBackupExtensionAbility（手机克隆 + 系统整机云备份）
│       │       ├── widget/pages/         # GiftWidgetCard.ets（2×2 / 2×4 桌面卡片界面）
│       │       ├── constants/            # 4 套新中式主题色彩与事由/金额/关系常量
│       │       ├── model/                # 礼簿、记录、亲友、提醒、统计、设置与路由模型
│       │       ├── utils/                # 公农历转换、大写金额、SHA-256、JSON/CSV 编解码、统计引擎、原子文件工具
│       │       ├── database/             # RelationalStore 版本化迁移建表与四表 DAO
│       │       ├── service/              # 全局状态、隐私生物识别、文件备份、代理提醒、卡片推送
│       │       ├── components/           # 印章、空状态、脱敏金额、Canvas 图表、卡片农历日期选择、隐私锁蒙层
│       │       ├── views/                # 礼簿、亲友、日程、统计、我的五大视图
│       │       └── pages/                # 8 个完整页面路由
│       └── ohosTest/                     # Hypium 鸿蒙单元测试
└── tests/                                # 自动化静态审计、核心单元测试与真实 SQLite 端到端集成测试
```

---

## 在 DevEco Studio 5.x 中运行与发布打包

1. 使用 **DevEco Studio 5.0+**（内置 HarmonyOS 5.0.0(12) 及以上 SDK）打开本项目根目录并等待同步完成。
2. **开发调试**：在 **File → Project Structure → Signing Configs** 中配置调试签名，选择模拟器或真机点击 **Run (`entry`)** 即可运行（纯净空白冷启动，无演示数据残留）。
3. **正式上架打包（AppGallery Connect）**：
   - 在 AppGallery Connect 申请正式发布证书（`.cer`）、密钥库（`.p12`）与发布 Profile（`.p7b`），并在 **Signing Configs** 中配置为 `release` 签名（**切勿将签名私钥提交至 Git**，且后续版本升级须始终沿用同一发布证书与 `bundleName: com.antigeneeal.giftbook`）。
   - 在顶部 Build Mode 切换为 **`release`**，点击 **Build → Build Hap(s)/APP(s) → Build APP(s)** 生成上架签名 `.app` 包。
4. **添加桌面服务卡片**：在手机桌面长按「礼记·人情簿」图标 → **服务卡片** → 选择 2×2 或 2×4 样式添加到桌面。

## 本地核心逻辑验证、端到端集成测试与 ArkTS 静态审计

项目附带零依赖 Node.js 22 测试脚本，可一键验证工程配置、资源引用、ArkTS 严格模式语法、发布门禁与核心纯算法，并基于 Node 原生 `node:sqlite` + HarmonyOS Kit 仿真层对全部 DAO、服务与 Ability 进行端到端测试：

```bash
# 1. 工程配置、资源完整性、ArkTS 严格模式与发布门禁审计 + 核心单元测试
node tests/verify-core.mjs

# 2. 真实 SQLite 四表 CRUD、礼簿/亲友/统计/提醒/隐私备份/云备份/升级零丢数全功能 E2E 测试
node tests/integration-e2e.mjs
```
