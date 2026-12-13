local ratios = {
    {name = "Default", value = "no"},
    {name = "1:1", value = "1:1"},
    {name = "4:3", value = "4:3"},
    {name = "16:9", value = "16:9"},
    {name = "16:10", value = "16:10"},
    {name = "2.21:1", value = "2.21:1"},
    {name = "2.35:1", value = "2.35:1"},
    {name = "2.39:1", value = "2.39:1"},
    {name = "5:4", value = "5:4"},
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
}

local font = "Adwaita Sans"
local menu_visible = false
local hovered_index = nil
local cursor = 1
local scroll_offset = 0
local current_index = 1
local custom_value = nil
local mouse_enabled = false
local ui = {}

local function get_osd_size()
    local width = mp.get_property_number("osd-width", 0)
    local height = mp.get_property_number("osd-height", 0)

    if not width or width <= 0 or not height or height <= 0 then
        return 1280, 720
    end

    return width, height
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

local function escape_ass(text)
    text = tostring(text or ""):gsub("[\r\n]+", " ")
    return text:gsub("[\\{}]", function(character)
        return "\\" .. character
    end)
end

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

local function parse_ratio(value)
    if not value or value == "" or value == "no" then
        return nil
    end

    local width, height = value:match("^%s*([%d%.]+)%s*[:/]%s*([%d%.]+)%s*$")
    if width and height then
        local numerator = tonumber(width)
        local denominator = tonumber(height)
        if numerator and denominator and denominator ~= 0 then
            return numerator / denominator
        end
    end

    return tonumber(value)
end

local function find_ratio_index(value)
    if not value or value == "" or value == "no" then
        return 1
    end

    local number = parse_ratio(value)
    if not number or number <= 0 then
        return 1
    end

    for index, entry in ipairs(ratios) do
        local candidate = parse_ratio(entry.value)
        if candidate and math.abs(candidate - number) < 0.005 then
            return index
        end
    end

    return nil
end

local function source_aspect_label()
    local aspect = mp.get_property_number("video-params/aspect")
    if aspect and aspect > 0 then
        return string.format("%.2f:1", aspect)
    end

    return "auto"
end

local function default_label()
    return string.format("Default (%s)", source_aspect_label())
end

local function current_label()
    if custom_value then
        return custom_value
    end

    local entry = ratios[current_index]
    if not entry or entry.value == "no" then
        return default_label()
    end

    return entry.name
end

local function current_override()
    local value = mp.get_property("file-local-options/video-aspect-override")
    if not value or value == "" then
        value = mp.get_property("video-aspect-override")
    end

    return value
end

local function publish_label()
    mp.set_property("user-data/aspect-ratio/label", current_label())
end

local function refresh_current()
    local value = current_override()
    local index = find_ratio_index(value)

    if index then
        current_index = index
        custom_value = nil
    else
        current_index = 1
        custom_value = (value and value ~= "" and value) or nil
    end

    publish_label()
end

local function build_layout()
    local screen_w, screen_h = get_osd_size()
    local scale = math.min(screen_w / 1280, screen_h / 720)
    scale = math.max(0.55, math.min(scale, 2.4))

    local unit = math.max(10, math.floor(20 * scale))
    local margin = math.floor(unit * 1.6)
    local panel_w = math.min(screen_w - margin * 2, math.floor(520 * scale))
    local panel_h = math.min(screen_h - margin * 2, math.floor(580 * scale))
    local x = math.floor((screen_w - panel_w) / 2)
    local y = math.floor((screen_h - panel_h) / 2)

    local pad = math.floor(unit * 1.5)
    local header_fs = math.floor(unit * 1.7)
    local small_fs = math.floor(unit * 0.65)
    local row_fs = math.floor(unit * 1.0)
    local sep_y = y + pad + math.floor(header_fs * 1.65)
    local rows_y = sep_y + math.floor(unit * 0.85)
    local footer_y = y + panel_h - pad - small_fs
    local row_h = math.floor(unit * 2.0)
    local rows_bottom = footer_y - math.floor(unit * 1.5)
    local visible_rows = math.max(3, math.floor((rows_bottom - rows_y) / row_h))
    local content_w = panel_w - pad * 2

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
        sep_y = sep_y,
        rows_y = rows_y,
        footer_y = footer_y,
        row_h = row_h,
        visible_rows = visible_rows,
        content_x = x + pad,
        content_w = content_w,
    }
