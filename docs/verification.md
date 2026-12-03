# Verification

Build the complete mod before adding or running focused tests. Python 3.10 or later and Lua 5.1 (`lua5.1`, `luac5.1`) are development tools; they are not runtime dependencies for players.

```sh
python3 tools/build.py
python3 tools/verify.py
```

The build enforces ASCII runtime source, Lua 5.1 syntax, and executable Lua exclusively under `media/lua/client`. It packages the `common` resource directory and the versioned mod and records file and archive hashes. The verifier runs category/storage and native-boundary integration suites, keeps logs and a JSON report outside Git, and fails if source files change during the run. Tests derive expected category unions, capacity-limited trips, cleanup batches, protected items, and cancellation behavior from the request or explicit hand-worked fixtures.

## Pour Into contracts

The ordinary verifier covers pouring: `pour-inventory` and `pour-stacks` choose which vessels count and in what order, `pour-menu` builds the rows, and `pouring` and `dispenser` drive whole flows over `tests/support/game.lua`, including shelf vessels, fixtures, cancellation and the player's own queue.

For collapsed versus expanded inventory selections, optionally supply the stock pane module too. This runs the unmodified pane refresh, right-click and physical item flattening with UI/Java boundaries doubled. It checks least-percent source choice and no fluid change on menu discovery, not rendered or live multiplayer behavior:

```sh
lua5.1 tests/stock/pour-stacks.lua "$STOCK_MEDIA_LUA_DIR/client/ISUI/ISInventoryPane.lua"
```

## Native interpreter and file APIs

Use a legally installed game directory containing `projectzomboid.jar`, `stdlib.lua`, and `jre64/bin/java`. JDK 25 is required to compile the development-only Java runner against the inspected game JAR.

```sh
python3 tools/verify.py --game /path/to/ProjectZomboid/projectzomboid
```

This lane runs the production Lua modules in the installed game's Kahlua engine. Native object/action doubles remain doubles, even in Kahlua. The file-I/O smoke check uses actual native file readers/writers with a temporary cache and home; it must roundtrip production Store data and validate native generation files. Compiled classes and temporary cache contents are removed. Licensed game files are read in place and are never packaged.

## Actual game checks

Launch an isolated client with a fresh cache, owned Xvfb display, packaged mod, and stock JRE. The launcher bypasses installed launcher overrides and does not touch a user's running game.

```sh
python3 tools/play.py --game /path/to/ProjectZomboid/projectzomboid --evidence /path/to/fresh/evidence
```

Read `session.json` for its display and owned process identities. Drive only that display. Use native Mods and Options controls to check discovery, category creation, nesting, item-type selection, errors, and reopening. Use an isolated save for actual looting, room/building/area jobs, carried nested bags, multi-label routing, vehicle access and fallback, repeated fill/delete cycles, cancellation, changed destinations, and reconnect persistence. A normal multiplayer server may enable the mod; it must have no LootBox executable server/shared files. Keep host trash and item-count policy enabled/disabled cases separate.

Stop the launcher owner and wait for its client/display to be reaped. `--resume` can restart that stopped owned cache to test saved preferences. Keep selected logs, screenshots, package hashes and reports outside Git. Remove disposable worlds, generated test credentials and caches when no longer needed. Do not claim complete room clearing from an unacknowledged native multiplayer container response.

## 0.1.0 gameplay qualification

The 0.1.0 package was checked on Linux with the installed Project Zomboid 42.22.2 engine. Its complete verifier passed with stable source: 25 category/storage, 7 App, 22 job, 23 native-adapter, and 24 world-boundary cases passed in both Lua 5.1 and Kahlua, plus actual native file-I/O verification. Those 101 contracts in each interpreter remain distinct from gameplay.

| Real user path | Observed result |
| --- | --- |
| Main-menu installation and category management | Native Mods discovery and Options entry worked. A custom Food inclusion matched 707 native types. Another category nested it and added `Base.Bandage`, matching 708 types; both saved and reopened after a process restart. |
| Single-player looting and cancellation | The character walked to native storage and collected 9 selected food items. Cancel stopped the job before the tenth. |
| Multiple labels, Keep, and sorting | A container accepted Food and a custom category; an instance received two custom memberships and Keep. Sorting moved the other 8 food items into labeled storage and retained the kept item. |
| Visual area selection | Two world clicks rendered the native highlight and restored a 1-by-2 tile selection on floor 0. Right-click cancellation retained the previous area. Escape cancellation restored the composer and retained its filters in multiplayer. |
| Normal multiplayer activation | An ordinary disposable account joined a loopback native server with `Mods=LootBox`, `DoLuaChecksum=true`, and zero executable LootBox server/shared Lua files. Matching source files were staged at server startup. A running host's cached checksum correctly rejected a client-only source update until a fresh matching server was started. |
| Nested carried bags and batch cleanup in multiplayer | An unequipped small backpack inside an equipped larger backpack held 8 nails; the outer bag also held 4 planks. The job moved all 12 selected items without changing equipment. A 10-capacity native bin already contained 8 approved nails. Unmodified server logs recorded exactly two `object.emptyTrash` calls, removing batches of 11 and 9 items: three planks plus existing nails, then one plank plus the nested nails. The final bin was empty and unrelated bag contents remained. |
| Multiplayer floor transfers | Four canned items were dropped through LootBox and then taken back through the floor inventory context menu. Each job reported 4 moved and zero left; the native floor and inventory views confirmed the changes. |
| Vehicle access and hauling in multiplayer | The job entered the driver's seat, unlocked storage through native actions, restored the original outside state, opened the trunk, and moved all 5 selected food items into it. |
| Vehicle capacity and remembered target | The Remember vehicle control saved successfully. A 19-plank, 57-weight floor load was hauled to that remembered vehicle; the job finished with 19 moved and zero left. Preview reserved 17 planks for the trunk and 2 for the driver's seat, and the native seat view showed those 2 planks at weight 6 of 20. |
| Repeated no-op requests | Two consecutive previews with no eligible carried materials showed zero moves and disabled Start. |
| Multiplayer reconnect persistence | The final package saved a remembered vehicle and a First Aid label on its driver's seat. After a normal disconnect and reconnect to the same host, the default remembered destination resolved to the trunk, and labeled storage resolved to that seat. A transfer to the remembered car finished with 1 moved and zero left. The native trunk inventory showed the bandage and the character returned outside. |

Evidence is outside Git under the app-verification LootBox state directory. `verify-delivery/report.json` records the final stable-source aggregate. The final client package is `20261110-first/package-8/`, and the matching host package is `mp-stable-keys/package/`; their file manifests match the verified source. Screenshots 267, 268, 275, 276, 277, and 280 record the final remember, label, reconnect, preview, and completed transfer controls. Earlier batch and overflow gameplay used client package 5 with host `mp-identity-fixed`; the Native and Jobs modules are unchanged in the final package. `mp-identity-fixed/batch-deletion-proof.json` records the native removal groups. Selected screenshots, native command excerpts, and videos show the actual controls and resulting states. Live checks rejected the initial reference-based transfer observer, premature account binding, and mechanical vehicle identity. The final package uses immutable item IDs, interactive account binding, and persisted vehicle key associations.

Windows, macOS, controller navigation, mod combinations, unusually large buildings or vehicle collections, modded vehicle door rules, blocked restoration under live multiplayer contention, and every moved/removed trash-can case are not qualified by these runs. Multiplayer's unacknowledged empty-source limitation remains an explicit incomplete result; the mod does not claim complete building clearance from it. Workshop publication and subscribe-only installation were not performed.

## 0.2.0 interaction qualification

The 0.2.0 verifier passes 165 contracts in each interpreter: 25 category/storage, 7 App, 22 job, 24 menu/guide, 23 native-adapter, 16 setup/preferences, 14 UI-workflow, 10 widget, and 24 world-boundary cases. The actual native file-I/O check also passes. Public menu and window tests use explicit native-boundary doubles; they do not establish native rendering or walking. `verify-ux-delivery-final/report.json` records the stable-source receipt.

The viewport checks execute the production row renderer with partially visible top and bottom rows, changing font heights, a visible scrollbar, and long names. Draw submissions remain inside the viewport. This local guard supplements the game's existing list stencil; the original defect was not an absent native stencil call. Native dropdown popups remain separate top-level controls.

A separate native JAR probe established that hiding a focused editable `UITextBox2`, or removing it from a visible registered parent, can leave `Core.isDoingTextEntry()` true. Explicit native `unfocus()` clears it. LootBox releases only its own registered text fields before replacing a page, hiding for area selection or a job, closing the manager, or handing control to a shortcut. The tests check ownership isolation and field-draft preservation. No global focus reset or shared combo-popup override is used.

Optional test tooling accepts `tools/play.py --luabuddy-runtime /path/to/an/installed/runtime.so`. It copies the selected runtime into disposable evidence and uses a private ID-only profile and empty template directory. The default launch remains a stock game JVM with no adapter. `tools/server.py launch --vanilla` enables and installs no mods and retains ordinary checksum enforcement. Neither option edits LuaBuddy or the user's profiles. LootBox itself requires no helper mod.

Native UI evidence is retained under `ux-20261110/`. The baseline saved a custom category before the upgrade; later views retained it. Linux Build 42.22.2 checks exercised the task hub, complete Help, Settings, category grouping, label list scrolling, native dropdowns, compact transfer review, adjustment into the full composer, named setups, and native search filtering. In ordinary multiplayer, three nails were dropped and taken back through the new context actions, each finishing with three moved and zero left. A named setup repeated the drop with ordinary confirmation disabled. Cleanup still opened a fresh explicit deletion review against a real native bin; that review was cancelled. Hiding the entire context entry left native Options access available. A normal disconnect and reconnect retained the named setup and the changed preferences.

The final client package is `ux-20261110/package-10/`, with matching host `mp-ux-delivery-final/package/` and verifier manifests. It joined as an ordinary account with native checksums enabled, no LootBox server/shared Lua, and no LuaBuddy agent in the client command or mapped libraries. A saved container setup was created through the composer, then reopened from a floor context without a container. Load reported the missing destination while management remained available. Delete removed that selected setup and retained the previously loaded Nails to floor preset. Screenshots `final-unavailable-preset.png` and `final-preset-deleted-correctly.png` record the result. Earlier transfer, cleanup-review, scroll, and reconnect checks used package 9; the only subsequent runtime change binds saved-setup management to the visible picker independently of successful target resolution.

Optional LuaBuddy local discovery also loaded all 13 client modules using only `id=LootBox`, with zero failed and zero server-loaded profiles, against a vanilla host. This separate compatibility check does not make LuaBuddy a player dependency. The final installed local mod matches the standalone package. Development fixtures used disposable caches, accounts, servers, and displays. The cross-platform, controller, large-world, and mod-combination limits stated above remain unqualified.

## 0.3.0 building and hauling qualification

The final verifier passes 287 contracts in each interpreter. The breakdown is 25 category/storage, 8 App, 61 Jobs, 26 menu/guide, 34 native-adapter, 14 routing, 16 setup/preferences, 11 survey, 25 UI-workflow, 10 widget, and 57 world-boundary cases. Actual native Store file I/O also passes. `building-20261111/verify-complete/report.json` records stable source. Interpreter runs use explicit native-boundary doubles and remain separate from gameplay.

Survey contracts cover actual floors including -1 and 31, overlapping native geometry, bounded metadata access, partial failures, finite completion, and an enormous synthetic rectangle whose first section starts without allocating the full tile volume. Routing contracts use hand-worked distances, packing and empty counts, incompatible items, larger-versus-nearer choices, deferred cleanup, directional observations, and bounded cache eviction. They do not establish the optimal terrain route. World and Jobs contracts cover streaming/reacquisition, changed live identities, protected and changed bin contents, transient non-nil review tokens, cancellation, normal weighted carrying limits, nested outer-bag mass, destination preference, and overloaded unloading. Native contracts cover coordinate and frontier walking plus progress, idle and hard-total deadlines.

The final Linux Build 42.22.2 gameplay repeat used `building-20261111/client/package-7/` and matching `server-7/package/`. Their runtime manifests match the final verifier. The client joined as a native ordinary `user` account with checksums enabled, zero executable LootBox server/shared Lua, and no debug flag, JVM agent, or mapped LuaBuddy library. A real two-story house contained 13 native rooms. Eight planks were dropped upstairs through the inventory shortcut. Clean this building retained an exact `Base.Plank` selection, approached two indoor bins that the player rejected, and paused for approval at an outside 10-capacity bin. Approval resumed the same job.

