# MuffinHud

MuffinHud puts a borderless square minimap, a tracked quest list, the combined bag and a footer of menu icons in a dark sidebar. The map fills the sidebar's inner width. Scroll over it to zoom or open Blizzard's tracking dropdown in the header. The rum icon beside it, at the screen edge end, opens MuffinHud's settings and closes them if they are already showing. Each section header has its name in the middle, with numbers such as the clock and bag slots at the end facing the game, and buttons at the screen edge end. Its chat panel has General, Whispers, Guild, and Trade/LFG tabs and has WoW's chat input docked inside it.

General shows everything except Trade/LFG, and Guild shows guild and officer chat. MuffinHud sets the game's **New Whispers** option to in-line so that whispers reach the Whispers tab. The option stays that way if you disable the addon; change it back in the game's Social settings.

## Install

1. Copy the `MuffinHud` folder into `World of Warcraft\_forever_\Interface\AddOns`. Check that `MuffinHud.toc` is directly inside `AddOns\MuffinHud`.
2. Restart WoW and enable MuffinHud on the character selection screen.

With RestedXP installed, a **RestedXP** section shows the bars for your current steps and hides the rest of RestedXP's window. The bars take MuffinHud's color scheme. Scroll to read long steps, and use the gear in the header for RestedXP's guide menu. **Bar size** under **RestedXP** in the settings scales the bars. It works with RestedXP's classic window, not its beta interface.

Scroll over **Objectives** to see more tracked quests and their progress. Click a quest title to open its details in the world map.

The **Bags** section combines your backpack and equipped bags into a scrollable grid anchored to the top left, or the top right when the sidebar is on the right. It has seven columns at the default width and fits more as the sidebar gets wider. The header shows used and total slots, even while the section is collapsed, with the used number turning from green to yellow, orange and finally red as the bags fill, and a scroll indicator appears on the side facing the game when there are more rows to scroll through. Your gold is shown in the middle of the header. Quest items have a gold border, as in the game's own bags. The keyring is omitted. Hover for an item's tooltip, right-click to use or equip it, or drag it to another slot. Items stay in their assigned slots between sessions. Swapping bags updates the grid's capacity automatically and can shift the grid positions of slots in later bags. **Sort** in the Bags header runs WoW's bag sort and the grid displays the new order. Stock bag shortcuts such as **B** collapse or expand the Bags section, and bring back a hidden sidebar with Bags open.

**Map header:** it shows the zone you are in, colored green for friendly, orange for contested, red for hostile and light blue for a sanctuary.

**Experience bar:** a bar above the footer icons shows your level, progress and rested experience, with the exact numbers on hover. It takes the place of the game's bar, including the reputation bar that shares its spot. It disappears at the level cap. Turn it off in settings and reload to get the game's bar back.

**Item locks:** Alt+right-click an item in the bags to lock it, and again to unlock it. A padlock marks it. A locked item cannot be picked up, so it cannot be dropped, destroyed, traded, mailed, banked or auctioned, and it cannot be sold at a vendor. Using or equipping it still works away from vendors. A lock is on that one copy, not on others of the same item, and is kept per character.

**Controller:** MuffinHud makes a macro named **MuffinHud** that runs `/FocusMuffinHud`. Put it on a button. With Blizzard's Gamepad UI on, it opens the sidebar if hidden and gives it controller focus. While focused, the D-pad moves between section headers (and the footer icons). The bottom face button goes into a section, where the D-pad stays inside and wraps around, and the right face button steps back to its header, then returns to the game with the sidebar still up. The left face button on a header collapses or expands it, and the left and right bumpers move it up and down to resize the sections around it: a press moves one step, and holding then glides. Inside a section the bottom face button clicks (on a bag slot it uses the item) and the left one right-clicks (on a bag slot it picks the item up). Bags on the game's radial menu opens the Bags section with the controller inside it, and closes it when chosen again from there.

At a vendor, mailbox, bank, auction house or trade window, the Bags section opens and every other section except Chat collapses. They go back to how they were when the window closes. On controller, the right trigger jumps into the bags while the window is open and the left trigger goes back to it. The top face button hides the sidebar and returns to the game. While focused, a box beside the top of the sidebar lists what the buttons do on the selected item. Focus is not available in combat. With Gamepad UI off the command does nothing.

Click a section header to collapse or expand it. Drag the Objectives, Bags or Chat header to resize the open sections on either side of it; collapsed headers move along, and can be dragged themselves. When a section reaches its minimum size, the next open one along gives up space. Drag the grip in the bottom corner to change the sidebar's width. Click the thin black line at the screen edge, or type `/muffinhud`, to hide or show the sidebar. Layout changes queued during combat apply when combat ends.

## Customize

**Settings > AddOns > MuffinHud** holds every option. **Import settings from** copies another character's MuffinHud settings over this one's and reloads the interface; item locks are not copied. A character is listed once it has logged in with a version of MuffinHud that has this option. Under **General**, **Column side** moves the sidebar to the left or right after you press **Reload UI**, and mirrors the headers, tracked quests, bag grid and resize grip. The choice is saved for each character. **Color scheme** offers **Default**, modelled on the game's interface with gold accents, stone backgrounds and the game's frame borders, **Modern**, which is flat and dark, **OLED**, which uses black wherever it can, and **Transparent**, which lets the game world show through; press **Reload UI** to apply a change. **Category font size** sizes all the text in the section headers, and **Category thickness** sets how tall the headers are.

Under **Bags**, you can turn the Bags section off, which brings back Blizzard's bags after a UI reload, and sets the slot size with a slider or by typing a number. Clear the number to return to seven slots per row. **Count font size** sets the font size of the stack numbers.

Under **Objectives**, you can turn the Objectives section off, which brings back the stock tracker after a UI reload. **Title font size** and **Description font size** size the quest names and the text under them.

Under **Chat**, you can turn the Chat section off, which brings back the stock chat window after a UI reload, and the lowest open section then stretches to fill its space. **Tab size** sizes the chat tabs and their names, and **Chat font size** sizes the messages.

Under **Micro menu**, you can turn the footer icons off, which brings back the stock micro menu after a UI reload. The sidebar width grip stays in the corner.

`Config.lua` controls the default side, width, widget order, target and minimum heights, colors, the default chat and objectives font size, and local or realm time. The sidebar fills the screen height. Its width follows `widthFraction` with a minimum in WoW UI units and a cap of 45% of the window. Removing an ID from `order` keeps that widget's module inactive. Use `/reload` after editing configuration.

To add a widget, load a new Lua file in the manifest, register it with `hud:Register(id, definition)`, and add its ID to `order`. Define a `title`, which names its settings group, and a `create(card, options)` function that creates its contents in `card.body`. Use `layout(card, visible)` for work that depends on the panel's size or visibility. Set `reserve = true` to retain the panel's height while minimized, or `headerless = true` to use the sidebar background and omit the header.
