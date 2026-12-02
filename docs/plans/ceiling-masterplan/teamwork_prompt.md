Execute the full Sprint 0 → Sprint 4 reform suite for *Command Horizon* (`《指挥地平线》`) end-to-end in Godot, implementing the approved 4-part design and engineering plans (`plan_00`–`plan_03`) while strictly following all constraints in `AGENTS.md`.

Working directory: .
Integrity mode: development

Reference material:
- Plan 00 (Master Architecture, Radical Cleanup Ledger, `NetworkGate` & `MatchSnapshot.VERSION = 24` Contract, Sprint 0–4 Roadmap): `./plan_00_master_architecture_and_roadmap.md`
- Plan 01 (Front-End Consolidation, 2.5D Parallax Command Deck, Transparent Battle HUD, Placement Previews, Procedural Ability SFX, Post-Match Charts & Unified `zh_CN` Glossary): `./plan_01_frontend_hud_and_audiovisual_polish.md`
- Plan 02 (Zero-Clunk Micro, `QWER` Liberation, Group Sync + Nearest-Ready Smart Sub-Cast, `CastMoveAction`, Quick-Cast, `Alt+1..0` Steal, Skirmish Hero Rework, Frontier Siege Mortar + 3-Faction Detection/Airlift, 3-Tier Veterancy Aces, Refining Exploit Fixes & 4 AI Personalities): `./plan_02_combat_micro_factions_and_ai.md`
- Plan 03 (16-Mission Rashomon Campaign Overhaul replacing `HeroTheater.tscn`, Risk-the-Batch Refining, 3 Cross-Campaign Moral Choices, 18 Mutually Exclusive Armory Mutations, 3 Experimental Behemoth Finale Bosses, 5-Stage Gold-Medal Tactical Academy, Interactive 3D Codex Sandbox, Meridian Conquest & Last Stand): `./plan_03_campaign_16_missions_and_endgame_modes.md`
- Repository conventions & hard constraints: `AGENTS.md`

## Requirements

### R1. Radical Cleanup, Determinism & `MatchSnapshot` v24 Contract (Sprint 0)
- Execute the Radical Cleanup Ledger in Plan 00: remove `Campaign.tscn`/`Campaign.gd`, `CommandHubWorld.gd` and its primitive 3D room scenes, `HeroTheater.tscn`/`HeroTheater.gd`/`CampaignInteriors.gd`/`HeroOperation.gd`, `BastionDemo` (extracting `TacticalPauseBar.gd`), dead scripts (`UnitTelemetryWidget.gd`, `MatchEndHandler.gd`), all `ResourceB.tscn` campaign/map remnants, and obsolete linear campaign tech/`INSIGNIA` entries; consolidate `ScenarioEditor` and `ModelGalleryMatch` under Codex / Tactical Workshop.
- Fix `CampaignStory.gd` swallowing `.intro` dialogue, `SkirmishResults` covering subtitles, Bastion `01 Supply Line` → `02 First Orders` ordering, `World.gd` codex crash, `Selection.gd` elevated ground selection/range ring disappearance, and `UnitCounters.gd` counter-hint mismatch.
- Mount `IdleWorkerHandler.gd`, `IdleWorkerBadge.gd`, and `ControlGroupsDock.gd`.
- Route refiner config (`CMD_REFINER_CONFIG`), black market fence (`CMD_BLACK_MARKET_FENCE`), weapon mode switching (`CMD_WEAPON_MODE`), production auto-repeat (`CMD_PRODUCTION_REPEAT`), and abilities (`CMD_CAST_ABILITY`) through `CommandRouter.gd` and `NetworkGate.gd`, and enable automatic deterministic replay recording (`user://replays/latest/`) across all modes.
- Bump `MatchSnapshot.VERSION` to `24` with new serialized fields and convert all archived saves in `docs/playtests/` and `tests/fixtures/` via a one-off script while preserving unit and resource IDs (no runtime migration code).
- Enforce the unified `zh_CN` glossary (`tools/localization/glossary_check.py`, `art/localization/*.tsv` compiled via `python3 art/localization/build_catalog.py`), default `health_bars = 2` (Damaged only), and default `subtitles = true` for non-English locales.

### R2. Front-End, 2.5D Parallax Command Deck, Transparent HUD, Procedural Assets & Audiovisual Polish (Sprint 1 & Plan 01)
- Restructure `Main.gd` hierarchy and first-run onboarding banner; add instant splash skip in `Logos.gd`, global `ScreenTransition.gd` armored shutter transitions, and 3-pane threaded `Loading.tscn`/`Loading.gd`.
- Replace 3D primitive hubs with the 2.5D layered parallax command deck (`ParallaxCommandDeck.gd`) featuring Operations, Armory & Doctrines (free doctrine switching + 18 A/B unit mutations), and Comms & Archive, plus 16 contour briefing maps and timeline-synced `CampaignBriefing.gd`. Generate any new 2.5D parallax deck visuals, briefing contour maps, 3D models (via `art/<faction>/build_*.py` + `art/common/weathering.py`), HUD textures (via `tools/ui/generate_hud_kit.py`), and audio procedurally via self-contained project scripts, shaders, and DSP pipelines.
- Upgrade the bottom HUD (keeping single-row direct-access tabs, no floating windows or scrolling/nested menus per `AGENTS.md`) with `InfoBay` 4-stat readouts and armor-multiplier tooltips, non-overlapping tooltip anchoring, rendered building/unit icons, `ProductionOverview.gd` idle indicators, elevated `Selection.gd` terrain-conforming rings, multi-unit `OrderRoutes.gd`, and `1.0m` grid-snapping `BlueprintFootprint.gd` radius previews.
- Implement procedural DSP SFX for all 12 silent active abilities in `CombatAudio.gd`, trim `VoiceNarratorController.gd` chatter, and build the 2.5s slow-motion match finale + 3-tab `SkirmishResults.gd` & `BattleRecord.gd` charts/replay controls.

