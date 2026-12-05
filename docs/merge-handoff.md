# Merge handoff

This page is for the agent that merges LootBox into the Second Nature monorepo, beside ZedWatch and KnoxAtlas. It records what that agent needs to keep LootBox working and its saves and settings carrying over. It describes the repository as of v0.10.13 (`c5c12f7`); nothing here was moved or renamed for the merge.

The user's own words on the merge: "I'm tired of maintaining all these separate mods that have overlapping logic." The combined mod keeps the name Second Nature ("we can keep secondnature"), with each of today's mods as a module that can be switched off, and "they may still have their own future plans".

## Identity

- Mod ID `LootBox`, display name `LootBox`, author `DevGuyRash`, in `Contents/mods/LootBox/42/mod.info`. There is no `common/mod.info`; `Contents/mods/LootBox/common/README.txt` is the only file in `common/`, there so the game finds the versioned Build 42 mod.
- Current version `0.10.13` (`modversion=0.10.13`), `versionMin=42.20.0`. No `require`, `loadModAfter`, `poster` or `versionMax`. The other mods give `versionMin=42.22` in a different form.
- Steam Workshop item `3838652822`, app `108600` (`workshop-publisher.json`, `workshop/workshop.txt`). Listing text and tags are in `workshop/workshop.txt`, the preview in `workshop/preview.png`, and each release's notes in `workshop/change-notes.txt`. The `version=1` in `workshop.txt` has not changed with releases.
- GitHub: `github.com/DevGuyRash/LootBox`. Tags `vX.Y.Z`, releases named `LootBox vX.Y.Z`.
- `docs/request.md` and `docs/design.md` call LootBox a working name ("Not sure on a name yet. Maybe LootBox or something?").

## How a release is made

The convention, as used for v0.10.10 to v0.10.13:

1. Feature work lands as `feat(...)` or `fix(...)` pull requests from short-lived branches, squash-merged once `python3 tools/verify.py --game ...` passes. The repository has no CI checks; the verifier is the gate.
2. A separate `chore(release): release vX.Y.Z with <summary>` pull request from branch `release/X.Y.Z` changes only `modversion` in `42/mod.info` and rewrites `workshop/change-notes.txt` (heading `LootBox X.Y.Z`, `### What's changed`, `### Verification`, the **Install** line). It is squash-merged.
3. Build and verify the merged commit into a fresh evidence folder, and check the ZIP holds exactly the tracked `Contents/mods/LootBox` files:
   - `python3 tools/build.py --out <dir>/package` writes `LootBox-X.Y.Z.zip` and `manifest.json`.
   - `python3 tools/verify.py --game ~/.local/share/Steam/steamapps/common/ProjectZomboid/projectzomboid --evidence <new dir>` must report `passed: true` (98 checks at v0.10.13).
4. Tag the merge commit `vX.Y.Z`, push the tag, and `gh release create vX.Y.Z --title "LootBox vX.Y.Z" --notes-file release-notes.txt --verify-tag LootBox-X.Y.Z.zip manifest.json release-notes.txt`, where `release-notes.txt` is a copy of `workshop/change-notes.txt`.
5. Publish to the Workshop with the shared publisher at `~/repos/SteamWorkshopPublisher`, through the running desktop Steam session: `python3 desktop.py probe --app-id 108600`, then `python3 folder.py /home/rashino/repos/LootBox/Contents --app-id 108600 --item-id 3838652822 --backend desktop --notes-file /home/rashino/repos/LootBox/workshop/change-notes.txt --publish`. The publisher keeps the listing's title, description, tags, visibility and preview. Its README also documents a GitHub-release-driven path (`just github-publish`, `local.py --publish`).
6. Install locally: a small per-release script under `~/.local/state/app-verification/LootBox/release-X.Y.Z/install.py` checks that `~/Zomboid/mods/LootBox` is exactly the previous release, swaps in the new tree atomically (`renameat2` exchange), keeps the old tree as `installed-backup-<old>` and writes `install-receipt.json`. The v0.10.13 folder, with the v0.10.12 backup, is kept.

