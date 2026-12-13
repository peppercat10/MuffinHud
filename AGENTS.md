# Working on MuffinHud

## Project direction

MuffinHud is a standalone Lua addon for **WoW Forever**, targeting interface `16001`. It brings selected HUD elements into one dark sidebar for a widescreen window. The user iterates on the addon in the live client, one widget at a time. Preserve the current layout and interactions when making a targeted change.

- The sidebar fills the screen height and defaults to the left. Settings -> AddOns -> MuffinHud moves it to either side right away. Sizing, order, theme, and the default side are editable in `MuffinHud/Config.lua`.
- A thin black rail (`railWidth`) stays on the screen edge. Clicking it, or `/muffinhud`, hides or shows the sidebar. There is no sidebar title or collapse button.
- A small dark border (`margin`) runs along the column's screen edge side and top. The footer ignores the side and bottom insets and stops only at the rail.
- On the right side the layout mirrors: header controls start at the screen edge end, objective text is right-justified with trailing dashes, the bag grid sits against the right edge with its scrollbar on the left and slot order unchanged, and the footer grip moves to the bottom left. Map and Chat bodies stay the same. Use `hud:IsRight()` and `hud:PlaceHeaderItem()` in widgets, and apply side-dependent anchors in `layout` so they update without a reload.
- Section headers carry no names; they are space for controls and information. A definition's `title` only names its settings group.
- Clicking a Map, Objectives, Bags, or Chat header collapses or expands that section. The icon footer has no header or individual toggle.
- Dragging the Objectives, Bags, or Chat header moves the boundary between the nearest open section above it and the nearest open section at or below it, so collapsed headers in between move along and collapsed headers can be dragged too. Once a section being pushed into reaches its minimum, the next open section along gives up space, and with none left the headers move into any free space above the footer. The map's minimum is `widgets.minimap.minHeight`. Dragging the footer's corner grip changes the sidebar width.
- Aim for a consistent dark style with compact, readable text. Color schemes live in `config.schemes` and are copied over `config.theme` at load, so widgets take colors from that table when they build their frames. ForeverChat inspired the tab split. MuffinHud owns the layout and artwork treatment.
- The scope currently omits XP, reputation, coordinates, gold, minimap addon buttons, and custom controller or keyboard mappings. Keep the third-party addon checks and optional dependencies out of the manifest and widgets. The user's setup assumes MuffinHud owns the relevant HUD areas.

## Code and ownership

`MuffinHud/` is the folder WoW loads from `Interface/AddOns`. The `.toc` loads config, core, settings, and widgets in that order. `Settings.lua` registers MuffinHud under the game's Settings -> AddOns as a single page in the game's native vertical layout, with a title over each group, General first. A widget that defines `settings(page, state)` gets its own titled group with an Enabled checkbox, and adds rows with `hud:AddSettingDropdown`, `hud:AddSettingCheckbox`, or `hud:AddSettingSlider`, each taking a unique key and a default. The slider row is MuffinHud's own template in `Settings.xml`, because the game has no slider with a type-in box. Keep it free of Blizzard row templates and mixins to avoid taint. A Reload UI button sits beside Blizzard's Defaults button on the MuffinHud page. A disabled widget is skipped at load, leaving the stock UI in place, so that change applies on reload. A definition with `loadsWhenDisabled` still loads and checks `hud.state.disabled` itself, as the footer does to keep its width grip. Each Lua file receives the shared `hud` table via `...`. There are no external libraries or build steps. Use Lua 5.1-compatible syntax and verify game APIs against Forever where client variants differ.

`Core.lua` initializes at `PLAYER_LOGIN`, owns sidebar layout, and stores collapsed state, section resize offsets, and sidebar width in per-character `MuffinHudState`. Register widgets through `hud:Register(id, definition)`, then add them to the manifest and the configured widget order. Widgets build their content in `card.body`. Use `layout(card, visible)` for geometry, `bodyHeight(width)` for width-dependent height, `minBodyHeight(width, options)` for the smallest useful height, `reserve` to keep space while minimized (no current widget uses it), and `headerless` for footer-style content. Chat absorbs flexible height, and with Chat turned off the lowest open non-square section takes the leftover. A collapsed section gives its height to the next expanded section below it, other than the square map. Use the existing combat deferral for protected frame changes.

