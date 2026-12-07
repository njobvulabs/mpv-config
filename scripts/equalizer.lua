local bands = {31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000}
local band_labels = {"31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"}

local presets = {
    Flat = {0, 0, 0, 0, 0, 0, 0, 0, 0, 0},
    Rock = {5, 4, 3, 1, -1, -1, 0, 2, 3, 4},
    Pop = {-1, 2, 4, 5, 4, 1, -1, -1, 0, 1},
    Jazz = {4, 3, 1, 2, -1, -1, 0, 1, 3, 4},
    Classical = {4, 3, 2, 0, -1, -1, 0, 2, 3, 4},
    Dance = {5, 4, 1, 0, 0, -2, -3, -2, 1, 3},
    Bass = {7, 6, 5, 3, 1, 0, 0, 0, 0, 0},
    Treble = {0, 0, 0, 0, 0, 1, 3, 5, 6, 7},
    Vocal = {-2, -1, 0, 2, 4, 4, 3, 1, 0, -1},
    Electronic = {5, 4, 1, 0, -2, 1, 2, 0, 3, 4},
}

local preset_order = {
    "Flat", "Rock", "Pop", "Jazz", "Classical",
    "Dance", "Bass", "Treble", "Vocal", "Electronic",
    "Custom",
}

local colors = {
    panel = "&H1E1615&",
    border = "&H00303030&",
    separator = "&H00303030&",
    text = "&H00F2F2F2&",
    muted = "&H00989898&",
    dim = "&H00686868&",
    accent = "&H00AAD400&",
    track = "&H003A3A44&",
    center = "&H006A6A6A&",
}

local font = "Adwaita Sans"
local current_preset = "Flat"
local menu_visible = false
local hovered_preset = nil
local mouse_enabled = false
local ui = {}
local state_path = mp.command_native({"expand-path", "~~/equalizer-state.txt"})

if not state_path or state_path == "" then
    state_path = "equalizer-state.txt"
end

local function save_state()
    local file = io.open(state_path, "w")
    if file then
        file:write(current_preset, "\n")
        file:close()
    end
end

local function load_state()
    local file = io.open(state_path, "r")
    if not file then
        return
    end

    local name = file:read("*l")
    file:close()

    if name and presets[name] then
        current_preset = name
    end
end

local function load_custom_preset()
    local f = io.open(CUSTOM_PRESET_PATH, "r")
    if not f then return nil end
    local line = f:read("*line")
    f:close()
    if not line then return nil end
    local t = {}
    for num in line:gmatch("[-%d%.]+") do
        table.insert(t, tonumber(num))
    end
    if #t == 10 then return t else return nil end
end

local function save_custom_preset(preset)
    local f = io.open(CUSTOM_PRESET_PATH, "w")
    if not f then return false end
    for i, v in ipairs(preset) do
        f:write(v)
        if i < #preset then f:write(" ") end
    end
    f:close()
    return true
end

local function build_filter(gains)
    local filters = {}
    for index, frequency in ipairs(bands) do
        filters[#filters + 1] = string.format(
            "equalizer=f=%d:t=q:w=1:g=%d",
            frequency,
            gains[index]
        )
    end
    return "@eq:lavfi=[" .. table.concat(filters, ",") .. "]"
end

local function rounded_rect(x, y, width, height, radius)
    x = math.floor(x)
    y = math.floor(y)
    width = math.floor(width)
    height = math.floor(height)
    radius = math.max(0, math.min(math.floor(radius), math.floor(width / 2), math.floor(height / 2)))

    if radius <= 0 then
        return string.format("m %d %d l %d %d l %d %d l %d %d c",
            x, y, x + width, y, x + width, y + height, x, y + height)
    end

    local k = 0.55228475
    local c = math.floor(radius * (1 - k))

    return string.format(
        "m %d %d l %d %d b %d %d %d %d %d %d l %d %d b %d %d %d %d %d %d l %d %d b %d %d %d %d %d %d l %d %d b %d %d %d %d %d %d c",
        x + radius, y,
        x + width - radius, y,
        x + width - c, y, x + width, y + c, x + width, y + radius,
        x + width, y + height - radius,
        x + width, y + height - c, x + width - c, y + height, x + width - radius, y + height,
        x + radius, y + height,
        x + c, y + height, x, y + height - c, x, y + height - radius,
        x, y + radius,
        x, y + c, x + c, y, x + radius, y
    )
