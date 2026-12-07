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
local playlist = {}
local playing_index = nil
local cursor = 1
local scroll_offset = 0
local hovered_index = nil
local menu_visible = false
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

local function raw_name(entry)
    local title = entry and entry.title
    if title and title ~= "" then
        return title
    end

    local filename = entry and entry.filename or ""
    return filename:match("([^/\\]+)$") or filename
end

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

local function build_layout()
    local screen_w, screen_h = get_osd_size()
    local scale = math.min(screen_w / 1280, screen_h / 720)
    scale = math.max(0.55, math.min(scale, 2.4))

    local unit = math.max(10, math.floor(20 * scale))
    local margin = math.floor(unit * 1.6)
    local panel_w = math.min(screen_w - margin * 2, math.floor(920 * scale))
    local panel_h = math.min(screen_h - margin * 2, math.floor(560 * scale))
    local x = math.floor((screen_w - panel_w) / 2)
    local y = math.floor((screen_h - panel_h) / 2)

    local pad = math.floor(unit * 1.5)
    local header_fs = math.floor(unit * 1.7)
    local small_fs = math.floor(unit * 0.65)
    local row_fs = math.floor(unit * 1.0)
    local label_fs = math.max(7, math.floor(unit * 0.55))
    local sep_y = y + pad + math.floor(header_fs * 1.65)
    local rows_y = sep_y + math.floor(unit * 0.85)
    local footer_y = y + panel_h - pad - small_fs
    local row_h = math.floor(unit * 2.15)
    local rows_bottom = footer_y - math.floor(unit * 1.5)
    local visible_rows = math.max(3, math.floor((rows_bottom - rows_y) / row_h))
    local content_w = panel_w - pad * 2
    local scroll_w = math.max(2, math.floor(unit * 0.25))
    local scroll_x = x + panel_w - pad - scroll_w
    local text_w = content_w - scroll_w - math.floor(unit * 0.8)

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
        sep_y = sep_y,
        rows_y = rows_y,
        footer_y = footer_y,
        row_h = row_h,
        visible_rows = visible_rows,
        content_x = x + pad,
        content_w = content_w,
        text_w = text_w,
        scroll_x = scroll_x,
        scroll_w = scroll_w,
    }
end