Each release and each install needs the user's explicit yes for that build.

## Where the Lua lives

- All code is client Lua in `Contents/mods/LootBox/42/media/lua/client/LootBox/`, 79 files. `tools/build.py` refuses any `.lua` outside `media/lua/client/`, reads Lua as ASCII only, checks every `require "LootBox/..."` names an existing module, syntax-checks with `luac5.1 -p`, and writes a reproducible ZIP.
- No server Lua, no shared Lua. The one shared file is the translation table `42/media/lua/shared/Translate/EN/UI_EN.txt` (keybind labels, Mod Options texts). KnoxAtlas uses `Translate/EN/UI.json`, so the paths do not collide today; a second `UI_EN.txt` at the same path in another module would silently replace this one.
- Nothing sits directly under `media/lua/client/` or `shared/` outside `LootBox/`. Every module is required as `LootBox/<Name>`, so same-named modules in the other mods (`Log`, `Store`, `Options`, `Carry`, `Places`, `Clock`, `Menus`, `World`, `Items`, `Routing`) do not collide.
- Entry point: `LootBox/Bootstrap.lua` (`require "LootBox/UI"`, `UI.install()`, `require("LootBox/Matching").install(UI)`); the game runs every client file, and `UI.install()` pulls in the rest.
- Modules: Act, App, AreaPicker, AutoNeeds, AutoPutAway, Bootstrap, Carry, Catalog, Categories, Clock, CompletionFeedback, CompletionHUD, Condense, ConsumeMenu, ContainerFocus, Describe, Dispenser, DispenserMenu, Facts, Fixture, Flow, FluidRows, GameWindows, Help, InfoPages, ItemCard, ItemCatalog, ItemFormulas, ItemLinks, ItemMenu, ItemSlots, ItemStats, Items, JobBar, Jobs, Labels, ListPages, Log, MainWindow, Matching, MenuKit, Menus, Native, Navigation, NeatContainerHeaders, NeedsInventory, ObjectMenu, Opening, Pack, PaneClicks, Picker, Places, PlanList, PlanPage, Pour, PourInventory, PourMenu, PourStacks, Recovery, Review, Routing, Safe, Selection, Setups, Sort, Spotted, Storage, StorageMenu, StorageView, Store, Survey, TillFull, TooltipLines, UI, UIKit, Vessels, World, WorldFluidMenu, WorldFluids. `docs/design.md` describes what each owns.
- Globals defined (from `luac -l`, `SETGLOBAL`):
  - `PZActionCompletionHUD` in `LootBox/CompletionHUD.lua`. Second Nature bundles a byte-identical `AutoMindful/CompletionHUD.lua`; whichever loads first defines it and the other returns it ("They share a queue, not a dependency"). In one repository this should become one file.
  - `CancelAction`, the game's global, wrapped in `LootBox/GameWindows.lua`.
- UI classes derived from game classes: `LootBoxAreaPicker`, `LootBoxMain`, `LootBoxPick`, `LootBoxJobBar`, `LootBoxGlass`, `LootBoxAmountBox`, `LootBoxReview`, `LootBoxMatchingTransfer`, `LootBoxMatchingDisplayed`, `LootBoxMatchingNearby`, `LootBoxPutAway`, `LootBoxCondense`, `LootBoxSmartTake`, `LootBoxSmartFloor*`, `LootBoxSmartObject*`.
- A custom game event: `OnFillInventoryContextMenuNoItems`, added with `LuaEventManager.AddEvent` and triggered in `LootBox/Menus.lua`.

## Everything saved

Old saves and settings must carry over. All of it is local to the client; nothing is stored in a save's ModData or on a server.