The final run processed all 13 rooms and 17 sections with zero unsearched sections. It hauled all eight planks downstairs in four two-plank deliveries. The observed carrying HUD was 9.86 of the normal 11 limit, falling to 3.86 after unloading. The native server recorded three whole-bin deletion groups of 3, 3, and 2 items, and the bin finished empty. Two result notes corresponded to the two bins explicitly rejected by the player. The last batch stayed at the approved outside bin. `final-building-gameplay.json` and screenshots 129 through 139 retain the controls, progression, and result. The installed local 0.3.0 files match the verified archive.

Earlier gameplay exposed per-container admission overloading and a later redundant bin switch that ignored cleanup still owed at a previous bin. Both were fixed before the final repeat. `normal-carry-gameplay.json` distinguishes the intermediate carry test from the final result. No actual enormous-building traversal, every blocked-stair layout, Windows/macOS/controller behavior, arbitrary mod combination, or concurrent shared-bin race is qualified by this run. Enormous synthetic metadata and failure paths have contract coverage. Native multiplayer empty replies and whole-bin deletion retain the client-only limits described in the README.

## 0.4.0 window and job control qualification

The stable-source aggregate `window-jobs-20261111/verify-final/report.json` passes 340 contracts in Lua 5.1 and the installed Kahlua interpreter, plus actual native Store file I/O. The breakdown is 25 category/storage, 9 App, 80 Jobs, 26 menu/guide, 53 native-adapter, 14 routing, 16 setup/preferences, 11 survey, 35 UI, 14 widget, and 57 world cases. These contracts use explicit native-boundary doubles and remain separate from gameplay.

Independent review reproduced detached-container callbacks after legitimate source unload/reload and lost vehicle restoration after a yielded action was cancelled. Known-source and discovery reproducers now move the selected item through the current resolved container. The vehicle reproducer preserves queued food, then restores the original seat or outside state. Additional cases cover completion during cancellation, original floor locations, native-permitted adjacent results, fresh bin review after Resume including cancellation after emptying, and protected or changed items while stopped.

Native UI candidate evidence includes all three frame resize grips, a retained typed setup name and selected item during manager resizing, a retained 100-item review plan, and cyan item / status-color / normal description rows in planning and progress. Protected rows show the specific Equipped reason rather than the former generic protection list. Candidate gameplay also showed native eating while the progress window was closed and physical transfers continuing afterward. It exposed an exact-tile completion observer that missed native adjacent floor drops; that observer was corrected before the final package. Do not interpret the earlier zero-move diagnostic screenshots as final-package results.

The font-scaled window contracts check row heights 28, 32 and 44, one complete list row, footer/grip separation and preserved controls. At the extreme synthetic row height 44, the separate existing fixed-row Settings page can exceed a 900-pixel screen; this work does not qualify that page's legibility at that size. Cross-platform/controller gameplay and arbitrary mod combinations remain unqualified.

The final stock multiplayer client package is `window-jobs-20261111/baseline-client/package-3/`, with matching `final-server/package/`. Both match the passing verifier file manifest. The native account role is ordinary `user`, the host retains checksums, and no debug flag or LuaBuddy agent is present. Aiming stopped an eight-plank job and exposed Resume. Resume plus gentle movement completed 8 of 8 with zero notes. A carried 120-nail cleanup rejected a bin whose nonempty garbage bag blocked approval, retained its job, reviewed another bin with location and capacity, and completed all 120 moves. The native server deleted 124 items in one command, matching 120 selected nails and 4 explicitly reviewed existing items.

A separate 100-nail floor job began while the character drank a pop can. OCR of the actual progress window captured five waiting frames, then visible progress. Cancel was clicked after progress appeared; the settled state showed 28 of 100 moved, 72 nails still carried and 1.4 floor weight. After manual movement while stopped, Resume completed the same 100-item job and the native floor view showed 5 weight. A subsequent one-nail cleanup was stopped by aiming before work. Resume paused for a fresh empty-bin review before transferring/deleting the nail; the native server recorded exactly one further removal. The unrelated empty drink can remained carried. `final-gameplay.json`, `visible-progress-cancel.json`, the bounded owned-process-guarded input driver, and screenshots 070 through 094 retain these results.

## 0.4.1 final review qualification

Final review found that the fixed Settings rows could overlap Save at larger fonts and narrower window sizes. A native child-panel scroll attempt still painted checkbox text over the introduction, including after nested clipping was removed. The final implementation uses the existing bounded list renderer, persistent preference rows and one selection map. It directly guards visible glyphs and backgrounds instead of relying on that child-panel mask. This closes the Settings density limitation recorded for 0.4.0.

A stock isolated Linux Build 42.22.2 client enabled LootBox through the native Mods screen and opened Settings through Options > Mods before entering a world. The native font option was changed to 19px. The manager was narrowed to 760 by 710, descriptions were scrolled, all nine choices remained reachable and Save stayed fixed below the list. An unsaved Inventory shortcuts change survived resizing; Save and reopening retained it. Native screenshots 025 through 030 under `settings-review-20261111/` show the final bounded rows and saved choices. No LuaBuddy or debug agent was loaded.

The final stable-source receipt is `settings-review-20261111/verify-delivery/report.json`. It passes 345 contracts in each interpreter, plus actual native Store file I/O. UI coverage is now 37 cases and widget coverage is 17; the other suites are unchanged. Additional cases cover every preference reaching the fixed footer across the native font-height range, selection/row identity, explicit-only persistence, nonselectable section headers and variable-height description drawing bounds. The previously qualified 0.4.0 job/Native modules are unchanged.

## 0.5.0 per-container qualification

The stable-source aggregate `container-20261111/verify-qualified/report.json` passes 369 contracts in Lua 5.1 and the installed Kahlua interpreter, plus actual native Store file I/O. The breakdown is 25 category/storage, 9 App, 80 Jobs, 49 menu/guide, 53 native-adapter, 14 routing, 16 setup/preferences, 11 survey, 38 UI, 17 widget, and 57 world cases. These contracts use explicit native-boundary doubles and remain separate from gameplay. The menu registry begins without the blank-pane event, matching native startup, and requires its explicit registration before subscribing. Other cases cover exact clicked sources, pooled buttons and submenus, foreign callback preservation, pane binding, visible destination identities, preferences, bag-item versus contents contexts, main inventory destinations, and multiple fixture compartments.

Native Linux Build 42.22.2 multiplayer evidence is under `container-20261111/`. The stock client uses no LuaBuddy adapter or debug flag. The host enables matching client files with native checksums and zero executable LootBox server/shared files. Right-clicking the carried backpack icon exposed one LootBox entry alongside native equipment actions. Unpack moved six eligible contents to main inventory and left the equipped bag empty. With Clothing Dryer selected, right-clicking Shelves previewed that different source and its nested contents. Empty contents moved the four seeded Nails onto the floor. Eleven Sewing Kit contents failed native pickup actions and remained in place with individual reasons; the nonempty kit remained protected. The failure count did not become a claim that the container was completely empty.

Candidate 4 also labeled the dryer for Materials, then sorted all four floor Nails into it through the floor container icon, with Shelves selected beforehand. The job finished with four moved and zero notes. The main-inventory review used its friendly name, and right-clicking an empty pane exposed the correct contents menu without a Lua error. Clean contents on the dryer opened a four-item deletion review with two sources still to inspect; that review was cancelled without starting deletion.

Native checks caught the initially unregistered blank-pane event and an unsafe custom-name call on the parentless floor container. Both were fixed and given contract coverage. The unpack description also now names native main inventory rather than displaying its internal `none` type. Client package 4 and its matching delivery host repeat the native menu checks after those fixes. Final source differs from that candidate only in Menus, two guide clarifications, and one Settings description: stacked same-name world sources now use sidebar identity or spatial/object identity, and Choose items and categories starts with an empty selection so checking one category cannot accidentally retain All unprotected items. Both menu changes have explicit request/identity contract coverage. The guide clarifications explain the observed external-bag limitation and the native empty-pane condition. The Settings wording uses the same empty-pane condition. Job, native-action, world, and remaining UI behavior are unchanged from candidate 4. `installed.json` records all 17 local installed files matching the final verifier package.

Closed bags inside external fixtures are not generally qualified by this run. Carried-bag unpacking succeeded, while this external Sewing Kit's native transfers failed. No bypass or direct inventory mutation was added. General vehicle routes, cleanup batching, multi-floor navigation, Resume, and protection use the unchanged previously qualified job/native runner. Arbitrary mod combinations and controller behavior remain unqualified.

## 0.5.1 context-icon qualification

The complete stable-source receipt `icons-20261111/verify-final/report.json` passes 375 contracts in Lua 5.1 and installed Kahlua, plus actual native Store file I/O. The menu/guide suite now has 55 cases. Its recursive checks require an icon or native item renderer on every LootBox node. Distinct static sibling actions use distinct symbols. Generated targets, presets and categories retain consistent action symbols. Cases also cover unavailable actions, preferences, unknown-container fallback, real bag references, single-compartment vehicle labels, and pooled option reuse. A read-only baseline run rejects the old missing and duplicate icons.

Native asset inspection checked 31 distinct texture keys in the installed Build 42.22.2 files. `native-assets.json` records those keys, direct PNG hashes, and packed-key provenance. `native-icon-sheet.png` records the visual comparison. These are local verification artifacts; no game artwork is copied into the mod. The only runtime changes are the context-menu icon assignments and native item/container image metadata.

An isolated ordinary multiplayer session used client package 2 and matching `server-final/package`, with stock JVM, no LuaBuddy adapter, and native checksums enabled. Native screenshots cover the full container menu, visible destinations, item/type actions, game categories, a newly created matching custom category, the actual bag icon and its contents submenu, loot and cleanup scopes, and a newly saved setup with its run action. Every observed LootBox row has an icon. The screenshot filenames under `icons-20261111/` name those paths. Vehicle-specific metadata, the category overflow action, unavailable states and suppression paths have boundary coverage; vehicle-specific rendering and arbitrary mod combinations are not qualified by these captures. The final local installation is checked against every file in the same verified package.

## 0.6.0 exact-selection qualification

The stable-source receipt `amount-20261111/verify-final/report.json` passes 413 contracts in Lua 5.1 and installed Kahlua, plus actual native Store file I/O. Selection adds 35 native-boundary cases, and the menu/guide suite has 58. Cases cover exact hovered stack ownership, header duplicates, child-only markers, full stacks, larger partial amounts, an unselected sentinel child, stale pane/member/floor identity, invalid amounts, nested/default/nested-apply cap isolation, external caps, return values, exceptions, refresh normalization, modal validation and cleanup, and the conditional top-level menu action. These are explicit boundary doubles, separate from gameplay.

Native multiplayer testing used ordinary account controls, stock JVM, no LuaBuddy adapter or debug flag, native checksums, and zero executable LootBox server/shared Lua. Candidate 3 selected two of four Nails without moving any items. Native Put in Container then moved exactly two to Shelves. Selecting one of those two in the loot pane and using native Grab took exactly one back, yielding three carried and one on Shelves. A 203-item carried stack then selected 75; native Put moved exactly 75, leaving 128 carried and 76 on Shelves. Native snapshots also show zero disabling OK, Escape preserving the prior selection, Enter applying a typed large amount, and full 128-item selection collapsing to its selected header.

Independent source review found two cap edge cases before final qualification. A nested apply could initialize a pane from another pane's temporary cap, and a hidden final child could be mistaken for the following unrelated row during native header completion. The final partial limit uses the external base and renders one unselected sentinel child. Both have interpreter coverage. Client package 4 and `amount-20261111/server-final/package` repeat the final runtime. Selecting 75 of the 76 shelf Nails, Ctrl-selecting a Rag, and dragging to native main inventory moved exactly 75 Nails plus the Rag. Shelves retained one Nail, while inventory rose from 128 to 203 Nails. The unselected sentinel prevented the extra Nail from being swept into the drag.

