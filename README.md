# LootBox

LootBox is a standalone Project Zomboid Build 42 client mod for looting, putting things away, hauling and cleaning up, with categories of your own, labelled storage and one-click jobs.

It runs entirely on the client through the game's own actions. There is no server script, command channel or helper mod. A host may distribute it through the ordinary mod list; server permissions, locks, safehouses and capacity always apply. See [verification](docs/verification.md) for what has been tested.

## Install locally

Subscribe to [LootBox on Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3838652822), or install the local package. The Workshop ID is `3838652822`, and the mod ID is `LootBox`.

Extract the built `LootBox-<version>.zip` package. Copy its `Contents/mods/LootBox` directory into your game's local `Zomboid/mods` directory and enable LootBox in the game's Mods menu. Preserve both the `42` and `common` directories. Existing saves and multiplayer servers have their own mod selections. No helper mod or development tools are required to play.

For a development build, use Python 3.10 or later and Lua 5.1.

```sh
python3 tools/build.py
```

The archive is `dist/LootBox-<version>.zip`. `dist/manifest.json` records its file hashes. The build does not download game files or alter a running game. After updating, reconnect or restart to load the new Lua environment. Workshop listing metadata and the preview are kept in `workshop/`; release uploads use the shared SteamWorkshopPublisher.

## How it works

Right-click an item, a container, a container's icon or title, a vehicle, or the ground indoors. LootBox appears as one entry and only when there is something useful to do there: no disabled rows, no settings or help entries, nothing about trash before a trash can is known, nothing about putting away before storage is labelled. One choice is a single row; several become a submenu.

| You right-click | You can get |
| --- | --- |
| An item | All of that type, of its category, or of one of your categories: put in the open container, put away, haul, drop, throw away, or take. Then **Belongs here** (one click: every one of its kind goes in the container it lies in, or the open one), **Where it goes** (any of your storage, for its kind, its category or only this one, with Show me), **Pick up when looting** and **Keep** (each for every one of its kind or only this one), and **Categories**. |
| A container, its icon, its NeatUI title or its empty space | The object's original options (for example Turn on, Settings, Disassemble), then **Take everything**, **Take my loot list**, **Take what I already carry**, **Move contents**, **Put in**, **Throw away contents**, and **Belongs here**: its labels, labelling it with the categories or the exact items inside, anything else, when to fill it, and copy, paste and clear. |
| A vehicle | **Load**, **My vehicle**, and the compartments you can reach. |
| The ground | **Around here**: within reach, this room, this floor, this building, or an area you mark. |
| The ground, while a job runs | **Job: ...** with Pause, Resume, Stop and Show progress. |

A room, floor or building is what you can walk through from where you stand, read from the game's own map: two shops that share one of the game's building records are two buildings, a house and its basement are one, and a hospital or a research facility is all its floors. Each row says how big the place is and is offered only when it is larger than the one before; on a terrace or balcony it is **The building here**, on a roof **The building below**. Buildings are named by their rooms as the game names their keys, such as Hospital, Gun Store, Motel or Residence.

Choosing an action starts it at once. A strip appears when a job takes a while or needs you. It can be dragged, hidden, and clicked open for notes. Press the job key (**F7**, rebindable) to bring it back, or to open the planner when nothing is running.

Starting a new job sets the current one aside; the strip offers to resume it afterwards. Planning or a click with nothing to do never disturbs a running job. Eating, drinking and pouring pause the job and it carries on by itself. Aiming, fighting, running and Escape pause it until you press Resume. Escape that closes a window, menu, text box or building cursor does not, nor does Escape pressed again within a second of that.

## The window

Open it with the job key, from **Around here > Plan a job**, or from **Options > Mods > LootBox**.

- **Plan a job:** choose what, from where and to where. The list below shows what would move, what stays and why. Presets save the whole job and then appear in right-click menus where they fit.
- **Loot list:** categories and items to pick up whenever you loot.
- **Categories:** groups of items, game categories and your other categories. Deleting one removes it wherever it was used.
- **Storage:** every container you labelled or named, open or out of sight: its name, what belongs in it (categories and items), whether it takes anything else, when to fill it, and **Show me**, which points the way.
- **Settings:** each switch applies as soon as you click it.
- **Help:** short walkthroughs.

## Inventory buttons