end

local function get_osd_size()
    local width = mp.get_property_number("osd-width", 0)
    local height = mp.get_property_number("osd-height", 0)

    if not width or width <= 0 or not height or height <= 0 then
        return 1280, 720
    end

    return width, height
end

local function build_layout()
    local screen_w, screen_h = get_osd_size()
    local scale = math.min(screen_w / 1280, screen_h / 720)
    scale = math.max(0.55, math.min(scale, 2.4))

    local unit = math.max(10, math.floor(20 * scale))
    local margin = math.floor(unit * 1.6)
    local panel_w = math.min(screen_w - margin * 2, math.floor(860 * scale))
    local panel_h = math.min(screen_h - margin * 2, math.floor(500 * scale))
    local x = math.floor((screen_w - panel_w) / 2)
    local y = math.floor((screen_h - panel_h) / 2)

    local pad = math.floor(unit * 1.5)
    local header_fs = math.floor(unit * 1.7)
    local small_fs = math.floor(unit * 0.65)
    local row_fs = math.floor(unit * 1.0)
    local label_fs = math.max(7, math.floor(unit * 0.55))
    local row_h = math.floor(unit * 1.8)
    local gap = math.floor(unit * 1.2)
    local content_x = x + pad
    local content_w = panel_w - pad * 2
    local col_w = math.floor((content_w - gap) / 2)
    local sep_y = y + pad + math.floor(header_fs * 1.65)
    local rows_y = sep_y + math.floor(unit * 0.85)
    local rows_end = rows_y + row_h * 5
    local footer_y = y + panel_h - pad - small_fs
    local bars_bottom = footer_y - math.floor(unit * 1.7)
    local available_h = bars_bottom - rows_end - math.floor(unit * 1.1)
    local bars_h = math.max(0, math.min(math.floor(unit * 5.4), available_h))
    local bar_step = content_w / 10
    local bar_w = math.max(3, math.floor(math.min(unit * 2.0, bar_step * 0.55)))

    return {
        screen_w = screen_w,
        screen_h = screen_h,
        unit = unit,
        x = x,
        y = y,
        w = panel_w,
        h = panel_h,
        pad = pad,
        header_fs = header_fs,
        small_fs = small_fs,
        row_fs = row_fs,
        label_fs = label_fs,
        row_h = row_h,
        gap = gap,
        col_w = col_w,
        sep_y = sep_y,
        rows_y = rows_y,
        footer_y = footer_y,
        bars_y = bars_bottom - bars_h,
        bars_h = bars_h,
        bars_bottom = bars_bottom,
        bar_x = content_x,
        bar_step = bar_step,
        bar_w = bar_w,
        labels_y = bars_bottom + math.floor(unit * 0.22),
    }
end

local function preset_rect(layout, index)
    local num_cols = 5
    local col = (index - 1) % num_cols
    local row = math.floor((index - 1) / num_cols)
    return layout.x + layout.pad + col * (layout.col_w + layout.gap),
           layout.rows_y + row * layout.row_h,
           layout.col_w,
           layout.row_h
end

local function preset_at(x, y, layout)
    if x < layout.x or x > layout.x + layout.w or y < layout.y or y > layout.y + layout.h then
        return nil
    end

    local row_inset = math.floor(layout.unit * 0.1)
    local row_height = layout.row_h - math.floor(layout.unit * 0.2)

    -- iterate backwards so that later presets (e.g. Custom) are checked first,
    -- preventing overlap with earlier presets (e.g. Dance) when clicking.
    for i = #preset_order, 1, -1 do
        local name = preset_order[i]
        local index = i
        local rect_x, rect_y, rect_w = preset_rect(layout, index)
        local rect_top = rect_y + row_inset

        if x >= rect_x and x <= rect_x + rect_w
            and y >= rect_top and y <= rect_top + row_height then
            return index, name
        end
    end

    return nil
end

local function update_mouse_area()
    if menu_visible then
        local layout = build_layout()
        mp.set_mouse_area(0, 0, layout.screen_w, layout.screen_h, "equalizer-ui")

        if not mouse_enabled then
            mp.enable_key_bindings("equalizer-ui")
            mouse_enabled = true
        end
    else
        mp.set_mouse_area(0, 0, 0, 0, "equalizer-ui")

        if mouse_enabled then
            mp.disable_key_bindings("equalizer-ui")
            mouse_enabled = false
        end
    end