- ModData: none written. Item `getModData()` is only read (the game's own `learnedRecipe`, fishing fields and `NoLabel`).
- Files, through `getFileWriter`/`getFileReader`, relative to `Zomboid/Lua/` (`LootBox/Store.lua`):
  - `LootBox/preferences`: interface preferences (see below).
  - `LootBox/categories`: custom categories.
  - `LootBox/world/<world and player key>`: per-world, per-player state. The key is the hex-escaped `world:username:playerNum`, split by `/` every 96 characters (`App.lua`). Its fields: `containerLabels`, `itemLabels`, `storage` (vehicle part names and fill order), `keep`, `keepTypes`, `vehicle`, `checklist` (loot list), `trip`, `trash` (remembered bins).
  - `<that path>/setups`: saved job setups and presets.
  - `<that path>/recovery`: personal-gear recovery receipts from cleanup.
  - `LootBox/log/index.txt` and `LootBox/log/session-1.txt` to `session-5.txt`: the local trace, five 4 MB slots.
- File format: each logical path is two alternating slots, `<path>.a.txt` and `<path>.b.txt`, the older kept as the previous complete save. Slot text is `LBS1|<revision>|LBD1|<checksum>|<body>`, a tagged encoding of strings, booleans, `%.17g` numbers and nested tables, limited to 8 MB, depth 64 and 200000 entries. A save is read back to verify it. A damaged slot is appended to `<path>.damaged.txt`, and loading falls back to the older complete slot. Paths must match `^[%w_./%-]+$`.
- Migrations in place: `World.lua` upgrades old container keys (`kind:x:y:z:<index>` to `kind:x:y:z:#<rank>`, logged as `KEYS-UPGRADED`) and old trash-bin entries; `Setups` and `App.repairState` repair documents entry by entry, dropping unknown or wrongly typed values.
- Preferences (`LootBox/Setups.lua`, `Setups.defaults`), all booleans: pourLootToLoot, pourMainOnly, pourEquippedFirst, pourMostRoomFirst, autoDrinkEquipped, autoConsumeCarried, autoConsumeNested, autoConsumeRiskyOpen, tillFullEnabled, tillFullBothNeeds, contextMenus, inventoryShortcuts, worldShortcuts, vehicleShortcuts, categoryShortcuts, savedShortcuts, confirmQuickMoves, confirmQuickCleanup, confirmBinReviews, smartTakeAllContainers, matchingTransferButtons, jobBar, rememberLastSetup, detailedLog, condenseButton, condenseRebalance, condenseUseUnequipped, condenseNested, storageTitles, storageTips, itemCard, itemCardOnly, putAwayButton, autoPutAway, escapeLeavesGameWindows, escapeClosesMenus, rightClickWhileMoving. The settings page lists them (`LootBox/InfoPages.lua`, `Settings.groups`).
- Mod Options: id `LootBox` (`PZAPI.ModOptions:create("LootBox", "LootBox")` in `UI.lua`), with the tick box `activateClickedContainer` (default on) and the buttons `settings`, `manageCategories`, `help`. The game stores these values. The other mods use the ids `AutoMindful`, `ZedWatch` and `KnoxAtlas`.
- Sandbox options: none defined. LootBox only reads the game's (`PlantGrowingSeasons`, `MinutesPerPage`, `LevelForMediaXPCutoff`, `ZombieLore.Toughness`) and the server option `TrashDeleteAll`.
- Keybinds, in a `[LootBox]` section added only if absent: `LootBoxCurrentJob` (F7), `LootBoxScrollTop` (Home), `LootBoxScrollBottom` (End), `LootBoxScrollPageUp` (Page Up), `LootBoxScrollPageDown` (Page Down). Second Nature's section is `[AutoMindful]`.

## Hooks and overrides

- Events added: OnGameStart, OnTick, OnTickEvenPaused, OnPlayerUpdate, OnKeyStartPressed, OnSave, OnDisconnect, OnMainMenuEnter, OnPostUIDraw, OnObjectRightMouseButtonDown, OnObjectRightMouseButtonUp, OnFillInventoryObjectContextMenu, OnFillInventoryContextMenuNoItems (its own), OnRefreshInventoryWindowContainers, OnFillWorldObjectContextMenu, OnForagePool. Most handlers run through `Log.guard`.
- Game functions and methods wrapped or replaced:
  - `ISToolTipInv.render` (`StorageView.lua`, wrapped at game start and again on the first tick so LootBox stays outermost). With the default setting `itemCardOnly`, the item card stands in for the game's tooltip, and what other mods draw on the tooltip is read and redrawn on the card (`TooltipLines.lua`).
  - The `ObjectTooltip` class methods seen from Lua (every `Draw*`, `setMeasureOnly`, `isMeasureOnly`) and the layout row methods (`setLabel`, `setValue`, `setValueRight`, `setValueRightNoPlus`), patched through their class metatables in `TooltipLines.lua`. They forward unchanged except while LootBox reads one tooltip.
  - `NeatInventory.Tooltip.extraLines`, when NeatUI is present (`StorageView.lua`); NeatUI's key listener is also re-dispatched through LootBox (`Navigation.lua`).
  - `ISTimedActionQueue.add` and `addAfter`, `ISInventoryTransferAction.new`, `ISInventoryPaneContextMenu.createMenu` and `getContainers`, `ISRecipeTooltip.getContainers`, `VehicleUtils.getContainers`, `ISUIElement.addToUIManager`, `ISHotbar.attachItem`, `ISSearchManager.spotIcon` and `removeIcon` (`Spotted.lua`; `Act.lua` swaps `ISTimedActionQueue.add` only for the length of one call).
  - `ISTextEntryBox.onOtherKey`, the global `CancelAction`, `IsoPlayer`'s `pressedCancelAction` through `__classmetatables`, `ISContextMenu.get`, `getNew`, `onKeyPress`, `isKeyConsumed` (`GameWindows.lua`).
  - `ObjectMenu.lua` swaps `getMouseXScaled`, `getMouseYScaled`, `ISContextMenu.get`, `ISWorldObjectContextMenuLogic`, `ISVehicleMenu.FillMenuOutsideVehicle` and the world menu's square lookup only while it builds one menu.
  - Live inventory panes and buttons get per-instance wraps (`Selection.lua`, `PaneClicks.lua`, `Navigation.lua`, `Menus.lua`, `Spotted.lua`).
  - Inventory buttons are added through `ISInventoryWindowContainerControls.AddHandler` and the loot window's handler lists (`Matching.lua`).
- Server and multiplayer:
  - Client-only by design; there is no server or shared Lua and no `OnClientCommand`/`OnServerCommand` handler. The one client command is the game's own `sendClientCommand(player, "object", "emptyTrash", ...)` (`Native.lua`), which needs the server option `TrashDeleteAll`.
  - `isClient()` branches in AutoNeeds, Dispenser, Facts, Spotted, Log, Native, Jobs and World; `isServer()` in AutoNeeds. Safehouse loot and interact permissions are checked.
  - Known multiplayer limits are in README "Client-only boundaries": an empty container reply is not acknowledged, a sent trash command cannot be recalled, labels and settings are per client.
- Other mods read: `getActivatedMods` only in `PourMenu.lua` (the PourIntoContainer mod) and `UI.lua` (the bug-report snapshot). The item-card modules (ItemCatalog, ItemFormulas, ItemLinks, ItemSlots, ItemStats, ItemCard, StorageView, TooltipLines) must name no other mod; `tools/verify.py` (`card-names-no-mod`) enforces it, allowing NeatUI names only inside the `hookTooltip` function of `StorageView.lua`.

## Tools and tests

- `tools/build.py [--out dir]`: package and manifest (needs Python 3.10+ and `luac5.1`).
- `tools/verify.py [--game <ProjectZomboid/projectzomboid>] [--evidence <new dir>]`: builds, runs every `tests/domain` and `tests/integration` suite with `lua5.1`, runs the item-card source checks, and with `--game` compiles `tools/KahluaCheck.java` and `tools/NativeStoreCheck.java` with JDK 25 `javac` against `projectzomboid.jar` and repeats every suite in the game's own Kahlua interpreter, plus `tests/native-store.lua` against a temporary game file system. Writes `report.json`; fails if the sources change during the run. Without `--game`, the text-key check is reported as skipped. The default evidence folder is `~/.local/state/app-verification/LootBox/verify-<timestamp>`.
- `tools/play.py --game <dir> --evidence <dir> [--resume] [--luabuddy-runtime <path>] [--debug]`: builds and runs an isolated game client on its own `Xvfb` display with the stock JRE and a private cache, never the personal saves; `--resume` reopens a stopped one. It writes `session.json` with its display; past sessions drove it (mouse, keys, screenshots) with a small throwaway script running `xdotool` and ImageMagick `import` against that display, which is not in the repository.
- `tools/server.py launch|stop|status --evidence <dir> [--game] [--memory-cache] [--vanilla]`: a disposable loopback multiplayer server.
- Tests: `tests/support/game.lua` models the game's API for the suites; `tests/domain` (5 suites), `tests/integration` (42 suites, including `item-card-*`, `tooltip-lines`, `storage-view`), `tests/stock/pour-stacks.lua` (an optional check against the pinned stock `ISInventoryPane.lua`, see `docs/verification.md`), `tests/native-store.lua` (run by `NativeStoreCheck`). Run one with `lua5.1 tests/integration/<name>.lua` from the repository root.
- Requirements: Python 3.10+, Lua 5.1 (`lua5.1`, `luac5.1`), JDK 25 `javac` and an installed Build 42 game for the native lane, `Xvfb` (and `xdotool`, ImageMagick `import`) for `play.py`. `docs/verification.md` opens with the full method.

## Plans, known bugs and open work

Nothing is in flight on a branch: at the time of writing `main` is the only branch on GitHub and locally, with no open pull requests, no issues, no stashes and no other worktrees, and no `TODO`/`FIXME` in the code. LootBox's plans live in its documents, which stay as they are:

- `docs/request.md`: the user's own requirements, from the creation request on November 10, 2026 through the item card (December 2026), section by section. It is the source of truth for intended behaviour.
- `docs/verification.md`: each release's checks and what they did not cover. Standing gaps include line 64 ("Windows, macOS, controller navigation, mod combinations, unusually large buildings or vehicle collections, modded vehicle door rules, blocked restoration under live multiplayer contention, and every moved/removed trash-can case are not qualified by these runs. Multiplayer's unacknowledged empty-source limitation remains an explicit incomplete result ..."), line 144 (stack selection is a mouse workflow; controllers are not qualified), and the item-card sections from line 505, whose "left as they are" items include durability material and hit points (not readable from Lua outside debug), animal hidden stats outside debug, best and risky planting months, rod-only combat details, and bait by habitat (left out because it needs the game's habitat, size and reel rules).
- `docs/research.md`, "Deferred completion follow-up" (line 84): Til Full's handling of `getHungChange()` for continuation.
- `docs/design.md` line 71: what the Lua bridge does not expose (durability components, `ObjectTooltip.LayoutItem` values), and "Acceptance" (line 83).
- README "Client-only boundaries": permanent limits of a client-only mod (unacknowledged empty replies in multiplayer, no persistent fixture identity, vehicles by key ID, human corpses not hauled).
- `workshop/change-notes.txt` for v0.10.13: "Not tested live: multiplayer, split screen, controllers."

Open ideas from the latest work session (December 3, 2026), proposed to the user and not built:

- A public API for the item card, so a mod (Second Nature in particular) can hand LootBox a section of rows, bars and coloured words as data instead of being read from what it draws. LootBox would still name no mod.
- Colour by what matters to the character now, from one shared rule table: hunger and thirst relief highlighted when hungry or thirsty, stale and rot times amber and red as they near, pain relief when in pain, insulation when cold, condition and hits left as they run low, XP rows dimmed once read, encumbrance amber or red when picking an item up would go over the limit.
- Second Nature's full food tooltip repeats some of the card's own rows in its own words; the user said Second Nature "might have better info on foods but not sure yet", so both are kept for now.

Open multiplayer testing from earlier sessions (November 20 to 24, 2026) is recorded outside the repository, in `~/.local/state/LootBox/observations/` with its staged fixtures in `~/.local/state/LootBox/` and run folders `~/.local/state/lootbox-*`. Its notes mark these as open: a real stock client and server round trip qualifying the current client-only action paths (the earlier evidence is a 0.9.21 server that advertised LootBox, not a stock server); the jug fixture runs, stopped by a dedicated server's fixed heap and by zombies in the throwaway world; and the exact private launch supervisor, lost from `/tmp`, which has to be recovered from its source before that kind of run is relied on again. Those folders were left in place for the user to decide on.

## Overlap with the other mods

Notes for the merge, not a refactor. LootBox's modules by area:

- Item finding: `World` (loaded containers, vehicles, trash bins), `Survey` (what in a building or area is still unsearched), `Items` (where an item went), `Spotted` (forage finds in the loot window), `Catalog`, `Matching` (Smart Take, Match), `Storage`, `Labels`, `Picker`, `Facts`. KnoxAtlas has `Search`, `Query`, `Loot`, `Items`, `Index`, `Memory`, `Sightings`.
- Hauling and moving items: `Jobs`, `Flow`, `Native`, `Act`, `Recovery`, `Carry`, `Pack`, `Condense`, `AutoPutAway`, `Dispenser`, `Review` (cleanup). Second Nature has `Hauling`, `Fetch`, `Storage`, `Jobs`, `Carry`, `Recovery`.
- Menus: `Menus`, `MenuKit`, `ItemMenu`, `ObjectMenu`, `StorageMenu`, `ConsumeMenu`, `PourMenu`, `DispenserMenu`, `WorldFluidMenu`, `FluidRows`, `GameWindows`. Second Nature has `ItemMenu`, `WorldMenu`, `CareMenu`; KnoxAtlas `ui/Menus`, `ui/Actions`, `ui/Select`.
- Map, places and routes: `Places` (room, floor and building from the game's metadata), `Survey`, `Routing`, `World`, `AreaPicker`, and the "Show me" marker in `StorageView`. `Navigation` is list scrolling, not map navigation. Second Nature has `Places`; KnoxAtlas `Route`, `Travel`, `Roads`, `Places`, `World`, `Trip`; ZedWatch `Route`, `Planner`, `Motor`.
- Combat: none. Jobs pause while aiming, attacking or shoving (`AutoNeeds`, `App`); weapon numbers appear only on the item card (`ItemCatalog`, `ItemFormulas`, `ItemStats`). ZedWatch has `Combat`, `Fight`, `Tactics`, `Threat`.
- Fluids and consuming: `Pour`, `PourInventory`, `PourStacks`, `Vessels`, `WorldFluids`, `TillFull`, `Opening`, `AutoNeeds`, `NeedsInventory`. Second Nature has `Fluids`.
- Settings: `InfoPages`, `Setups`, `MainWindow`, `ListPages`, `PlanPage`, `UI` (Mod Options), `ContainerFocus`. Second Nature has `Options`, `Preferences`, `Saved`; ZedWatch and KnoxAtlas `Options`.
- Saving: `Store` (two-slot checked files). Second Nature has `Saved`; KnoxAtlas `Store`.
- Logging: `Log` (local trace, `Log.guard`). All three others have a `Log`.
- Interface kit: `UIKit` (palette, buttons, cards, lists), `Picker`, `JobBar`, `CompletionHUD` (shared with Second Nature, see above). Second Nature has `Window`, `Theme`; ZedWatch `Hud`.
- Tooltips: `ItemCard`, `TooltipLines`, `StorageView`, `ItemCatalog`, `ItemFormulas`, `ItemLinks`, `ItemSlots`, `ItemStats`. Second Nature draws its own food tooltip (`FoodHover`, `Cards/Nutrition`), which LootBox reads and redraws without naming it.
