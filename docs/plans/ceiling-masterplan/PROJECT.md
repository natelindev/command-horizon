# Project: Command Horizon (`《指挥地平线》`) Sprint 0–4 Reform Suite

## Architecture
- **Engine & Runtime**: Godot `4.7.2.stable`, `Forward Plus`, `1920x1080` (`canvas_items`/`expand`), `30Hz` physics tick (`physics_interpolation=true`). Formatting/linting via `gdformat` and `gdlint`.
- **Autoloads (`project.godot`)**: `FeatureFlags`, `Constants`, `Localization`, `Globals`, `MatchSignals`, `Signals`, `Utils`, `SaveManager`, `MusicDirector`, `UIAudio`, plus new `ScreenTransition` (`source/ui/ScreenTransition.gd`).
- **Module Boundaries & Data Flow**:
  1. **Boot, Front-End & Transitions (`source/Main.gd`, `source/Logos.gd`, `source/ui/ScreenTransition.gd`, `source/main-menu/`)**: Entry routing (`--room-server`, `--dedicated-server`, `Logos`, `Main`), `OnboardingBanner`, 3-pane threaded `Loading`, `Play` skirmish/Last Stand lobby, `ConquestMapUI`, `TacticalAcademy` selector, `CampaignHub` (2.5D `ParallaxCommandDeck`), `World` (3D Codex + Sandbox), `ScenarioEditor` Workshop.
  2. **Determinism, Networking, Replays & Snapshots (`source/match/network/`, `source/match/saves/`)**: All mutating player inputs (`order`, `build`, `ability`, `refiner_config`, `black_market_fence`, `weapon_mode`, `production_repeat`, etc.) flow through `NetworkGate.intercept()` -> `NetworkSession`/`SimulationBoundary` -> `CommandRouter` -> deterministic match state + `ReplayFile` (`user://replays/latest/`). `MatchSnapshot.VERSION = 24` serializes match state cleanly with offline fixture conversion (no runtime migration).
  3. **Match Core, Economy, Combat & Factions (`source/match/`)**: `FactionCatalog` + `.tres`, `TechnologyCatalog` (9 techs/faction), `RefiningComponent` (unified Risk-the-Batch Raw Materials -> Refined Cores across all modes), `CombatRules`, `Veterancy`, `UnitAbilities`, `Hero` (3 reworked skirmish commanders), `AdvancedTank` (un-anchor on move), `Battle Rig` mortar + `Skyhook Dropship` + 3-faction detection, `skirmish-ai/` (4 personalities + `Brutal`).
  4. **Match HUD, Input & AV (`source/match/hud/`, `source/input/`, `source/match/audio/`, `source/match/effects/`)**: Single-row direct-tab bottom console (`AGENTS.md`), `AbilityTray` top bar, `BattleSubtitles` top-left radio bar (`layer = 12`), `IdleWorkerHandler`/`Badge`, `ControlGroupsDock`, `ProductionOverview`, `Selection` terrain-conforming rings, `OrderRoutes` multi-unit navmesh paths, `BlueprintFootprint` `1m` snap & radii, `KeyBindings` (`QWER` liberated), `DirectOrders` (Group Sync, Smart Sub-Cast, `CastMoveAction`, Quick-Cast), procedural `CombatAudio` & `SkirmishResults`/`BattleRecord` charts.
  5. **Campaign, Academy & Endgame (`source/match/campaign/`, `source/match/academy/`, `source/conquest/`, `source/match/modes/`)**: `CampaignHubState` (`user://campaign-hub.json` with 3 causal choices + 18 A/B unit mutations), `CampaignBriefing` (16 contour maps + timeline directives), `CampaignScenario` + 16 bespoke missions on elevated `battlefields/` + 3 procedural GLB Behemoths (Campaign/PvE boss only per `AGENTS.md`), 5-stage `TacticalAcademy`, `Meridian Conquest`, and `Last Stand`.
  6. **Procedural Asset & Localization Pipelines (`art/`, `tools/`)**: `tools/ui/generate_hud_kit.py`, `art/<faction>/build_*.py` + `art/common/weathering.py`, `tools/textures/`, `art/localization/*.tsv` -> `build_catalog.py` -> `assets/translations/ui.csv`, `tools/localization/glossary_check.py`.