| Widget | Current behavior and implementation |
| --- | --- |
| Map | The native minimap supplies terrain, pins, zoom, and tracking. MuffinHud docks it as a borderless square that fills the panel width and centers a clock in the header, with a rum icon that opens or closes MuffinHud settings at the screen edge end and the native tracking dropdown beside it. The clock defaults to local time. Trainer tracking appeared unreliable in the stock client during testing too. Compare stock behavior before changing tracking. |
| Objectives | MuffinHud renders watched quests from `C_QuestLog` in a scrollable list. It uses the chat font, has separate title and description sizes that default to the configured chat size, colors titles by quest difficulty, shows progress and turn-in state, and opens the corresponding quest when clicked. The stock objective tracker is hidden. |
| Bags | MuffinHud renders its own grid over real inventory slots. Square slots are sized to give seven columns at the default width unless the player sets a slot size from 20 to 64, and a wider sidebar fits more columns. The grid stays anchored to the top corner on the screen edge side. The viewport starts at three rows, can be resized, and scrolls by row. The header centers occupied slots over total capacity, including while the section is collapsed, with Sort at the screen edge end while open. The used number is green, yellow from 33% full, orange from 66%, and red when no slot is free. The grid appears when the section is expanded, and stock bag shortcuts such as **B** collapse or expand the section instead of opening Blizzard's bags, and show a hidden sidebar. |
| Chat | MuffinHud renders General, Whispers, Guild, and Trade/LFG tabs. It hooks native chat output, deduplicates messages delivered to multiple frames, and keeps WoW's edit box for typing, sending, and slash commands. See Chat details below. Preserve link handling and guards for restricted API values. |
| Footer | MuffinHud draws a single row of clickable icons on the sidebar background. The row spans the column, sits flush with the bottom of the screen, and keeps the resize grip in the corner facing the game world. It uses Blizzard's existing icon artwork and routes clicks to the game's menu actions. The stock micro menu stays hidden during normal gameplay. Leave a custom icon set for a later design discussion. |

## Inventory details

- Each grid cell maps to a real bag ID and slot. Empty cells stay in slot order so users can place items where they want. **Sort** invokes `C_Container.SortBags()`, and the grid displays WoW's resulting slot order.
- Use bag and inventory events for data updates. In particular, `BAG_CONTAINER_UPDATE` and `BAG_UPDATE_DELAYED` refresh capacity and occupancy. Keep timer polling and per-frame updates out of the bag widget.
- The keyring is omitted entirely. It reported 32 slots even when empty during live testing. The equipped reagent bag is included and retains WoW's item restrictions.
- A live bag removal changed the grid from 72 to 60 cells. The first three rows looked the same because both grids overflowed the viewport. For capacity bugs, compare total rendered cells, reported capacity, and the bottom of the scroll range. WoW's `/eventtrace` can confirm the event sequence.
- Preserve secure item buttons, drag and drop, tooltips, and stock slot interactions when changing visuals. Switching bags can shift later slots because the grid follows actual container order.

## Chat details

- General shows everything except Trade/LFG, including whispers and guild chat. Whispers includes AFK, DND, ignored, and Battle.net offline replies. Guild holds guild and officer chat only. Trade/LFG matches channel names for trade and group finding.
- The game's edit box is docked in the widget's input row and is visible only while it has focus. The game re-anchors it, so a `SetPoint` hook docks it again. The default "im" chat style leaves an idle box shown.
- MuffinHud sets the `whisperMode` CVar to `inline`. In `popout` mode the main chat frame drops whispers, and Battle.net whispers did not reach the Whispers tab. This changes a game setting that persists without the addon.
- Temporary chat windows are numbered past `NUM_CHAT_WINDOWS`. Adopt them from `CHAT_FRAMES`, as soon as they open.

## Validation and delivery

Use the live Forever client for UI and API behavior. The user's development install has used a Windows junction from `_forever_/Interface/AddOns/MuffinHud` to the workspace addon folder. Verify the install path before assuming the client sees workspace edits. Reload with `/console reloadui`. A reload is enough for new widget files and manifest changes too; no game restart is needed. When operating the client, verify chat is focused and that it contains the exact slash command before pressing Enter.

Validate the edited behavior in game and note what was verified. For layout work, check alignment, scrolling, and collapse and expansion. For capacity work, observe one equip or removal and compare the reported count before and after. A Lua 5.1 mock harness was used during development but is outside this repository.

The repository is `https://github.com/peppercat10/PepperHud`, branch `main`. Commit and push when the user asks. Keep the installable source under `MuffinHud/`. The standalone `MuffinHud.zip` is a release asset. It should contain the top-level `MuffinHud/` folder with the manifest inside it.
