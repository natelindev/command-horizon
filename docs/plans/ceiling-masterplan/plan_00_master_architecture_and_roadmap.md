# Plan 00 · 大刀阔斧改革总纲、历史包袱清理与工程执行路线图

> [!IMPORTANT]
> **本文档为《指挥地平线 (Command Horizon)》冲击“独游 RTS 天花板”的总控工程契约（仅规划，暂不改动源码）。**  
> 所有开放式设计分歧已全部拍板锁定，采取**大刀阔斧去芜存菁**策略：直接砍掉一切拉低品质的程序员占位场景、冗余双界面与半截子旧经济残留，将全部开发精力集中到高表现力 2.5D 交互、零粘滞感微操、16 关差异化战役与百小时肉鸽终局模式上。

---

## 一、 全量方案文档索引（Series Map）

本系列由 **1 份总纲 + 3 份深度专项设计书** 组成，覆盖每一处 UI、数值、机制、关卡脚本与验收标准：

1. **[plan_00_master_architecture_and_roadmap.md](./plan_00_master_architecture_and_roadmap.md)（本文档）**：锁定决策、大刀阔斧删改清单、网络/回放/存档 `v24` 契约、五阶段实施路线图。
2. **[plan_01_frontend_hud_and_audiovisual_polish.md](./plan_01_frontend_hud_and_audiovisual_polish.md)**：前端动线重构、2.5D 视差手绘指挥舱、底部 HUD 透明化、建造网格与半径圈、全技能合成音效、战后曲线复盘与中文术语锁表。
3. **[plan_02_combat_micro_factions_and_ai.md](./plan_02_combat_micro_factions_and_ai.md)**：`QWER` 键位解放、群体同步与智能单发施法、超距走位施法、三阵营遭遇战英雄重做、边疆破阵与三阵营反隐补完、三星王牌老兵、精炼漏洞封堵与 4 类 AI 人格。
4. **[plan_03_campaign_16_missions_and_endgame_modes.md](./plan_03_campaign_16_missions_and_endgame_modes.md)**：淘汰 11 关平板复读模板、16 关“一关一机制”逐关设计表、3 大实验型巨兽 Boss 战、18 组军械库二选一改装、5 关战术学院与终局王牌模式 **【子午线战区远征】+【最后防线】**。

---

## 二、 四大核心设计拍板锁定（零摇摆执行基准）

| 决策项 | 锁定方案（Confirmed Direction） |
| :--- | :--- |
| **1. 战役指挥枢纽形态** | **彻底移除 3D 积木房间与双选关页**，合并为单一 **【2.5D 分层视差手绘指挥舱】**（含动态环境光效 Shader + 作战沙盘 / 军械改装台 / 截获电台三大热区）。 |
| **2. 战役经济与关卡架构** | **全游戏 100% 统一为“押注式批次精炼（Risk-the-Batch Refining）”经济**，彻底清除战役中的旧版 `ResourceB` 地面矿堆；废弃 `HeroTheater.tscn` 平板模板，基于现有 19 张高低差地形将 16 关全部重做为 **“一关一核心机制 + 实体盟友参战 + 3 场终局实验型巨兽 Boss 战”**。 |
| **3. 键位解耦与智能微操** | 镜头旋转改绑 **`[` / `]`** 与 **`Alt + 鼠标中键拖拽`**，将 **`Q / W / E / R`** 100% 释放给单位主动技能与精炼面板；实装**状态技能整队同步、指向技能就近单发分派、超距自动走位施法（`CastMoveAction`）、可选智能施法（Quick-Cast）与 `Alt+1..9` 夺取编队**。 |
| **4. 终局单机重玩模式排序** | **第一优先级上线轻肉鸽战略征服模式【子午线战区远征 (Meridian Conquest)】**（星图 12 节点 + 10 战场词缀 + 30 战术遗物协议 + 灾变难度 1–10）；**第二优先级上线【最后防线 (Last Stand)】** 昼夜波次死守（支持单人冲榜与双人房间合作）。 |

---

## 三、 大刀阔斧：废弃、删除与合并清单（Radical Cleanup Ledger）

为了根除“新旧两套半成品并存”的割裂感，实施阶段将直接执行以下清理与收拢：

