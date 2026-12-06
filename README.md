# 治愈空间 Cozy Space

> **包名**：`tech.zhongbei.cozyspace` | **当前版本**：`1.1.0` (`1001000`)
> **所属系列**：治愈 COZY（情绪价值与专注效率）
> **产品定位**：日系治愈动态自习室 + 任务驱动多轮番茄钟 + 本机实时合成 Lofi & 白噪音混音的纯血鸿蒙应用
> **商业模式**：基础功能永久免费 + Pro 一次性买断（**¥28**，`cozyspace_pro_lifetime`，无订阅、无广告、无内购抽卡）
> **运行模式**：单机离线优先、零账号、无开发者业务服务器、支持鸿蒙手机 / 平板 / 2in1 电脑

---

## 1. 核心特性概览（v1.1.0）

1. **高审美低功耗日系动态自习室**
   - 内置 6 套原创插画场景（免费：雨夜书房、午后咖啡馆；Pro：海边小屋、秋日列车、樱花阳台、雪夜木屋），支持白昼 / 黄昏 / 夜晚与晴 / 雨 / 雪切换及本机时间自动晨昏流转。
   - 采用分层静态绘制 + 24fps 局部轻量微动效（雨丝、雪花、炉火呼吸、打盹小橘猫呼吸眨眼）与 OLED 像素防烧屏微移，适合手机支架与平板长时间常亮陪伴。
2. **多轮循环番茄钟、深度沉浸防分心与任务待办闭环**
   - 支持多轮番茄循环（自定义专注、短休、每组轮次与满轮自动长休息）、自由正计时、休息自动静音与全屏极简翻页大时钟。
   - **深度沉浸防分心模式**：专注中切到后台时发送温和本地通知提醒回到自习室；零分心完成番茄钟额外奖励 `+2` 星光。
   - **任务驱动待办**：支持高/中/低优先级、目标番茄数与备注，一键关联专注并自动累计番茄进度，专注完成后可填写收获笔记。
3. **本机 DSP 实时合成音频引擎与 `CSPC1:` 空间配方分享**
   - `core-audio` Worker 通过 `AudioRenderer.on('writeData')` 实时合成 **15 台永不重复的生成式 Lofi 电台** 与 **23 种环境白噪音**，零外部采样版权风险、飞行模式秒开，接入系统 `AVSession` 后台锁屏播控。
   - 支持保存「空间配方」（混音轨道 + 场景晴雨昼夜），并支持一键生成 / 粘贴 **`CSPC1:...` 空间配方口令** 分享同款自习氛围。
4. **每日专注目标环、黄金时段分析与 12 枚陪伴成就勋章**
   - 可配置每日专注目标（`30–240` 分钟，默认 `60` 分钟），首页陪伴徽章与统计页环形进度卡实时反馈达标状态。
   - 纯本地 SQLite 统计：月度学习打卡热力图、本周趋势柱状图、清晨/上午/下午/夜晚四时段效率分布（自动识别「最佳专注时段」）、标签占比、历史检索及 Markdown / CSV 报告导出。
   - 内置 **12 枚可点亮陪伴成就勋章** 与 **7 款星光兑换桌面摆件**（零氪金，纯专注成长正反馈）。
5. **深度鸿蒙原生集成**
   - **实况窗（Live View）**：专注与休息期间在通知栏胶囊与锁屏实况窗实时倒计时。
   - **桌面卡片与快捷方式**：`2×2`「今日专注」与 `2×4`「自习桌台」服务卡片；长按桌面图标直达「开始专注」「今日待办」「专注统计」。
   - **数据自主与多端备份**：接入系统 `EntryBackupAbility` 云备份/换机克隆，同时支持本地 JSON 备份合并/覆盖恢复及可选自建 WebDAV 云同步。

---

## 2. 工程结构

```text
cozy-space/
├── AppScope/                  # 全局包名、版本号（1.1.0 / 1001000）与分层图标
├── core-audio/                # 实时 DSP 合成混音引擎、Lofi 即兴器、AVSession 后台播控 HAR
├── core-iap/                  # 华为 IAP Kit 非消耗型买断封装与 ProStoreView HAR
├── core-shell/                # 统一主题管理、导航栏、设置组件、弹窗与 Toast HAR
├── core-storage/              # Preferences 轻量封装、日期与主键工具 HAR
├── core-widget/               # 桌面服务卡片快照同步底座 HAR
├── entry/                     # 主应用模块（场景、计时、待办、统计、卡片、快捷方式、系统备份）
├── tests/                     # 宿主机纯 TypeScript 单元测试（计时循环、待办、热力图、成就、口令、同步）
├── scripts/                   # 命令行构建、WCAG 2.2 对比度门禁、WhatsNew 校验脚本
├── docs/                      # 功能规格（features.md）、商店上架资料（STORE.md）、自托管法务源文件
└── whatsnew/                  # 中英文版本更新说明（zh-CN.txt / en-US.txt）
```

---

## 3. 常用研发与发布校验命令

```bash
# 1. 运行宿主机单元测试（计时循环、待办、热力图、每日目标、12 枚成就、时段分布、CSPC1 口令、WebDAV）
./tests/run.sh

# 2. 运行 WCAG 2.2 AA 浅色/深色双主题对比度门禁审计（要求 0 失败）
./scripts/audit-contrast.sh

# 3. 命令行构建 Debug / Release HAP
./scripts/build.sh debug
./scripts/build.sh release
```

---

## 4. 上架与合规文档索引

- 商店上架全套文案与审核说明：[docs/STORE.md](docs/STORE.md)
- 页面与功能规格书：[docs/features.md](docs/features.md)
- 隐私政策源文件：[docs/legal/privacy-policy.md](docs/legal/privacy-policy.md)（线上公开页：<https://auth.zhongbei.tech/legal/cozyspace/privacy>）
- 用户协议源文件：[docs/legal/terms-of-service.md](docs/legal/terms-of-service.md)（线上公开页：<https://auth.zhongbei.tech/legal/cozyspace/terms>）