end

local function panel_events(layout)
    local events = {}
    local radius = math.floor(layout.unit * 0.9)
    local shadow_radius = radius
    local border = math.max(1, math.floor(layout.unit * 0.1))

    events[#events + 1] = string.format(
        "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c&H000000&\\1a&H90&}%s",
        rounded_rect(layout.x + layout.unit * 0.3, layout.y + layout.unit * 0.4,
            layout.w, layout.h, shadow_radius)
    )

    events[#events + 1] = string.format(
        "{\\an7\\pos(0,0)\\p1\\bord%d\\3c%s\\1c%s\\1a&H12&\\shad0}%s",
        border, colors.border, colors.panel,
        rounded_rect(layout.x, layout.y, layout.w, layout.h, radius)
    )

    events[#events + 1] = string.format(
        "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s}%s",
        colors.accent,
        rounded_rect(layout.x + layout.pad, layout.y + layout.pad,
            math.floor(layout.unit * 0.25), math.floor(layout.header_fs * 1.1),
            math.floor(layout.unit * 0.125))
    )

    events[#events + 1] = string.format(
        "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s\\1a&H40&}%s",
        colors.separator,
        rounded_rect(layout.x + layout.pad, layout.sep_y,
            layout.w - layout.pad * 2, math.max(1, math.floor(layout.unit * 0.08)), 1)
    )

    local selected_index = 1
    for index, name in ipairs(preset_order) do
        if name == current_preset then
            selected_index = index
            break
        end
    end

    local num_cols = 5
    local selected_col = (selected_index - 1) % num_cols
    local selected_row = math.floor((selected_index - 1) / num_cols)
    local highlight_x = layout.x + layout.pad + selected_col * (layout.col_w + layout.gap)
    local highlight_y = layout.rows_y + selected_row * layout.row_h + math.floor(layout.unit * 0.1)

    events[#events + 1] = string.format(
        "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s\\1a&H68&}%s",
        colors.accent,
        rounded_rect(highlight_x, highlight_y, layout.col_w,
            layout.row_h - math.floor(layout.unit * 0.2), math.floor(layout.unit * 0.45))
    )

    if hovered_preset and hovered_preset ~= selected_index then
        local hover_x, hover_y = preset_rect(layout, hovered_preset)
        events[#events + 1] = string.format(
            "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s\\1a&H58&}%s",
            colors.accent,
            rounded_rect(hover_x, hover_y + math.floor(layout.unit * 0.1), layout.col_w,
                layout.row_h - math.floor(layout.unit * 0.2), math.floor(layout.unit * 0.45))
        )
    end

    local center_y = layout.bars_y + math.floor(layout.bars_h / 2)

    for index = 1, #bands do
        local bar_x = math.floor(layout.bar_x + (index - 1) * layout.bar_step
            + (layout.bar_step - layout.bar_w) / 2)

        events[#events + 1] = string.format(
            "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s\\1a&H20&}%s",
            colors.track,
            rounded_rect(bar_x, layout.bars_y, layout.bar_w, layout.bars_h,
                math.floor(layout.bar_w / 2))
        )
    end

    events[#events + 1] = string.format(
        "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s\\1a&H70&}%s",
        colors.center,
        rounded_rect(layout.bar_x, center_y - 1, layout.w - layout.pad * 2, 2, 1)
    )

    for index, gain in ipairs(presets[current_preset]) do
        if gain ~= 0 and layout.bars_h > 0 then
            local bar_x = math.floor(layout.bar_x + (index - 1) * layout.bar_step
                + (layout.bar_step - layout.bar_w) / 2)
            local value_h = math.max(
                math.floor(layout.unit * 0.45),
                math.floor(math.abs(gain) / 7 * (layout.bars_h / 2 - layout.unit * 0.3))
            )
            value_h = math.min(value_h, math.floor(layout.bars_h / 2))
            local fill_y = gain >= 0 and center_y - value_h or center_y
            local fill_radius = math.min(math.floor(layout.bar_w / 2), math.floor(value_h / 2))

            events[#events + 1] = string.format(
                "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s}%s",
                colors.accent,
                rounded_rect(bar_x, fill_y, layout.bar_w, value_h, fill_radius)
            )
        end
    end

    return table.concat(events, "\n")
end