## Code Layout
- `source/Main.gd`, `source/Logos.gd`, `source/ui/ScreenTransition.gd` — Boot, splash, global shutter transitions
- `source/main-menu/` — Front-end menus, `ParallaxCommandDeck.gd`, `CampaignHub.gd`, `Play.gd`, `World.gd`, `Loading.gd`, `Options.gd`
- `source/input/` — `KeyBindings.gd` (`VERSION = 8`)
- `source/match/` — Core `Match.gd`, `Skirmish.gd`, `BattleRecord.gd`
- `source/match/network/` — `NetworkGate.gd`, `NetworkProtocol.gd`, `CommandRouter.gd`, `ReplayFile.gd`, `RoomServer.gd`
- `source/match/saves/` — `MatchSnapshot.gd` (`VERSION = 24`), `SnapshotSchema.gd`, `MatchRestore.gd`
- `source/match/hud/` — `SkirmishHUD.gd`, `TacticalPauseBar.gd`, `UnitMenus.gd`, `RosterInfo.gd`, `RosterButton.gd`, `AbilityTray.gd`, `ControlGroupsDock.gd`, `IdleWorkerBadge.gd`, `ProductionOverview.gd`, `OrderRoutes.gd`, `BattleSubtitles.gd`, `SkirmishResults.gd`, `DirectOrders.gd`
- `source/match/units/`, `source/match/combat/`, `source/match/economy/`, `source/match/research/` — Units, `CastMoveAction`, `Hero`, `AdvancedTank`, `Veterancy`, `CombatRules`, `RefiningComponent`, `BattlefieldSalvage`, `TechnologyCatalog`
- `source/match/players/skirmish-ai/` — `SkirmishAI.gd`, `SkirmishDifficulty.gd`, faction strategies & 4 AI personalities
- `source/match/campaign/` & `source/match/campaign/missions/` — `CampaignScenario.gd`, `CampaignStory.gd`, `CampaignBriefing.gd`, `CampaignHubState.gd`, 16 mission scripts
- `source/match/academy/` — `TacticalAcademy.gd` (5-stage trials)
- `source/conquest/` — `ConquestState.gd`, `ConquestMapUI.gd`, `ConquestMutators.gd`
- `source/match/modes/` — `LastStand.gd`
- `source/scenario/` — `ScenarioEditor.gd`, `ScenarioDocument.gd`
- `art/` & `tools/` — Procedural GLBs (`weathering.py`), HUD kits, terrain/decals, briefing contour maps, `art/localization/*.tsv`, `tools/localization/glossary_check.py`, `tools/saves/`
- `tests/headless/`, `tests/rendered/`, `tests/e2e/` — Verification suites (all `--script` tests use runtime `load()`, never top-level `preload()` on autoload-dependent `source/` scripts)

## Feature Inventory
Every Plan 00–03 and `ORIGINAL_REQUEST.md` feature assigned to a milestone (none unassigned):

