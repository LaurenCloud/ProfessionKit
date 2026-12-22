"""Import Forever rank requirements and their exact NPCs from What's Training? and Recipe Sources."""
import argparse
import json
from pathlib import Path
import re
import sys

PROJECT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(PROJECT / ".tools"))
from lupa.lua51 import LuaRuntime


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--addons-directory", type=Path, help="AddOns folder containing WhatsTraining and WhatsTraining_RecipeSources.")
    arguments = parser.parse_args()
    if arguments.addons_directory is None:
        parser.print_help()
        return
    training = arguments.addons_directory / "WhatsTraining"
    sources = arguments.addons_directory / "WhatsTraining_RecipeSources"
    versions, licenses = set(), set()
    for directory in (training, sources):
        manifest = (directory / f"{directory.name}.toc").read_text(encoding="utf-8-sig")
        versions.add(re.search(r"^## Version: (.+)$", manifest, re.MULTILINE)[1])
        licenses.add((directory / "LICENSE").read_text(encoding="utf-8-sig").strip())
    if len(versions) != 1 or len(licenses) != 1:
        raise ValueError("Check that both addons are from the same release.")
    license_text = licenses.pop()
    if not license_text.startswith("MIT License") or "]]" in license_text:
        raise ValueError("Review the source license before importing.")

    lua = LuaRuntime()
    load_data = lua.eval("function(text, environment) return setfenv(assert(loadstring(text)), environment)('WhatsTraining', environment.namespace) end")
    environment = lua.eval("{namespace = {L = {}, Recipes = {}}}")
    load_data((sources / "Camelot/Data.lua").read_text(encoding="utf-8-sig"), environment)
    data = environment.WhatsTraining_RecipeSourcesData
    lines = [f"-- Forever ranks from What's Training? and Recipe Sources {versions.pop()}, Camelot.",
             "-- Regenerate with scripts/import_profession_ranks.py.", "--[[", license_text, "]]",
             "local _, addon = ...", "addon.professionRanks = {"]
    caps = {"Journeyman": 75, "Expert": 150, "Artisan": 225}
    paths = sorted((training / "Crafting/Recipes/Camelot").glob("*.lua"))
    if not paths:
        raise ValueError("No Forever professions found.")
    for path in paths:
        contents = path.read_text(encoding="utf-8-sig")
        profession_id = int(re.search(r"ns\.Recipes\[(\d+)\] = \{", contents)[1])
        load_data(contents, environment)
        load_data((sources / "Camelot" / path.name).read_text(encoding="utf-8-sig"), environment)
        lines.append(f"    [{profession_id}] = {{ -- {path.stem}")
        records = environment.namespace.Recipes[profession_id]
        ranks = [records[index] for index in range(1, len(records) + 1) if records[index].rank]
        if [entry.rank for entry in ranks] != list(caps):
            raise ValueError(f"Review rank progression for {path.name}")
        for entry in ranks:
            cap = caps[entry.rank]
            fields = [f'name = "{entry.rank}"', f"maximum = {cap + 75}", f"level = {entry.level}"]
            source = data.recipes[entry.spell]
            if entry.source[1] == "trainer":
                fields.append(f"cost = {entry.cost}")
                references = source.trainers.values()
            elif entry.source[1] == "vendor":
                fields.append(f"book = {entry.teach}")
                references = source.vendors.values()
            elif entry.source[1] == "quest" and len(source.quests) == 1:
                quest = source.quests[1]
                fields.append(f"quest = {json.dumps(quest.name)}")
                references = [start for alternative in quest.alternatives.values() for start in alternative.starts.values()]
            else:
                raise ValueError(f"Unknown rank source for {entry.spell}")
            people = [data.sources[index] for index in references]
            if not people or any(person.kind != "npc" for person in people):
                raise ValueError(f"Expected NPC sources for {entry.spell}")
            fields.append("npcIDs = {" + ", ".join(str(identifier) for identifier in sorted({person.id for person in people})) + "}")
            lines.append(f"        [{cap}] = {{ " + ", ".join(fields) + " },")
        lines.append("    },")
    lines.append("}")
    (PROJECT / "ProfessionKit/ProfessionRanks.lua").write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"Imported {len(paths) * len(caps)} rank upgrades for {len(paths)} professions.")


if __name__ == "__main__":
    main()