Screenshots and receipts under `amount-20261111/` name these paths. The final source manifests match client package 4, the final host, and verifier package; local installation is checked file by file. This is a mouse workflow. Controller selection, arbitrary mod callbacks, and extreme stack-size frame costs are not qualified. No inventory-transfer or deletion engine was added to Select amount.

## 0.6.1 native carrying admission

The complete stable-source receipt `hauling-20261112/verify-hard-admission/report.json` passes 421 contracts in Lua 5.1 and installed Kahlua, plus actual native Store file I/O. World now has 59 cases and Jobs 86. Carry fixtures explicitly model native hard capacity independently of comfort weight. New coverage checks hard50/75 boundaries, live capacity changes, source-bag searching disabled with bag destinations available, bags before main inventory, shared bag/main mass reservations, native-accepted rearrangement, over-hard unloading, and unlimited carrying while retaining native item rules.

The native multiplayer baseline at 13.16 carried weight against a normal HUD threshold of9 refused one 0.05-weight Nail, showing zero planned moves and the old Normal carrying limit reason. Client package5 and matching `hauling-20261112/server/package` then previewed that same Nail into Small Backpack. The job finished one of one with zero notes at HUD13.17/9, and Shelves no longer held the Nail. This directly verifies that normal encumbrance no longer blocks admission. The live budget comes from main inventory getCapacityWeight/getEffectiveCapacity, and native per-item/server checks remain authoritative.

Screenshots `baseline-comfort-rejects-one-nail.png`, `fixed-over-comfort-preview.png`, and `fixed-over-comfort-completed.png` retain the controls and result under `hauling-20261112/`. The verified package, final candidate, host, and local installed files are compared by manifest. Bin-source settlement, late capacity deferral, review controls, equipment preparation, and heavy-item staging remain separate follow-up slices.

## 0.7.0 hauling, job controls and personal recovery

The stable-source receipt `hauling-20261112/verify-delivery/report.json` passes 538 contracts in both Lua 5.1 and installed Kahlua, plus actual native Store file I/O. The breakdown is 25 category/storage, 14 App, 18 Carry, 108 Jobs, 61 menu/guide, 73 native-adapter, 24 Recovery, 14 routing, 35 selection, 16 setup/preferences, 11 survey, 57 UI-workflow, 17 widget and 65 world-boundary cases. Boundary contracts supplement native gameplay; they do not establish arbitrary mod or server combinations.

An owned ordinary multiplayer client without LuaBuddy exercised the container context menu, native cleanup and Current job shortcut. A Nail already in a native bin completed as one processed, zero moved, one cleared in place, with zero notes. F7 reopened the result after the window was closed. A second run automatically equipped an inventory duffel before collecting eight Planks, paused through the visible Pause button, resumed, continued with Progress closed, and finished eight of eight with zero notes. The native duffel pane held five Planks while the remaining three went into the existing backpack. `fixed-bin-in-place-and-f7.png`, `native-paused-after-bag-equip.png` and `native-bag-first-resumed-eight.png` retain those observations under the same evidence directory.

Focused contracts cover exact source/ID/type deletion outcomes, source order, failure and delayed deletion after Pause, finite capacity retries after unloading, final protection changes, review generations and App identity, dismissal and manual reopening, typing, native key rebinding, and per-job review policy. Recovery contracts independently model write-ahead intent, whole nested bags, reserved endpoints and descendants, live permissions, reconnect reconciliation, missing contents, changed equipment, two-hand restoration and transient raw bag readmission. A failing native reach assertion exposed a missing final staging-container approach; the corrected workflow streams then approaches the endpoint before transfer.

A larger native load exposed premature preview capacity exclusions before bag setup. Capacity-dependent carried-storage items now remain planned when useful native bag preparation is available, and the preview explains the later capacity check. Jobs has a regression for both useful preparation and the unchanged hard-capacity exclusion when no useful preparation exists.

Client package9 and the matching `server-native/package` repeat the final runtime in a stock JVM with native checksums enabled. The installed optional lower-back companion supplied its own native definitions and declared variant metadata. A useful carried duffel converted through the native clothing-extra action, appeared as the lower-back variant, retained six Planks and showed18/18 in its native inventory pane. Both hands also held carrying bags and the existing backpack remained equipped. No companion ID or file was added to LootBox. The disposable fixture used ordinary native mod directories because native item-script loading did not resolve symlinked mod/cache paths correctly.

A selected three-weight Plank at47.86 carried weight against hard50 required staging. The default arrival popup opened with Progress closed, displayed an observed protected bag, and disabled approval. Closing suppressed automatic reopening; F7 and Review bin reopened it. Try another bin reached an empty10-capacity bin, and Approve and skip further bin reviews continued without further manual approval while retaining fresh inspection. LootBox staged one whole16-weight duffel containing five Planks in separate ordinary storage. Aiming paused the job with the bag safely staged. The real native journal was decoded read-only at revision4 with pending=true, phase=staged, one exact bag ID and five descendant identities. Resume hauled the selected Plank, the ordinary server logged one native emptyTrash removal, and the personal duffel returned intact. The journal ended at revision7 with pending=false. The final job counted one moved of one, with only the deliberately skipped protected-bin note. `native-aim-pause-with-whole-bag-staged.png`, `native-heavy-cleanup-restored.png`, `native-recovery-paused.json` and `native-recovery-finished.json` retain the evidence.

`native-package-agreement.json` records all21 files matching the native client package9, matching host package and its `verify-release` receipt. Final review then changed only review-row presentation in UI.lua: capacity-dependent moves now show the amber After bag setup status. A public UI contract checks its item, status and description segments in both interpreters. The final `verify-delivery` package retains identical execution modules, and `installed-release.json` records all21 final files installed locally. Recovery after reconnect, failure, missing descendants and occupied original slots has native-interpreter boundary coverage; the native gameplay run qualified in-session aiming pause and restoration. Arbitrary companion mods, every map geometry and every multiplayer policy remain outside this qualification.

## 0.8.0 direct quick actions, Smart Load and matching companions

The stable-source receipt `quick-smart-20261112/verify-final/report.json` passes 615 contracts in each of Lua 5.1 and installed Kahlua, plus actual native Store file I/O. The breakdown is25 category/storage,17 App,18 Carry,119 Jobs,19 Matching,63 menu/guide,73 native-adapter,24 Recovery,14 routing,35 selection,20 setup/preferences,11 survey,80 UI-workflow,17 widget and80 world-boundary cases. The complete production built before new tests were written. An actual native toolbar workflow preceded the new contracts.

The native inventory footer showed each original matching-transfer control followed by its ALL companion. One displayed-target click moved four Nails from main inventory plus four from the backpack into a shelf with one existing Nail, ending with nine in the shelf and eight of eight completed with no notes. A later quiet nearby-target click moved three Batteries to a dryer and five Nails from main and bag sources to the shelf, completing eight of eight; target counts became four Batteries and fourteen Nails. Quiet Smart Load took nine Nails into the backpack without a preview or Progress window. Native matching rules and sorting are reused, including clothing-extra aliases. Alias, hidden nested sources, protection, capacity fallback and private-target edge cases have boundary coverage.

Review choices were enabled through the real Settings screen, saved and read again after a native client/server restart. The displayed-floor ALL action then showed six planned moves from main and backpack into the floor. Selecting Skip future transfer previews and starting completed six of six with zero notes, leaving seven floor Nails including its seed. The next matching transfer ran quietly and raised the floor count to eight. Read-only verification of the real preference journal showed transfer previews false while cleanup and bin reviews remained true. The same workflow exercised Skip future cleanup previews and Skip future bin reviews independently; the final real journal revision 4 recorded all three review flags false, matching buttons true and quick Progress false. Screenshots and decoded preference receipts are under `quick-smart-20261112/`.

Contracts exposed a floor-delivery phase regression: the transfer could finish but leave execution in walk without a walking state. The callback now restores delivery before approaching or reporting failure. The new matching-floor case and five older floor cases require a successful terminal state, rather than only counting transferred items. Tests also caught and corrected a global underscore assignment in the toolbar and an untouched stale preview checkbox overwriting newer Settings.

Client package3, `server-release/package`, the final verifier and local installation match all 22 distribution file hashes, recorded in `native-package-agreement.json` and `installed.json`. The ordinary Build 42.22.2 multiplayer host uses native checksums and no executable LootBox server/shared Lua. Native gameplay uses the stock JVM without LuaBuddy. Native-interpreter suites use explicit boundary doubles and do not establish arbitrary mod combinations or every multiplayer policy.

After all three opt-outs were stored, another Floor context Clean contents action picked up and deleted one newly dropped Nail without any preview, bin approval or Progress window. The ordinary server logged the native emptyTrash removal, and the job log ended finished. `native-quiet-cleanup-after-optout.png` and `native-preferences-all-optouts.json` retain that final default-flow observation.

## 0.9.0 Condense and Smart Take

The stable-source `condense-20261112/verify-delivery/report.json` passes 645 contracts in each of Lua 5.1 and installed Kahlua, plus actual native Store file I/O. The breakdown is 25 category/storage, 17 App, 18 Carry, 129 Jobs, 29 Matching, 63 menu/guide, 73 native-adapter, 24 Recovery, 14 routing, 35 selection, 23 setup/preferences, 11 survey, 83 UI-workflow, 17 widget, and 84 world-boundary cases. The whole production build preceded new tests, and native button use preceded the focused Smart Take contracts. The tests use explicit native-boundary doubles; native gameplay has separate evidence.

In an owned ordinary multiplayer session on Linux Build 42.22.2, native Wear equipped a military backpack. Condense packed loose items and lowered carried weight from 17.65 to 8.81. A later single Plank run showed one item reorganized, one transfer, zero notes, and weight changing from 11.81 to 9.26. Repeated Condense finished without another transfer. The footer placed Condense before Transfer All.

The loot footer kept each original native button followed by its companion. Smart Take All quietly moved four items from a drawer, emptied it, and finished four of four with zero notes. Smart Take Matching then highlighted and took five floor Glue items using a seed in carried storage while main inventory held no Glue. The three unrelated floor Nails remained. The military backpack subsequently showed all six Glue together.

A larger floor run took twelve Planks and again left the three Nails. The military backpack already held four Planks and ended with seven at 26.3 of 28 capacity. The duffel held six Planks at 18 of 18, and the small backpack held three with its existing bat and hammer at 12.5 of 15. Main inventory held no Planks. The completed job reported twelve of twelve and zero notes. Screenshots `native-smart-overflow-twelve.png`, `native-overflow-military.png`, `native-overflow-duffel.png`, and `native-overflow-small.png` retain the result under `condense-20261112/`.

Contracts cover heavier-first packing into stronger bags, the hand-worked 9/8/2 fragmentation exchange, equal-weight no-op exchanges, equipped-only defaults, opt-in unequipped bags, nested ancestor capacity, native item-size and temporary hard-cap limits, rollback after refusal, exactly-once settlement across Pause and Resume, and capture failure pausing. The latter exposed a runner defect where inventory-capture failure could be treated as endless planning; the runner now pauses with the reason. Smart Take contracts cover object and floor registration, native callback preservation, matching aliases across nested carried bags, source capture, grouping order, hover cleanup, unwanted exclusions at preview and final dispatch, and saved or adjusted requests retaining that policy.

The native host keeps Lua checksums enabled and has no executable LootBox server or shared Lua. The client uses the stock JVM without LuaBuddy or debug mode. Global packing optimality, controller navigation, other operating systems, arbitrary bag mods, and every multiplayer policy remain unqualified.

Final client package 3, the restarted host, the verifier, and the local installation match all 23 distribution file hashes. `native-final-package-agreement.json` and `installed-release.json` record those comparisons. The Optimize setting saved through native Settings survived the full restart. In that final runtime, Optimize paused after two transfers and resumed through the visible buttons. It finished with twelve items reorganized through eighteen native transfers, zero notes, and carried weight reduced from 16.35 to 15.89. Intermediate controls truthfully showed temporary carrying increases while an exchange used working space. The final result reported no remaining beneficial move and no buffered items. `native-optimize-paused.png` and `native-final-optimize-finished.png` retain those controls. No global optimality claim follows from this run.

## 0.9.1 grouping within Condense

