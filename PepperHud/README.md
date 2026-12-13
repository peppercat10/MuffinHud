# PepperHud

PepperHud puts a borderless square minimap, a tracked quest list, the combined bag and a footer of menu icons in a dark sidebar. The map fills the sidebar's inner width. Scroll over it to zoom or open Blizzard's tracking dropdown beside the clock. Its chat panel has General, Whispers, Guild, and Trade/LFG tabs and uses WoW's chat input.

## Install

1. Copy the `PepperHud` folder into `World of Warcraft\_forever_\Interface\AddOns`. Check that `PepperHud.toc` is directly inside `AddOns\PepperHud`.
2. Restart WoW and enable PepperHud on the character selection screen. Disable ForeverChat and JTS Quest Tracker there so PepperHud can take over those two frames.
3. If you use Bartender4, turn off its **Micro Menu** module and reload the UI. You can keep its action bars.

Scroll over **Objectives** to see more tracked quests and their progress. Click a quest title to open its details in the world map.

The **Bags** section combines your backpack and equipped bags into a scrollable grid with seven columns sized to fill the available width. The header shows total capacity, and an indicator appears at the right edge when there are more rows to scroll through. The keyring is omitted. Hover for an item's tooltip, right-click to use or equip it, or drag it to another slot. Items stay in their assigned slots between sessions. Swapping bags updates the grid's capacity automatically and can shift the grid positions of slots in later bags. **Sort** in the Bags header runs WoW's bag sort and the grid displays the new order. Use the header's plus or minus to show or hide the grid. The section reserves space when minimized, and stock bag shortcuts such as **B** are inactive while the widget is enabled.

Each header's minus or plus toggles its contents. The arrow at the top collapses the sidebar into a clickable edge line. `/pepperhud` also toggles the sidebar. Layout changes queued during combat apply when combat ends.

## Customize

`Config.lua` controls the side, width, widget order, target and minimum heights, colors, shared chat and objectives font size, and local or realm time. The sidebar fills the screen height. Its width follows `widthFraction` with a minimum in WoW UI units and a cap of 45% of the window. Removing an ID from `order` keeps that widget's module inactive. Use `/reload` after editing configuration.

To add a widget, load a new Lua file in the manifest, register it with `hud:Register(id, definition)`, and add its ID to `order`. Define a `title` and a `create(card, options)` function that creates its contents in `card.body`. Use `layout(card, visible)` for work that depends on the panel's size or visibility. Set `reserve = true` to retain the panel's height while minimized, or `headerless = true` to use the sidebar background and omit the header.
