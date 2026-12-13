local _, hud = ...

hud.config = {
    side = "LEFT",
    widthFraction = 0.10,
    minWidth = 270,
    railWidth = 2, -- UI units before UI scale.
    gap = 6,
    inset = 8,
    margin = 4, -- Dark border on the column's left and top.
    headerHeight = 24,
    fontSize = 12,
    order = { "minimap", "objectives", "guide", "bags", "chat", "menu" },
    widgets = {
        minimap = { localTime = true, minHeight = 140 },
        objectives = { height = 156, minHeight = 88 },
        guide = { height = 220, minHeight = 60 }, -- Only with RestedXP installed.
        chat = { height = 150, minHeight = 74, fill = true, history = 350 },
        menu = { height = 34, minHeight = 26 },
    },
    theme = {
        column = { 0.040, 0.051, 0.066, 0.95 },
        panel = { 0.070, 0.085, 0.105, 0.96 },
        header = { 0.094, 0.112, 0.137, 1 },
        border = { 0.17, 0.21, 0.26, 1 },
        text = { 0.89, 0.92, 0.96, 1 },
        muted = { 0.61, 0.67, 0.74, 1 },
        accent = { 0.42, 0.78, 0.73, 1 },
    },
    -- Other color schemes. Each replaces the theme colors it lists, and may add game art.
    schemes = {
        oled = {
            column = { 0, 0, 0, 1 },
            panel = { 0, 0, 0, 1 },
            header = { 0, 0, 0, 1 },
            border = { 0.13, 0.13, 0.13, 1 },
            text = { 0.86, 0.86, 0.86, 1 },
            muted = { 0.55, 0.55, 0.55, 1 },
        },
        blizzard = {
            column = { 0.06, 0.05, 0.04, 1 },
            panel = { 0.10, 0.08, 0.06, 1 },
            header = { 0.20, 0.13, 0.07, 1 },
            border = { 0.55, 0.45, 0.26, 1 },
            text = { 1, 1, 1, 1 },
            muted = { 0.75, 0.70, 0.60, 1 },
            accent = { 1, 0.82, 0, 1 }, -- The game's gold.
            columnArt = "Interface\\FrameGeneral\\UI-Background-Marble",
            panelArt = "Interface\\FrameGeneral\\UI-Background-Rock",
            edgeArt = "Interface\\Tooltips\\UI-Tooltip-Border",
        },
    },
}