| # | Feature | Description | Milestone | Source |
|---|---------|-------------|-----------|--------|
| 1 | Sprint 0 Dead Code & Scene Cleanup | Remove `UnitTelemetryWidget.gd`, `MatchEndHandler.*`, `BastionDemo*` (extract `TacticalPauseBar.gd`), disable `ResourceB.tscn` campaign/legacy spawning | M1 | Plan 00 §3, R1 |
| 2 | Sprint 0 Critical Bugfixes | Fix `CampaignStory.gd:98` `.intro` swallow, `BattleSubtitles.gd` layer 12 & top radio bar, `CampaignCatalog` `01 Supply Line`->`02 First Orders`, `World.gd:220` crash, `Selection.gd` elevated ground rings, `UnitCounters.gd` mismatch | M1 | Plan 00/01/03, R1 |
| 3 | QoL Handler & Widget Mounting | Add `Human.gd` to `"human_players"`, mount `IdleWorkerHandler.gd`, `IdleWorkerBadge.gd`, `ControlGroupsDock.gd` in `Match.gd`/`SkirmishHUD.gd` | M1 | Plan 01 §3, R1 |
| 4 | Deterministic `NetworkGate` & `CommandRouter` Opcodes | Route `CMD_REFINER_CONFIG`, `CMD_BLACK_MARKET_FENCE`, `CMD_WEAPON_MODE`, `CMD_PRODUCTION_REPEAT`, `CMD_CAST_ABILITY` (`group_sync`/`smart_subcast`/`queue_append`) via `NetworkProtocol`/`NetworkGate`/`CommandRouter` | M1 | Plan 00 §4.2, R1 |
| 5 | Universal Replay Recording | Automatic deterministic replay capture (`user://replays/latest/`, rolling 10) across single-player skirmish, Conquest, and multiplayer | M1 | Plan 00 §4.2, R1 |
| 6 | `MatchSnapshot.VERSION = 24` & Archive Converter | Bump `VERSION = 24` with v24 schema fields (`CastMoveAction`, `auto_repeat_roles`, `HeroBeacon`, `CampaignScenarioState`), convert all 811+ saves in `docs/playtests/` & `tests/fixtures/` preserving IDs & `SHA256SUMS` | M1 | Plan 00 §4.3, R1 |
| 7 | Unified `zh_CN` Glossary & Options Defaults | Update `art/localization/*.tsv` + `build_catalog.py` (`ui.csv`), add `tools/localization/glossary_check.py` & `LocalizationAudit.gd`, fix 16+57 baseline failures, default `health_bars=2`, `subtitles=true` non-EN, keep `language` on reset | M1 | Plan 01 §5, R1 |
| 8 | Main Menu Hierarchy & First-Run Banner | Reorder `Main.gd` (Campaign primary, Conquest, Academy, Skirmish & Last Stand, Multiplayer, Continue/Replays, Archives/Workshop), keep `--headless-startup-smoke`, add `onboarding_seen` badge | M2 | Plan 01 §1.1, R2 |
| 9 | Splash Skip, `ScreenTransition` & Threaded `Loading` | `Logos.gd` instant skip + dark branded boot splash; `ScreenTransition.gd` autoload shutters + `MenuChrome` `_offset_y`; 3-pane `Loading.tscn`/`Loading.gd` with `ResourceLoader.load_threaded_request()` | M2 | Plan 01 §1.2, R2 |
| 10 | Transparent Bottom HUD (`InfoBay`, Tooltips, Icons, `ProductionOverview`) | `AGENTS.md`-compliant single-row bottom HUD: 4-stat `InfoBay` + armor multipliers + refining telemetry, `RosterButton` star icon + 2-line wrap + non-overlapping tooltip anchor, `IconRenderBooth` icons, `ProductionOverview` persistent `IDLE` slots + LMB/2xLMB/RMB | M2 | Plan 01 §3.1, R2 |
| 11 | Multi-Unit `OrderRoutes` & `1.0m` Snap `BlueprintFootprint` | Up to 12 units navmesh path lines + moving target tracking; `1.0m` grid snap (`Alt` free) + smelter/condenser/repair/overdrive/catalyst radius & tether previews | M2 | Plan 01 §3.2, R2 |
| 12 | Procedural Ability SFX & Chatter Trim | Synthesize procedural DSP SFX in `CombatAudio.gd` for all 12 silent active abilities + hero skills; remove `"Training."` spam in `VoiceNarratorController.gd` | M2 | Plan 01 §4.1, R2 |
| 13 | 2.5s Match Finale & 3-Tab `SkirmishResults` / `BattleRecord` | `0.35x` 2.5s slow-mo finale (preserving campaign `.victory`/`.defeat`), 4s faction stingers, `unit_destroyed` listener + 10s all-player time series, 3-tab Overview / Trend Curves (`_draw()`) / Actions & Save Replay | M2 | Plan 01 §4.2, R2 |
| 14 | `QWER` Liberation & Input Ergonomics | Decouple `[`/`]`/`Backspace`/`Alt+MMB` camera rotation, free `Q/W/E/R`, unify `A`/`Ctrl+A`, add `Ctrl/Shift/Alt+1..0` steal, `.`/`Ctrl+.`, `F2`, `F5..F8` bookmarks, `F9`/`F10` quicksave/load, `Quick-Cast` modes | M3 | Plan 02 §1.1, R3 |
| 15 | Smart Group Sync, Nearest-Ready Sub-Cast, `CastMoveAction`, Un-Anchor, Pause Pre-Cast, Auto-Repeat | `DirectOrders.gd` Type A/B dispatch + `CastMoveAction` (`Shift` queue), `Siege Colossus` `15m`/`22m` + `1.2s` auto-unanchor on move, pause pre-casting preview, factory `Auto-Repeat ↻` | M3 | Plan 02 §1.2, R3 |
| 16 | Skirmish 3-Hero Rework | Rewrite `Hero.gd` (`Marshal Aegis`, `Spectre Nyx`, `Pathfinder Rook`): passive auras, 2 actives (`[Q]/[E]`), 45s half-cost death beacons (`50%` XP) | M3 | Plan 02 §2, R3 |
| 17 | Roster Completion, Detection Chain, Airlift & 3 Combat Fixes | `Battle Rig [E]` mortar, `Convoy HQ [Q]` Wasteland Mobilization, 3-faction stealth/mine detection (`Pulse Radar`, `Bulwark Walker`, `Kite Drone`, `Scrapper Rig`, `Marksman [Q]`, `Sniper [Q]`), `Skyhook Dropship` (procedural weathered GLB), `Frag Grenade` bunker fix, `iron_blitz` fire-on-move fix, `Prism Skimmer` prep fix | M3 | Plan 02 §3.1, R3 |
| 18 | 3-Tier Veterancy & Gold Ace Perks | Rewrite `Veterancy.gd` (`100/280/550 XP`), HP/shield scaling, out-of-combat regen, faction Gold Ace perks | M3 | Plan 02 §3.2, R3 |
| 19 | Economy Exploit Fixes & 9-Tech Parity | `is_home_field` hot-zone check, enemy-wreck `>=6` salvage check, Helix phase-delivery condenser boost, 3 new T1 techs (`9` per faction) | M3 | Plan 02 §4, R3 |
| 20 | Multi-Slot Skirmish Lobby, `Relay Domination` & 4 AI Personalities | `Play.gd` 2–4 slot table + handicap + `Relay Domination` (500 pts) + `.rtsmap` scan; `Bulwark`, `Blitzkrieg`, `Sky Marshal`, `Spec-Ops` AI personalities + `Brutal` (`0.4s`, zero map-hack) | M3 | Plan 02 §5, R3 |
| 21 | Campaign Cleanup & 2.5D Parallax Command Deck | Delete `Campaign.*`, `CommandHubWorld.gd`+3D rooms, `HeroTheater.*`, `CampaignInteriors.gd`, `HeroOperation.*`, obsolete `CampaignHubState` techs/`INSIGNIA`; build `ParallaxCommandDeck.gd` (Operations, Armory & Doctrines with free switching + 18 A/B mutations, Comms & Archive) | M4 | Plan 00 §3, Plan 01 §2.1, R1/R2/R4 |
| 22 | 16 Contour Briefing Maps & Timeline `CampaignBriefing` | Offline generator for 16 contour maps, `briefings.json` timeline directives, `CampaignBriefing.gd` animated tactical overlays, 3-state portraits, audio waveform | M4 | Plan 01 §2.2, R2/R4 |
| 23 | 16-Mission Rashomon Campaign & 3 Cross-Campaign Choices | `CampaignScenario.gd` + 16 bespoke `missions/*.gd` (6 Bastion, 5 Helix, 5 Frontier) on elevated terrain, unified Risk-the-Batch Refining, allied squads, 16 black boxes, 3 causal choices in `user://campaign-hub.json`, 18 A/B mutations wired in combat | M4 | Plan 03 §1–4, R4 |
| 24 | 3 Experimental Behemoth Bosses | Procedural GLB Behemoths (`art/<faction>/build_behemoth_*.py` + `weathering.py`): `Apex Prism Citadel`, `Hexapod Arbiter`, `The Iron Anvil War-Train` (Campaign/PvE boss only per `AGENTS.md`) | M4 | Plan 03 §3, R4 |
| 25 | 5-Stage Tactical Academy & Interactive 3D Codex Sandbox | `TacticalAcademy.gd` (5 Gold-Medal stages, 2–3 min, tech point rewards); rewrite `World.gd` with 3D turntable (intact/damaged toggle + firing range) & Workshop consolidation | M4 | Plan 03 §5, R4 |
| 26 | Meridian Conquest (12-Node Roguelite) | `source/conquest/` (`ConquestState.gd`, `ConquestMapUI.gd`, `ConquestMutators.gd`): 12-node 3-act star-map, 6 starter battalions, 10 mutators, 30 tactical decrees, Ascension 1–10 | M5 | Plan 03 §6.1, R4 |
| 27 | Last Stand (10-Wave Day/Night Defense) & Workshop Closure | `source/match/modes/LastStand.gd` on 3 ring maps (`90s` day/night, Wave 10 double-Behemoth, solo leaderboard + 2P `RoomServer` co-op); full `ScenarioEditor` Workshop -> `Play.gd` `.rtsmap` pipeline | M5 | Plan 03 §6.2, R4 |
| 28 | E2E Testing Track (Opaque-Box Tiers 1–4) | Independent requirement-driven E2E infra (`TEST_INFRA.md`) + Tiers 1–4 suite (`>= 5*N` Tier 1, `>= 5*N` Tier 2, pairwise Tier 3, real-world Tier 4), publishing `TEST_READY.md` | E2E | Project Pattern, Verification |
| 29 | Final Milestone: E2E Tiers 1–4 Pass, Tier 5 Adversarial & Rendered Visual Judge | Pass 100% E2E Tiers 1–4 sequentially, Tier 5 white-box adversarial loop, full AI matrix & headless regressions, and non-headless rendered PNG visual inspection (`HudConsolePreview`, `TerrainLayersPreview`, `WeatheringPreview`, 16-mission renders) | M6 | Acceptance Criteria |

