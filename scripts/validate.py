"""Run full-addon workflows in Lua 5.1 and render the actual emitted frame tree."""
import argparse
import base64
import hashlib
import json
import math
import re
import sys
import xml.etree.ElementTree as ElementTree
import zlib
from pathlib import Path
from datetime import datetime, timezone

PROJECT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(PROJECT / ".tools"))
from lupa.lua51 import LuaRuntime
from PIL import Image, ImageDraw, ImageFont


def plain(value):
    if hasattr(value, "items"):
        entries = list(value.items())
        if entries and all(isinstance(key, int) and 1 <= key <= len(entries) for key, _ in entries):
            return [plain(value[index]) for index in range(1, len(entries) + 1)]
        return {key: plain(item) for key, item in entries}
    return value


def render_scene(scene, destination):
    widgets = {widget["identifier"]: widget for widget in scene}
    positions = {}

    def rectangle(widget):
        identifier = widget["identifier"]
        if identifier in positions:
            return positions[identifier]
        width, height = widget["width"], widget["height"]
        if widget.get("name") == "UIParent":
            result = (0, 0, width, height)
        else:
            point = (widget.get("points") or [["TOPLEFT", widget.get("parent"), "TOPLEFT", 0, 0]])[0]
            anchor, parent_identifier, relative_anchor, offset_x, offset_y = point
            parent = widgets.get(parent_identifier)
            parent_x, parent_y, parent_width, parent_height = rectangle(parent) if parent else (0, 0, 1440, 900)
            def factor(anchor):
                return (0 if "LEFT" in anchor else 1 if "RIGHT" in anchor else 0.5,
                        0 if "TOP" in anchor else 1 if "BOTTOM" in anchor else 0.5)
            relative_horizontal, relative_vertical = factor(relative_anchor)
            horizontal, vertical = factor(anchor)
            if widget["kind"] == "EditBox" or (len(widget.get("points", [])) == 2 and anchor == "TOPLEFT"
                                               and widget["points"][1][0] == "BOTTOMRIGHT" and widget["points"][1][1] == parent_identifier):
                opposite_point = widget["points"][1]
                width = parent_width - offset_x + opposite_point[3]
                height = parent_height + offset_y - opposite_point[4]
            elif len(widget.get("points", [])) == 2 and anchor == "TOPLEFT" and widget["points"][1][0] == "TOPRIGHT":
                width = parent_width - offset_x + widget["points"][1][3]
            if not width and widget["kind"] == "FontString":
                width = len(widget.get("text", "")) * widget.get("fontSize", 13) * 0.53
            result = (parent_x + parent_width * relative_horizontal + offset_x - width * horizontal,
                      parent_y + parent_height * relative_vertical - offset_y - height * vertical, width, height)
        positions[identifier] = result
        return result

    image = Image.new("RGB", (1440, 900), (29, 37, 42))
    draw = ImageDraw.Draw(image, "RGBA")
    font_path = Path("C:/Windows/Fonts/georgia.ttf")
    def color(channels, default):
        return tuple(round(channel * 255) for channel in channels[:3]) if channels else default

    def draw_widget(widget, image, draw):
        if widget["kind"] == "Texture" and widgets.get(widget.get("parent"), {}).get("kind") == "Slider":
            return  # The slider renderer positions its track and native thumb from the current value.
        x, y, width, height = rectangle(widget)
        if widget.get("backgroundColor"):
            background = color(widget["backgroundColor"], (30, 40, 50))
            backdrop = widget.get("backdrop", {})
            if "UI-Background-Marble" in backdrop.get("bgFile", ""):
                background = tuple(round(channel * .23) for channel in background)
            border = color(widget.get("borderColor"), (60, 70, 80))
            if backdrop and not backdrop.get("edgeFile"):
                border = None
            if len(widget.get("borderColor", [])) == 4 and widget["borderColor"][3] == 0:
                border = (105, 88, 59)
            draw.rectangle((x, y, x + width, y + height), fill=background, outline=border)
        if widget.get("template") == "BasicFrameTemplate":
            draw.rectangle((x, y, x + width, y + 24), fill=(48, 39, 27), outline=(130, 115, 80))
        if widget.get("texture") == r"Interface\ChatFrame\UI-ChatIM-SizeGrabber-Up":
            for length in (4, 8, 12):
                draw.line((x + width - length, y + height - 2, x + width - 2, y + height - length), fill=(173, 153, 115), width=2)
        if widget["kind"] == "Slider" and widget.get("value") is not None:
            if widget.get("alpha") == 0:
                return
            fraction = (widget["value"] - widget["minimum"]) / max(1, widget["maximum"] - widget["minimum"])
            if widget.get("orientation") == "VERTICAL":
                center = x + width / 2
                thumb_top = y + fraction * (height - widget["thumbHeight"])
                half_width = widget["thumbWidth"] / 2
                draw.rectangle((center - half_width, thumb_top, center + half_width, thumb_top + widget["thumbHeight"]), fill=(143, 130, 102))
            else:
                left, right, middle = x + 9, x + width - 9, y + height / 2
                draw.line((left, middle, right, middle), fill=(143, 125, 94), width=3)
                thumb_x = left + fraction * (right - left)
                draw.ellipse((thumb_x - 5, middle - 6, thumb_x + 5, middle + 6), fill=(234, 187, 73), outline=(81, 57, 29))
        if widget["kind"] == "StatusBar":
            minimum, maximum = widget.get("minimum", 0), widget.get("maximum", 1)
            progress = max(0, min(1, (widget.get("value", 0) - minimum) / (maximum - minimum)))
            if progress > 0:
                draw.rectangle((x + 2, y + 2, x + 2 + (width - 4) * progress, y + height - 2), fill=color(widget.get("statusBarColor"), (255, 184, 31)))
        if widget.get("checked"):
            draw.line((x + 5, y + 13, x + 11, y + 19, x + 22, y + 6), fill=(255, 209, 0), width=3)
        if widget["kind"] == "Line":
            start_parent, start_x, start_y = widget["startPoint"]
            end_parent, end_x, end_y = widget["endPoint"]
            origin_x, origin_y, _, _ = rectangle(widgets[start_parent])
            draw.line((origin_x + start_x, origin_y - start_y, origin_x + end_x, origin_y - end_y), fill=color(widget.get("lineColor"), (255, 209, 0)), width=max(1, round(widget["thickness"])))
        if widget["kind"] == "Texture" and widget.get("atlas", "").startswith("Professions-Icon-Skill-"):
            atlas = widget["atlas"]
            levels = 3 if atlas.endswith("High") else 2 if atlas.endswith("Medium") else 1
            for level in range(levels):
                top = y + 2 + level * 4
                draw.line((x + 3, top + 4, x + width / 2, top, x + width - 3, top + 4), fill=(218, 197, 147), width=2)
        elif widget["kind"] == "Texture" and widget.get("texture") == r"Interface\AddOns\ProfessionKit\CraftWheel.tga":
            with Image.open(PROJECT / "ProfessionKit/CraftWheel.tga") as atlas:
                left, right, top, bottom = widget["textureCoordinates"]
                tile = atlas.crop((left * atlas.width, top * atlas.height, right * atlas.width, bottom * atlas.height))
                tile = tile.resize((round(width), round(height)), Image.Resampling.LANCZOS)
                image.paste(tile, (round(x), round(y)), tile)
        elif widget["kind"] == "Texture" and "MiniMap-QuestArrow" in str(widget.get("texture", "")):
            texture_path = PROJECT / "reference/arrows/MiniMap-QuestArrow.PNG"
            if texture_path.exists():
                texture = Image.open(texture_path).convert("RGBA")
                left, right, top, bottom = widget.get("textureCoordinates", [0, 1, 0, 1])
                texture = texture.crop((left * texture.width, top * texture.height, right * texture.width, bottom * texture.height))
                texture = texture.rotate(math.degrees(widget.get("rotation", 0)))
                texture = texture.resize((round(width), round(height)), Image.Resampling.LANCZOS)
                image.paste(texture, (round(x), round(y)), texture)
            else:
                draw.polygon((x + width / 2, y + height, x, y + height / 3, x + width, y + height / 3), fill=(196, 179, 132))
        elif widget.get("texture") == r"Interface\AddOns\ProfessionKit\MinimapIcon.tga":
            with Image.open(PROJECT / "ProfessionKit/MinimapIcon.tga") as logo:
                size = (round(width), round(height))
                mask = Image.new("L", size)
                ImageDraw.Draw(mask).ellipse((0, 0, size[0] - 1, size[1] - 1), fill=255)
                image.paste(logo.resize(size, Image.Resampling.LANCZOS), (round(x), round(y)), mask)
        elif widget.get("texture") == r"Interface\Minimap\MiniMap-TrackingBorder":
            draw.ellipse((x + 5, y + 3, x + 29, y + 27), outline=(200, 166, 92), width=2)
        elif widget["kind"] == "Texture" and widget.get("lineColor"):
            channels = widget["lineColor"]
            draw.rectangle((x, y, x + width - 1, y + height - 1), fill=tuple(round(channel * 255) for channel in channels))
        elif widget["kind"] == "Texture" and widget.get("lineColor"):
            draw.rectangle((x, y, x + width - 1, y + height - 1), fill=color(widget["lineColor"], (255, 255, 255)))
        elif widget["kind"] == "Texture" and width:
            draw.rounded_rectangle((x, y, x + width, y + height), radius=4, fill=(82, 106, 116), outline=(137, 157, 153))
            draw.line((x + width * .2, y + height * .7, x + width * .7, y + height * .2), fill=(193, 211, 199), width=3)
        if not widget.get("text"):
            return
        text = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", str(widget["text"]))
        # The game uses its own coin textures; preserve their inline space in this approximation.
        coin_matches = list(re.finditer(r"\|T[^|]*UI-(Gold|Silver|Copper)Icon[^|]*\|t", text))
        coin_metals = [match.group(1) for match in coin_matches]
        text = re.sub(r"\|T[^|]*\|t", "● ", text)
        font = ImageFont.truetype(str(font_path), int(widget.get("fontSize", 13)))
        if widget["kind"] == "EditBox" and widget.get("justify") == "CENTER":
            y += (height - font.size) / 2
        lines = []
        for paragraph in text.splitlines():
            line = ""
            for word in paragraph.split(" "):
                candidate = (line + " " + word).strip()
                if draw.textlength(candidate, font=font) > width and line and widget.get("wrap") is not False:
                    lines.append(line); line = word
                else:
                    line = candidate
            lines.append(line)
        for line_number, line in enumerate(lines):
            if widget.get("wrap") is False:
                while line and draw.textlength(line, font=font) > width:
                    line = line[:-1]
            remaining_width = max(0, width - draw.textlength(line, font=font))
            text_x = x + (remaining_width / 2 if widget.get("justify") == "CENTER" else remaining_width if widget.get("justify") == "RIGHT" else 0)
            shade = color(widget.get("textColor"), (232, 235, 230))
            if widget.get("shadowColor"):
                shadow_x, shadow_y = widget.get("shadowOffset", [1, -1])
                draw.text((text_x + shadow_x, y + line_number * (font.size + 2) - 2 - shadow_y), line, font=font, fill=color(widget["shadowColor"], (0, 0, 0)))
            draw.text((text_x, y + line_number * (font.size + 2) - 2), line, font=font, fill=shade)
            for coin_match in re.finditer("●", line):
                if not coin_metals:
                    break
                metal = coin_metals.pop(0)
                coin_x = text_x + draw.textlength(line[:coin_match.start()], font=font)
                coin_y = y + line_number * (font.size + 2) + 2
                coin_color = {"Gold": (235, 188, 54), "Silver": (192, 203, 212), "Copper": (195, 117, 64)}[metal]
                draw.ellipse((coin_x, coin_y, coin_x + 10, coin_y + 10), fill=coin_color, outline=(70, 49, 29))

    # Draw consecutive descendants to a shared layer and composite only the viewport.
    layer, clip_box = image, None
    # The recipe thumb sits above the rows. Its track belongs to the list underneath them.
    for widget in sorted(scene, key=lambda widget: widget.get("orientation") == "VERTICAL" and widget["kind"] == "Slider"):
        parent = widgets.get(widget.get("parent"))
        while parent and not parent.get("clipsChildren"):
            parent = widgets.get(parent.get("parent"))
        next_clip = None
        if parent:
            x, y, width, height = rectangle(parent)
            next_clip = (round(x), round(y), round(x + width), round(y + height))
        if next_clip != clip_box:
            if clip_box:
                image.paste(layer.crop(clip_box), clip_box)
            clip_box = next_clip
            layer = image.copy() if clip_box else image
            draw = ImageDraw.Draw(layer, "RGBA")
        draw_widget(widget, layer, draw)
    if clip_box:
        image.paste(layer.crop(clip_box), clip_box)
    draw = ImageDraw.Draw(image, "RGBA")
    draw.text((160, 835), "LAYOUT PREVIEW · Native artwork approximated · Placeholder item icons · Simulated inventory and prices", font=ImageFont.truetype(str(font_path), 12), fill=(170, 185, 190))
    image.save(destination)