| 操作 | 目标文件 / 模块 | 处置原因与替代方案 |
| :--- | :--- | :--- |
| **直接删除** | [Campaign.tscn](../../../source/main-menu/Campaign.gd) / `Campaign.gd` | 与 `CampaignHub` 功能完全重叠的旧版双栏文字墙选关页，全部合并进新版 2.5D `CampaignHub.tscn`。 |
| **直接删除** | [CommandHubWorld.gd](../../../source/match/campaign/CommandHubWorld.gd) 及 `BastionWarTrain.tscn` / `HelixNexusCore.tscn` / `FrontierOutpost.tscn` | 用 `BoxMesh`/`CylinderMesh`/`TorusMesh` 拼搭的程序员占位 3D 房间，是破坏美术高级感的最大元凶，由 `ParallaxCommandDeck.gd` 取代。 |
| **直接删除** | [HeroTheater.tscn](../../../source/match/maps/HeroTheater.gd) / `HeroTheater.gd` / `CampaignInteriors.gd` / [HeroOperation.gd](../../../source/match/campaign/HeroOperation.gd) | 造成 11/16 关完全同质化的平板地图与静态刷怪模板；由基于真实高低差战场的模块化 `CampaignScenario.gd` + 16 份独立关卡配置脚本取代。 |
| **直接删除** | `source/match/BastionDemo.tscn` / `BastionDemo.gd` / `BastionDemoHUD.gd`（提取通用暂停条后移除） | 早期里程碑孤立演示场景，主菜单无入口；将战术暂停条抽离为干净的 `TacticalPauseBar.gd` 后彻底移除。 |
| **直接删除** | `source/main-menu/UnitTelemetryWidget.gd`、[MatchEndHandler.gd](../../../source/match/handlers/MatchEndHandler.gd) | 从未被引用或运行时立即 `queue_free()` 的历史遗留死代码。 |
| **彻底下线** | 战役与地图中的 `ResourceB.tscn` 刷矿逻辑（`FirstOrdersMap.gd`、`SplitSignalMap.gd`、`BrokenFoundryMap.gd`、`CommandHorizonMap.gd`、[LegacyHomeFields.gd](../../../source/match/economy/LegacyHomeFields.gd#L31) 特判） | 终结战役挖电子矿、遭遇战搞精炼的“精神分裂”；全模式统一采集 **原矿（Raw Materials）** 并通过三阵营精炼引擎转化为 **精炼核心（Refined Cores）**。 |
| **彻底清理** | [CampaignHubState.gd](../../../source/match/campaign/CampaignHubState.gd#L16-L93) 中的 `weapons_1..3`、`armor_1..3`、`service`、`dual_purpose_aa`、`tank_stabilizers` 及假徽章 `INSIGNIA` | 清理已在遭遇战废弃的旧版纯数值科技、卖给边疆的无效 `碉堡加固` 以及零作用的纪念徽章；全面升级为 **18 组兵种二选一质变改装（Unit Mutations）**。 |
| **收拢降级** | 主菜单底部的 `ScenarioEditor` 与 `ModelGalleryMatch` 直出入口（[Main.gd](../../../source/main-menu/Main.gd#L179-L191)） | 首屏仅保留商业级玩家入口；模型转台直接内嵌进 **【战争档案与图鉴 (Codex)】**，地图编辑器收纳进 **【战术工坊】** 并打通遭遇战自定义地图列表。 |

---

## 四、 核心底层架构契约（遵守 `AGENTS.md` 硬性约束）

### 1. 界面、美术与镜头铁律
- **底部 HUD 零弹窗/零嵌套**：所有新增精炼批量按钮、英雄双技能、边疆迫击炮架设、自动循环生产开关均直接呈现在底部单层面板或顶部 `AbilityTray.gd` 中，绝不引入浮动窗口、滚动条或“返回上一级”子菜单。
- **管线驱动生成**：HUD 纹理修改走 `tools/ui/generate_hud_kit.py`；新模型（如战役巨兽 Boss、空投运输机、黑匣子信标）走 `art/<faction>/build_*.py` + `art/common/weathering.py` 顶点旧化管线；所有本地化词条写入 `art/localization/*.tsv` 并由 `python3 art/localization/build_catalog.py` 编译生成 `assets/translations/ui.csv`。
- **镜头纪律**：遭遇战、战术学院、战区远征、最后防线的镜头保持 **100% 丝滑惯性平移，严禁任何震屏**；镜头震动仅限 16 关战役中的脚本化剧情高潮（如烬河重炮落地、铸造厂通道爆破坍塌、巨兽 Boss 登场）。
- **实验型巨兽边界**：三台实验型超重型单位（天穹棱镜塔、CANTOR 六足母舰、铁砧号装甲列车）严格限定在战役终章与远征/死守关底 Boss 登场，**绝不加入玩家常规遭遇战建造列表**。

### 2. 确定性指令路由（`CommandRouter` & `NetworkGate`）与全模式回放
当前精炼面板、边疆黑市兑换与螺旋兰斯武器切换绕过了 `NetworkGate`，导致联机与回放必然失步。改革方案统一补齐以下确定性指令协议：
- 在 `CommandRouter.gd` 与 `NetworkGate.gd` 新增标准指令码：
  - `CMD_REFINER_CONFIG`（支持传入 `unit_ids: Array`，统一处理冶炼批次切换、超压开关、自动循环、紧急倾倒、冷凝目标档位、立即泄压、蒸馏车部署/打包/燃料注入/现场拼装）；
  - `CMD_BLACK_MARKET_FENCE`（边疆废料场紧急兑换）；
  - `CMD_WEAPON_MODE`（螺旋相位兰斯精准/防空切换、边疆战斗车行进/迫击炮模式切换）；
  - `CMD_PRODUCTION_REPEAT`（工厂自动循环生产开关）；
  - `CMD_CAST_ABILITY`（重构支持 `group_sync`、`smart_subcast` 与 `queue_append` 标志位）。
- **全模式回放打通（改造 `Replays.gd` & `Match.gd`）**：无论单人遭遇战、战区远征还是联机对战，默认在后台记录轻量级确定性指令流至 `user://replays/latest/`（保留最近 10 场自动回放，战后结算页一键“收藏永久回放”）。

### 3. 存档快照 `MatchSnapshot.VERSION = 24` 一次性升级契约
依据 `AGENTS.md` 规范（无运行时旧档迁移代码，升级版本号时一次性离线转换测试存档并保留全部单位/资源 ID）：
- 将 [MatchSnapshot.gd](../../../source/match/saves/MatchSnapshot.gd#L7) 从 `VERSION = 23` 提升至 **`VERSION = 24`**。
- 新增序列化字段：
  - `ACTION_FIELDS["CastMoveAction"] = ["ability_id", "target_point", "target_unit_id"]`；
  - 工厂 `ProductionQueue.auto_repeat_roles: Array`；
  - 英雄复活信标 `HeroBeacon`（坐标、剩余秒数、保留经验值）；
  - 战役新状态 `CampaignScenarioState`（当前阶段、已拾取黑匣子 ID、盟友小队状态、Boss 部位血量与阶段计时器）。
- 编写一次性转换脚本更新 `docs/playtests/` 与 `tests/fixtures/` 下全部存量归档文件（严格保持既有 `unit_id` / `resource_id` 不变），并通过无头回归验证。

---

## 五、 五阶段实施路线图与验收门禁（Sprint 0 → Sprint 4）

```mermaid
flowchart LR
    S0["Sprint 0 · 止血与底层契约\n(修吞台词/崩溃/选框/挂载死代码/术语统一)"] --> S1["Sprint 1 · 零粘滞微操与HUD透明化\n(QWER解放/走位施法/数值面板/建造预览/全音效)"]
    S1 --> S2["Sprint 2 · 三阵营生态与AI进化\n(英雄技能化/边疆迫击炮/反隐链/三星老兵/4人格AI)"]
    S2 --> S3["Sprint 3 · 2.5D指挥舱与16关战役重塑\n(视差枢纽/全精炼经济/16关机制/3大巨兽Boss/战术学院)"]
    S3 --> S4["Sprint 4 · 百小时终局双模式\n(子午线战区远征12节点肉鸽 + 最后防线昼夜死守 + 曲线战报)"]
```

| 阶段 | 核心交付范围 | 强制验收门禁（Headless + Rendered） |
| :--- | :--- | :--- |
| **Sprint 0：止血、收口与确定性底座** | • 修复 `CampaignStory.gd` 吞 `.intro` 对话与 `SkirmishResults` 遮挡字幕；恢复堡垒 `01 补给线` → `02 第一道命令` 正确顺序；<br>• 修复 `World.gd` 图鉴崩溃、`Selection.gd` 高地选框/射程圈消失、`UnitCounters.gd` 克制错位；<br>• 挂载并激活 `IdleWorkerHandler`、`IdleWorkerBadge`、`ControlGroupsDock`；<br>• 精炼与模式切换全量接入 `NetworkGate` + 单人遭遇战自动存回放；<br>• 执行中文唯一术语表更新，默认开启非英语字幕与受伤血条。 | • `BehaviorRegression.gd`、`MacroEconomyRegression.gd`、单人回放确定性哈希一致性测试 100% 通过；<br>• `LocalizationAudit` 零漏翻英文、零分裂译名。 |
| **Sprint 1：零粘滞微操、HUD 透明化与前端质感** | • 实装 `QWER` 键位解耦、`CastMoveAction` 超距走位施法、状态技能整队同步、指向技能就近单发、`Alt+1..9` 夺取编队、工厂 `↻` 自动循环；<br>• 底部 `InfoBay` 实装 4 项核心数值与护甲倍率悬浮框；`BlueprintFootprint` 实装 `1m` 网格吸附与精炼/维修/超载半径圈；<br>• 补齐 `CombatAudio.gd` 全部 12 项主动技能合成音效；<br>• 实装秒跳过开屏、`ScreenTransition` 装甲快门转场、异步战术加载屏与战后曲线对比复盘面板。 | • 新增 `MicroErgonomicsRegression.gd` 验证群施法、走位施法、暂停预施法与巨像移动自动收起；<br>• 实机运行 `HudConsolePreview.gd` 审阅三阵营中英双语 720p/1080p/4K 零截断、零遮挡。 |
| **Sprint 2：三阵营战术生态补完与 AI 人格** | • 重做遭遇战三英雄（双主动技 + 指挥光环 + 45s 信标半价重召）；<br>• 实装边疆 `Battle Rig` 野战迫击炮模式 + 边疆总部【废土动员令】、三阵营反隐/探雷链、空投机动与三星王牌老兵特质；<br>• 封堵边疆主矿 Hot-Zone 与拆工人刷车漏洞，新增实验室 T1 前置科技；<br>• 实装 4 类 AI 战术人格、`极难 (Brutal)` 档位与多槽位独立配置遭遇战大厅。 | • 新增 `HeroAndRosterRegression.gd` 与 36 场三阵营交叉 AI 对战矩阵测试（验证双学说覆盖率与胜率区间 40%–60%）；<br>• `WeatheringPreview.gd` 校验新增部件旧化质感。 |
| **Sprint 3：2.5D 指挥舱、战术学院与 16 关重塑** | • 删除旧 3D 积木枢纽与 `HeroTheater.tscn`；上线 **2.5D 视差手绘指挥舱**、动态态势图简报与 **18 组兵种二选一改装**；<br>• 上线主菜单首推引导流、**【5 关战术学院勋章试炼】** 与内嵌 3D 转台实战沙盒图鉴；<br>• 交付全部 **16 关差异化机制战役**（全精炼经济 + 实体盟友 + 16 个战场黑匣子 + 3 个跨关因果抉择 + **3 场终局实验型巨兽 Boss 战**），升级 `MatchSnapshot.VERSION = 24`。 | • 全部 16 关无头通关/战败/存档读档回环测试 + 16 关实机渲染开场/高潮/结局审阅；<br>• 战术学院 5 关金牌条件可达成性自动化验证。 |
| **Sprint 4：百小时单机终局双模式** | • 上线 **【子午线战区远征 (Meridian Conquest)】**（12 节点星图、6 初始战团、10 战场词缀、30 协同遗物、灾变 1–10）；<br>• 上线 **【最后防线 (Last Stand)】**（3 张环形高地图、昼夜精炼押注与 10 波攻城潮、单人高分榜 + 2P 合作兼容）；<br>• 打通 `ScenarioEditor` 自定义地图一键出现在遭遇战列表。 | • 战区远征完整 12 节点种子复现回归、遗物叠加边界测试、最后防线 10 波压力帧率与双人同步测试全部绿灯。 |
