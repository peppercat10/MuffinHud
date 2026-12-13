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
    order = { "minimap", "objectives", "guide", "bags", "chat", "xp", "menu" },
    widgets = {
        minimap = { localTime = true, minHeight = 140 },
        objectives = { height = 156, minHeight = 88 },
        guide = { height = 220, minHeight = 60 }, -- Only with RestedXP installed.
        chat = { height = 150, minHeight = 74, fill = true, history = 350 },
        xp = { height = 14, minHeight = 14 },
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
        rail = { 0, 0, 0, 1 }, -- The strip on the screen edge.
    },
    -- The scheme used until the player picks one.
    defaultScheme = "default",
    -- Color schemes. Each replaces the theme colors it lists, and may add game art. Modern is the
    -- theme above as it stands.
    schemes = {
        modern = {},
        -- The game world shows through. Headers, borders and the edge rail keep a little shade so
        -- that they can still be seen and clicked.
        transparent = {
            column = { 0, 0, 0, 0 },
            panel = { 0, 0, 0, 0 },
            header = { 0, 0, 0, 0.35 },
            border = { 1, 1, 1, 0.18 },
            rail = { 0, 0, 0, 0.5 },
            chat = { 0.18, 0.18, 0.18, 0.55 }, -- Behind the chat and its tabs, to keep it readable.
            text = { 1, 1, 1, 1 },
            muted = { 0.85, 0.85, 0.85, 1 },
        },
        oled = {
            column = { 0, 0, 0, 1 },
            panel = { 0, 0, 0, 1 },
            header = { 0, 0, 0, 1 },
            border = { 0.13, 0.13, 0.13, 1 },
            text = { 0.86, 0.86, 0.86, 1 },
            muted = { 0.55, 0.55, 0.55, 1 },
        },
        -- Modelled on the game's own interface.
        default = {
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