### R3. Zero-Clunk Micro, Faction Roster Completion, Veterancy & AI Personalities (Sprint 1–2 & Plan 02)
- Decouple camera rotation (`[` / `]`, `Backspace`, `Alt+MMB`) from `Q/W/E/R` ability slots; unify `A` attack-move / `Ctrl+A` force-attack; support `Ctrl/Shift/Alt+1..0` group steal, `.`/`Ctrl+.`, `F2`, `F5..F8` camera bookmarks (`F9`/`F10` quick save/load), and configurable `Quick-Cast`.
- Implement Group Sync vs. Smart Nearest-Ready Sub-Cast + `CastMoveAction` (with `Shift` queuing), `Siege Colossus` automatic un-anchor on move order, tactical pause pre-casting, and factory `Auto-Repeat ↻`.
- Rework the 3 skirmish heroes (`Marshal Aegis`, `Spectre Nyx`, `Pathfinder Rook`) with passive command auras, 2 active skills, and 45s half-cost revival beacons.
- Add Frontier `Battle Rig` `[E]` field mortar mode, `Convoy HQ` `[Q]` Wasteland Mobilization, symmetric-but-distinct 3-faction stealth/mine detection, `Skyhook Dropship` airlift, 3 combat rule fixes (`Frag Grenade`, `iron_blitz` turret fire-on-move, `Prism Skimmer` precision window), and 3-tier Veterancy with faction Gold Ace perks.
- Fix Frontier home-field hot-zone exploit, self-salvage `Outrider` exploit, Helix harvester passive, and T1 lab tech gap (9 techs per faction).
- Deliver multi-slot Skirmish lobby with `Relay Domination` mode, custom workshop `.rtsmap` discovery, and 4 AI personalities (`Bulwark`, `Blitzkrieg`, `Sky Marshal`, `Spec-Ops`) up to `Brutal` (no map-hack cheating).

### R4. 16-Mission Rashomon Campaign, 3 Behemoth Bosses, Tactical Academy & Endgame Modes (Sprint 3–4 & Plan 03)
- Fix `BattleSubtitles.gd` non-intrusive top radio bar and implement the 3 cross-campaign causal choices stored in `user://campaign-hub.json`.
- Rebuild all 16 campaign missions (`6` Bastion + `5` Helix + `5` Frontier) on bespoke elevated terrain scripts (`source/match/campaign/missions/*.gd`) with unified Risk-the-Batch Refining economy, allied squads, 16 black boxes, 18 A/B unit mutations, and the 3 experimental Behemoth finale bosses (strictly restricted to Campaign/PvE boss encounters per `AGENTS.md`).
- Implement the 5-stage Gold-Medal `TacticalAcademy.gd` and interactive 3D Codex sandbox in `World.gd`.
- Implement `Meridian Conquest` (12-node roguelite star-map, 6 starter battalions, 10 mutators, 30 tactical decrees, Ascension 1–10) and `Last Stand` (3 ring-defense maps, 90s day/night 10-wave holdout with double-Behemoth finale, solo leaderboard & 2P `RoomServer` co-op), plus custom map integration from `ScenarioEditor`.

## Verification Resources
- Repository headless and rendered test suites under `tests/headless/` and `tests/rendered/`
- Archived save fixtures under `docs/playtests/` and `tests/fixtures/`
- Repository constraints in `AGENTS.md` and Sprint 0–4 acceptance gates in `plan_00_master_architecture_and_roadmap.md`

## Acceptance Criteria
- [ ] All Sprint 0–4 headless regressions pass: `BehaviorRegression.gd`, `MacroEconomyRegression.gd`, single-player replay deterministic hash consistency, `MicroErgonomicsRegression.gd`, `HeroAndRosterRegression.gd`, 36-match 3-faction cross AI matrix (verifying dual-doctrine coverage and 40%–60% winrate band), 16-mission win/loss/save-load round-trips on `MatchSnapshot.VERSION = 24`, Tactical Academy 5-stage gold-medal reachability, Meridian Conquest 12-node seed reproducibility & relic stacking bounds, and Last Stand 10-wave stress FPS & 2P sync tests.
- [ ] `LocalizationAudit` and `tools/localization/glossary_check.py` pass with zero untranslated English strings and zero deprecated `zh_CN` glossary terms.
- [ ] All `AGENTS.md` contracts hold: single-row direct-tab bottom HUD with no floating windows or scrolling, smooth Skirmish camera with zero screen shake, Behemoths excluded from Skirmish player build lists, faction-specific vehicle damage states, script-generated HUD/terrain/GLB/localization artifacts, and runtime `load()` in `--script` headless tests.
- [ ] Rendered visual verification passes via automated non-headless execution and agent-as-judge inspection of image captures (`HudConsolePreview.gd`, `TerrainLayersPreview.gd`, `WeatheringPreview.gd`, and 16-mission opening/climax/ending renders) against a concrete rubric: zero text clipping, truncation, or tooltip overlap across all 3 factions in EN and `zh_CN` at 720p/1080p/4K; single-row bottom HUD with visible unit/cost/stat readouts; distinct terrain layering and model weathering; and distinct terrain/framing/boss presentation across all 16 campaign missions.