The whole production build preceded the new native check and regression contracts. An ordinary Linux Build 42.22.2 multiplayer client used the stock JVM, no LuaBuddy or debug mode, native checksums, and no executable LootBox server or shared Lua. Two Small Backpacks, one worn and one held in the secondary hand, each had 70% reduction. Native drag transfers put two Glue and two Nails in each bag. After enabling Optimize through Settings, Condense completed four transfers with zero notes. The worn bag held all four Nails, and the held bag held all four Glue. Current job showed carried weight 3.74 both before and after, with estimated reduction 0.00. A repeated Condense finished with zero transfers and the same weight.

Evidence under `grouping-workshop-20261112/` includes the two before panes, `native-grouping-finished-unchanged-weight.png`, both after panes, and `native-grouping-repeat-noop.png`. The client package 3 and native host package share all 23 runtime file hashes. The first native database initialization was slow on the filesystem cache, so this run used the existing disposable `--memory-cache` server lane. Its normal permissions and checksum policy stayed enabled.

The verifier receipt `grouping-workshop-20261112/verify-release/report.json` passes 651 contracts in each of Lua 5.1 and installed Kahlua, plus native Store file I/O. Jobs now has 135 contracts. New cases cover protected grouping seeds, native clothing aliases, gradual consolidation of split stacks, equal-weight exchanges between full bags across Pause and Resume, repeated no-op runs, tiny reduction differences, and rejection of positive weight changes. Exact weight ranking is separate from the native capacity tolerance, and compound scores use a stable item order so temporary staging roundoff cannot qualify as an improvement. These boundary cases supplement the native grouping check; arbitrary bag mods, controller navigation, other operating systems, and globally optimal packing remain unqualified.

## 0.9.2 explicit matching label and busy quick actions

The matching loot companion now names its action as Smart Take Matching and measures the complete label with the native icon. A stock Linux Build 42.22.2 multiplayer footer showed the complete text beside its native peer and Move To Floor, without clipping at the tested default width. The icon, registry order and transfer behavior remain unchanged.

The reported exception was reproduced in an owned stock multiplayer session by clicking Smart Take All again while its first job was running. The old fallback tried to build the composer, then indexed an absent combo tooltip map in `onDestinationChanged`. Native `ISComboBox` stores explicit help on each option and provides `setToolTipMap` for default help. The former test double invented a map and mirrored option help into it, masking the native contract mismatch. The widget now uses the native default map, and destination changes update the inventory option's own help. Blocked quick previews use the runner-owned `canPreview` capability to show Current job with the refusal reason; other invalid requests still open the composer for adjustment, and settled cancellation still allows new work.

With the fixed package, a repeated Smart Take All click showed Current job and its explanation while the original twenty-Nail job finished twenty of twenty with zero notes. The composer opened through its actual Actions tab afterward. Selecting Matching item types displayed the all-carried source explanation through the native tooltip getter. No `onDestinationChanged` or attempted-index exception occurred in the fixed run. Evidence is under `smart-label-20261112/`, including `native-busy-click-current-job.png`, `native-composer-opens.png` and `native-composer-matching-tooltip.png`. The native host retained normal checksums; client code ran in the stock JVM without LuaBuddy or debug mode.

The whole build preceded native reproduction and fixed gameplay checks, then the updated tests ran. `smart-label-20261112/verify-release/report.json` passes 658 contracts in each of Lua 5.1 and installed Kahlua, plus native Store file I/O. Jobs has 136 cases, UI 87, and Widgets 19. New coverage uses native-shaped tooltip doubles, checks real option/default precedence, busy-action routing and original error preservation, invalid-source adjustment, and readiness across Pause, Resume, cancellation and bin review. All 23 runtime files agree across the native client/host, verified package, local installation and Workshop staging. The local home filesystem briefly filled during the fixture; obsolete disposable data was removed, and the final gameplay verification was rerun with working persistence. The reproduced Lua exception is distinct from native missing-player/container messages already present before the user's first recorded LootBox job; those messages are not causally attributed by this check.

## 0.9.3 rebuilt dropdown selections

A final caller review found that native combo `clear()` retains its selected ordinal. Rebuilding a shorter list could leave an invalid selection. The two owned rebuild paths now reset through native `setSelected(0)` before adding options. Destination restoration uses semantic data only within the same destination kind, preserving a valid `false` default without letting another kind's sentinel override a saved vehicle. Label targets restore by kind and object reference; a different or missing target falls back to the first available choice, or none for an empty pool. No native combo method is overridden.

The complete production build preceded an actual stock multiplayer UI check. Selecting Ammo, the third entry in a longer category-target list, then changing to the two-entry matching destination selected All nearby containers visibly. Selecting Displayed loot container and reselecting the same destination kind preserved Displayed. A bag context supplied two storage targets; selecting the second Small Backpack, refreshing the same kind, then switching to its single item-tag target kept valid selections and an enabled Save tags and Keep control. The source, client/host packages, verified release, local installation and Workshop staging agree on all 23 distribution files.

`dropdown-selection-20261112/verify-release/report.json` passes 665 contracts in each Lua 5.1 and installed Kahlua, plus native Store file I/O. UI has 94 cases. Added contracts cover list shrink/empty cases, same-kind and saved choices, valid false sentinels, resize/rebuild behavior, semantic label restoration after reorder, and the correct Save target. Native screenshots are `native-long-list-ammo-selected.png`, `native-short-matching-list-valid.png`, `native-matching-choice-preserved.png`, `native-second-storage-target.png`, `native-storage-choice-preserved.png`, and `native-single-item-target-valid.png`. These checks qualify the exercised stock Linux Build 42.22.2 UI paths, not arbitrary mod combinations or every layout. No installed game file changed; the separate native packet-identity investigation still needs server-side attribution.

## 0.9.4 compact Smart Take Matching

The Smart Take Matching footer now uses the native button factory’s complete-title measurement and padding. Removed the extra icon reservation and left alignment. Both Smart Take buttons use native text sizing; the icon-bearing ALL transfer companions keep their existing presentation. Executing the installed ISButton and container-handler Lua with deterministic 7-pixel glyphs and a 14-pixel font showed the old matching button at 171 pixels with 35 pixels after the title, and the fixed button at 143 pixels with 5 pixels on each side. Reused controls also resized correctly as font metrics grew and shrank. These measurements use explicit drawing/font adapters and are separate from actual game rendering.

An isolated stock Linux Build 42.22.2 multiplayer client rendered the full compact label in both a drawer and the ground footer. The native matching icon remained beside its companion, and inventory ALL companions retained their icons. Smart Take All recovered a dropped Chips item into carried storage; the ground emptied and the native job log reached finished. The host retained normal checksums and zero executable LootBox server/shared Lua, and the client used no debug flag or LuaBuddy adapter. Native screenshots and the package agreement are under `footer-spacing-20261112/`.

The stable-source `verify-release/report.json` passes all 665 contracts in both Lua 5.1 and installed Kahlua, plus native Store file I/O. The 29 matching cases cover object and floor footers, both Smart Take labels, compact widths, and reused controls changing font size. All 23 source, native client/host, verified package and locally installed files agree. Actual rendering qualifies the default-font Linux layout exercised here; larger-font geometry is covered through the installed native Lua proof.

## 0.9.5 distinct inventory matching labels

The inventory companions are Match Displayed and Match Nearby. Both use native title sizing and retain tooltips describing all carried containers, including nested bags. The existing native matching-transfer icons, callbacks, registration order, matching rules and protection behavior remain in place. Help, Settings and current documentation now use the visible labels.

A stock Linux Build 42.22.2 multiplayer client displayed both labels on one row at the default inventory width. Resizing the inventory narrower wrapped the nearby pair onto the next row, with both complete labels and their native peers visible. Hovering each control showed its correct displayed or nearby destination and all-carried source scope. The host retained normal checksums with no executable LootBox server/shared Lua, and the client ran without a debug flag or LuaBuddy adapter. Evidence is under `inventory-labels-20261113/`, including `native-both-labels.png`, `native-narrow-footer.png`, `native-displayed-tooltip.png` and `native-nearby-tooltip.png`.

The stable-source `verify-final/report.json` passes all 665 contracts in both Lua 5.1 and installed Kahlua, plus native Store file I/O. The matching contract checks distinct titles, compact geometry, and the same cached controls growing and shrinking with font metrics. The guide contract requires both visible labels while retaining the all-carried scope check. Installed native Lua with deterministic font adapters separately verified symmetric padding and resizing. All 23 source, client/host, verified-package and locally installed runtime files agree. Actual rendering qualifies the default-font Linux layouts exercised here; larger-font geometry has native Lua boundary coverage.

## 0.9.6 camera-independent amount capture and grid selection

Published 0.9.5 reproduced both reported failures. In an isolated ordinary Build 42.22.2 multiplayer client with NeatUI Inventory, its framework, AllInfo and AutoAll loaded from upstream files in place, confirming 3 of 10 carried Nails with Enter left zero selected rows. The same two-Bowl loot stack exposed Select amount at camera zoom 1 but lost it after one zoom-out step. Native logging showed the identical group and UI bounds while the scaled pointer changed from 942,234 to 1177,292, making capture refuse it. Installed JAR bytecode confirms those scaled getters multiply by world camera zoom, while native UI element coordinates use the raw getters. Capture now uses raw UI coordinates.

The selection path uses native item markers for exact references. Standard panes retain native expansion and restoration; the optional active-grid branch calls the existing view's opening and geometry APIs. No addon requirement, forced view, copied renderer or selection fallback was added. Native consumers execute the installed vanilla selection helpers with no NeatInventory global and the full installed grid-view module separately. They qualify exact Enter selection, native save/restore, whole-stack behavior, 100 of 120 with an unselected sentinel and restored global cap, and view-correct reveal scrolling.

Actual fixed Columns gameplay selected 60 of 80 carried Nails with Enter. The normal native Drop action received exactly 60 selected items and left 20 carried plus 60 on the ground. A final ordinary multiplayer replay opened the zoomed loot menu, typed and confirmed 2 of 10 floor Nails, showed two selected cells and passed exactly those two to the normal native Grab action. The result was 2 carried and 8 remaining on the ground. The world-scaled pointer in that final right-click was 1410,111, outside the loot UI's 672,46,395,220 bounds, while raw UI capture succeeded. Native screenshots and read-only probe logs are under `amount-selection-20261113/`.

A separate stock client loaded only LootBox, with no addon or probe code. Enter selected exactly 3 of 10 carried Nails without selecting the header; native Drop left 7 carried and 3 ground. Its zoomed loot menu exposed Select amount. The stock loot pickup step was interrupted before completion, so that native gameplay scope is separate from the vanilla consumer and completed Columns pickup proof. Its screenshots and source/client/host manifests are under `amount-selection-stock-20261113/`.

The stable-source `verify-delivery/report.json` passes all 668 contracts in each Lua 5.1 and installed Kahlua, plus native Store file I/O. The 38 selection cases include camera zoom independence in both panes, native marker restoration, optional grid opening, large selections and render-scoped reveal. All 23 final source, client/host, checked-package and locally installed runtime files agree. Screenshots `delivery-loot-two-selected.png`, `delivery-grab-two-menu.png` and `delivery-exact-pickup-finished.png` record the actual completed pickup; earlier baseline captures remain to show the failures.

## 0.9.7 repeated toolbar clicks

The old 0.9.6 package reproduced the reported behavior in an owned ordinary Build 42.22.2 multiplayer client. Double-clicking Smart Take All during a 40-Nails floor pickup opened Current job with the already-active-job refusal. Native ISButton sends double-clicks through the same press/release callback, so the fix changes job dispatch rather than mouse timing. Evidence is under `reclick-20261113/`, including `baseline-proof.json` and `baseline-double-click-opens-progress.png`.

The fixed native client used no NeatUI, LuaBuddy, debug flag, or executable LootBox server/shared Lua, with native multiplayer checksums enabled. The same double-click and an ordinary walk followed by a repeated click kept the game view open. Running stopped the pickup at 9 of 40 items. With a different cupboard displayed, clicking Condense resumed the original floor pickup quietly. Explicit F7 showed the same 40-item job continuing, and it finished 40 of 40 with zero notes. `native-proof.json`, `fixed-double-click-stays-in-game.png`, `fixed-walk-reclick-stays-in-game.png`, `fixed-cancelled-checkpoint.png`, `fixed-condense-resumes-quietly.png`, `fixed-same-forty-item-job-resumed.png`, and `fixed-job-result.png` record these paths. After completion, Smart Take Matching started a fresh 3-Nails pickup, stayed quiet on double-click and finished 3 of 3 with zero notes, recorded in `fixed-fresh-matching-job-quiet.png` and `fixed-fresh-three-item-job.png`. All 23 runtime files agree across the native client, server and verified package in `package-agreement.json`.