def load_addon(replace_native=None, saved_variables=None, auction_quotes=None, auction_analysis=None, demand_history=None):
    runtime = LuaRuntime(unpack_returned_tuples=True)
    runtime.execute((PROJECT / "validation/client.lua").read_text(encoding="utf-8"))
    runtime.execute("ProfessionKitAddon = {}")
    if saved_variables is not None:
        runtime.globals().ProfessionKitDB = runtime.table_from(saved_variables, recursive=True)
    elif replace_native is not None:
        runtime.globals().ProfessionKitDB = runtime.table_from({"replaceNative": replace_native})
    addon = runtime.globals().ProfessionKitAddon
    manifest = (PROJECT / "ProfessionKit/ProfessionKit.toc").read_text(encoding="utf-8")
    character_variables = re.search(r"^## SavedVariablesPerCharacter: (.+)$", manifest, re.MULTILINE)
    assert character_variables and "ProfessionKitFishingGear" in character_variables[1].split(", ")
    assert "ProfessionKitFishingPole" in character_variables[1].split(", ")
    if auction_quotes is not None:
        assert character_variables and "ProfessionKitAuctionQuotes" in character_variables[1].split(", ")
        runtime.globals().ProfessionKitAuctionQuotes = runtime.table_from(auction_quotes, recursive=True)
    if auction_analysis is not None:
        assert "ProfessionKitAuctionAnalysis" in character_variables[1].split(", ")
        runtime.globals().ProfessionKitAuctionAnalysis = runtime.table_from(auction_analysis, recursive=True)
    if demand_history is not None:
        assert "ProfessionKitDemandHistory" in character_variables[1].split(", ")
        runtime.globals().ProfessionKitDemandHistory = runtime.table_from(demand_history, recursive=True)
    for filename in manifest.splitlines():
        if filename.endswith(".lua"):
            source = (PROJECT / "ProfessionKit" / filename).read_text(encoding="utf-8")
            runtime.execute("return function(...)\n" + source + "\nend")("ProfessionKit", addon)
    return runtime