local function text_events(layout)
    local events = {}
    local title_x = layout.x + layout.pad + math.floor(layout.unit * 0.55)
    local subtitle_y = layout.y + layout.pad + math.floor(layout.header_fs * 1.02)

    events[#events + 1] = string.format(
        "{\\an7\\pos(%d,%d)\\fn%s\\fs%d\\b1\\fsp1\\c%s}EQUALIZER",
        title_x, layout.y + layout.pad, font, layout.header_fs, colors.text
    )

    events[#events + 1] = string.format(
        "{\\an7\\pos(%d,%d)\\fn%s\\fs%d\\fsp1\\c%s}10-BAND EQ",
        title_x, subtitle_y, font, layout.small_fs, colors.muted
    )

    events[#events + 1] = string.format(
        "{\\an9\\pos(%d,%d)\\fn%s\\fs%d\\c%s}CURRENT{\\c%s}  %s",
        layout.x + layout.w - layout.pad,
        layout.y + layout.pad + math.floor(layout.unit * 0.15),
        font, layout.small_fs, colors.muted, colors.accent, current_preset:upper()
    )

    for index, name in ipairs(preset_order) do
        local col = index <= 5 and 0 or 1
        local row = (index - 1) % 5
        local x = layout.x + layout.pad + col * (layout.col_w + layout.gap)
        local y = layout.rows_y + row * layout.row_h
            + math.floor((layout.row_h - layout.row_fs) / 2)
        local selected = name == current_preset
        local hovered = index == hovered_preset
        local marker = selected and "▸" or " "
        local key_color = selected and colors.accent or (hovered and colors.accent or colors.dim)
        local name_color = selected and colors.text or (hovered and colors.text or colors.muted)
        local bold = selected and "1" or "0"

        events[#events + 1] = string.format(
            "{\\an7\\pos(%d,%d)\\fn%s\\fs%d\\b%s\\c%s}%s{\\c%s} %d{\\c%s}   %s",
            math.floor(x + layout.unit * 0.55), y,
            font, layout.row_fs, bold,
            key_color, marker, key_color, index - 1, name_color, name
        )
    end

    events[#events + 1] = string.format(
        "{\\an7\\pos(%d,%d)\\fn%s\\fs%d\\b1\\fsp1\\c%s}RESPONSE",
        layout.x + layout.pad,
        layout.bars_y - math.floor(layout.unit * 0.85),
        font, layout.label_fs, colors.muted
    )

    for index, label in ipairs(band_labels) do
        local center_x = math.floor(layout.bar_x + (index - 0.5) * layout.bar_step)
        events[#events + 1] = string.format(
            "{\\an8\\pos(%d,%d)\\fn%s\\fs%d\\c%s}%s",
            center_x, layout.labels_y, font, layout.label_fs, colors.dim, label
        )
    end

    events[#events + 1] = string.format(
        "{\\an7\\pos(%d,%d)\\fn%s\\fs%d\\c%s}Click{\\c%s} / {\\c%s}0-9{\\c%s} select   {\\c%s}Wheel{\\c%s} cycle   {\\c%s}Shift+E{\\c%s} next",
        layout.x + layout.pad, layout.footer_y,
        font, layout.small_fs,
        colors.accent, colors.muted,
        colors.accent, colors.muted,
        colors.accent, colors.muted,
        colors.accent, colors.muted
    )

    events[#events + 1] = string.format(
        "{\\an9\\pos(%d,%d)\\fn%s\\fs%d\\c%s}Ctrl+E{\\c%s} close",
        layout.x + layout.w - layout.pad, layout.footer_y,
        font, layout.small_fs,
        colors.accent, colors.muted
    )

    return table.concat(events, "\n")
end

local function render_menu()
    if not menu_visible then
        return
    end

    local layout = build_layout()

    if not ui.panel then
        ui.panel = mp.create_osd_overlay("ass-events")
        ui.panel.z = 10
    end

    if not ui.text then
        ui.text = mp.create_osd_overlay("ass-events")
        ui.text.z = 11
    end

    for _, overlay in pairs(ui) do
        overlay.res_x = layout.screen_w
        overlay.res_y = layout.screen_h
    end

    ui.panel.data = panel_events(layout)
    ui.text.data = text_events(layout)
    ui.panel:update()
    ui.text:update()
end

local function show_menu()
    menu_visible = true
    hovered_preset = nil
    render_menu()
    update_mouse_area()