**Put Away** puts what you carry into its labelled storage nearby; see [Storage](#storage). **Smart Take All** and **Smart Take Matching** take from the open containers into your bags. **Match Displayed** and **Match Nearby** put carried items where the same kind already is. They appear only while they have something to do. **Condense** packs loose items into the bags that reduce weight most, keeping the same things together where the weight is equal; Settings adds rearranging what is already in bags, unworn bags and bags inside bags. Keys stay in main inventory or go on a key ring, because the game looks for them nowhere else, and a labelled bag takes only what its label names.

## Storage

A container's labels say what belongs in it: one item, a kind of item, one of your categories, a game category, or **Anything else**. Labelled containers show it in their title and tooltip and carry a small mark on their icon, and every item's tooltip says where it goes, that it is in its place, or that its place is full. A fixture's name is the game's own container name, so every player sees it; a bag keeps its own name; a vehicle part gets a name from LootBox.

One ranking decides for tooltips, menus, the button and jobs alike. A place for that very item comes first, then a label for its kind, then where the same thing already lies with one of your categories or a game category, then storage for anything else. Among equals, storage set to fill **first** comes before the rest and storage set to fill **last** waits for the others, then the nearest. Something already in storage moves only to storage meant for it more closely. The bags you carry are for bringing loot home: there only a label for an item or its kind makes one its place, and what a bag labelled by category collected goes on to storage that stays put. Keys go only where keys are named.

**Put Away** in the inventory window shows how many things you carry have a place within 20 tiles; its tooltip says what goes where. The same job is **Around here > Put away what I carry**.

**Settings > Storage > Put away what I bring home by myself** is off unless you turn it on. Home is near storage you labelled that stays put. Leaving it, LootBox notes what you carry and what is in the vehicle you leave in; none of that is ever moved. Back home and standing still for three seconds, out of danger, what you brought home is put away, and so is what came home in your vehicle once you take it out. Moving, acting, a menu, a drag, a text box, crafting or a LootBox window stops it for good; zombies only put it off. Keep, favorite, worn and held things are never touched.

**Keep** on one item stops LootBox moving or deleting it. **Keep** for every one of a kind holds on to the ones you carry and never throws one away; the others are still picked up and put away, and it still eats, drinks and pours them.

## Container icons and titles

Right-clicking a container's icon, or its title in NeatUI Inventory, gives the options of exactly that object. Options the bare floor also offers (Walk to, Sit, other mods' global entries) and options about other objects on the same tile are left out. When the game's own lookup would dismantle a lookalike instead, Disassemble is unavailable there. **Options > Mods > LootBox > Activate the clicked container** controls whether the click also selects it.

## Spotted finds

What you spotted while searching and recognised is listed in the loot window under a magnifier, **Spotted**, also once search mode is off: every such find on your floor within 20 tiles, nearest first. Taking one, by double-click, by dragging it, with **Pick up** or with **Pick up everything spotted**, walks you there and runs the game's own forage pick-up, so it costs the same time and tiredness, passes the same server check and brings everything that find gives at once. A find goes into the bag you dropped it on, otherwise into your main inventory. Right-clicking a find gives the game's own menu for that kind of item, and other mods' rows and LootBox's too, under the two pick-up rows: choosing Eat, Equip, Keep or anything else picks up only the finds that row touches, then does it with the real item; Grab one on a stack from several finds picks up one find, and Select amount highlights the finds so you can drag them. A find comes whole, as the game gives it. A find you cannot reach, with a wall or fence between, says so. Nothing can be put into the list, and crafting and building do not see it. Finds you have not spotted, or not recognised, stay hidden as the game keeps them. The game forgets what you spotted when a save is loaded, and replaces its finds when the time of day changes outside search mode; the list follows it.

## Item card

Hovering an item shows a card in place of the game's tooltip: everything the tooltip says, and what the item does for you, worked out from the game's own code with your skills and traits, and what changes from what it would replace. A weapon is set against the one in your hands of the same kind, clothing and bags against what wearing them takes off, and a gun part against the part in its slot on the gun in your hands; green is better, red worse, and the three biggest changes come first. Values are coloured too: bars for condition, sharpness and charge blend from your good colour to your bad colour as they wear, as the game's own bars do (so they follow its colour-blind settings), and a part's or food's numbers are green where they help and red where they hurt. Lists of guns and parts run one to a line, with yours or what is fitted first in green. Rows that did not change, and the end of a long list, fold away; hold Shift for all of them.