## Milestones
| # | Name | Scope | Dependencies | Status |
|---|------|-------|-------------|--------|
| M1 | Sprint 0: Cleanup, Determinism, Snapshot v24 & L10n | Features #1–#7 (Cleanup subset, Sprint 0 fixes, QoL mount, NetworkGate opcodes, universal replays, `MatchSnapshot` v24 + 811 fixture converter, glossary + L10n audit + Options defaults) | none | DONE (`glossary_check` 3293/3293, `LocalizationAudit` 619/619, `ArchivedSnapshot` 812/812, 553/553 `SHA256SUMS`, `Suite01` 50/50, `SinglePlayerReplayHash` 0 failures) |
| M2 | Sprint 1A: Front-End, HUD Transparency, Placement & AV | Features #8–#13 (`Main`, `Logos`, `ScreenTransition`, `Loading`, `InfoBay`/tooltips/icons/`ProductionOverview`, `OrderRoutes`/`BlueprintFootprint`, 12+ ability SFX, 2.5s finale & 3-tab `SkirmishResults`) | M1 | DONE (`Suite02` 40/40, `Suite03` 40/40, `Speech` / `RichTextures` / `Options` / `TacticalPauseBar` / `PlacementFeedback` / `CombatPresentation` 0 failures) |
| M3 | Sprint 1B+2: Zero-Clunk Micro, Roster, Veterancy & AI | Features #14–#20 (`QWER`/bindings/Quick-Cast, `DirectOrders`/`CastMoveAction`/un-anchor/pause-cast/auto-repeat, 3 Hero rework, `Battle Rig` mortar/`Convoy HQ [Q]`/detection/`Skyhook Dropship`/3 combat fixes, 3-tier Veterancy, economy/tech parity, multi-slot `Play.gd` + `Relay Domination` + 4 AI personalities + `Brutal`) | M2 | DONE (`Suite04` 70/70, `HeroAndRoster` 0 failures, `MicroErgonomics` 0 failures, `LocalizationAudit` 620/620, `AiMatrix` 36/36 matches Bastion 56.3% / Helix 43.8% / Frontier 50.0%) |
| M4 | Sprint 3: 2.5D Command Deck, 16-Mission Campaign, Behemoths & Academy/Codex | Features #21–#25 (Remaining cleanup, `ParallaxCommandDeck`, 16 contour maps + `CampaignBriefing`, `CampaignScenario` + 16 bespoke missions + 3 causal choices + 18 mutations, 3 Behemoth procedural GLB bosses, 5-stage `TacticalAcademy`, 3D Codex sandbox in `World.gd`) | M3 | DONE (`Suite05` 50/50, 16/16 missions v24 + win/loss probe 0 failures, `CampaignProgressionUpgradesRegression` 0 failures, `SnapshotV24Regression` 0 failures, `LocalizationAudit` 620/620, `glossary_check` 3293/3293) |
| M5 | Sprint 4: Meridian Conquest, Last Stand & Workshop Closure | Features #26–#27 (`source/conquest/` 12-node roguelite, `LastStand.gd` 10-wave solo + 2P `RoomServer` co-op, `ScenarioEditor` -> `Play.gd` closure) | M4 | DONE (`Suite06` 20/20, `Suite02` 40/40, `LocalizationAudit` 620/620, `glossary_check` 3444/3444, `SnapshotV24Regression` 0 failures, expanded Conquest/LastStand/Workshop probe 0 failures, Gate 2 PASS) |
| E2E | E2E Testing Track (Parallel) | Feature #28 (`TEST_INFRA.md` + opaque-box Tiers 1–4 suite -> `TEST_READY.md`) | none | DONE (`311` tests across `Suite01`–`Suite08`; `TEST_READY.md` published; `919dd859`) |
| M6 | Final Milestone: E2E Tiers 1–4, Tier 5 Adversarial & Visual Audit | Feature #29 (Phase 1 Tiers 1–4 pass; Phase 2 Tier 5 hardening; 36-match AI matrix; `HudConsolePreview`/`TerrainLayersPreview`/`WeatheringPreview`/16-mission rendered inspection) | M5, E2E | DONE (Gate 1 23/23 PASS: RunE2E 311/311 T1=135/135 T2=135/135 T3=27/27 T4=14/14, Tier5AdversarialRegression 0 failures, AiMatrix Bastion 50.0% / Helix 43.8% / Frontier 56.3%, ArchivedSnapshot 812/812, glossary_check 3592/49 TSVs, LocalizationAudit 620/620, HudConsole/Weathering/TerrainLayers/CampaignMissions previews 0 failures; Gate 2 Shards 1&2 PASS; PNG visual audit PASS) |