The installed native ISBaseObject, ISButton and ISInventoryWindowControlHandler sources also drove all seven LootBox toolbar controls through real single- and double-click dispatch with explicit framework, App and world adapters. The 0.9.6 consumer failed because a double-click opened a window. The fixed consumer passed in Lua 5.1 and installed Kahlua, including paused/cancelled checkpoint precedence, blocked checkpoint preservation and fresh work after completion. `native-button-report.json` records this boundary scope separately from gameplay.

The complete production build preceded new contracts. `verify-final/report.json` passes 680 contracts in each of Lua 5.1 and installed Kahlua, plus native Store file I/O, with stable source. Matching has 33 cases, UI 102, and Jobs 136. Coverage includes every toolbar variant before fresh scans, empty or changed displayed sources, rejected resumes, game pause, running and settling jobs, bin review, and recovery-blocked checkpoints even when new previews are allowed. Direct context-menu quick-action semantics and fresh-start review/progress preferences remain covered. A click during true pausing or cancelling cleanup stays quiet; a stopped checkpoint can resume once cleanup settles. Ordinary walking continues through the existing yield-and-retry path. The disposable Linux display launcher now uses Xvfb `-noreset`, after the old invocation reproduced a display reset that prevented GLFW initialization.

### Til Full portable lane

`tests/integration/til-full.lua` runs the real flow over the model of the game's queue, recipes and server replies in `tests/support/game.lua`, with amounts worked out by hand; `consume-menu` and `auto-needs` cover the menu rows and automatic intake. These are not native gameplay or multiplayer acceptance, nor proof of exact consumption timing.


## Delayed consumption and exact-stack regression (November 16, 2026)

A reported gameplay incident described consuming beyond fullness and then taking
unrelated food. The installed checkout was confirmed at `01d6cf9`. No matching
log entry established the entire reported sequence. Source inspection and
regressions independently identified two unsafe boundaries:

- The menu attached the entire inventory multi-selection to each native Eat/Drink
  submenu. It now freezes only the row/stack containing that submenu's native
  item, matching its source container and full type. Separate selected rows and
  unrelated containers cannot become implicit continuation candidates.
- Native `perform()` retires the client action, while `complete()` applies food
  nutrition, and multiplayer item/stat updates can arrive separately. A small
  need improvement alone previously allowed another action. The controller now
  requires the requested portion of the same item's raw food quantity or fluid
  filled ratio to be observed as consumed as well as the planned need reduction.
  Missing confirmation stops without dispatching more items.

The new controller delayed-food regression and menu mixed-selection regression
fail against the original modules and pass with the fixes. Seven controller
regressions cover delayed completion, partial progress, reversed item/stat packet
order, unrelated need improvement, delayed fluid progress, and intermediate stat updates. All 17 portable
Lua suites pass in an isolated Lua 5.1 runtime (Lupa's Lua 5.1), including 33
controller scenarios. This is source testing with explicit game-boundary doubles,
not a real inventory, multiplayer server, or live in-game acceptance claim.


Expanded-stack follow-up: regression coverage includes native flat selected-child
context shape, individual-only selection, same-source/type filtering, hunger and
thirst growth while consuming, and already-full no-op preserving unrelated jobs.

## Native acceptance for automatic supplies

For a release, replay these against the exact packaged files in a disposable save. Portable tests and the installed-interpreter lane are not live gameplay proof.

1. With all four switches off, approach a hunger/thirst threshold while carrying food and water. Only the game's ordinary auto-drink should act. Enable only **Drink from worn and held bottles by myself** (it needs the game's own Auto-Drink) and test a stock hydration backpack, belt-attached or worn canteen, and an ordinary main-inventory bottle. Record actual thirst, volume and queued action counts. A selected vessel alone does not count as a sip.
2. Test **Eat and drink carried supplies by myself** with food in the main inventory, a modded worn bag, and a bag inside that bag. Toggle **Also from bags inside bags** independently. A floor duplicate or dropped parent must never be selected. Repeat with a favorite, a Keep-protected item, mixed hazardous drink and unsafe raw food.
3. In SP, watch a nested pure-water bottle drunk with the game's own Drink action, which takes it out of its bag and puts it back. Try walking and starting another action meanwhile. No unrelated action or item may be lost.
4. With the can and regular opener in main, validate one stock opening action and only its own edible output. No knife opening with **Open cans with a blade if there is no opener** off. When enabled, remove the opener, provide an eligible sharp tool and adjacent legal surface; confirm the game owns injury/tool wear and no walk is queued. Never use a production save to test this.
5. In multiplayer confirm server-observed food/non-water beverage changes and no duplicate drink. For nested pure water require the same bottle ID and both a matching volume drop and thirst improvement. For cans verify ordinary safe and opted-in risky recipes on the server, exact can removed, and that the opened item is the one eaten next. Test interruption and delayed or missing acknowledgement. Do not claim server results from client logs alone.

## 0.9.16 active-container mouse input and scoped world picking

The native Mod Options tickbox is the only stored value for click focus. On stock single-container lists a displayed row already belongs to the active source. NeatUI keeps its own grid, selection, drag handling, section detection and Combined mode. The new hooks run on mouse gestures only; the normal stock selector remains responsible for access, exploration, the sidebar and selection notifications. Recycled buttons are rebound by physical container identity after native refresh. The synthetic fixture-menu scope supplies no world-scaled cursor pick, without changing the raw popup position or real world-menu dispatch.

Run the normal stable-source suite in Lua 5.1 and the installed Kahlua interpreter. For an additional installed-source slice run:

```sh
python3 tools/check-container-world-stock.py (removed in 0.10.0) --game "$PZ" --neat-views "$NEAT_VIEWS" --shelf-entry "$SHELF_ENTRY"
```

The latter exercises installed vanilla input, selector, selection, options and world-menu functions; native World Actions submenu pooling, nesting and callback dispatch; NeatUI's grid hit-tests, open stacks and input handlers; and Shelf Aware's original vehicle-first world subscriber. The stock water-source argument shape exercises promotion and the installed get-up action before calling the stock wash callback. Inventory objects, Java menu generation, rendering and networking at this boundary are doubles. This is not a real mouse/renderer or multiplayer gameplay claim. In a disposable client, separately check the active sidebar highlight and the normal item, mixed-stack, modifier, drag, crate and actual vehicle menus with the switch on and off.

## 0.9.21 mounted top-up on matching multiplayer hosts

The exact distributed package was verified on Project Zomboid 42.22.2 with an ordinary player and a stock dedicated host that advertised the same LootBox build and kept native checksums enabled. Two plain-water top-ups added 250 mL each, first into an empty dispenser and then into that partially filled dispenser. A same-server reconnect independently confirmed 500 mL remained mounted. No undeclared host, other fluid, larger pour, or server restart was qualified.

The exact 54 distribution files contain 50 client Lua scripts and no executable server/shared Lua. Its deterministic ZIP SHA-256 is `3e4ab62296b60b96f9e6b0ddd82b131b74b28f4c0d40c28e107d91bfff073952`. The 74 portable and installed-interpreter checks are separate from the private gameplay evidence.

## Interface rebuild, trace and engine repair (November 25, 2026)

`python3 tools/verify.py --game ...` passed 84 checks: 41 suites in Lua 5.1 and again in the installed 42.22.2 Kahlua, plus native store files. Suites for the replaced windows, menus and container bridge were replaced by `menus`, `object-menu`, `ui-actions`, `job-engine`, `pour-menu`, `consume-menu` and `log`.

Played in isolated 42.22.2 clients with mouse input:

| Path | Observed |
| --- | --- |
| Container icon and NeatUI title | Baseline threw `NullPointerException` in `ISContextMenuWrapper.getContextFromOption` and kept only global rows. Now: Rename, the appliance's Turn on and Settings, Disassemble of that object, then LootBox. Same in vanilla UI and on a multiplayer fridge. |
| Contextual menus | Item, stack, bag, loot item, floor, vehicle and trash can show only applicable rows; trash rows appear after a can is seen. |
| Room loot, takeover, set aside and resume | 39 items; a second job set the first aside and the strip resumed it. |
| Drink during a job | Job paused, Til Full restored thirst, the job continued by itself. |
| Single-player pour | 0.8 L moved exactly, one operation. |
| Room cleanup with reviews | 46 of 46, and 19 of 19 with plan and can reviews. |
| Multiplayer, ordinary player, no debug | Building loot, 22 of 22; no LootBox server code. |
| Windows | Every page in game and in the main menu; 1280x720, 1600x900 and 1920x1080 with small, 3x and 4x fonts; Escape closes. |

Not exercised: controller, split screen, real modded menus other than NeatUI, vehicle relocking and gear recovery in live multiplayer.

## Result finding, engine, packing and cleaning sweep (November 25, 2026)

`python3 tools/verify.py --game ...` passes every suite in Lua 5.1 and in the installed 42.22.2 Kahlua. `tests/support/game.lua` models the stock queue, the engine's action loop (including starting an action inside the call that queues it, and clearing the stack after a walk, run or aim), and a server that sends changes in order and then reports an action done. `til-full`, `dispenser` and `pouring` drive whole flows over it in both modes; `job-engine` drives whole jobs; Condense is compared with brute force.

Played on a disposable dedicated 42.22.2 server as an ordinary non-admin player. The first version (main at `db46ee6`) was played first: opening a can or refilling a dispenser was cancelled by one unrelated nail arriving meanwhile, and a ration that was drunk was reported as failed.

| Path, with a nail arriving mid-action where it matters | Observed |
| --- | --- |
| Open and eat: chili, beans, unlabelled can, stack of chili | Finished, right item, through a relay adding 90-150 ms each way and 1% loss |
| Dispenser: one source; two sources with a twin bottle already carried | 6 + 3.8 + 3 = 12.8 L on the server; the twin untouched |
| Dispenser after its source emptied, interrupted pour | Bottle back on its stand |
| Overloaded opening | Result found at the feet; the message that says so came afterwards and is covered by tests |
| Two bottles to the last drop | Two portions, confirmed by the need |
| Shelf bottles poured into and returned; main, worn bag and shelf bottles filled from a sink | All confirmed on the server |
| 60 nails and 6 planks from a shelf | 66 of 66; the nails in three actions |
| Table to dresser, both in reach | Straight across |
| Put away into labelled counter and wardrobe | One stop each |
| Condense | Bag filled to exactly 15 of 15; a second click moved nothing |
| Clean a room into an outdoor can | 23 of 23, one trip, can emptied |

Single player: open and eat, canned milk, sardines, refill (a ration was opened and the game auto-drank it; reporting that as done came afterwards). A paused game no longer uses up a step's time. After the review fixes to queue handling, opening, refilling and draining bottles were replayed on the server.

Not exercised live: controller, split screen, masks, automatic intake, vehicles, gear staging, huge buildings, other modded menus. A refitted dispenser may show a stale amount on a lagging client until the area reloads; the server's amount is right, and the stock actions do the same.

## Storage from start to finish (November 25, 2026)

`python3 tools/verify.py --game ...` passes every suite in Lua 5.1 and in the installed 42.22.2 Kahlua. New suites: `auto-put-away` (what counts as brought home, what stops it, vehicles, a new character, turning it off), `storage-view` (titles, icons, item tooltips with and without NeatUI and another tooltip mod, Show me), `storage-page` (the Storage page with the real picker). `job-engine` drives the ranking through whole jobs: kinds over where things lie, one item's own place, anything else, first and last, full places, carried bags, keys, kept kinds in rooms, bags and cans, `only` and `near`.

Played in isolated 42.22.2 clients, stock and NeatUI Inventory, single player and a disposable dedicated server as an ordinary player through a relay adding 60-90 ms each way:

| Path | Observed |
| --- | --- |
| Item menu: Belongs in Crate | One click labelled the crate for nails; the title read "Crate: Nails", the icon took the mark, the tooltip said "Goes to Crate" |
| Container icon menu: Label with the categories inside | Labelled for its two categories; the title and NeatUI's section header followed |
| Storage page | Typing a name and clicking the picker kept both; the name became the game's container name, also on the server; First, Last and Anything else saved |
| Show me | Homing arrow and outline; the outline stayed a moment on arrival |
| Put Away | 9 of 9 on the server into Drawer, Cupboard and Tool table; a kept hammer, the key ring and a key stayed |
| Automatic put-away | Walking 30 tiles away and back with new loot: after three still seconds only the new things went (canned beans, a saw, eight sheets to the catch-all filled last); moving stopped it |

Not exercised live: controller, split screen, a vehicle trip, crafting windows open during an automatic start, other tooltip mods.

## Places: which room, floor and building (November 28, 2026)

`python3 tools/verify.py --game ...` passes all 36 suites in Lua 5.1 and in the installed 42.22.2 Kahlua (72 checks). New: `places`, with 25 cases on explicit room-record, tile, stair and key-name doubles: two shops in one record, a wall not yet loaded, a basement record joined by its stairs, a flat over a shop with no way between, stair landings beside a sealed shop, a flight whose top is not sampled, two records divided by a wall, room numbers too long for Lua, a motel's outside units, shops with offices, naming by rooms, a whole-building kind and a zone, a mall's lone stockroom, open air over loaded ground, terraces and roofs, ground over a basement, a 20-floor 500-room tower read once, a record cut off at the room limit, and background reading that gives way each frame. `world`, `jobs`, `job-engine`, `survey` and `menus` cover the place-wide walking frontier, room and floor scopes refused outdoors, a room whose way in failed, a marked area with one blocked corner, and partly loaded room facts.

Played in an isolated 42.22.2 single-player debug world with the game sped up:

| Place | Observed |
| --- | --- |
| Fallas Lake gun store and garden store, one record | Gun Store: 1 floor, 4 rooms. Garden Store: 2 floors, 15 rooms. Take everything from the gun store moved what it could reach; the 291 items next door stayed. Its last 91 items are behind see-through cage walls (`WallNTrans`) the game's pathfinder cannot pass, reported per item |
| Hospital, 5 floors, 298 rooms | Take everything from the ground floor: 1,894 of 1,906 items from 425 containers, every one inside that floor's rooms; the rest are freezers the game wants opened first and three unreachable tiles |
| House and basement, two records | From the basement: Residence, 1 floor and a basement, 9 rooms; once its key-locked doors were opened, everything in both records was taken, 0 left |
| Military research facility, 2 floors and 17 basements, 276 rooms | Basement 17 is 27 rooms; its reachable part was taken. The cave and south halls cannot be walked to from the office wing even by the game's own pathfinder; the job now says so in 82 seconds instead of walking at the cave's 250 parts for over half an hour |
| Office tower, 28 floors, 563 rooms | Office, the same from the lobby; read once for the whole stack |
| Motel, 2 floors, 54 rooms, units reached from outside | Motel. Take everything walked outside between units and upstairs: 113 items from 34 containers, all in the motel; 39 behind upstairs doors still locked |
| Hotel, 5 floors, 304 rooms; shop block of a diner, pharmacy and grocery | Motel; the block is one building with no name of its own |
| A 999-tile roof terrace | The building here (Office): its 3-room booth |

Not exercised live: multiplayer (whether a client has the game's key-name lists), split screen, modded maps.

## Game windows, Escape and right-click (November 28, 2026)

`python3 tools/verify.py --game ...` passes all 37 suites in Lua 5.1 and in the installed 42.22.2 Kahlua (74 checks). New: `game-windows`, with 11 cases on doubles of the game's UI list, placement cursor, entity window registry, text box, Cancel Action, the player's `pressedCancelAction` and click handler; `app` gains the one-second Escape rule, its tick-poll path and recording before any session exists.

Causes, found in an isolated 42.22.2 single-player world before any change: Escape that closed the crafting window paused the running LootBox job; the extra presses reached the game's Cancel Action (bound to Escape by default) and stopped the current action; with the recipe search box focused, four Escapes left the window open and the box focused; the closing Escape itself force-stopped a walk in progress, and the action queued after it, through the player's raw Cancel Action check; and a right-click while walking or sprinting was dropped whenever the release picked a different tile from the press.

Played with the change, in the same kind of world:

| Case | Observed |
| --- | --- |
| Crafting window, LootBox job running, Escape four times | Window closed; job kept running; Cancel Action called three times and held back each time; 0 failed job steps |
| Crafting window, search box focused, one Escape | Window closed; box unfocused; no pause menu; job kept running; 0 failed steps |
| Walking 14 tiles with an action queued after it, crafting window, Escape four times | Walk and queued action kept going; Cancel Action held back three times (the walk later stopped at a blocked tile, as it does with no Escape) |
| A plain game action, crafting window, Escape three times | Action kept going; a lone Escape 1.5 s later cancelled it as the game intends |
| Building window, Build cursor, Escape three times | Cursor gone, then window closed; job kept running; 0 failed steps |
| Metal Bandsaw station window, search box Escape, then Escape three times | Window closed both times; job kept running; 0 failed steps |
| Escape option off, station search box focused, Escape twice | Window stayed open with the box focused, as in the game |
| Right-click on the world while walking, running, sprinting | 6 of 6 menus each, and later 4 of 4 each opened for the object under the cursor at the press; with the option off 4 of 6 walking and 1 of 6 sprinting |
| Right-click an inventory row while sprinting | 4 of 4, as before: the game already allowed it |

Presses more than a second apart are separate: a test tool that spaced them 1.05 s apart saw the later ones cancel, as intended.

Not exercised live: multiplayer, split screen, a controller.

## Spotted finds in the loot window (November 29, 2026)

`python3 tools/verify.py --game ...` passes all 37 suites in Lua 5.1 and in the installed 42.22.2 Kahlua, 76 checks with the native compile and file checks. New: `spotted`, with cases on doubles of the search manager, zone records, forage and transfer actions, action queue, menus and container lists: what is listed (spotted, recognised by marker or skill, still recorded, same floor, 20 tiles, nearest first), the list surviving search mode wiping its markers, copies that are not the game's items and carry its poison facts, one forage action per find with a walk there, a bag or the main inventory as target, a marker made again from the record, refused transfers into the list, the copies' menu, the container lists of crafting, the recipe tooltip and vehicles, split-screen players kept apart, follow-up actions that name a copy in any field left out (the radio's battery and headphone boxes, a list of items), a hotbar slot that picks a copy up instead of taking off what is there, a freshly made marker not counted as recognition, and in multiplayer a find let go a minute after the player leaves its zone, kept while they stand near it, and a new one listed again. Breaking the range or the refusal of transfers into the list fails the suite.

Found first in the game's sources and confirmed live: leaving search mode wipes every marker (`ISSearchManager:reset` clears the icons), while the zone records keep each find, a spotted one with its item list, and the manager keeps what was spotted, so a list built on the markers would be empty the moment search mode goes off.

Played in an isolated 42.22.2 single-player world; a disposable fixture only set the foraging level, the hour and called the game's own spotting on the nearest finds, then reported:

| Case | Observed |
| --- | --- |
| Three finds spotted, search mode off, markers wiped | The loot window showed a **Spotted** section below the floor, 2.15 / 50, with Aluminum Scrap (2), Nails (3) and Sharp Flint Flake; finds beyond 20 tiles were not listed |
| Double-click Sharp Flint Flake | Walked there, one `ISForageAction`, then 1 flake in the inventory and the row gone |
| Right-click Nails | Only **Pick up Nails** and **Pick up everything spotted**; food finds too offer nothing else |
| Pick up everything spotted, 7 items in 3 finds | Queue of walk and forage three times; 3 berries, 3 mushrooms and 1 flake arrived; the section disappeared when empty |
| Drag a stone from the section to the inventory | Walked there, picked up, 1 stone in the inventory |
| Transfer All in the inventory with the section selected; drag an inventory item onto it | Nothing moved and nothing was queued |
| The game's container list for crafting, every report | Never included the section |
| Right-click the section's icon | The section selected, no menu and no error (the game's own icon menu assumes a container on a tile) |
| Double-click Twigs (3) after the review fixes | Walked there, 3 twigs in the inventory |
| NeatUI Inventory 1.1.1 in another world | The section appeared in its combined view; its right-click gave the same two rows; double-click walked 16 tiles and picked up a magazine; shift-double-click on a leather jacket picked it up with only walk and forage queued, the game's wear action on the copy left out |

No errors from LootBox in the game log. Not exercised live: multiplayer, where the same `ISForageAction` goes to the server's `forageServer.onPickup` (which accepts within 30 tiles and keeps the find while the player stays near its zone), split screen and a controller.

## Optimization pass (November 30, 2026)

`python3 tools/verify.py --game ...` passes 76 of 76 checks. Measured in an isolated 42.22.2 single-player world with NeatUI Inventory 1.1.1 and a disposable profiler mod that timed every LootBox event handler, every game function LootBox replaces and, for attribution, every function of its modules (millisecond clock, so single calls under 1 ms count as 0 or 1):

| Case | Before | After |
| --- | --- | --- |
| Standing still, both windows open | 0.25 ms of LootBox per frame | unchanged; nothing worth taking out |
| Transfer All of 91 carried items to the floor, 45 s | 1.38 ms per frame; Smart Take's visibility check described every item of the open containers, 3.7 ms per check | 0.87 ms per frame (-37%); worst call 4 ms |
| Log writing during jobs | a file open, append and close every second, single calls up to 98 ms | every 10 s, at 1500 lines, at once for warnings and errors, and when the game saves |
| Room graph upkeep | 0.08 ms every frame | skipped while the player stays on one tile once the graph is ready |

Changes: Smart Take All and Smart Take Matching decide whether to show by stopping at the first item they would take (`World:smartLootAny`), by the same rules as the full list, and refuse as it does when the game cannot read a container; job status is read once per tick; the job strip works out its text ten times a second instead of every frame (at once after a click or a change of size); the Spotted list redraws the loot window when the finds in range change, because not every inventory window rebuilds its list as the player walks (asked once per set of finds). The job strip change was not measured live, since the jobs in the test world ended before the strip showed.

Unchanged by choice: a detailed-log line costs about 1.5 of the 2.5 ms of each job step, but steps come about once a second; saving a remembered setup when a job starts can take 75 ms of disk time once per click; a failure of the game's own item ordering is not foreseen by the Smart Take check, so the button shows and its click names the failure. Lines written while leaving a world still go to the next session's file, as before.

## Spotted finds get the game's own item menu (November 30, 2026)

`python3 tools/verify.py --game ...` passes 76 of 76 checks; `spotted` has 34 cases, now including: the game's rows kept under the two pick-up rows with submenus, rows naming the list removed; a game row picking the find up first and then acting on the real items, a repeated first stack item included; a list argument copied with the real item; a row that keeps its item to itself chosen again on the game's menu for the real item, and waiting while another menu is open; a cancelled pick-up never stood in for by another item of its kind; a refresh between two pick-ups; in single player the find's own item chosen over another of its kind that arrived first; in multiplayer two waiting rows never given the same new item; a menu the game cannot build on copies still offering the pick-up rows; a find dropped for being too heavy still counting; a row that never got picked up, or could not be chosen again within 30 s, said so on screen; a find behind a wall reached from a free side, or the player told it cannot be. Forcing type-only matching in single player fails the suite.

Played in an isolated 42.22.2 single-player world with NeatUI Inventory 1.1.1:

| Case | Observed |
| --- | --- |
| Right-click grapes, a ladybug, garlic, a caterpillar | Pick up, Pick up everything spotted (when more than one find), then the game's Eat with its portions, Grab, Place Item, More and LootBox's own rows |
| Right-click scrap metal; a stack of 5 twigs from 2 finds | Equip Primary, Equip Secondary, Craft; Grab one/half/all, Place One/Half/All and Select amount for the stack |
| Eat 1/2 on grapes | Walked there, forage pick-up, then the game's eat action: the bunch in the inventory shows Hunger -6 of the item's -15 |
| Eat All on a caterpillar and on garlic | Walk, forage pick-up, `ISEatFoodAction` on the picked-up item; gone from the list and the inventory |
| Keep, only these 5, on the twigs stack | Both finds picked up, then LootBox kept the 5 real twigs in the main inventory |
| Scrap metal across a wall from a free tile | Nothing happened, by double-click too: the walk stopped on the wrong side and the forage action refused. The change (walk to an open side, or say the find cannot be reached) is covered by the suite and was not retried live |

No LootBox errors in the game log. Not exercised live: multiplayer, controller.

## Spotted rows pick up only what they touch (November 30, 2026)

`python3 tools/verify.py --game ...` passes 76 of 76 checks; `spotted` has 44 cases. New or changed: Grab one on a stack from two finds picks up the first find only and nothing more happens; Eat picks up only the find of the item it eats; a row acting on every item picks up every find; a follow-up after a move, a hotbar attach and a row that keeps its item to itself (LootBox's Keep, a closure that reads it) happen on the real item once picked up; what else a row queues happens once (a mask taken off for eating is taken off once, after the pick-up); a placing cursor opened on a copy is dropped and opened again with the real item; a row that changes nothing that can be seen (the game's Mark unwanted, for the whole kind) is done on the copies; a row made for copies (Select amount) is left to; a window opened on a copy (caught as it is added, since the game shows it a frame later) is closed and opened again on the real item; a cursor from a submenu row that is gone once the item is carried still opens with the real item; an action holding a fluid container wrapper of a copy waits for the real item; LootBox's own rows about one item are done directly on the real item; the game's own put-back after eating no longer fails on what stands in for a moved copy.

Played in an isolated 42.22.2 single-player world without NeatUI (only LootBox and the spotting fixture):

| Case | Observed |
| --- | --- |
| Large branch: Equip in Both Hands | Walked there, picked up, equipped |
| Mushrooms (2, one find): Select amount, then Eat All on the one selected | The game's amount prompt opened at once with no pick-up; then the find was picked up and one mushroom eaten, one left |
| Cockroach: Eat All | Walk, pick-up, the game's eat action; no error (the first run had exposed the put-back failure, fixed since) |
| Animal bone: Keep, only this one | Picked up, then the real bone in the main inventory kept |
| Butter knife: Place Item | No cursor while walking; after the pick-up the game's placing cursor with the real knife; placed on the ground |
| Tree branches (2, one find): Grab one | One forage action; the find gives 2 branches, both came, as the game gives a find whole |
| Potato: More > Set Unwanted | Applied to the kind with no pick-up; the row then read Unset Unwanted |
| Berries (3): LootBox > Pick up when looting > Only these 3 | Picked up and marked; the marks came off once carried, as the loot list does |

No LootBox errors in the game log after the fix. Not exercised live: multiplayer, controller.

## Item card (November 30, 2026)

`python3 tools/verify.py --game ...` passes every check in Lua 5.1 and Kahlua; the new `item-card` suite has 25 cases, each expected number worked out by hand from the game method it names: an axe against the bat in hand (hit power with skill, Strength and crit, crit chance, hits to fell a tree and break a door, wear, hits until broken, swing speed), the -1 start of `getWeaponLevel`, a heavy two-hander's swing, the sandbox's zombie toughness, reload straps by ammo kind, guns that cannot jam, tree hits only for the ChopTree tag and faster for an Axe Man, held items not compared, Shift unfolding, a gun's hit chance, crit, jam, sight range, reach and rounds, a gun naming its rounds through its magazine and every part it takes with the ones on marked and each of those naming the guns (hidden scripts left out, "Fits your" for the held gun), body-part protection with the layers kept and without what comes off (capped at 100, a pair showing its weaker side, a part only the old item covered showing the loss), a place that holds several, a bag against the bag on the back and its run speed as it fills (from its script text), held torches and tape not compared, food freshness at room temperature, in a powered fridge and frozen, skill books, fishing rods and bait, seeds shown only when the game would tell (through the card), a value too wide for its column written under its name, a torch's hours and beam, the card's placement right of the tooltip, above it at the screen's right edge, else to its left, and on screen, a card taller than the screen in columns, the cache, and no card for weight alone.

Played in an isolated 42.22.2 single-player world, with a fixture giving 33 kinds of item and logging every card, first without NeatUI, then with NeatUI Framework and Inventory:

| Case | Observed |
| --- | --- |
| Firefighter Axe with a Baseball Bat in hand | Card beside the tooltip: +343% damage, 30 fewer hits to break a door, +60% hits left; tree hits 5 (largest 16); the bat's outline on the damage bar |
| Shift held on the axe | Targets per swing and Knockdown, folded before, shown |
| M9 Pistol | Fires 9x19mm Round from a M9 Magazine; Takes Gun Light, Laser Sight, Tritium Pistol Sights |
| M9 Magazine, 5.56 rounds, x4 Scope, Recoil Pad | Each names the guns it fits (the scope seven rifles) |
| Bulletproof vest, padded jacket | Bite / scratch per covered part now and with it on; the jacket against the visor it takes off |
| Books, apple, worm, torch, walkie-talkie, rod, bags | Too-hard note on Aiming III; stale in 5 days; bait used up on 95% of catches; light lasts 27.7 h, beam 120 degrees; battery 4.6 days; line, hook and bait; capacity and weight on you |
| NeatUI | The same card beside NeatUI's tooltip |
| After review fixes | ALICE pack run speed x0.94 and schoolbag x0.97, read from their scripts; sledgehammer swing x1.17 with the heavy bonus; no tree row on what cannot chop |

A Claude review and a GPT review found 18 issues, fixed above. The link index took 24 to 75 ms once at game start; a card took about 3 ms and is made again at most every half second. No LootBox errors in the game logs. Not exercised live: multiplayer, controller, a screen too short for a card (covered by the suite).

## Item card detail and colour (November 30, 2026)

`python3 tools/verify.py --game ...` passes all 78 checks in Lua 5.1 and Kahlua; the `item-card` suite has 34 cases, each expected number worked out by hand from the game method it names. The new ones: a hammer's handle and head (condition, wear per hit and hits each, the head's bar amber at 3 of 10), "Always" for a weapon that always knocks down and the 10% floor for a dull blade, arm strain per hit from `addCombatMuscleStrain` (one-handed, two-handed with skill and a strain modifier, and none when the sandbox turns it off), aim and recoil in seconds, "No magazine" in red and rounds per load compared rather than rounds loaded, fire mode, a scope against the scope in its slot on the gun in hand and against nothing in an empty slot, part changes summarised as amounts, lists one to a line with the held gun first and a long one trimmed until Shift (drawn on the card), weight off you with what it weighs attached or equipped, a torch's hours as a clock and its uses bar amber, "+8 pellets" rather than a share, and food and part values coloured by whether they help.