end

local function close_menu()
    menu_visible = false
    hovered_preset = nil
    for _, overlay in pairs(ui) do
        overlay:remove()
    end
    ui = {}
    update_mouse_area()
end

local function show_toast(name)
    mp.osd_message(string.format(
        "{\\fn%s\\fs30\\b1\\c%s}EQUALIZER{\\c%s}   %s",
        font, colors.accent, colors.text, name
    ), 1500)
end

local function apply_preset(name, quiet)
    if name == "Custom" then
        local preset = load_custom_preset()
        if preset then
            set_preset(preset)
        else
            mp.osd_message("No custom preset file", 1500)
        end
        if menu_visible then render_menu() end
        if not quiet then show_toast(name) end
        return
    end

    if not presets[name] then
        return
    end

    current_preset = name
    local active_filters = mp.get_property("af") or ""
    if active_filters:find("@eq", 1, true) then
        mp.command_native({"af", "remove", "@eq"})
    end
    mp.command_native({"af", "add", build_filter(presets[name])})
    save_state()

    if menu_visible then
        render_menu()
    elseif not quiet then
        show_toast(name)
    end
end

local function update_hover(x, y)
    if not menu_visible then
        return
    end

    local layout = build_layout()
    local index = preset_at(x, y, layout)

    if index ~= hovered_preset then
        hovered_preset = index
        render_menu()
    end
end

local function handle_mouse_click(x, y)
    if not menu_visible then
        return
    end

    local layout = build_layout()

    if x < layout.x or x > layout.x + layout.w or y < layout.y or y > layout.y + layout.h then
        close_menu()
        return
    end

    local index, name = preset_at(x, y, layout)
    if index then
        hovered_preset = index
        apply_preset(name)
    end
end

local function toggle_menu()
    if menu_visible then
        close_menu()
    else
        show_menu()
    end
end

local function cycle_preset(step)
    local current_index = 1
    for index, name in ipairs(preset_order) do
        if name == current_preset then
            current_index = index
            break
        end
    end

    local next_index = ((current_index - 1 + step) % #preset_order) + 1
    apply_preset(preset_order[next_index])
end

mp.set_key_bindings({
    {"mbtn_left",
        function()
            if menu_visible then
                local x, y = mp.get_mouse_pos()
                handle_mouse_click(x, y)
            end
        end,
        function() end},
    {"wheel_up", function()
        if menu_visible then
            cycle_preset(1)
        end
    end},
    {"wheel_down", function()
        if menu_visible then
            cycle_preset(-1)
        end
    end},
}, "equalizer-ui", "force")

load_state()

mp.add_key_binding(nil, "menu", toggle_menu)
mp.add_key_binding(nil, "next", function() cycle_preset(1) end)
mp.add_key_binding(nil, "prev", function() cycle_preset(-1) end)

mp.add_key_binding(nil, "save-custom-preset", function()
    local preset = load_custom_preset()
    if preset then
        save_custom_preset(preset)
        set_preset(preset)
        mp.osd_message("Custom preset saved", 1500)
    else
        mp.osd_message("Failed to save custom preset", 1500)
    end
end, {repeatable=false})

mp.add_key_binding(nil, "load-custom-preset", function()
    local preset = load_custom_preset()
    if preset then
        set_preset(preset)
        mp.osd_message("Custom preset loaded", 1500)
    else
        mp.osd_message("No custom preset file", 1500)
    end
end, {repeatable=false})

for index = 0, #preset_order - 1 do
    local preset_name = preset_order[index + 1]
    mp.add_key_binding(nil, "preset-" .. index, function()
        if menu_visible then
            apply_preset(preset_name)
        end
    end)
end

mp.observe_property("mouse-pos", "native", function(_, position)
    if not menu_visible then
        return
    end

    if position and position.hover then
        update_hover(position.x, position.y)
    elseif hovered_preset then
        hovered_preset = nil
        render_menu()
    end
end)

mp.observe_property("osd-width", "number", function()
    if menu_visible then
        render_menu()
        update_mouse_area()
    end
end)

mp.observe_property("osd-height", "number", function()
    if menu_visible then
        render_menu()
        update_mouse_area()
    end
end)

mp.register_event("file-loaded", function()
    apply_preset(current_preset, true)
    if menu_visible then
        render_menu()
        update_mouse_area()
    end
end)
