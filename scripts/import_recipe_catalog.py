"""Import the MIT-licensed Forever recipe records from an installed What's Training? addon."""
import argparse
from pathlib import Path
import re

PROJECT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--addon-directory", type=Path, help="Path to the WhatsTraining addon folder.")
    arguments = parser.parse_args()
    if arguments.addon_directory is None:
        parser.print_help()
        return
    source = arguments.addon_directory
    license_text = (source / "LICENSE").read_text(encoding="utf-8").strip()
    if not license_text.startswith("MIT License") or "]]" in license_text:
        raise ValueError("Review the source license before importing.")
    manifest = (source / "WhatsTraining.toc").read_text(encoding="utf-8-sig")
    version = re.search(r"^## Version: (.+)$", manifest, re.MULTILINE)[1]
    localization = (source / "LocalizationFallbacks.lua").read_text(encoding="utf-8-sig")
    english = re.search(r"enUS = \{(.*?)\n    \},", localization, re.DOTALL)[1]
    faction_names = dict(re.findall(r'(FACTION_\d+) = ("[^"]+")', english))
    lines = [f"-- Forever recipe records from What's Training? {version}, Crafting/Recipes/Camelot.",
             "-- Regenerate with scripts/import_recipe_catalog.py.", "--[[", license_text, "]]",
             "local _, addon = ...", "addon.recipeCatalog = {"]
    count = 0
    profession_milestones = {}
    for path in sorted((source / "Crafting/Recipes/Camelot").glob("*.lua")):
        contents = path.read_text(encoding="utf-8-sig")
        profession_id = re.search(r"ns\.Recipes\[(\d+)\] = \{", contents)[1]
        lines.append(f"    [{profession_id}] = {{ -- {path.stem}")
        seen = set()
        training_levels = set()
        for line in contents.splitlines():
            if "rank =" in line:
                training_levels.add(int(re.search(r"\bskill = (\d+)", line)[1]))
                continue
            if "spell =" not in line:
                continue
            row = re.fullmatch(r"\s*\{ spell = (\d+), (.*) \},\s*", line)
            if not row or row[1] in seen:
                raise ValueError(f"Unexpected record in {path.name}: {line}")
            seen.add(row[1])
            fields = re.sub(r'ns\.L\.(FACTION_\d+)', lambda match: faction_names[match[1]], row[2])
            if "ns." in fields:
                raise ValueError(f"Unexpected localization key in {path.name}: {fields}")
            lines.append(f"        [{row[1]}] = {{ {fields} }},")
            count += 1
        lines.append("    },")
        if training_levels:
            profession_milestones[profession_id] = sorted(training_levels | {75, 150, 225, 300})
    if not count:
        raise ValueError("No Forever recipes found.")
    lines.append("}")
    lines.append("addon.professionSkillMilestones = {")
    for profession_id, levels in profession_milestones.items():
        lines.append(f"    [{profession_id}] = {{ " + ", ".join(map(str, levels)) + " },")
    lines.append("}")
    (PROJECT / "ProfessionKit/RecipeCatalog.lua").write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"Imported {count} recipes from What's Training? {version}.")


if __name__ == "__main__":
    main()