## Interface Contracts
### `NetworkProtocol` / `CommandRouter` ↔ `NetworkGate`
- `NetworkProtocol.KINDS` adds:
  - `"refiner_config"` (`CMD_REFINER_CONFIG`): `{kind: "refiner_config", player_id: int, unit_ids: Array[int], op: String, value: Variant}` (`op` in `["set_batch_tier", "toggle_overpressure", "toggle_auto_cycle", "abort_batch", "set_target_tier", "discharge_now", "deploy", "pack_up", "inject_fuel", "assemble_raider"]`)
  - `"black_market_fence"` (`CMD_BLACK_MARKET_FENCE`): `{kind: "black_market_fence", player_id: int}`
  - `"weapon_mode"` (`CMD_WEAPON_MODE`): `{kind: "weapon_mode", player_id: int, unit_ids: Array[int], mode: String}`
  - `"production_repeat"` (`CMD_PRODUCTION_REPEAT`): `{kind: "production_repeat", player_id: int, building_id: int, role: String, enabled: bool}`
  - Extended `"ability"` (`CMD_CAST_ABILITY`): `{kind: "ability", player_id: int, unit_ids: Array[int], ability_id: String, point: Vector3, target_id: int, group_sync: bool, smart_subcast: bool, queue_append: bool}` (preserving backwards-compatible single-`unit_id` decoding if needed).