Played in an isolated 42.22.2 single-player world, with a fixture giving the items from the user's comparison screenshots and setting them up as shown there (a butterfly knife at 80% sharpness, a club hammer at 8/10 handle and 9/10 head, a dull steak knife, a torch at 77 uses, an M16 with a red dot and no magazine in hand), first with NeatUI Framework and Inventory, then without:

| Case | Observed |
| --- | --- |
| Sledgehammer swung in the world | The card predicted 3.75921 arm stiffness a hit; the swing added 3.75921 to the right hand |
| Club Hammer | Handle Condition 8/10, handle wear 4%, 200 hits; Head Condition 9/10, head wear 2%, 450 hits; both bars green |
| Sledgehammer, steak knife | Critical chance Always, in green; the dull knife 10%, its sharpness bar red |
| M16 in hand, no magazine | Fire mode Full Auto (or Single); Ammo "Need Magazine to operate." (the game's own words) in red; rounds per load 30; aiming time 0.87 s, recoil 0.43 s; Takes with Red Dot Sight (on) first in green |
| Double Barrel Shotgun against the M16 | -1% jam chance, +8 pellets, -15 tiles range; Ammo 0/2 in amber with no delta; rounds per load 2 (-28) |
| x4 Scope with the M16 in hand | vs Red Dot Sight on your M16 Assault Rifle; +0.58 s aiming time, +6 tiles close sight range, +0.2 weight; aiming time +0.29 s in the same seconds as the rifle's 0.87 s; sight range +16 tiles (+6 tiles) in green |
| Shotgun shells | Fits five shotguns, one to a line |
| Torch | Light lasts 12h 50m; uses bar blended between the player's bad and good colours, as the game's own Remaining bar beside it; Encumbrance 0.5 (0.15 equipped) |
| Club Hammer, second pass | Swing Bat (the game's name for its swing); handle and head bars in the player's good colour |
| Vanilla tooltip | The same card beside the game's own tooltip |

A Claude review and a GPT review found 11 issues, all fixed above with cases: a long list now goes on in the next column line by line and a long name wraps instead of being cut; arm strain counts a two-handed weapon held in one hand as the game does and uses its own `muscleStrainMod`; a part held in the other hand is still set against the one fitted; a part's aim and recoil read in seconds; swing type added; the game's own words for fire mode, no magazine, equipped and unattached; wear bars blended in the player's own good and bad colours as the game blends its bars; the weight note only on what the game notes it for; compared bars keep their green and red; a change written under its name keeps its delta; under a minute no longer reads "0 min". No LootBox errors in the four game logs. Not exercised live: multiplayer, controller, a hotbar-attached item's weight (covered by the suite).

## Optimization pass (December 1, 2026)

Thirteen GPT-6.2-Astra agents each took a disjoint set of modules and made repeated passes over the work they do each frame, tick, hover or item scanned: fewer calls into Java inside loops, fewer tables and strings made per frame, scans that stop early or are skipped when nothing changed, and caches only where something invalidates them. Each pass ran the verifier before its commit. The areas: item card (stats classified once per item, comparison values without temporary rows, formula, slot and link reads), native actions and items (snapshots and queue checks skipped while nothing changed, ID lookups within the traversal budget, narrower recipe, opener, result and vessel searches), spotted finds (empty queues skipped, forage zones read once per scan, no re-sort of unchanged finds), places and storage (no answer keys or repeated square reads while warming, shared walls counted without walking settled edges, fewer item descriptions), menus and dispenser, condensing and packing, upkeep (intake safety checks, carried bag scores, recovery, menu fact counts, action and player polling), pouring (vessels read from the holder they are in, square checks shared, display and return lookups skipped while polling), the world, jobs, the app and log, and the UI kit.

`python3 tools/verify.py --game ...` passes all 78 checks in Lua 5.1 and Kahlua, with about 20 new cases for the paths that changed. Played in the isolated 42.22.2 world from the item card run: the save loads with no LootBox errors, a fixture builds 80 item cards without error, the club hammer and shotgun cards draw as before, and the item menu and Condense work. A side-by-side card dump against main was not taken: the game's 2 GB heap ran out loading that world on the busy host, for main and the new build alike.

An Opus review found no bug and six smaller points, fixed: the empty-table check and a menu's parameter list keep their plain loops, the trash job's check for a bag holding items outside the selection runs for every record again rather than relying on its caller, the catalog and survey keep their old code since they run rarely, and a test checks the checklist that results rather than how many saves made it. A GPT-6.2-Sol review after its usage limit reset found no regression in this change or the v0.10.9 release and two nits: an item lookup asked the game to search empty carried bags, fixed in #71, and a one-type item menu builds the carried-type index the container menus reuse, kept. It also noticed that the bag-inside-itself test never reached the loop; #71 keeps that bag carried and checks it is read once. Not exercised live: multiplayer, controller.

## Escape closes right-click menus (December 2, 2026)

`python3 tools/verify.py --game ...` passes all 78 checks in Lua 5.1 and Kahlua. `game-windows` has 21 cases, ten of them new: they send keys the way `GameKeyboard.update` does, press and release apart, with a window under the menu, an empty menu, a rebound pause menu key, an Escape held before the menu opened, a placement cursor, the option turned off during play, another mod's menu key handlers and a menu another mod already made ask for keys, kept asking with the option off, and a rebound key shared by the pause menu and Cancel Action, held after closing a menu. The test menus keep want-key-events on their Java side as the game's do, since the game clears the Lua field once a menu has one. `app` adds a hold that outlasts the one-second grace and ends on release or when leaving the world. Removing any of the key eat, the empty-menu, this-frame, placement or option checks, or setting or clearing the hold, fails a case. That the hold is cleared from `OnTickEvenPaused`, which the game fires every frame even while paused, is read from the game's code, not tested.

Played in the isolated 42.22.2 world from the item card run with a new character: on 1ed9baa a world right-click menu with its LootBox submenu open closed on Escape, with no pause menu, and the next Escape opened the pause menu as usual, as af1ca97 did with a Disassemble submenu. The last change, ignoring the press on the tick after typing ends, touches only LootBox's own Escape poll and was not played. The LootBox log had no errors. Not exercised live: an empty menu, a placement cursor, a held Escape during a walk, a rebound pause key, controllers, split screen and multiplayer.

Two Opus reviews and two GPT-6.2-Sol reviews shaped the change: an empty menu the game leaves showing off screen keeps Escape for the game; only a press made this frame counts, so the release of an Escape held before the menu opened still reaches the pause menu; a placement cursor keeps the game's Escape; a held Escape stays spent for walks until it is released, even while paused; and the option off stops menus asking for keys. While a text box such as chat has focus, Escape is the box's, as in the base game. The hold and LootBox's own Escape poll read the raw key (`GameKeyboard.isKeyDownRaw`), because the ordinary read says up while a text box has focus; the poll ignores a press made while typing, or on the tick after it, since Escape in a box also takes the box's focus away before the tick runs, so an Escape typed into a box never pauses a job or makes the next real one count as spent.

## Item card in crafting windows (December 3, 2026)

The user's multiplayer client logged bursts of `expected argument of type int, got IsoPlayer` from `ItemCard.lua:224`: 55 on December 1 at 23:46 (`2026-12-01_22-39_DebugLog.txt`) and 20 on December 3 from 00:59:58 to 01:06:04 (`2026-12-02_17-02_DebugLog.txt`), each caught by LootBox's guard, so the card was not drawn for that tooltip. The tooltip's owner names its player differently by window: inventory panes keep the number in `player`, the hotbar and equipped-item panel in `playerNum`, the crafting window's item list (`ISCraftInventoryPanel`), fluid bars and trading keep the player object in `player`, and AllInfo's crafting output gives an image with no player at all. LootBox read `owner.player` as a number. It now takes a number from either field, asks a player object for its number, or uses the character the game's tooltip was given, falling back to the first player. `storage-view` covers each form; the old reading fails it. Played in the isolated 42.22.2 world on f39ca23: hovering a Club Hammer in the crafting window's Available Ingredients list, whose owner keeps the player object, drew the full item card with no error in the log. The errors between December 2 02:00 and 02:05 (`2026-12-01_22-39_DebugLog.txt`) came from Second Nature (`BagPark.lua:346`), not LootBox, as do those after 01:07:20 on December 3 (`BagPark.lua:191`).

## Item card against the user's mods (December 3, 2026)

The user's Reloading Volume 3 card lacked the reading speed, Pinyo's Shelf Aware line and read its time as 3 min where the tooltip said 2 minutes. Of the 26 mods in the user's load order, six draw item tooltip lines: AllInfo, Pinyo's Shelf Aware, NutritionHelper, Second Nature, LootSense Storage and NeatUI Inventory. GPT-6.2 agents read the game's tooltip code (`InventoryItem.DoTooltip` and each item kind's `DoTooltip`, `Food.getName`, `FluidUtil`, `ISToolTipInv`, `ISInventoryPane`) and each of those mods line by line, listed every line they can draw by item kind, and compared each against the card; Sonnet 5.5 and GPT-6.2 reviewed every round of fixes until a round came back clean of real bugs. The card gained every line the game draws for reading, food, fluids and medicine, weapons, ammunition and parts, wearables and bags, and the rest (power, fishing, seeds, animals, media, keys, maps), written as the game writes them: durations in whole minutes counted down and in days and whole hours from a day on, percentages under ten to two places, and fluid amounts to the places `FluidUtil` picks for the larger number (whole millilitres under a litre, the unit as translated).

That first round also read those mods' own Lua tables, options and text keys, and showed a row only while its mod was active and its switch on. The user's review ("just make sure it's built right, SSOT, generically fixed instead of hard coding another mod or creating a link where there doesnt need to be one") led to taking all of it out. The card now reads only the game: it names no other mod, asks which mods are active, or reads a mod's globals or translation keys, and one rule serves each kind of value whatever a mod's option says.

What moved to LootBox's own rows, worked out from the item, the character and the game's scripts, shown whatever mods are installed, in LootBox's wording and formats and compared as any other row is: a weapon's base critical chance, speed against an untrained one, the arm strain with both hands and how far it can be sharpened; a gun's base hit chance and critical chance; a plain pair of shoes' stomp power, a mask filter's charge and how long it lasts worn, and a pillow's rest bonus; the width of a light with no cone, which reads all round; a drink's effects per fill, its intoxication and poison; the dose time, delay and effect of each medicine, and a beta blocker's cut to incoming panic (0.30, or 0.15 above 10 intoxication, as `BodyDamage.JustTookPill` calls `BetaBlockers`), which follow the game's own per-type rules and compare `getType()` as it does; reading speed, and for recorded media the lines heard, the experience and the recipes still to learn, and the skills the tape teaches (from every line's codes, read as `ISRadioInteractions` reads them, with `tonumber`) once no experience is left to list; a rod's tension, what it breaks into, the tugs left in its fitted line from the line's live condition and the bites of its fitted hook, written as a multiplier; and what a bait attracts in a trap, which `ISTrapMenu` offers only for food that is not cooked, has nothing added and is not a drink. The conditions each of those followed in a mod (a switch, a hardware reading of a spent light, a dose time in another clock) are gone with it.

