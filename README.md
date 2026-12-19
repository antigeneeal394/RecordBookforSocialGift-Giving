# 礼记 · 人情簿（HarmonyOS NEXT 原生版）

基于 **HarmonyOS NEXT (API 12+ / Stage 模型 / ArkTS + ArkUI)** 打造的**新中式礼簿风**人情往来礼金本，采用朱砂红、宣纸白、鎏金与黛青视觉体系，全本地 `RelationalStore` 关系型数据库持久化存储，隐私安全不上云。

---

## 核心功能模块

1. **收礼礼簿 & 随礼记账**
   - 支持按喜事创建专题收礼礼簿（如新婚答谢喜宴、宝宝满月酒、乔迁新居暖居宴），内置多套新中式线装封面配色。
   - 快捷录入单笔随礼支出或收礼入账，内置 `200 / 300 / 500 / 600 / 800 / 1000 / 2000 / 5000` 吉利金额胶囊。
   - 实时展示**传统礼簿中文大写金额**（如 `1288.5` → `壹仟贰佰捌拾捌元伍角`）与**1900–2100 年高精度公农历自动换算**。
   - 支持 `待还礼 / 已还礼` 状态标注与一键切换。

2. **亲友往来档案**
   - 记账时自动匹配或创建亲友档案，按 `亲戚 / 朋友 / 同事 / 同学 / 邻里 / 长辈 / 其他` 分组管理。
   - 聚合每位亲友的**累计收礼、累计随礼、人情净差额**与待还提醒，支持按姓名/备注快速检索及双向时间线查阅，一键发起回礼记账。

3. **统计分析看板（原生 Canvas 图表，零三方库）**
   - 支持按年度或全部历史维度切换，实时汇总收礼、随礼与人情净结余。
   - 内置原生 ArkUI `Canvas` 绘制的**事由分类占比圆环图**与**月度收支双柱趋势图**。
   - 自动生成**亲友往来排行 Top 8**，点击直达亲友详情档案。

4. **人情提醒 & 喜事待办日历**
   - 展示今日公农历黄历感横幅与即将到来的喜事倒计时。
   - 接入 `@kit.BackgroundTasksKit` (`reminderAgentManager`)，按设定提前天数在上午 09:00 调度系统日历代理提醒。
   - 支持喜事卡片**一键转记账**（自动生成随礼记录并标为已办）与待还人情快捷回礼清单。

5. **数据备份与隐私保护**
   - **金额隐私脱敏**：首页、统计与桌面服务卡片实时隐藏具体金额为 `¥ ****`。
   - **应用隐私锁**：支持 4 位 PIN 码（加盐 SHA-256 本地存储）及 `@kit.UserAuthenticationKit` 系统人脸/指纹生物识别解锁，切回后台自动落锁。
   - **JSON / CSV 导入导出**：接入 `@kit.CoreFileKit` (`DocumentViewPicker`)，支持全量 JSON 备份（合并/覆盖恢复）以及带 UTF-8 BOM 防 Excel/WPS 乱码的 CSV 礼单导出与批量导入。

6. **鸿蒙桌面服务卡片（2×2 & 2×4）**
   - 基于 `@kit.FormKit` (`FormExtensionAbility`) 实现 2×2 紧凑卡片与 2×4 新中式双栏卡片。
   - 实时同步本年人情收支与近期喜事倒计时，支持从桌面一键拉起“记随礼 / 记收礼”编辑页。

---

## 工程目录结构

```text
RecordBookforSocialGift-Giving/
├── AppScope/                             # 应用全局配置与新中式分层图标
├── build-profile.json5                   # HarmonyOS 5.0.0(12) 构建配置
├── oh-package.json5                      # ohpm 工程依赖配置
├── hvigor/hvigor-config.json5            # Hvigor 5.0.0 构建工具配置
├── entry/
│   └── src/
│       ├── main/
│       │   ├── module.json5              # EntryAbility、FormExtensionAbility 与权限声明
│       │   ├── resources/                # 色彩/文案/路由/卡片配置及分层图标资源
│       │   └── ets/
│       │       ├── entryability/         # EntryAbility（数据库初始化、卡片深链路由、隐私落锁）
│       │       ├── entryformability/     # GiftWidgetFormAbility（桌面服务卡片生命周期）
│       │       ├── widget/pages/         # GiftWidgetCard.ets（2×2 / 2×4 桌面卡片界面）
│       │       ├── constants/            # 新中式色彩体系与事由/金额/关系常量
│       │       ├── model/                # 礼簿、记录、亲友、提醒、统计、设置与路由模型
│       │       ├── utils/                # 公农历转换、大写金额、SHA-256、JSON/CSV 编解码、统计引擎
│       │       ├── database/             # RelationalStore 建表与四表 DAO
│       │       ├── service/              # 全局状态、隐私生物识别、文件备份、代理提醒、卡片推送
│       │       ├── components/           # 朱砂印章、空状态、脱敏金额、Canvas 图表、隐私锁蒙层
│       │       ├── views/                # 礼簿、亲友、统计、日程四大主视图
│       │       └── pages/                # 7 个完整页面路由
│       └── ohosTest/                     # Hypium 鸿蒙单元测试
└── tests/verify-core.mjs                 # 核心纯逻辑自动化测试与 ArkTS 严格模式静态审计脚本
```

---

## 在 DevEco Studio 5.x 中打开与运行

1. 使用 **DevEco Studio 5.0+**（内置 HarmonyOS 5.0.0(12) 及以上 SDK）打开本项目根目录。
2. 等待 `hvigor` 与 `ohpm` 自动同步工程配置。
3. 在 **File → Project Structure → Signing Configs** 中勾选自动签名（调试真机或模拟器）。
4. 选择 HarmonyOS NEXT 模拟器或真机，点击 **Run (`entry`)** 即可运行体验（首次启动将自动写入一组可随时清空的体验示例礼簿与人情记录）。
5. **添加桌面服务卡片**：在手机桌面长按「礼记·人情簿」图标 → **服务卡片** → 选择 2×2 或 2×4 样式添加到桌面。

## 本地核心逻辑验证、端到端集成测试与 ArkTS 静态审计

项目附带零依赖 Node.js 22 测试脚本，可一键验证工程配置、资源引用、ArkTS 严格模式语法、核心纯算法，并基于 Node 原生 `node:sqlite` + HarmonyOS Kit 仿真层对全部 DAO、服务与 Ability 进行端到端测试：

```bash
# 1. 工程配置、资源完整性、ArkTS 严格模式审计与纯业务单元测试
node tests/verify-core.mjs

# 2. 真实 SQLite 四表 CRUD、礼簿/亲友/统计/提醒/隐私备份/2×2与2×4卡片全功能端到端集成测试
node tests/integration-e2e.mjs
```
