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
    order = { "minimap", "objectives", "bags", "chat", "menu" },
    widgets = {
        minimap = { localTime = true, minHeight = 140 },
        objectives = { height = 156, minHeight = 88 },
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
}
