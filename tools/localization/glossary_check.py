#!/usr/bin/env python3
"""CI glossary and translation catalog validator for Command Horizon (Plan 01 §5.1)."""
from __future__ import annotations

import csv
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TSV_DIR = ROOT / "art" / "localization"
UI_CSV = ROOT / "assets" / "translations" / "ui.csv"
UI_CSV_IMPORT = ROOT / "assets" / "translations" / "ui.csv.import"

LOCKED_EXACT = {
    "Bastion Directorate": "堡垒统辖局",
    "Helix Systems": "螺旋系统",
    "Free Frontier Coalition": "自由边疆联盟",
    "Materials": "原矿",
    "Electronics": "精炼核心",
    "Marshal Aegis": "埃吉斯元帅",
    "Spectre Nyx": "幽影妮克斯",
    "Pathfinder Rook": "斥候洛克",
    "Wren": "雷恩",
    "Mule Hauler": "骡式重型采集车",
    "Flux Skimmer": "通量采集艇",
    "Scrapper rig": "拾荒工程车",
    "Worker": "采集车",
    "Outrider": "先驱突袭车",
    "Battle Rig": "战斗运输车",
    "Crack-Rig": "裂解蒸馏车",
    "Industrial Smelter": "工业冶炼炉",
    "Phase Condenser": "相位冷凝塔",
}

LOCKED_PREFIX = {
    "Logistics · %d / 100": "后勤点",
}

UNCONDITIONAL_FORBIDDEN = [
    "铁壁局",
    "螺旋集团",
    "赫利克斯",
    "自由边境联盟",
    "边疆契约",
    "材料",
    "原料",
    "电子元件",
    "电路",
    "精炼晶核",
    "后勤储备",
    "补给值",
    "支援能量",
    "神盾元帅",
    "阿吉斯",
    "暗影妮克斯",
    "幽影尼克丝",
    "尼克丝",
    "尼克斯",
    "铁鸦",
    "游侠洛克",
    "探路者鲁克",
    "鲁克",
    "骡式运输车",
    "通量掠行车",
    "通量悬浮采集艇",
    "先驱战车",
    "先驱者",
    "战斗运输平台",
    "战斗平台",
    "前线精炼厂",
    "前线精炼站",
    "工业冶炼厂",
    "移动精炼车",
    "英雄 · ",
    "英雄·",
]

REN_NON_NAME_COMPOUNDS = (
    "自由放任",
    "班主任",
    "任务",
    "任何",
    "任意",
    "责任",
    "信任",
    "任命",
    "担任",
    "胜任",
    "任由",
    "任凭",
    "放任",
    "前任",
    "现任",
    "继任",
    "就任",
    "离任",
    "连任",
    "上任",
    "卸任",
    "主任",
)

PLACEHOLDER_RE = re.compile(r"%[-+0-9.]*[sdf]|%%")


def _check_entry(origin: str, en: str, zh: str, violations: list[str]) -> None:
    if not zh.strip():
        violations.append(f"{origin}: empty zh_CN translation for {en!r}")
        return

    for term in UNCONDITIONAL_FORBIDDEN:
        if term in zh:
            violations.append(f"{origin}: forbidden term {term!r} in {zh!r} (en={en!r})")

    # 自由边疆 is only valid inside 自由边疆联盟
    cleaned_coalition = zh.replace("自由边疆联盟", "")
    if "自由边疆" in cleaned_coalition:
        violations.append(f"{origin}: forbidden term '自由边疆' outside '自由边疆联盟' in {zh!r}")

    # 边境: valid only in documented literal border prose
    if "边境" in zh:
        if en.startswith("Border settlements, deserters"):
            if "边境人" in zh or zh.replace("边境聚落", "").find("边境") != -1:
                violations.append(f"{origin}: forbidden faction '边境' in {zh!r}")
        elif en.startswith("Border rebels who refuse"):
            if zh.replace("边境反抗军", "").find("边境") != -1:
                violations.append(f"{origin}: forbidden faction '边境' in {zh!r}")
        else:
            violations.append(f"{origin}: forbidden term '边境' in {zh!r} (en={en!r})")

    # 物资: valid only in documented non-resource prose
    if "物资" in zh:
        if en == "Deliver the medical stores to Hask":
            allowed_supplies = "物资" not in zh.replace("医疗物资", "", 1)
        elif en == (
            "Bastion held the cities that refused. Frontier crews cut the uplinks and ran "
            "supplies through the ruins. They agree that Helix must fall. They disagree on who "
            "gets to give orders when the shooting stops."
        ):
            allowed_supplies = "物资" not in zh.replace("运送物资", "", 1)
        elif en == (
            "Do not charge past valuable wrecks while your armor burns. Recover what the route "
            "allows, repair between fights, and keep enough mobile force to leave safely."
        ):
            allowed_supplies = "物资" not in zh.replace("可取的物资", "", 1)
        else:
            allowed_supplies = False
        if not allowed_supplies:
            violations.append(f"{origin}: forbidden resource term '物资' in {zh!r} (en={en!r})")

    # 工程师: valid only for civil engineers in Bastion faction lore
    if "工程师" in zh:
        civil_en = (
            "City defenders, engineers and surviving civil authorities. Bastion believes freedom "
            "needs walls, supply lines and people willing to stand their ground. Its commanders "
            "must remember that protecting a city is not the same as owning it."
        )
        if en != civil_en or "工程师" in zh.replace("工程师", "", 1):
            violations.append(f"{origin}: forbidden unit term '工程师' in {zh!r} (en={en!r})")

    # Wren -> 雷恩 vs Ren -> 任
    wren_count = len(re.findall(r"\bWren\b", en))
    if wren_count > 0 and zh.count("雷恩") < wren_count:
        violations.append(f"{origin}: 'Wren' must translate to '雷恩' in {zh!r}")
    if re.search(r"\bRen\b", en):
        zh_for_ren = zh.replace("雷恩", "", wren_count)
        zh_for_ren_stripped = zh_for_ren
        for compound in REN_NON_NAME_COMPOUNDS:
            zh_for_ren_stripped = zh_for_ren_stripped.replace(compound, "")
        if "任" not in zh_for_ren_stripped or "雷恩" in zh_for_ren:
            violations.append(f"{origin}: 'Ren' must translate to '任', not '雷恩', in {zh!r}")