end

local function max_scroll(layout)
    return math.max(0, #ratios - layout.visible_rows)
end

local function row_rect(layout, index)
    if index < 1 or index > #ratios then
        return nil
    end

    local position = index - scroll_offset
    if position < 1 or position > layout.visible_rows then
        return nil
    end

    return layout.content_x,
           layout.rows_y + (position - 1) * layout.row_h,
           layout.content_w,
           layout.row_h
end

local function row_at(x, y, layout)
    if x < layout.content_x or x > layout.content_x + layout.content_w then
        return nil
    end

    if y < layout.rows_y or y >= layout.rows_y + layout.visible_rows * layout.row_h then
        return nil
    end

    local position = math.floor((y - layout.rows_y) / layout.row_h) + 1
    local index = scroll_offset + position

    if index >= 1 and index <= #ratios then
        return index
    end

    return nil
end

local function ensure_cursor_visible(layout)
    cursor = clamp(cursor, 1, #ratios)

    if cursor - 1 < scroll_offset then
        scroll_offset = cursor - 1
    elseif cursor - 1 >= scroll_offset + layout.visible_rows then
        scroll_offset = cursor - layout.visible_rows
    end

    scroll_offset = clamp(scroll_offset, 0, max_scroll(layout))
end

local function panel_events(layout)
    local events = {}
    local radius = math.floor(layout.unit * 0.9)
    local border = math.max(1, math.floor(layout.unit * 0.1))

    events[#events + 1] = string.format(
        "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c&H000000&\\1a&H90&}%s",
        rounded_rect(layout.x + layout.unit * 0.3, layout.y + layout.unit * 0.4,
            layout.w, layout.h, radius)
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

    local highlight_inset = math.floor(layout.unit * 0.12)
    local highlight_h = layout.row_h - highlight_inset * 2

    if hovered_index and hovered_index ~= cursor then
        local rect_x, rect_y, rect_w = row_rect(layout, hovered_index)
        if rect_x then
            events[#events + 1] = string.format(
                "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s\\1a&H58&}%s",
                colors.accent,
                rounded_rect(rect_x, rect_y + highlight_inset, rect_w, highlight_h,
                    math.floor(layout.unit * 0.45))
            )
        end
    end

    local cursor_x, cursor_y, cursor_w = row_rect(layout, cursor)
    if cursor_x then
        events[#events + 1] = string.format(
            "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s\\1a&H70&}%s",
            colors.accent,
            rounded_rect(cursor_x, cursor_y + highlight_inset, cursor_w, highlight_h,
                math.floor(layout.unit * 0.45))
        )
    end

    if not custom_value then
        local active_x, active_y = row_rect(layout, current_index)
        if active_x then
            events[#events + 1] = string.format(
                "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s}%s",
                colors.accent,
                rounded_rect(active_x + math.floor(layout.unit * 0.15),
                    active_y + math.floor(layout.unit * 0.45),
                    math.max(2, math.floor(layout.unit * 0.2)),
                    layout.row_h - math.floor(layout.unit * 0.9),
                    math.floor(layout.unit * 0.1))
            )
        end
    end

    if #ratios > layout.visible_rows then
        local scroll_w = math.max(2, math.floor(layout.unit * 0.25))
        local scroll_x = layout.x + layout.w - layout.pad - scroll_w
        local track_y = layout.rows_y
        local track_h = layout.visible_rows * layout.row_h - highlight_inset * 2
        local thumb_h = math.max(
            math.floor(layout.unit * 1.2),
            math.floor(track_h * layout.visible_rows / #ratios)
        )
        local max_offset = max_scroll(layout)
        local thumb_y = track_y + math.floor((track_h - thumb_h) * scroll_offset / math.max(1, max_offset))

        events[#events + 1] = string.format(
            "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s\\1a&H60&}%s",
            colors.track,
            rounded_rect(scroll_x, track_y, scroll_w, track_h,
                math.floor(scroll_w / 2))
        )

        events[#events + 1] = string.format(
            "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s\\1a&H20&}%s",
            colors.accent,
            rounded_rect(scroll_x, thumb_y, scroll_w, thumb_h,
                math.floor(scroll_w / 2))
        )
    end

    return table.concat(events, "\n")
end

local function text_events(layout)
    local events = {}
    local title_x = layout.x + layout.pad + math.floor(layout.unit * 0.55)
    local subtitle_y = layout.y + layout.pad + math.floor(layout.header_fs * 1.02)

    events[#events + 1] = string.format(
        "{\\an7\\pos(%d,%d)\\fn%s\\fs%d\\b1\\fsp1\\c%s}ASPECT RATIO",
        title_x, layout.y + layout.pad, font, layout.header_fs, colors.text
    )

    events[#events + 1] = string.format(
        "{\\an7\\pos(%d,%d)\\fn%s\\fs%d\\fsp1\\c%s}FILE-LOCAL OVERRIDE",
        title_x, subtitle_y, font, layout.small_fs, colors.muted
    )

    events[#events + 1] = string.format(
        "{\\an9\\pos(%d,%d)\\fn%s\\fs%d\\c%s}%s{\\c%s}  %s",
        layout.x + layout.w - layout.pad,
        layout.y + layout.pad + math.floor(layout.unit * 0.15),
        font, layout.small_fs,
        custom_value and colors.muted or colors.accent,
        custom_value and "CUSTOM" or "CURRENT",
        colors.text, escape_ass(current_label())
    )

    for index, entry in ipairs(ratios) do
        local rect_x, rect_y, rect_w, rect_h = row_rect(layout, index)
        if rect_x then
            local text_y = rect_y + math.floor((rect_h - layout.row_fs) / 2)
            local active = not custom_value and index == current_index
            local selected = index == cursor
            local hovered = index == hovered_index
            local marker = " "
            if active then
                marker = "●"
            elseif selected then
                marker = "▸"
            end

            local name_color = active and colors.accent or (selected or hovered) and colors.text or colors.muted
            local marker_color = active and colors.accent or selected and colors.accent or colors.dim
            local bold = (active or selected) and "1" or "0"
            local label = entry.name
            if entry.value == "no" then
                label = string.format("Default   %s", source_aspect_label())
            end

            events[#events + 1] = string.format(
                "{\\an7\\pos(%d,%d)\\clip(%d,%d,%d,%d)\\fn%s\\fs%d\\b%s\\c%s}%s{\\c%s} %s",
                rect_x + math.floor(layout.unit * 0.45), text_y,
                rect_x, rect_y, rect_x + rect_w, rect_y + rect_h,
                font, layout.row_fs, bold,
                marker_color, marker,
                name_color, escape_ass(label)
            )
        end
    end

    events[#events + 1] = string.format(
        "{\\an7\\pos(%d,%d)\\fn%s\\fs%d\\c%s}↑↓{\\c%s} move   {\\c%s}Enter{\\c%s} apply   {\\c%s}Esc{\\c%s} close",
        layout.x + layout.pad, layout.footer_y,
        font, layout.small_fs,
        colors.accent, colors.muted,
        colors.accent, colors.muted,
        colors.accent, colors.muted
    )

    events[#events + 1] = string.format(
        "{\\an9\\pos(%d,%d)\\fn%s\\fs%d\\c%s}Click{\\c%s} apply   {\\c%s}Wheel{\\c%s} move",
        layout.x + layout.w - layout.pad, layout.footer_y,
        font, layout.small_fs,
        colors.accent, colors.muted,
        colors.accent, colors.muted
    )

    return table.concat(events, "\n")
end

local function render_menu()
    if not menu_visible then
        return
    end

    local layout = build_layout()
    ensure_cursor_visible(layout)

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

local function update_mouse_area()
    if menu_visible then
        local layout = build_layout()
        mp.set_mouse_area(0, 0, layout.screen_w, layout.screen_h, "aspect-ratio-ui")

        if not mouse_enabled then
            mp.enable_key_bindings("aspect-ratio-ui")
            mouse_enabled = true
        end
    else
        mp.set_mouse_area(0, 0, 0, 0, "aspect-ratio-ui")

        if mouse_enabled then
            mp.disable_key_bindings("aspect-ratio-ui")
            mouse_enabled = false
        end
    end
end

local function close_menu()
    menu_visible = false
    hovered_index = nil
    for _, overlay in pairs(ui) do
        overlay:remove()
    end
    ui = {}
    update_mouse_area()
end

local function show_menu()
    refresh_current()
    menu_visible = true
    hovered_index = nil
    cursor = current_index or 1
    scroll_offset = 0

    local layout = build_layout()
    scroll_offset = clamp(
        cursor - 1 - math.floor(layout.visible_rows / 2),
        0,
        max_scroll(layout)
    )

    render_menu()
    update_mouse_area()
end

local function toggle_menu()
    if menu_visible then
        close_menu()
    else
        show_menu()
    end
end

local function show_toast()
    mp.osd_message(string.format(
        "{\\fn%s\\fs28\\b1\\c%s}ASPECT RATIO{\\c%s}   %s",
        font, colors.accent, colors.text, escape_ass(current_label())
    ), 1500)
end

local function apply_ratio(index, quiet)
    local entry = ratios[index]
    if not entry then
        return
    end

    mp.set_property("file-local-options/video-aspect-override", entry.value)
    current_index = index
    custom_value = nil
    publish_label()

    if menu_visible then
        render_menu()
    elseif not quiet then
        show_toast()
    end
end

local function apply_cursor()
    if not menu_visible then
        return
    end

    apply_ratio(cursor, true)
    close_menu()
end

local function move_cursor(delta)
    cursor = clamp(cursor + delta, 1, #ratios)
    render_menu()
end

local function move_home()
    cursor = 1
    render_menu()
end

local function move_end()
    cursor = #ratios
    render_menu()
end

local function update_hover(x, y)
    if not menu_visible then
        return
    end

    local layout = build_layout()
    local index = row_at(x, y, layout)

    if index ~= hovered_index then
        hovered_index = index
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

    local index = row_at(x, y, layout)
    if index then
        cursor = index
        apply_cursor()
    end
end

local function cycle_ratio(step)
    local base = current_index or 1
    local index = ((base - 1 + step) % #ratios) + 1
    apply_ratio(index)
end

mp.set_key_bindings({
    {"UP", function() move_cursor(-1) end},
    {"DOWN", function() move_cursor(1) end},
    {"HOME", move_home},
    {"END", move_end},
    {"ENTER", apply_cursor},
    {"KP_ENTER", apply_cursor},
    {"ESC", close_menu},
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
            move_cursor(-1)
        end
    end},
    {"wheel_down", function()
        if menu_visible then
            move_cursor(1)
        end
    end},
}, "aspect-ratio-ui", "force")

refresh_current()

mp.add_key_binding(nil, "toggle", toggle_menu)
mp.add_key_binding(nil, "next", function() cycle_ratio(1) end)
mp.add_key_binding(nil, "prev", function() cycle_ratio(-1) end)

mp.observe_property("mouse-pos", "native", function(_, position)
    if not menu_visible then
        return
    end

    if position and position.hover then
        update_hover(position.x, position.y)
    elseif hovered_index then
        hovered_index = nil
        render_menu()
    end
end)

mp.observe_property("file-local-options/video-aspect-override", "string", function()
    refresh_current()
    if menu_visible then
        render_menu()
    end
end)

mp.observe_property("video-aspect-override", "string", function()
    refresh_current()
    if menu_visible then
        render_menu()
    end
end)

mp.observe_property("video-params/aspect", "number", function()
    publish_label()
    if menu_visible then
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
    refresh_current()

    if menu_visible then
        render_menu()
        update_mouse_area()
    end
end)
