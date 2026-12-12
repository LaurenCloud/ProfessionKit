![ProfessionKit banner with a leather field kit, copper bar, and spool of twine](https://raw.githubusercontent.com/LaurenCloud/ProfessionKit/d4c4f2c6c87e38d0cf93fa7b0e40ae110417be63/artwork/listing/ProfessionKit-banner.png)

**Whether you're crafting for skill-ups or profits, ProfessionKit can tell you your best options!** ProfessionKit replaces the default professions window for **WoW Forever** and makes the process easy.

Choose **Margin** to compare what one craft earns after buying missing reagents. **Sale value** shows the auction value of one craft and, when you have materials, a separate total for the batch you can make. **Skill-ups** labels each available batch with its expected gain, for example **Est. 3 skill-ups**. Select a recipe to see its next difficulty change or trained skill cap and which materials you still need. Recipes with empty bags sort by one-craft potential.

![ProfessionKit’s Alchemy window showing pinned recipes ranked by margin per craft and the missing reagents for Elixir of Lesser Fortitude](https://raw.githubusercontent.com/LaurenCloud/ProfessionKit/4cae9e5664fd97f3976aece85b22fa3df1ad4f4c/artwork/listing/Alchemy-pinned-recipes.png)

## At the crafting bench

- **Keep favorites handy.** Select **Pin recipe** to keep a recipe at the top of its profession. Your pins stay there across reloads.
- **Make your materials count.** A yellow recipe you can craft a dozen times can outrank an orange recipe you can craft once. Switch to **Sale value** to see which batch has the highest auction value.
- **Price both sides of a recipe.** See the auction price of each reagent alongside its vendor price, then check what the finished item sells for. The recipe ledger shows one value per row for the selected sort. Vendor prices stay in the recipe details.

## Getting started

Open a profession as usual, press **K**, click the Field Kit on your minimap, or type `/professionkit`. **Vanilla professions** takes you back to Blizzard’s window for the current session.

**Auctionator is optional.** ProfessionKit uses prices from your local Auctionator scans and shows how recently the output price was seen. **Sale value** shows gross auction value. Open the **ProfessionKit** auction house tab to compare profit per craft or plan a batch using current listings.

Targets WoW Forever interface **16001** and the English client.

## Using the addon

Open a profession normally, press **K**, use the professions menu button, click the minimap icon, or type `/professionkit`.

Drag the bottom-right grip up or down to choose a window height. A taller window shows more recipe rows. ProfessionKit remembers your height across reloads and makes extra room for taller recipe details or an active batch while needed. The width is fixed.

- The bracketed count shows how many crafts your bags support. A gray dash beside the count means the recipe cannot grant a skill point at your current rank. With **Unlearned** off, **Can make** and **Needs materials** separate recipes within each section. Turn on **Unlearned** to compare all matching recipes by the selected score within each section.
- Tied skill-up estimates sort by margin per craft. Tied skill or sale scores then favor the larger available quantity. Equal margins sort by recipe name.
- The ledger shows the value used for ranking. Select a recipe to see its vendor and auction output values per craft, including when the craftable quantity is zero.
- Search matches recipe names and categories.
- Check **Unlearned** beside the sort buttons to browse recipes you can learn. Closing ProfessionKit or reloading the UI clears this checkbox. Toggling the checkbox keeps your selected recipe and scrolls it into view if it passes the filters. Each unlearned row shows its skill-up arrow beside the muted item icon. A dash means no skill-up and a question mark means the difficulty is unknown. The row says **Unlearned** once you meet the training skill. A higher requirement appears in red. Pin a recipe to keep it visible after turning the filter off. Learning it keeps the pin and restores its crafting controls.
- With **Unlearned** checked, drag **Max skill** to a numbered stop to show recipes whose required skill is at or below that number. Stops include your current skill, the profession’s training thresholds and its rank caps. Unchecking **Unlearned** hides the slider and suspends its limit. Each time you check **Unlearned**, the limit starts at your current profession skill. While it stays checked, you can change the limit independently for each profession. Selecting **All** includes recipes with an unknown requirement.
- Select an unlearned recipe to see materials for one craft, quantities in your bags, and **Where to learn**. Missing reagent data is labeled in the materials section. Sources combine the client’s information with the Forever catalog from What’s Training? 11.4.9. QuestieDB supplies names and drop information when available. **Find on map** searches MapSeek for the teaching item or a recorded quest. **Find trainers on map** searches for trainers of that profession. Results depend on MapSeek’s coverage.
- Select a recipe and click **Pin recipe** below its name to keep it in **Pinned** at the top of that profession. Pinned regular and Camping recipes rank together using the current sort. Click **Unpin recipe** to return a recipe to **Recipes** or **Camping**. Pins are saved across reloads.
- Recipe details show owned/required materials, vendor purchase prices, auction prices, and the resulting item.
- Hover a recipe's icon to see the crafted item's native tooltip. Equipment enchant icons show the spell tooltip. Click anywhere on the row to select the recipe.
- A gold wheel around the recipe icon marks the active craft. It fills clockwise over the batch, or spins when the client has no duration.
- **Create** crafts the entered quantity. **Create all** uses the available quantity, capped by remaining recipe charges. Recipes that allow only one craft hide batch controls. Cooldowns display their remaining duration, and client-disabled recipes show their reason.
- The **Total** row keeps the vendor and auction values of everything you could craft when the batch started. It updates again when crafting ends.
- If a batch stops early, **Create** shows the number of unfinished crafts. If you’re browsing another recipe, the quantity updates when you return to the stopped recipe. Click **Create** to finish the batch.
- Square **+ / −** buttons adjust the quantity. You can browse professions and recipes while crafting. ProfessionKit keeps the batch's profession open in WoW and shows the other tab's saved recipes or recipes the client can read across professions. When the batch ends, **Create** and **Create all** work from the selected recipe in the profession you were browsing. Pressing the button opens the profession, and releasing it crafts once live data is ready. A separate, gold-bordered panel at the bottom right always names the active recipe and shows its icon. A gold progress bar shows remaining time in white, with batch count and estimated total time beside it. Its layout stays the same as you change selections. Timing follows the live cast when available. Only one batch runs at a time; Create becomes available again when it ends.
- **Enchanting** opens in **By slot**. Each equipment section shows the actual effect, such as **Stamina +4**. Stronger versions of a stat appear above weaker ones. Training rank orders the other choices. A green **Equipped** marks the effect on your worn gear. Choose **Skill-ups** when leveling. Pins, search and the Unlearned filter work in both views.
- To apply an enchant, click the target item slot to open your bags, then drag an eligible item into the slot. Click **Equipped…** to select the only eligible worn item, or choose from a list when several match. Right-click the slot to clear it. **Enchant** applies one enchant; the target stays selected for repeat casts. When WoW reports identical old and new enchant names during that click, ProfessionKit tries to confirm the repeat. If the prompt stays open, choose **Yes** or **No** as usual. The effect description replaces output prices, since an equipment enchant is not an auctionable item.
- Missing tools or stations replace the craft controls with a requirement such as **Requires: Forge**.
- Small station icons beside profession ranks light up with a green border when a relevant station is nearby. Hover for individual station names and states, including specialized stations from learned recipes. Dim icons mean unavailable or not yet known; the tooltip distinguishes these. Individual recipes still check their own tools and stations.

Drag the Field Kit button around the minimap rim to choose its position. ProfessionKit remembers that position across reloads. Left-click to toggle the professions window. Right-click to configure **Replace the normal professions window**, enabled by default. **Vanilla professions**, or `/professionkit native`, opens Blizzard's window for the current session.

## Installation

Place the `ProfessionKit` folder inside `World of Warcraft/_forever_/Interface/AddOns/`. The resulting path should contain `ProfessionKit/ProfessionKit.toc` directly, without an extra enclosing folder. Restart WoW after the initial installation; `/reload` is enough for updates to an existing installation.

**Upgrading from ProfessionPro or Professionator.** Exit WoW normally so it saves your latest settings. The repository installer below archives both previous addon folders and carries over each account's settings, including pinned recipes and vendor prices.

For a manual upgrade, move any `ProfessionPro` and `Professionator` folders from `Interface/AddOns` to a backup location outside `AddOns`, then install `ProfessionKit`. In each account's `WTF/Account/<account>/SavedVariables` folder, keep any existing `ProfessionKit.lua`. If it is missing, copy `ProfessionPro.lua` to `ProfessionKit.lua` (use `Professionator.lua` if it is the only previous file). In the copy, change only the opening variable name from `ProfessionProDB` or `ProfessionatorDB` to `ProfessionKitDB`. Keep the original as a backup, then start WoW.

**Auctionator** supplies locally recorded auction prices. At an auctioneer, click **Refresh profession prices** in the upper-right corner to look up this character's recipe items, reagents and products. The refresh includes unlearned catalog recipes and recipes you have no materials for. It uses the reagent lists the client exposes and the character's saved recipe book. Opening a profession once can fill in missing reagent lists. For equipment, the refresh checks matching equipment categories to find listed levels and suffixes.

The header button refreshes prices on your current tab. Open the **ProfessionKit** tab for recipe rankings. It starts in **Per craft**, which uses recorded prices to show the margin after all reagent costs for one craft. ProfessionKit remembers your choice of **Per craft** or **Batch pricer** across visits and reloads. Click **Refresh analysis** inside the tab for the longer scan of individual listings and reagent quantities. You can start analysis directly in either view. Switching views uses the data already available.

**Batch pricer** uses the last completed analysis for this character and auction house. Refresh analysis checks individual listing books for recipe products and reagents, including materials missing from the bulk price refresh. Equipment uses the listed level and suffix variants. Reagent cost values bag materials at the lowest buyable unit price and prices shortages from the cheapest available reagent listings, stopping before another craft would break even or lose money. **Crafts**, **Reagent cost** and **Est. batch profit** cover the same batch. Batch pricer uses the lowest detailed output buyout to determine the shopping quantity and estimated profit after the AH cut. A completed analysis also saves that output price for the crafting window. It carries over after you leave the auction house or reload, until a new quote replaces it. The crafting window’s AH Total is the gross value of all craftable output before fees and material costs. Recipes that need purchases appear first, ranked by batch profit. Each recipe is an independent opportunity and can use the same listings as another recipe.

**Batch pricer** estimates how many units of an item move across all prices. A price change alone never resets demand. ProfessionKit keeps the latest seven UTC dates with usable comparisons for this character, item and auction house. Days away leave those observations intact.

A muted **?** means **Demand unknown**. Use **Refresh analysis** at the same auction house 15 minutes to two hours apart. Two comparable intervals are needed, so start with three scans. A large amber **!** means **Low movement**. Observed movement falls short of the batch plus competing stock. When movement covers both, the profit stands alone. Profit and shopping always use the full batch and assume it all sells at the scanned price.

Hover over a batch to compare the output with movement and competing stock. A shrinking stack on the same auction ID indicates a partial fill. For other losses, ProfessionKit compares stock that could not yet have expired with all remaining stock across prices, excluding your own listings and avoiding double-counting partial fills. Missing or uncertain timers cannot establish a sale. Cancellations can look like sales, and restocking can hide sales. Older estimates combine partial fills and missing listings.

Hover over a batch to see its output unit price, sale total, AH cut, value of bag materials, purchase total, the quantity to buy of each reagent and the highest unit price used. **Find reagents** opens one temporary Auctionator Shopping search for all the shortages, with exact names, quantities and price filters. Check the live purchase total before confirming since listings can change. Every row has **Find reagents**. In Per craft, or when a batch needs no purchases, the button searches all recipe ingredients by exact name without a quantity or price limit. Eligible unlearned recipes are labelled.

After a refresh, Per craft reports how many recipes have a positive margin. Batch pricer reports how many profitable recipes need reagent purchases. It also shows confirmed prices, items without a priced listing, and listed items whose prices could not be confirmed. Click **Stop refresh** in the header or **Stop analysis** in the tab to cancel the corresponding scan. Leaving the ProfessionKit tab also stops analysis. Starting another auction search or closing the auction house stops either scan. Reopening the tab restores the last completed analysis with its date and time, including after a reload. Batch quantities use current bag counts and the saved listing prices and quantities. An interrupted analysis preserves the previous completed scan. Items with no current listings can still show historical prices in the profession window. ProfessionKit works without Auctionator for other profession features.

## Ranking and price details

Skill-up estimates use the current recipe difficulty and points awarded per successful craft. For a one-point recipe, the estimate allows one craft per orange point, two per yellow point and five per green point. Known difficulty changes adjust the estimate as a batch crosses them. Displayed gains round down and sorting keeps fractional values. At Engineering 156, Gold Power Core with seven Gold Bars shows **Est. 3 skill-ups** in the list. The selected recipe shows **Turns green at 170** and **Need 21 more Gold Bars**. Each craft uses one bar and yields three cores. Actual gains vary. Shopping estimates require a known target and reagent counts.

Sale value per craft is the minimum output quantity times its recorded auction price. The batch total multiplies that amount by the number of available crafts. Recipes with materials rank by batch total, and recipes missing materials rank by per-craft value. Each recipe is an alternative use of the same materials; the list is not a combined crafting plan. Unknown prices sort last within each availability group and display as `?`. The header shows the actual recorded output price's age when available. Vendor purchase prices are learned when visiting a merchant; they are distinct from vendor sale values.

**Margin** ranks by estimated cash margin after the AH cut. Both figures are per craft. **w/ bag mats** appears when you own at least one unit of any required reagent and deducts the cost of buying the rest. **w/ AH mats** prices every required reagent at the auction house. The details show the reagent purchases needed. Cash margin equals the minimum output’s auction value less the AH cut and those purchases. The estimate uses 5% when planning away from an auctioneer or at a faction house, and 15% at a recognized Blackwater auctioneer. The entered quantity determines how many reagents the materials list shows as needed. A missing ingredient list or necessary quote shows as `?` for the affected estimate.

Craftability counts materials directly in your bags. Intermediate crafts are evaluated as separate recipes. **Vanilla professions** remains available for trade-window enchants on another player's gear, disenchanting/salvage, gathering journals, and recipes requiring reagent choices. Crafting always requires an explicit click and rechecks the live profession, inventory, requirements, cooldown, allowed quantity, target item, and combat state. Nothing buys materials, posts auctions, or sends messages.

## Diagnostics and limitations

For unexpected recipe reordering, run `/professionkit report` with the affected recipe selected, then `/reload`. The report includes refresh event counts, scan timings when available, the first differing row for the last twelve automatic order changes, and the selected recipe’s reagent counts and prices.

For a flicker when opening the window or switching **Unlearned**, leave it open for five seconds before capturing the report. It records first-frame time, the longest later frame, and changes in window visibility, height, scale or opacity during that interval.

Local diagnostics are currently enabled and bounded to the latest 160 entries in `ProfessionKitDB.craftDiagnostics`. They record craft requests, client calls/events, recipe/material/session data, and nearby errors. Blocked or forbidden addon actions are captured even outside crafting, preserving the addon/action named by WoW and whether combat or the custom window was active. The named addon can be unknown; a record does not by itself establish the root cause. Diagnostics do not read chat or upload data. `/professionkit report` captures an additional diagnostic; `/reload` saves it to disk. Review captured data before sharing it with a bug report.

The addon has been exercised through full-addon simulated workflows and live personal use. Protected API behavior, client artwork, station proximity, and batch completion while browsing another profession still require in-game verification. Camping grouping currently recognizes the English client category name.

Report issues through [GitHub Issues](https://github.com/LaurenCloud/ProfessionKit/issues), with the addon version, profession/recipe, expected behavior, and what happened. Mention whether the same craft works in **Vanilla professions**.

## Development

The source is plain Lua; no compilation is needed. The workflow runner uses Python, Lua 5.1 through `lupa`, and Pillow. Its preview renderer currently expects Windows fonts.

```powershell
python -m pip install lupa Pillow
python scripts/validate.py --run
.\scripts\deploy.ps1 -Install -GameDirectory 'C:\Program Files (x86)\World of Warcraft\_forever_'
python scripts/package.py --build
```

Validation loads every addon Lua file and drives its actual UI/event callbacks with simulated frames, recipes, inventory, and prices. It covers cold opens, profession changes, ranking and search, camping sections, scrolling, missing data, crafting, timing, interrupted/blocked requests, native fallback, preferences, and reload persistence. Enchanting scenarios exercise bag opening, invalid drops, equipped selection, item movement/removal, locked items, overwrite accept/cancel, and single casts. Cooldown, charge, single-craft, disabled-recipe and station-proximity scenarios use native-shaped API data. It writes an inspectable report and layout previews under `artifacts/`. Previews approximate game artwork and use placeholder item icons; they are not game screenshots.

For an optional read-only Auctionator replay, pass both `--auctionator-directory` and `--auctionator-settings` to `scripts/validate.py`, pointing to your installed addon directory and its saved `Auctionator.lua` file. No saved settings are bundled or committed.

The installer and package builder require a passing validation report whose source hashes match the current addon. Installation backs up existing files and verifies the copied hashes. Packaging includes only the addon, this README, and the MIT license. Downloaded references, local tools, backups, and captured data are excluded.

API reference: [Forever UI source](https://github.com/Gethe/wow-ui-source/tree/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated). ProfessionKit reads recorded prices and opens shopping searches through Auctionator's public API.

## License

[MIT](LICENSE), copyright 2026 LaurenCloud. Referenced WoW artwork remains Blizzard's; game textures are loaded from the client and are not bundled in this repository or addon package.