def load_questie_database(runtime, directory):
    """Replay the installed Forever addon with its own API, corrections and zone data."""
    import cbor2

    manifest = (directory / "QuestieDB_Forever.toc").read_text(encoding="utf-8-sig").splitlines()
    metadata = dict(line[3:].split(": ", 1) for line in manifest if line.startswith("## ") and ": " in line)

    # Keep arbitrary binary strings base64-encoded across LuaRuntime's UTF-8 boundary.
    def decompress(encoded, method):
        assert method == 1
        data = base64.b64decode(encoded)
        return base64.b64encode(zlib.decompress(data)).decode("ascii")

    def deserialize(encoded):
        return runtime.table_from(cbor2.loads(base64.b64decode(encoded)), recursive=True)

    client = runtime.globals()
    client.readMetadata = lambda name, key: metadata.get(key) if name == "QuestieDB" else None
    client.deserialize = deserialize
    client.decompress = decompress
    runtime.execute("""
        C_AddOns.GetAddOnMetadata = function(name, key) return readMetadata(name, key) end
        C_EncodingUtil = {DecodeBase64 = function(text) return text end, DecompressString = decompress, DeserializeCBOR = deserialize}
        function UnitFactionGroup() return "Alliance" end
        function UnitClassBase() return "DRUID", 11 end
        function UnitRace() return "Night Elf", "NightElf", 4 end
        function UnitClass() return "Druid", "DRUID", 11 end
        function GetLocale() return "enUS" end
        bit = {band = function(left, right)
            local result, place = 0, 1
            while left > 0 and right > 0 do
                if left % 2 == 1 and right % 2 == 1 then result = result + place end
                left, right, place = math.floor(left / 2), math.floor(right / 2), place * 2
            end
            return result
        end}
    """)
    namespace = runtime.table()
    for filename in manifest:
        if filename.endswith(".lua") and not filename.startswith("#"):
            source = (directory / filename.replace("\\", "/")).read_text(encoding="utf-8-sig")
            runtime.execute(source, "QuestieDB", namespace)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run", action="store_true", help="Run the workflow and write the report and previews.")
    parser.add_argument("--output-directory", type=Path, default=PROJECT / "artifacts")
    parser.add_argument("--addons-directory", type=Path, help="Replay Baganator, Syndicator, Auctionator Selling and QuestieDB from the installed AddOns folder (read-only).")
    parser.add_argument("--auctionator-directory", type=Path, help="Also replay the installed Auctionator API and database code (read-only).")
    parser.add_argument("--auctionator-settings", type=Path, help="Auctionator.lua settings to read for the real database replay.")
    arguments = parser.parse_args()
    if not arguments.run:
        parser.print_help()
        return 0
    if bool(arguments.auctionator_directory) != bool(arguments.auctionator_settings):
        parser.error("Provide both --auctionator-directory and --auctionator-settings for the read-only replay.")
    arguments.output_directory.mkdir(parents=True, exist_ok=True)
    runtime = load_addon()
    preferences_runtime = load_addon(replace_native=False)
    camping_runtime = load_addon()
    gathering_runtime = load_addon()
    fishing_runtime = load_addon()
    fishing_reload = load_addon()
    bags_runtime = load_addon()
    trainers_runtime = load_addon()
    recipe_ranking_runtime = load_addon()
    recipe_controls_runtime = load_addon(saved_variables={"replaceNative": True})
    background_runtime = load_addon()
    enchanting_runtime = load_addon()
    navigation_runtime = load_addon()
    unlearned_runtime = load_addon()
    refresh_runtime = load_addon()
    auction_runtime = load_addon()
    success = True
    error = None
    try:
        runtime.execute((PROJECT / "validation/workflow.lua").read_text(encoding="utf-8"))
        runtime.execute((PROJECT / "validation/craft_lifecycle.lua").read_text(encoding="utf-8"))
        runtime.execute((PROJECT / "validation/batch_timing.lua").read_text(encoding="utf-8"))
        runtime.execute((PROJECT / "validation/craft_diagnostics.lua").read_text(encoding="utf-8"))
        refresh_runtime.execute((PROJECT / "validation/refresh_activity.lua").read_text(encoding="utf-8"))
        preferences_runtime.execute((PROJECT / "validation/preferences.lua").read_text(encoding="utf-8"))
        camping_runtime.execute((PROJECT / "validation/camping.lua").read_text(encoding="utf-8"))
        gathering_runtime.execute((PROJECT / "validation/gathering.lua").read_text(encoding="utf-8"))
        secure_templates = PROJECT / "reference/SecureTemplates.lua"
        if secure_templates.is_file():
            fishing_runtime.globals().Harness.secureTemplates = secure_templates.read_text(encoding="utf-8-sig")
        fishing_workflow = (PROJECT / "validation/fishing.lua").read_text(encoding="utf-8")
        binding = ElementTree.parse(PROJECT / "ProfessionKit/Bindings.xml").find("Binding[@header='PROFESSIONKIT']")
        assert binding is not None and binding.get("category") == "ADDONS"
        for session in (fishing_runtime, fishing_reload):
            session.globals().Harness.swapBinding = binding.attrib["name"]
        fishing_runtime.execute(fishing_workflow)
        saved_gear = plain(fishing_runtime.globals().Harness.savedFishingGear)
        fishing_reload.globals().ProfessionKitFishingGear = fishing_reload.table_from(saved_gear, recursive=True)
        fishing_reload.globals().ProfessionKitFishingPole = fishing_runtime.globals().Harness.savedFishingPole
        fishing_reload.globals().Harness.savedSwapMacro = fishing_reload.table_from(plain(fishing_runtime.globals().Harness.savedSwapMacro))
        fishing_reload.globals().Harness.secureTemplates = fishing_runtime.globals().Harness.secureTemplates
        fishing_reload.execute(fishing_workflow)
        bags_runtime.execute((PROJECT / "validation/tool_markers.lua").read_text(encoding="utf-8"))
        if arguments.addons_directory:
            installed = arguments.addons_directory.resolve()
            bags_runtime.globals().BaganatorDirectory = (installed / "Baganator").as_posix()
            bags_runtime.globals().AuctionatorDirectory = (installed / "Auctionator").as_posix()
            load_questie_database(trainers_runtime, installed / "QuestieDB")
            bags_runtime.execute((PROJECT / "validation/baganator.lua").read_text(encoding="utf-8"))
            bags_runtime.execute((PROJECT / "validation/auction_tools.lua").read_text(encoding="utf-8"))
            trainers_runtime.execute((PROJECT / "validation/trainers.lua").read_text(encoding="utf-8"))
        recipe_ranking_runtime.execute((PROJECT / "validation/recipe_ranking.lua").read_text(encoding="utf-8"))
        recipe_ranking_runtime.execute((PROJECT / "validation/craft_margin.lua").read_text(encoding="utf-8"))
        recipe_controls_runtime.execute((PROJECT / "validation/recipe_controls.lua").read_text(encoding="utf-8"))
        recipe_controls_runtime.execute((PROJECT / "validation/window_height.lua").read_text(encoding="utf-8"))
        recipe_controls_runtime.execute((PROJECT / "validation/skill_slider.lua").read_text(encoding="utf-8"))
        profile_reload_runtime = load_addon(saved_variables=plain(recipe_controls_runtime.globals().ProfessionKitDB))
        profile_reload_runtime.execute("""
            ProfessionKitDB.multiplyByQuantity = false
            ProfessionKitDB.maximumRecipeSkill = {[186] = "all"}
            Harness.Event("ADDON_LOADED", "ProfessionKit")
            ProfessionKitAddon.Open(186); Harness.Advance(1)
            Harness.Check("An old unchecked quantity preference is retired on reload", ProfessionKitDB.multiplyByQuantity == nil and ProfessionKitAddon.UI.multiplyByQuantity == nil)
            local UI = ProfessionKitAddon.UI
            UI.showUnlearned:Click()
            Harness.Check("An existing profile with All saved starts at the current Mining skill", UI.skillSlider.stops[UI.skillSlider:GetValue()] == Harness.professions[1].rank)
            UI.showUnlearned:Click()
            Harness.Check("Reload restores the height chosen with the resize grip", UI.frame:GetHeight() == 610 and ProfessionKitDB.windowHeight == 610)
            Harness.Check("Reload restores the pinned Mining recipe by ID", UI.rows[1].id == 2657 and UI.rows[1].section == "Pinned"
                and UI.recipeHeadings.Pinned:IsVisible() and UI.pinRecipe.label:GetText() == "Unpin recipe")
        """)
        for check in plain(profile_reload_runtime.globals().Harness.checks):
            runtime.globals().Harness.Check(check["name"], check["passed"], check["detail"])
        background_runtime.execute((PROJECT / "validation/background_crafting.lua").read_text(encoding="utf-8"))
        enchanting_runtime.execute((PROJECT / "validation/enchanting_stations.lua").read_text(encoding="utf-8"))
        navigation_runtime.execute((PROJECT / "validation/crafting_navigation.lua").read_text(encoding="utf-8"))
        unlearned_runtime.execute((PROJECT / "validation/unlearned_recipes.lua").read_text(encoding="utf-8"))
        recipe_reload = load_addon(saved_variables=plain(unlearned_runtime.globals().ProfessionKitDB))
        recipe_reload.execute("""
            Harness.recipes[3304].info.learned = false
            ProfessionKitDB.showUnlearned = true  -- An older installation exited with the checkbox checked.
            Harness.Event("ADDON_LOADED", "ProfessionKit")
            ProfessionKitAddon.Open(186); Harness.Advance(1)
            local UI = ProfessionKitAddon.UI
            Harness.Check("Reload restores a pinned unlearned recipe with the filter off", not UI.showUnlearned:GetChecked()
                and UI.rows[1].id == 3304 and UI.rows[1].section == "Pinned" and UI.rows[1].learned == false)
            UI.showUnlearned:Click()
            Harness.Event("PLAYER_LOGOUT")
            Harness.Check("Exiting with Unlearned checked leaves no checkbox preference in saved settings",
                UI.showUnlearned:GetChecked() and ProfessionKitDB.showUnlearned == nil)
        """)
        for check in plain(recipe_reload.globals().Harness.checks):
            runtime.globals().Harness.Check(check["name"], check["passed"], check["detail"])
        navigation_reload = load_addon(saved_variables=plain(navigation_runtime.globals().ProfessionKitDB))
        navigation_reload.globals().ProfessionKitRecipeBook = navigation_reload.table_from(plain(navigation_runtime.globals().ProfessionKitRecipeBook), recursive=True)
        navigation_reload.execute("""
            local addon = ProfessionKitAddon
            Harness.Event("ADDON_LOADED", "ProfessionKit")
            addon.Open(186); Harness.Advance(1)
            addon.UI.create:Click()
            C_TradeSkillUI.GetAllRecipeIDs = function() return {2657} end
            addon.Open(197)
            Harness.Check("A reloaded character can browse saved Tailoring with only Mining live", #addon.UI.rows == 13 and Harness.current == 186
                and addon.state.crafting and not addon.UI.create.enabled and not addon.UI.recipeStatus:IsVisible())
        """)
        for check in plain(navigation_reload.globals().Harness.checks):
            runtime.globals().Harness.Check(check["name"], check["passed"], check["detail"])
        for open_from_menu, in_combat in ((False, False), (True, False), (False, True), (True, True)):
            first_open_runtime = load_addon()
            first_open_runtime.globals().Harness.openFromMenu = open_from_menu
            first_open_runtime.globals().Harness.combat = in_combat
            first_open_runtime.execute((PROJECT / "validation/first_open.lua").read_text(encoding="utf-8"))
            for check in plain(first_open_runtime.globals().Harness.checks):
                runtime.globals().Harness.Check(check["name"], check["passed"], check["detail"])
        saved_variables = plain(runtime.globals().ProfessionKitDB)
        reload_runtime = load_addon(saved_variables=saved_variables)
        reload_runtime.execute("""
            local before = #ProfessionKitDB.craftDiagnostics.entries
            Harness.Event("ADDON_LOADED", "ProfessionKit")
            local _, _, _, x, y = ProfessionKitAddon.launcher:GetPoint()
            Harness.Check("Reload restores the dragged minimap button position", math.abs(x) < 0.01 and math.abs(y + 75) < 0.01)
            Harness.Check("Reload preserves the previous craft comparison", #ProfessionKitDB.craftDiagnostics.entries == before + 1
                and ProfessionKitDB.craftDiagnostics.entries[before].kind == "saved")
            for index = 1, 170 do ProfessionKitAddon.Diagnostics.Record("bounded-capture", {index = index}) end
            Harness.Check("Craft diagnostics have a fixed retention limit", #ProfessionKitDB.craftDiagnostics.entries == 160)
        """)
        for check in plain(reload_runtime.globals().Harness.checks):
            runtime.globals().Harness.Check(check["name"], check["passed"], check["detail"])
        if arguments.auctionator_directory:
            auction_runtime.globals().AuctionatorDirectory = arguments.auctionator_directory.as_posix()
        auction_runtime.execute((PROJECT / "validation/auction_refresh.lua").read_text(encoding="utf-8"))
        auction_reload = load_addon(saved_variables={"auctionViewMode": "batch"}, auction_analysis={"Alliance/5": {"completedAt": 1234}})
        auction_reload.globals().ProfessionKitRecipeBook = auction_reload.table_from(plain(auction_runtime.globals().ProfessionKitRecipeBook), recursive=True)
        auction_reload.execute("""
            Harness.Event("ADDON_LOADED", "ProfessionKit")
            AuctionHouseFrame = CreateFrame("Frame", nil, UIParent)
            AuctionHouseFrame.Tabs = {CreateFrame("Button", nil, AuctionHouseFrame)}
            local tabButton = CreateFrame("Button", nil, AuctionHouseFrame)
            LibStub = function() return {
                CreateTab = function(_, _, panel) panel:Hide() end,
                GetButton = function() return tabButton end,
                SetSelected = function() ProfessionKitAuctionPanel:Show() end,
            } end
            Auctionator.API.v1.RegisterForDBUpdate = function() end
            C_AuctionHouse = {SearchForItemKeys = function() error("Unexpected auction search on open") end}
            Harness.Event("AUCTION_HOUSE_SHOW")
            tabButton:Click()
            local panel = ProfessionKitAuctionPanel
            Harness.Check("An old batch preference opens the recipe list without restoring analysis or requesting prices",
                panel.resultsFrame:IsVisible() and not ProfessionKitDB.auctionViewMode and not panel.market and not panel.analysisButton)
        """)
        for check in plain(auction_reload.globals().Harness.checks):
            runtime.globals().Harness.Check(check["name"], check["passed"], check["detail"])
        for check in plain(auction_runtime.globals().Harness.checks):
            runtime.globals().Harness.Check(check["name"], check["passed"], check["detail"])
        runtime.globals().Harness.result.auctionRefresh = runtime.table_from(plain(auction_runtime.globals().Harness.result.auctionRefresh), recursive=True)
        if arguments.auctionator_directory and arguments.auctionator_settings:
            runtime.globals().AuctionatorDirectory = arguments.auctionator_directory.as_posix()
            runtime.globals().AuctionatorSettingsPath = arguments.auctionator_settings.as_posix()
            runtime.execute((PROJECT / "validation/auctionator.lua").read_text(encoding="utf-8"))
    except Exception as exception:
        success = False
        error = str(exception)
    harness = runtime.globals().Harness
    report = plain(harness.result) if success else {"checks": plain(harness.checks), "error": error}
    if not success:
        report["checks"].extend(plain(auction_runtime.globals().Harness.checks))
    # Include partial workflow results on failure so the report cannot say every
    # check passed while omitting the session that actually failed.
    for session in (preferences_runtime, camping_runtime, gathering_runtime, fishing_runtime, fishing_reload, bags_runtime, trainers_runtime, recipe_ranking_runtime, recipe_controls_runtime, background_runtime, enchanting_runtime, navigation_runtime, unlearned_runtime, refresh_runtime):
        report["checks"].extend(plain(session.globals().Harness.checks))
    if arguments.addons_directory:
        report["trainerCoverage"] = plain(trainers_runtime.globals().Harness.trainerCoverage)
    report["timestamp"] = datetime.now(timezone.utc).isoformat()
    report["passed"] = success
    report["sourceHashes"] = {path.name: hashlib.sha256(path.read_bytes()).hexdigest() for path in (PROJECT / "ProfessionKit").iterdir() if path.is_file()}
    (arguments.output_directory / "integration-report.json").write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    for session in (harness, preferences_runtime.globals().Harness, camping_runtime.globals().Harness, gathering_runtime.globals().Harness, fishing_runtime.globals().Harness, trainers_runtime.globals().Harness, recipe_ranking_runtime.globals().Harness, recipe_controls_runtime.globals().Harness, enchanting_runtime.globals().Harness, navigation_runtime.globals().Harness, unlearned_runtime.globals().Harness, auction_runtime.globals().Harness):
        for name, scene in session.snapshots.items():
            converted = plain(scene)
            (arguments.output_directory / f"{name}.json").write_text(json.dumps(converted, indent=2, ensure_ascii=False), encoding="utf-8")
            render_scene(converted, arguments.output_directory / f"{name}.png")
    passed = sum(check["passed"] for check in report["checks"])
    status = "Workflow passed" if success else "Workflow failed"
    print(f"{status}. {passed}/{len(report['checks'])} completed checks passed. Report: {arguments.output_directory / 'integration-report.json'}")
    if error:
        print(error)
    return 0 if success else 1


if __name__ == "__main__":
    raise SystemExit(main())