Where such a row would repeat or contradict what the game already gives, only the game's row stays: the crit chance beside the game's; a gun's condition loss counting Maintenance beside the game's roll for a shot; a spent light's reach and brightness; a weapon type beside the game's own skill row (`getPerk`, which names Long Blade where the script's categories name Spear); a clip size beside the ammunition the game loads by `getMaxAmmo` (a 7-round `Base.45Clip` read "4 / 15" from the gun's `ClipSize`); a fuel potential beside "Burns for", which is `ISCampingMenu.getFuelDurationForItem` (Graph Paper is 1.5 minutes by weight, not its 5 minute table value); a gun's base range and noise beside "Your range" and "Heard from outdoors"; a drainable's "Uses left" beside "Remaining", the one fraction the game's tooltip draws; a caffeine tablet's generic fatigue row beside its dose row, which halves it above 10 intoxication as `JustTookPill` does; "Teaches" beside "Base XP left", which name the same skills; a loose line or hook's wear and bites beside the "On a rod" line; the raw swing animation id beside nothing, so only the game's debug row stays; a list of the three best species for a bait, which left out the game's habitat, skill-size and reel limits (an alligator gar for a Fishing 0 survivor) and sat beside "Cooked, no longer fishing bait"; the prose list of what each pill does; and the second timers and food forecasts a mod measures beside the game's own. The first round's note that the bait rows were read from a mod's own tables was wrong: the habitat lines read the game's `Fishing` tables. The card still leaves bait by habitat off, but not because a mod owns it: it needs the game's habitat, size and reel rules, and the game's own tooltip does not show it. Where the game and a mod disagree the game wins: nutrition and a seed's growth show only when the game would show them (a readable label or a nutritionist, Farming 6 or the season recipe), a worn garment's insulation, wind and water ratings and its condition follow the game's tooltip rules, a charge hidden by `HIDE_REMAINING` stays hidden, burnt food carries no age word as `Food.getName` writes it, tainted water guidance is the game's (`hasMetal` picks the microwave text), and a cooking estimate counts at the appliance's heat without a warm-up allowance. A light's hours are the game's two drains (`DrainableComboItem.update`, read with javap), each only if its flag is set: a use every ten game minutes in a hand or attached (`UseWhileEquipped`), and a use every `ticksPerEquipUse` ticks, in a hand or not (`UseWhileUnequipped`), a tick being 0.8 of the day's minutes of a game minute. So a torch reads by the first, a lit candle (`UseWhileUnequipped`) by both, and a light with neither spends nothing and gives no time; nothing without a light says how long it lasts. Other held things (a torch, tape, food) are not set against each other, as before.

One rule serves each kind of value. Percentages follow the rule main documented for small ones: whole from 10%, up to two places trimmed under it, a zero never signed, and a change written by the same rule on its own size, with a change that rounds to nothing shown as none. Where the card deliberately mirrors the game's tooltip it keeps the game's format instead: garment bite, scratch and bullet ratings truncate to whole numbers, the debug fluid alcohol by volume cuts to a whole number, and a fluid holds line is written as `FluidUtil` writes it ("0 / 20 L"). A count over its capacity reads "8/15" (so do Bloody, Dirty and Wet, and "Lines heard" reads "1/2"), tiles go through the one number format (best range too), every duration is the card's clock (under a minute "< 1 min", from a day days and whole hours, the day cutoff owned in one place for hours and minutes alike, so a 25 hour filter reads "1d 1h"), a fitted and a loose line count their tugs with one helper that subtracts the wear as `FishingRod:damageLine` does (a new line at 0.2 / 15 a tug is still above 0 after 75 and gone on the 76th; one at 62.5% has 47), and a hook's bites read through the shared multiplier format. A row whose two values are written the same by its unit format has no change and counts as unchanged for folding; a row whose text reads the item (a damage range, a sight range) is judged on its numbers, so a weapon's damage and range keep their changes.

Off the card, because only a mod knows them: its settings and thresholds, its diet goals and forecasts of weight and energy, its ownership of an item, its tags and container labels, the source line of a combined inventory view, its reading marks, its nutrition levels and its own bait habitat lines. Each mod draws those in its own tooltip lines, which sit in the tooltip beside the card, so the user loses none of them.

The card is also placed and sized better. It tries right of the tooltip, then above, left and below, clear of the tooltip and of any box another mod draws beside it, which are measured against the tooltip's final size; LootBox's storage lines go past those boxes too. It never runs past the screen's width or height, and its foot says how many lines did not fit. A long name wraps inside the card. When a mod later wraps the tooltip and draws it whole, returning early, LootBox wraps the tooltip again outermost on the first tick of the game, so the card still shows. A new stack weight refreshes the card at once. Masks name their fitted filter without the game's `getItemNameFromFullType` throwing on a type with no module, which the user's game logged for `GasmaskFilter`.

Not on the card, because the Lua API has no reading for them: a durability material's hit points, and an animal's hidden fields outside debug mode. Kept on purpose: a recorded tape keeps its "Teaches" row when fully heard; a crafting output image another mod draws shows a different candidate each moment, and the card follows the item the tooltip shows; the bag preview is not paged, since the game shows fewer lines and the card says how many it hid; a plain item gets no card for its stack weight alone; the best and risky planting months, which belong to the game's sow action tooltip rather than the seed's, are not on it. A fishing rod keeps the card's rod rows and gets none of the combat rows.

`python3 tools/verify.py --game ...` passes all 95 checks in Lua 5.1 and Kahlua (the third round's evidence is `decouple3-0946` under `~/.local/state/app-verification/LootBox/`). `item-card-independence` builds the card model, its comparison and the lines it draws for nineteen items (food, bait, axe, gun, jacket, shoes, torch, lantern, radio, drink, book, two recorded tapes, bag, gun part, magazine, seed, rod, pills) with the six mods' globals stubbed present and active and every option on, and again with none of them, and requires the same card. Each environment is installed before the card's modules are loaded, and they are loaded afresh for each, so a read made when a module loads is caught; a mod's text keys answer only while that mod is present, so a lookup of one differs; every global the card reads that the suite has not defined must be on a short list of game globals, so a seventh mod's is caught without being named; and each card must have the rows its double calls for (reading speed included), so a row that fails alike in both builds cannot pass. It fails on the build before the first change, and a mutation reading a mod's global at module load, a seventh mod's global, a mod's text key, or a broken reading speed each fails it on this one. The verifier's `card-names-no-mod` check requires that the card's modules name none of the six mods, and name NeatUI or its tables only inside the tooltip hook in `StorageView`, whose first and last lines are held to the same rule as the rest of the file. The game was not launched for this change, so the replay of the earlier build in the isolated 42.22.2 world has not been repeated on this one.
