-- Mac app settings, applied by the dot_apply_settings action. They live in the app and not in init.lua, because
-- client actions fail at load time. Values were checked against the Mac Actions reference; the comments name the ones
-- whose accepted text the reference does not give.
local theme_name = 'kanagawa-wave'

return {
    -- Imported before the settings, which select it by name. `client.theme.import` takes an absolute path, so the
    -- action joins this with the config directory. The name the app gives the imported theme is assumed to be the
    -- file name; check it with `client.setting.themes.dark.palette` in the app's settings.
    theme_file = 'themes/kanagawa-wave',
    theme_name = theme_name,

    settings = {
        { 'client.setting.terminal.typography.font', 'UbuntuSansMono Nerd Font Mono' },
        { 'client.setting.terminal.typography.size', 16 },
        -- Ghostty's bold SemiBold, italic Italic and bold italic SemiBoldItalic faces have no action: the reference
        -- lists no `client.setting` for them, only the UI rows under Advanced font settings. They are set by hand
        -- once and persist, at the cost of a drift the action cannot detect or repair.
        -- A string "in pixels or percent"; `-10%` is Ghostty's adjust-cell-width, check the accepted notation with
        -- `rex api describe client.perform` on the Mac.
        { 'client.setting.terminal.advanced_fonts.character_spacing', '-10%' },
        { 'client.setting.interface.appearance.scheme', 'dark' },
        { 'client.setting.themes.dark.palette', theme_name },
        -- Ghostty's selection-invert-fg-bg: the selection swaps the cell's own colors.
        { 'client.setting.terminal.selection.foreground', 'cell_background' },
        { 'client.setting.terminal.selection.background', 'cell_foreground' },
        -- Ghostty's macos-option-as-alt = left.
        { 'client.setting.terminal.keyboard.option', 'left_sends_alt' },
        { 'client.setting.interface.active_panes.active_border', true },
        -- The setting takes a named color, not hex: `text` (the theme foreground, #dcd7ba) is the closest to the
        -- #c8c093 asked for; `yellow` (#c0a36e) is the other near one.
        { 'client.setting.interface.active_panes.active_border_color', 'text' },
        { 'client.setting.terminal.keyboard.sequence_hints', true },
    },
}