- Melee weapons and tools: your hit power with skill, Strength and crits, crit chance as the game rolls it ("Always" for a weapon that always knocks down), swing speed, stamina and arm strain per hit, reach, targets per swing, hits to fell a tree (for what can chop) and to break a door, sharpness, and for a weapon with a head its handle and head each with condition, wear per hit and hits until it breaks.
- Guns: hit chance and crit at their best range with your Aiming, the range the sights work best at, reach, fire mode, rounds in it (or that it has no magazine) and rounds per load, aiming time and recoil in seconds, your reload speed (with a strap or pouch for that ammo), jam chance, noise, the rounds they fire and from which magazine, and every part they take, the ones on first. Rounds, magazines and parts name the guns they fit, yours first; a part says its slot and what it adds to a gun.
- Clothing: each body part's bite and scratch protection now and with it on, counting the layers you keep, plus insulation, wind and water resistance, combat speed, discomfort, vision and hearing.
- Bags: capacity for you, weight reduction, what it weighs on you, how much it slows a run as it fills (read from the bag's own script, which no game method returns), combat speed.
- Food: hunger, thirst and the rest, nutrition, hours until stale and rotten where it is now (a fridge, frozen), minutes until cooked or burnt.
- Books: the skill and levels, the XP boost, pages read, time left to read for you, new recipes, and whether it is too easy or too hard for you.
- Fishing rods: how long the line holds for your Fishing, line and its condition, hook, bait; line, hooks and bait say what they do on a rod.
- Lights and radios: hours left, reach, beam width; seeds: days to grow and when to sow, once the game would tell you; also fire fuel time, fluid held, medical power, charge remaining, and what an item weighs off you and where it would be carried (worn, held or on a belt).

Where the card cannot read a line the game's tooltip has, such as a beer bottle's material and hit points, the tooltip still shows with the card beside it. What other tooltip mods add (AllInfo's rows, Second Nature's food section with its bars and the like) is read from what they draw and drawn again at the foot of the card under **From other mods**, as they drew it; LootBox names none of them, and nothing shows there unless such a mod is installed. Settings, Storage, **Show the item card instead of the game's tooltip** off puts the card beside the tooltip everywhere, and **Show an item's stats beside its tooltip** turns the card off.

## Pouring

Right-click a vessel and choose **Pour Into** or **Fill From**, directly after the game's Fluid entry. Only vessels and fixtures that fit are listed, each with its contents and space. **Pour into all** and **Fill all** need at least two targets and never mix liquids; mixing is always a single row that says so. Favorite and Keep vessels can be filled in place. If another mod already provides Pour Into, LootBox keeps its entry inside its own submenu.

A vessel on a shelf or on the ground is fetched, used and put back where it was. If something stops the work, what was fetched goes back when it can, and otherwise the message says what you are still carrying.

### Water dispenser

Right-click a carried vessel and choose **Pour Into > Water Dispenser**, or right-click the stand and choose **Refill dispenser**. Pick one source, or **Fill from all <liquid>**. LootBox walks to the stand, takes the bottle, pours, and fits the same bottle again, with the game's own actions in single-player and multiplayer. Other things may happen in your inventory meanwhile. If nothing can be poured the bottle is put back; if you stop, the message says the bottle is in your inventory. For an empty stand, **Refill and fit a bottle** lets you choose which loose bottle. To pour out of a mounted dispenser, use the game's **Transfer Fluids**.

## Eat or drink Til Full

**Til Full** appears beside the game's own Eat and Drink amounts, only when it would do something. It uses only the items you clicked, one at a time, and stops when that need is met: Eat follows hunger, Drink follows thirst. **Til Full satisfies hunger and thirst together** in Settings makes it continue until both are.

**Open and Eat Til Full** and **Open and Drink Til Full** use the game's own opening recipe, then eat or drink exactly what came out, in single-player and multiplayer. The game fetches the can and the opener and puts the opener back. Other things may arrive or move in your inventory meanwhile. If you are over the carrying limit the game drops the opened food at your feet and LootBox tells you so. Knives (which can injure), alcohol, and packs that hold several items are left to the game's own menu.

Walking is fine where the game allows it. Aiming, fighting, running, Escape or Cancel stop it; an action you queue yourself simply goes first. Spoiled, burnt, frozen, poisonous or alcoholic items and Keep items are refused; favorites are fine when you chose them.

## Automatic food and drink

In **LootBox > Settings > Eating and drinking**, all four switches start **off**:

- **Drink from worn and held bottles by myself:** use the liquid in a worn, held or belt-attached vessel. This includes the reservoir in a hydration backpack; it does not mean drinking every bottle in its pockets.
- **Eat and drink carried supplies by myself:** choose one safe food or beverage from the main inventory or directly inside a carried bag. Nothing on the floor, in a nearby crate or in a vehicle is considered.
- **Also from bags inside bags:** extend the second switch into nested carried bags. By itself this does nothing. Locked or protected bags are not traversed.
- **Open cans with a blade if there is no opener:** prefer an ordinary can opener in both single-player and multiplayer. With this switch on, supported stock food cans may instead use the game's sharp-tool recipe at an adjacent craft surface. The game can damage the tool and cut your hand. No bare-handed opening is invented. For automatic opening, the can and tool must be in main inventory; unknown recipes and outputs are skipped.

**Drinking requires Project Zomboid's own Auto-Drink option.** The game already drinks from many equipped pure-water vessels and LootBox leaves that to it. In single-player, an equipped vessel the game selects but does not use gets one retry after 20 seconds of rising thirst. Water and drinks in bags are drunk with the game's ordinary Drink action, which takes the vessel out and puts it back.

A can is opened with the game's recipe and what comes out is eaten at once, in single-player and multiplayer alike.

Automatic intake waits for meaningful thirst (20%) or hunger (25%), then uses one native portion for that need. The manual **Til Full satisfies hunger and thirst together** preference is not used for background intake. LootBox does not interrupt movement, aiming, combat, existing queued actions, an active or paused LootBox job, or pending gear recovery. It skips unsafe, spoiled, alcoholic, medical and unrecognized supplies; favorites and **Keep** items are never chosen. A portion that did not help is not repeated in the same need episode; an interrupted one may be tried again later. In multiplayer the client can stop requesting work, but it cannot recall a bite or sip the server has already accepted. Manual Eat, Drink and Til Full remain available.

## Select an exact stack amount

Right-click a stack with at least two items and choose **Select amount...** directly in the normal item context menu. Enter a whole number and confirm. This highlights that many items in the pane you clicked. It starts no transfer or LootBox job. The **On items and containers** setting controls the option.

For a partial amount, the stack expands and only the chosen item rows or cells are selected. Drag those highlighted rows, or right-click a highlighted row and use the game's ordinary Take, Put in Container, Drop, or other action. Right-clicking an unselected stack header changes the selection normally. Choosing the whole stack selects its collapsed header. Cancel or Escape leaves the current selection alone. The same workflow applies to carried inventory, bags, loot containers, and visible floor stacks.

Counts and source identity are checked again before selection. A stale stack or changed pane is refused rather than silently selecting different loot or reducing the amount. Larger partial selections use the active view's expanded rows or cells in that pane. This is a mouse workflow; controller selection is not qualified. LootBox shortcuts named All of this type retain their bulk meaning, so use normal game actions for the highlighted amount.

## Inventory navigation shortcuts

Hover the item list in your inventory or the loot window, then use **Home** or **End** to reach its top or bottom. **Page Up** and **Page Down** move one viewport with a row of overlap so partially visible rows are not skipped. These shortcuts only scroll the hovered list; they do not select, transfer, or consume items. Home and End leave the item popup closed until you move the mouse again. You can also click the row under the pointer without moving it first. Change or unbind all four under **Options > Key bindings > LootBox**. Text entry, context menus, modal dialogs, and item dragging leave the shortcuts inactive.

## Game controls

Escape that closes a crafting, building or station window (a forge, furnace, kiln, bandsaw or any other) never stops what you are doing, a LootBox job or the game's own action, even when you press it several times. The game also uses Escape as its Cancel Action key, for queued actions and for walking to them, so an Escape that closes something, and each Escape pressed within a second of the last such press, no longer reaches it. To cancel after mashing, wait a second and press Escape once; moving still cancels at any time. A single Escape with nothing open cancels as before.

**Escape leaves crafting, building and station windows from their search box** (on by default) closes the window even while you type in its recipe search box. Without it, the game sends every key to the box and Escape does nothing until you click elsewhere. Escape outside the box closes these windows either way.

**Escape closes a right-click menu** (on by default) closes an open right-click menu and its submenus, as a controller's B button does, with Escape or whichever key you bound to the pause menu. Without it, that key opens the pause menu over the menu, as in the base game. While you place an item or type in a box such as chat, Escape stays the game's. Otherwise, while a menu is open, that Escape only closes the menu: it does not cancel what your character is doing, and a window under the menu closes with the next Escape. A job keeps running either way.

**Right-click while walking, running or sprinting** (on by default) opens the world menu even when the view scrolls under the cursor between press and release. The game drops such a click because the release lands on a different tile; LootBox opens the menu for what was under the cursor when you pressed the button. A click held half a second or longer, a double click, and dragging off while standing still behave as before.

All three are under **Settings > Game controls**.

## Details

Choose what, a source, and a destination in the planner. Sources include carried inventory, a selected container, within reach, the current room, the current building, a visually selected area on one floor, or known containers with a chosen label. Including what you carry and looking inside bags are separate switches. Native transfers can refuse nested contents inside external fixtures; affected items remain in place and appear in the result.

Destinations include carried storage, a selected container, a chosen floor location, the remembered vehicle, matching labeled storage, and known trash cans. The list under the choices shows what would move, what stays and why, and what is still to be searched. Start runs a finite job, and the job strip's notes keep the reasons. A trash can check identifies the actual bin, floor, coordinates, observed contents weight, capacity and free space before asking for whole-bin deletion approval. Hauling uses available bag space before main inventory and retries temporary capacity failures after unloading. Unrelated carried items stay protected; a truly hard-limit-blocked cleanup item can use the temporary personal-gear workflow below. A full destination leaves an item behind with a reason. Native floor dropping can use an adjacent permitted tile when the original tile is blocked or full; the job retains that original drop area if the player moves away during an interruption.

Automatic pickup uses the main inventory's live native hard capacity and current capacity weight. The HUD's normal encumbrance threshold does not block hauling; over-encumbrance is allowed. Eligible carried bags are tried before main inventory, independently of whether source-bag searching is enabled. The aggregate destination is named **My bags**. Worn bags, held bags and key rings count as storage; the Condense settings add bags that are not worn and bags inside bags. Bags already containing similar item types are preferred. Full or unsuitable bags spill into the next eligible bag; other bags are ordered by actual weight reduction, and main inventory is last. Native clothing-variant aliases count as matching types. Individual bag and main-inventory destinations remain available and receive a direct transfer. Before collecting, LootBox can equip useful carried or found bags in compatible free worn locations, including extra locations declared by other mods, then free hands when the load needs them. It considers what the bag would accept of the load, the room worn bags still have, existing contents and preparation cost, and retains occupied user equipment. A bag that is itself being moved is not put on, except when it is being taken for the player. Native bag conversions preserve observed contents and migrate LootBox labels and Keep to the observed replacement. Only an equipped outer bag's reduction affects nested contents; unequipped bags still count at full carried weight. Preview shares a body-mass reservation across the bags, and each native pickup rechecks item rules, capacity and server acceptance. Unloading and weight-reducing rearrangement remain available while overloaded.

Vehicle hauling prefers native trunk storage, then available seat and other storage. The client uses legitimate driver access to unlock storage when possible and restores the player's original seat or outside state. Occupied seats, moving vehicles, inaccessible keys/doors, blocked exits, and unusual modded vehicle access can prevent the operation. A failed restoration is reported with the remaining player location.

Cleanup remembers the trash cans you walk past, outside a building or on another floor too, and forgets them when they are gone. It uses the nearest one within 150 tiles that takes the item, or a bigger one when the emptyings it saves outweigh the detour. A full can is emptied before anything is refused, each can is emptied before it is left, and items no can can hold stay where they are. When no can works the job pauses with your load, and Resume tries again.

A can is opened on arrival. If you asked to be asked and it holds anything you have not approved, its review opens by itself, even with other windows closed, and waits while you type. **Empty and continue** approves what it holds; **Use another can** keeps the job and tries a different one. An empty can needs no question, and approvals last for the job. Arrival reviews are optional and off by default (**Settings > Ask at each trash can**). In a review, **Don't ask at trash cans** turns them off again, and **Throw away, skip can checks** skips them for the current job only. Protected items, permissions, identity and native rules are still checked. Approval tokens and skip choices are never saved in a setup. Eligible items already in a usable approved trash can are cleared in place and counted separately from hauled items.

If a cleanup item still exceeds the live hard carry budget after unloading and preparing bags, LootBox can temporarily store whole top-level personal items or bags in ordinary permitted world storage. The staging container is separate from trash, and it plus the recorded personal items and descendants are excluded from cleanup. A local recovery receipt is saved before any movement. LootBox delivers and deletes the heavy load, then restores the personal items and original equipment slots. Planning checks the temporary raw weight needed to pick bags back up, including their contents. If no safe storage and restoration route fits, the item stays with a reason. An interruption, missing item, changed slot or unavailable container retains the receipt and its coordinates; choose **Fetch my gear** on the job strip. **Forget it** stops tracking gear that can no longer be found. User equipment changes are retained, and occupied original slots must be cleared before restoration. A changed world-object index while disconnected can require manual recovery at the recorded location.

The native trash command empties the whole server bin and does not accept an atomic client approval list. Multiplayer has no reliable Lua acknowledgment of an empty container reply; the inspection wait is not proof of server synchronization. Reviews show client-observed contents, and a client mod cannot guarantee protection against unseen or concurrent server changes. Multiplayer servers must allow `TrashDeleteAll`. Cancel cannot recall a trash command that has already been sent. Cleanup does not change server loot respawn rules or guarantee respawn.

## Client-only boundaries

Item discovery is limited to physically loaded, permitted native locations. Building geometry comes from native metadata; walking can stream distant sections before inspecting their sources. Source fixtures, bags, keyed vehicle storage, and floor locations are resolved again after a long delivery trip, while item IDs and types remain strict. Unkeyed vehicles can be used through their live handle but are not adopted after unloading. Multiplayer's Lua API does not acknowledge an empty container-content response, and its normal inventory UI marks exploration before synchronization completes. Jobs move observed eligible items and report newly searched sources as unconfirmed; they cannot certify a fully cleared building from an empty local list. Human corpse hauling is excluded because its special native action can change held equipment. Native failure remains visible instead of becoming a direct inventory mutation.

Categories, interface preferences, checklists, and setups are private local data. Container and instance labels, fill order, vehicle part names, kinds kept, and named setups persist per world and player; they are not automatically shared with other clients. Optional setup and preference documents are separate from labels and Keep, so a damaged optional file does not block ordinary item handling. Native fixture identity has no persistent UUID, so an identical replacement in the same location and slot cannot always be distinguished across reconnect. Vehicle memory and labels use the native key ID and model. Lookup requires a unique loaded match and never adopts a nearby car by its appearance or position. Native key IDs are key associations rather than guaranteed UUIDs; keyed-alike modded vehicles can remain ambiguous. Explicit rekeying or a model change requires remembering and labeling the vehicle again. Unloaded remembered locations remain unverified, and observed missing trash cans are retired.

## Logs

LootBox keeps a local trace in `Zomboid/Lua/LootBox/log/session-<n>.txt` (five sessions, 4 MB each). Every click is one numbered interaction: what was asked and from which control, your character's position, load, bags and action queue, the containers involved, the plan and every reason for leaving an item, each native operation with the state before and after, and how it ended. Starts, ends and problems also go to `console.txt` as `[LootBox] #n`. **Settings > Write a snapshot to the log** adds a full picture for a report; **Keep a detailed log** turns the per-step lines off. The files contain item and container names and coordinates, never leave your computer, and can be deleted at any time.

## Develop and verify

```sh
python3 tools/verify.py
python3 tools/verify.py --game /path/to/ProjectZomboid/projectzomboid
python3 tools/play.py --game /path/to/ProjectZomboid/projectzomboid --evidence /path/to/fresh/evidence
```

Portable verification builds the full package before running contracts. The optional native lane needs JDK 25 and repeats contracts in the installed game's Kahlua interpreter. Boundary doubles are explicitly separate from actual gameplay. `tools/play.py` starts an owned Xvfb display and an isolated game cache using the stock game JRE, without reading launcher overrides or touching personal saves. Stop its owning process to terminate and reap its client/display. `--resume` restarts a stopped owned cache for persistence checks. See [verification](docs/verification.md), [design](docs/design.md), [reference findings](docs/research.md), and the [user's own requirements](docs/request.md).