def _expected_catalog(violations: list[str]) -> dict[str, tuple[str, str]]:
    entries: dict[str, str] = {}
    english_values: dict[str, str] = {}
    for source in sorted(TSV_DIR.glob("*.tsv")):
        rel = source.relative_to(ROOT)
        for line_number, line in enumerate(source.read_text().splitlines(), 1):
            if not line or line.startswith("#"):
                continue
            if "\t" not in line:
                violations.append(f"{rel}:{line_number}: missing tab separator")
                continue
            raw_en, raw_zh = line.split("\t", 1)
            en = raw_en.replace("\\n", "\n").replace("\\t", "\t")
            zh = raw_zh.replace("\\n", "\n").replace("\\t", "\t")
            if en in entries and entries[en] != zh:
                violations.append(f"{rel}:{line_number}: conflicting translation for {en!r}")
            if PLACEHOLDER_RE.findall(en) != PLACEHOLDER_RE.findall(zh):
                violations.append(f"{rel}:{line_number}: placeholder mismatch for {en!r}")
            entries[en] = zh
            _check_entry(f"{rel}:{line_number}", en, zh, violations)

    for en, zh in list(entries.items()):
        entries.setdefault(en.strip(), zh.strip())

    for name in ("main_menu", "match"):
        csv_path = ROOT / "assets" / "translations" / f"{name}.csv"
        if not csv_path.exists():
            continue
        with csv_path.open() as stream:
            for row in list(csv.reader(stream))[1:]:
                if len(row) > 1 and row[1] in entries:
                    entries[row[0]] = entries[row[1]]
                    english_values[row[0]] = row[1]

    return {k: (english_values.get(k, k), entries[k]) for k in sorted(entries)}


def main() -> int:
    violations: list[str] = []

    if not UI_CSV_IMPORT.exists():
        violations.append(f"{UI_CSV_IMPORT.relative_to(ROOT)}: missing import metadata")
    elif "compress=0" not in UI_CSV_IMPORT.read_text().splitlines():
        violations.append(f"{UI_CSV_IMPORT.relative_to(ROOT)}: compress=0 is required by FormattedTranslation")

    expected = _expected_catalog(violations)

    if not UI_CSV.exists():
        violations.append(f"{UI_CSV.relative_to(ROOT)}: missing compiled catalog")
        actual: dict[str, tuple[str, str]] = {}
    else:
        actual = {}
        with UI_CSV.open(newline="") as stream:
            reader = list(csv.reader(stream))
        if not reader or reader[0] != ["keys", "en", "zh_CN"]:
            violations.append(f"{UI_CSV.relative_to(ROOT)}:1: invalid header {reader[:1]}")
        for idx, row in enumerate(reader[1:], 2):
            if len(row) != 3:
                violations.append(f"{UI_CSV.relative_to(ROOT)}:{idx}: expected 3 columns, got {len(row)}")
                continue
            key, en, zh = row
            actual[key] = (en, zh)
            _check_entry(f"{UI_CSV.relative_to(ROOT)}:{idx}", en, zh, violations)

    if actual and actual != expected:
        missing = sorted(set(expected) - set(actual))
        extra = sorted(set(actual) - set(expected))
        changed = sorted(k for k in set(expected) & set(actual) if expected[k] != actual[k])
        violations.append(
            f"{UI_CSV.relative_to(ROOT)}: uncompiled drift vs build_catalog.py "
            f"(missing={len(missing)}, extra={len(extra)}, changed={len(changed)})"
        )

    for key, locked_zh in LOCKED_EXACT.items():
        if key not in actual:
            violations.append(f"{UI_CSV.relative_to(ROOT)}: missing locked glossary key {key!r}")
        elif actual[key][1] != locked_zh:
            violations.append(
                f"{UI_CSV.relative_to(ROOT)}: locked term {key!r} must be {locked_zh!r}, got {actual[key][1]!r}"
            )

    for key, prefix in LOCKED_PREFIX.items():
        if key not in actual:
            violations.append(f"{UI_CSV.relative_to(ROOT)}: missing locked glossary key {key!r}")
        elif not actual[key][1].startswith(prefix):
            violations.append(
                f"{UI_CSV.relative_to(ROOT)}: locked term {key!r} must start with {prefix!r}, got {actual[key][1]!r}"
            )

    if violations:
        for item in violations:
            print(f"GLOSSARY VIOLATION: {item}", file=sys.stderr)
        print(f"Glossary check FAILED: {len(violations)} violation(s)", file=sys.stderr)
        return 1

    print(f"Glossary check PASSED: {len(actual)} catalog keys verified across {len(list(TSV_DIR.glob('*.tsv')))} TSV files.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