local function max_scroll(layout)
    return math.max(0, #playlist - layout.visible_rows)
end

local function row_rect(layout, index)
    if index < 1 or index > #playlist then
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

    if index >= 1 and index <= #playlist then
        return index
    end

    return nil
end

local function ensure_cursor_visible(layout)
    if #playlist == 0 then
        scroll_offset = 0
        return
    end

    cursor = clamp(cursor, 1, #playlist)

    if cursor - 1 < scroll_offset then
        scroll_offset = cursor - 1
    elseif cursor - 1 >= scroll_offset + layout.visible_rows then
        scroll_offset = cursor - layout.visible_rows
    end

    scroll_offset = clamp(scroll_offset, 0, max_scroll(layout))
end

local function refresh_data()
    playlist = mp.get_property_native("playlist") or {}
    local position = mp.get_property_number("playlist-pos", -1)
    playing_index = position and position >= 0 and position + 1 or nil

    if #playlist == 0 then
        cursor = 1
        scroll_offset = 0
        hovered_index = nil
    else
        cursor = clamp(cursor, 1, #playlist)
        if hovered_index and hovered_index > #playlist then
            hovered_index = nil
        end
    end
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

    if playing_index then
        local playing_x, playing_y = row_rect(layout, playing_index)
        if playing_x then
            events[#events + 1] = string.format(
                "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s}%s",
                colors.accent,
                rounded_rect(playing_x + math.floor(layout.unit * 0.15),
                    playing_y + math.floor(layout.unit * 0.45),
                    math.max(2, math.floor(layout.unit * 0.2)),
                    layout.row_h - math.floor(layout.unit * 0.9),
                    math.floor(layout.unit * 0.1))
            )
        end
    end

    if #playlist > layout.visible_rows then
        local track_y = layout.rows_y
        local track_h = layout.visible_rows * layout.row_h - highlight_inset * 2
        local thumb_h = math.max(
            math.floor(layout.unit * 1.2),
            math.floor(track_h * layout.visible_rows / #playlist)
        )
        local max_offset = max_scroll(layout)
        local thumb_y = track_y + math.floor((track_h - thumb_h) * scroll_offset / math.max(1, max_offset))

        events[#events + 1] = string.format(
            "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s\\1a&H60&}%s",
            colors.track,
            rounded_rect(layout.scroll_x, track_y, layout.scroll_w, track_h,
                math.floor(layout.scroll_w / 2))
        )

        events[#events + 1] = string.format(
            "{\\an7\\pos(0,0)\\p1\\bord0\\shad0\\1c%s\\1a&H20&}%s",
            colors.accent,
            rounded_rect(layout.scroll_x, thumb_y, layout.scroll_w, thumb_h,
                math.floor(layout.scroll_w / 2))
        )
    end

    return table.concat(events, "\n")
end

local function text_events(layout)
    local events = {}
    local title_x = layout.x + layout.pad + math.floor(layout.unit * 0.55)
    local subtitle_y = layout.y + layout.pad + math.floor(layout.header_fs * 1.02)
    local total = #playlist

    events[#events + 1] = string.format(
        "{\\an7\\pos(%d,%d)\\fn%s\\fs%d\\b1\\fsp1\\c%s}PLAYLIST",
        title_x, layout.y + layout.pad, font, layout.header_fs, colors.text
    )

    events[#events + 1] = string.format(
        "{\\an7\\pos(%d,%d)\\fn%s\\fs%d\\fsp1\\c%s}%d %s",
        title_x, subtitle_y, font, layout.small_fs, colors.muted,
        total, total == 1 and "ITEM" or "ITEMS"
    )

    local status = "EMPTY"
    if playing_index then
        status = string.format("NOW PLAYING  %d/%d", playing_index, total)
    elseif total > 0 then
        status = string.format("READY  %d", total)
    end

    events[#events + 1] = string.format(
        "{\\an9\\pos(%d,%d)\\fn%s\\fs%d\\c%s}%s",
        layout.x + layout.w - layout.pad,
        layout.y + layout.pad + math.floor(layout.unit * 0.15),
        font, layout.small_fs, colors.accent, status
    )

    if total == 0 then
        local center_x = layout.x + math.floor(layout.w / 2)
        local center_y = layout.rows_y + math.floor(layout.visible_rows * layout.row_h / 2) - layout.unit
        events[#events + 1] = string.format(
            "{\\an5\\pos(%d,%d)\\fn%s\\fs%d\\b1\\fsp1\\c%s}PLAYLIST IS EMPTY",
            center_x, center_y, font, layout.row_fs, colors.muted
        )
        events[#events + 1] = string.format(
            "{\\an5\\pos(%d,%d)\\fn%s\\fs%d\\c%s}Open files to add them",
            center_x, center_y + math.floor(layout.unit * 1.8),
            font, layout.small_fs, colors.dim
        )
    else
        local digits = math.max(2, #tostring(total))
        for index, entry in ipairs(playlist) do
            local rect_x, rect_y, rect_w, rect_h = row_rect(layout, index)
            if rect_x then
                local text_y = rect_y + math.floor((rect_h - layout.row_fs) / 2)
                local current = index == playing_index
                local selected = index == cursor
                local hovered = index == hovered_index
                local marker = " "
                if current and selected then
                    marker = "➤"
                elseif current then
                    marker = "▶"
                elseif selected then
                    marker = "▸"
                end

                local name_color = current and colors.accent or (selected or hovered) and colors.text or colors.muted
                local marker_color = current and colors.accent or selected and colors.accent or colors.dim
                local index_color = current and colors.accent or selected and colors.text or colors.dim
                local bold = (current or selected) and "1" or "0"
                local number = string.format("%0" .. digits .. "d", index)
                local name = escape_ass(raw_name(entry))

                events[#events + 1] = string.format(
                    "{\\an7\\pos(%d,%d)\\clip(%d,%d,%d,%d)\\fn%s\\fs%d\\b%s\\c%s}%s{\\c%s} %s{\\c%s} %s",
                    rect_x + math.floor(layout.unit * 0.45), text_y,
                    rect_x, rect_y, rect_x + rect_w, rect_y + rect_h,
                    font, layout.row_fs, bold,
                    index_color, number,
                    marker_color, marker,
                    name_color, name
                )
            end
        end
    end

    events[#events + 1] = string.format(
        "{\\an7\\pos(%d,%d)\\fn%s\\fs%d\\c%s}↑↓{\\c%s} move   {\\c%s}PgUp/PgDn{\\c%s} page   {\\c%s}Enter{\\c%s} play   {\\c%s}BS{\\c%s} remove   {\\c%s}Esc{\\c%s} close",
        layout.x + layout.pad, layout.footer_y,
        font, layout.small_fs,
        colors.accent, colors.muted,
        colors.accent, colors.muted,
        colors.accent, colors.muted,
        colors.accent, colors.muted,
        colors.accent, colors.muted
    )

    events[#events + 1] = string.format(
        "{\\an9\\pos(%d,%d)\\fn%s\\fs%d\\c%s}Click{\\c%s} play   {\\c%s}Wheel{\\c%s} move",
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
        mp.set_mouse_area(0, 0, layout.screen_w, layout.screen_h, "playlist-ui")

        if not mouse_enabled then
            mp.enable_key_bindings("playlist-ui")
            mouse_enabled = true
        end
    else
        mp.set_mouse_area(0, 0, 0, 0, "playlist-ui")

        if mouse_enabled then
            mp.disable_key_bindings("playlist-ui")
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
    refresh_data()
    menu_visible = true
    hovered_index = nil
    cursor = playing_index or 1
    scroll_offset = 0

    local layout = build_layout()
    if #playlist > 0 then
        scroll_offset = clamp(
            cursor - 1 - math.floor(layout.visible_rows / 2),
            0,
            max_scroll(layout)
        )
    end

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

local function move_cursor(delta)
    if #playlist == 0 then
        return
    end

    cursor = clamp(cursor + delta, 1, #playlist)
    render_menu()
end

local function move_page(delta)
    if #playlist == 0 then
        return
    end

    local layout = build_layout()
    cursor = clamp(cursor + delta * layout.visible_rows, 1, #playlist)
    render_menu()
end

local function move_home()
    if #playlist == 0 then
        return
    end

    cursor = 1
    render_menu()
end

local function move_end()
    if #playlist == 0 then
        return
    end

    cursor = #playlist
    render_menu()
end

local function play_cursor()
    if #playlist == 0 then
        return
    end

    mp.commandv("playlist-play-index", cursor - 1)
    close_menu()
end

local function remove_cursor()
    if #playlist == 0 then
        return
    end

    local index = cursor
    mp.commandv("playlist-remove", index - 1)
    refresh_data()

    if #playlist == 0 then
        close_menu()
        return
    end

    cursor = clamp(index, 1, #playlist)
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
        play_cursor()
    end
end

mp.set_key_bindings({
    {"UP", function() move_cursor(-1) end},
    {"DOWN", function() move_cursor(1) end},
    {"PGUP", function() move_page(-1) end},
    {"PGDWN", function() move_page(1) end},
    {"HOME", move_home},
    {"END", move_end},
    {"ENTER", play_cursor},
    {"KP_ENTER", play_cursor},
    {"RIGHT", play_cursor},
    {"BS", remove_cursor},
    {"DEL", remove_cursor},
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
}, "playlist-ui", "force")

mp.add_key_binding(nil, "toggle", toggle_menu)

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

mp.observe_property("playlist", "native", function()
    if menu_visible then
        refresh_data()
        render_menu()
    end
end)

mp.observe_property("playlist-pos", "number", function()
    if menu_visible then
        refresh_data()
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
    if menu_visible then
        refresh_data()
        render_menu()
        update_mouse_area()
    end
end)
