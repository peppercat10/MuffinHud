# Working on PepperHud

## Project direction

PepperHud is a standalone Lua addon for **WoW Forever**, targeting interface `16001`. It brings selected HUD elements into one dark sidebar for a widescreen window. The user iterates on the addon in the live client, one widget at a time. Preserve the current layout and interactions when making a targeted change.

- The sidebar fills the screen height and defaults to the left. The side, sizing, order, and theme are editable in `PepperHud/Config.lua`.
- The top control collapses the sidebar into a clickable edge rail. The Map, Objectives, Bags, and Chat headers control their own sections. The icon footer has no header or individual toggle.
- Aim for a consistent dark style with compact, readable text. ForeverChat inspired the tab split. PepperHud owns the layout and artwork treatment.
- The scope currently omits XP, reputation, coordinates, gold, minimap addon buttons, and custom controller or keyboard mappings. Keep the third-party addon checks and optional dependencies out of the manifest and widgets. The user's setup assumes PepperHud owns the relevant HUD areas.

## Code and ownership

`PepperHud/` is the folder WoW loads from `Interface/AddOns`. The `.toc` loads config, core, and widgets in that order. Each Lua file receives the shared `hud` table via `...`. There are no external libraries or build steps. Use Lua 5.1-compatible syntax and verify game APIs against Forever where client variants differ.

`Core.lua` initializes at `PLAYER_LOGIN`, owns sidebar layout, and stores collapsed state in per-character `PepperHudState`. Register widgets through `hud:Register(id, definition)`, then add them to the manifest and the configured widget order. Widgets build their content in `card.body`. Use `layout(card, visible)` for geometry, `bodyHeight(width)` for width-dependent height, `reserve` to keep space while minimized, and `headerless` for footer-style content. Chat absorbs flexible height. Use the existing combat deferral for protected frame changes.

| Widget | Current behavior and implementation |
| --- | --- |
| Map | The native minimap supplies terrain, pins, zoom, and tracking. PepperHud docks it as a borderless square that fills the panel width and puts the native tracking dropdown and a clock in the header. The clock defaults to local time. Trainer tracking appeared unreliable in the stock client during testing too. Compare stock behavior before changing tracking. |
| Objectives | PepperHud renders watched quests from `C_QuestLog` in a scrollable list. It shares the chat font and size, shows progress and turn-in state, and opens the corresponding quest when clicked. The stock objective tracker is hidden. |
| Bags | PepperHud renders its own grid over real inventory slots. Seven square columns fill the width from the left edge to the right scrollbar gutter. The viewport fits three whole rows and scrolls by row. The header shows occupied slots over total capacity. The grid appears when the section is expanded, and stock bag shortcuts such as **B** are intercepted while the widget runs. |
| Chat | PepperHud renders General, Whispers, Guild, and Trade/LFG tabs. It hooks native chat output, deduplicates messages delivered to multiple frames, and keeps WoW's edit box for typing, sending, and slash commands. Preserve link handling and guards for restricted API values. |
| Footer | PepperHud draws a single row of clickable icons on the sidebar background. It uses Blizzard's existing icon artwork and routes clicks to the game's menu actions. The stock micro menu stays hidden during normal gameplay. Leave a custom icon set for a later design discussion. |

## Inventory details

- Each grid cell maps to a real bag ID and slot. Empty cells stay in slot order so users can place items where they want. **Sort** invokes `C_Container.SortBags()`, and the grid displays WoW's resulting slot order.
- Use bag and inventory events for data updates. In particular, `BAG_CONTAINER_UPDATE` and `BAG_UPDATE_DELAYED` refresh capacity and occupancy. Keep timer polling and per-frame updates out of the bag widget.
- The keyring is omitted entirely. It reported 32 slots even when empty during live testing. The equipped reagent bag is included and retains WoW's item restrictions.
- A live bag removal changed the grid from 72 to 60 cells. The first three rows looked the same because both grids overflowed the viewport. For capacity bugs, compare total rendered cells, reported capacity, and the bottom of the scroll range. WoW's `/eventtrace` can confirm the event sequence.
- Preserve secure item buttons, drag and drop, tooltips, and stock slot interactions when changing visuals. Switching bags can shift later slots because the grid follows actual container order.

## Validation and delivery

Use the live Forever client for UI and API behavior. The user's development install has used a Windows junction from `_forever_/Interface/AddOns/PepperHud` to the workspace addon folder. Verify the install path before assuming the client sees workspace edits. Reload with `/console reloadui`. When operating the client, verify chat is focused and that it contains the exact slash command before pressing Enter.

Validate the edited behavior in game and note what was verified. For layout work, check alignment, scrolling, and collapse and expansion. For capacity work, observe one equip or removal and compare the reported count before and after. A Lua 5.1 mock harness was used during development but is outside this repository.

Keep the installable source under `PepperHud/`. The standalone `PepperHud.zip` is a release asset. It should contain the top-level `PepperHud/` folder with the manifest inside it.