- `ReplayFile` records deterministic commands in both `NetworkSession` and offline `Match`/`Skirmish` (`user://replays/latest/`, max 10 rolling files).

### `MatchSnapshot.VERSION = 24` ↔ `SnapshotSchema` / `MatchRestore`
- `MatchSnapshot.VERSION = 24`.
- `ACTION_FIELDS["CastMoveAction"] = ["ability_id", "target_point", "target_unit_id"]`.
- `ProductionQueue` snapshot includes `"auto_repeat_roles": Array` (defaults `[]` in clean fixtures).
- Root snapshot includes optional/structured `"hero_beacons": Array` (`{player_id, faction, role, position, remaining_seconds, saved_xp}`) and `"campaign_scenario": Dictionary` (`{mission_id, stage, collected_black_boxes, allied_squads, boss_parts, phase_timer}`).
- All 811+ fixtures in `docs/playtests/` and `tests/fixtures/` converted offline to `VERSION = 24` via `tools/saves/` while keeping `unit_id` and `resource_id` invariant and updating `SHA256SUMS`.

### `CampaignHubState` (`user://campaign-hub.json`) ↔ Missions & Armory
- Schema bumped cleanly (no `weapons_1..3`, `armor_1..3`, `INSIGNIA`):
  - `doctrines: Dictionary` (non-locking: freely switchable before any mission)
  - `unlocked_mutations: Dictionary` / `equipped_mutations: Dictionary` (18 A/B pairs, `6` per faction, `A` or `B` per slot)
  - `moral_choices: Dictionary` (`cinder_ford_civilians`, `frontier_prisoners`, `helix_arden_or_city`)
  - `black_boxes: Array[String]` (16 collectible IDs)
  - `academy_medals: Dictionary` (5 stages: `none`/`bronze`/`silver`/`gold`)
  - `tech_points: int`

### `E2E Testing Track` ↔ Implementation Track
- E2E writes `TEST_INFRA.md` and `TEST_READY.md` in `./` (and tests in `tests/e2e/`). Wait: `TEST_INFRA.md` and `TEST_READY.md` live at the Teamwork run state root per File Workspace Convention (`shared PROJECT.md/TEST_INFRA.md/TEST_READY.md` resolve to the scratch state folder), while executable E2E test scripts live in `tests/e2e/`.
