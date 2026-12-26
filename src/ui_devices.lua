local mp          = require 'mp'
local daemon      = require 'src.daemon'
local deps        = require 'src.deps'
local devices     = require 'src.devices'
local firewall    = require 'src.firewall'
local live        = require 'src.daemon_devices'
local list_search = require 'src.list_search'
local state       = require 'src.state'
local theme       = require 'src.theme'
local lang        = require 'src.lang'
local notify      = require 'src.notify'
local ui          = require 'src.ui'
local ui_input    = require 'src.ui_input'
local ui_confirm  = require 'src.ui_confirm'
local ui_choice   = require 'src.ui_choice'
local ui_request  = require 'src.ui_request'
local view        = require 'src.view'

local M = {}

local tick_every = 0.5

local colors = {
    idle     = "on_color",
    busy     = "value_color",
    paused   = "warning_color",
    offline  = "warning_color",
    unpaired = "warning_color"
}

local errors = {
    unreachable = true,
    version     = true,
    too_old     = true,
    too_new     = true,
    not_open    = true,
    busy        = true,
    wrong_code  = true,
    declined    = true,
    expired     = true,
    lost        = true
}

local timer    = nil
local handle   = nil
local starting = false

local function trim(text)
    return text:match("^%s*(.-)%s*$")
end

local function show_error(event)
    local key = "devices_pair_" .. (errors[event.error] and event.error or "failed")
    if event.port then key = "devices_pair_port" end
    notify.show(lang.t(key, { name = event.name, port = event.port }), true, "error")
end

local function report(event)
    if event.kind == "paired" or event.kind == "host" then
        notify.show(lang.t("devices_paired", { name = event.name }), true)
    elseif event.kind == "failed" then
        show_error(event)
    elseif event.kind == "host_failed" then
        notify.show(lang.t(event.error == "wrong_code" and "devices_host_wrong" or "devices_host_failed"), true, "error")
    elseif event.kind == "renamed" then
        notify.show(lang.t("configs_renamed", { from = event.from, to = event.to }))
    elseif event.kind == "rename_failed" then
        notify.show(lang.t("devices_rename_failed", { name = event.name }), true, "error")
    end
end

local function tick()
    local event = live.tick()
    if event then report(event) end
    if handle then return handle(event) end
    if event and (event.kind == "taken" or event.kind == "replace") then notify.show(lang.t("devices_taken_open", { name = event.name }), true, "warn") end
    if live.waits() then return end
    timer:kill()
    timer = nil
end

local function watch()
    if not timer then timer = mp.add_periodic_timer(tick_every, tick) end
end

function M.show(on_close)
    local v       = view.new("devices", on_close)
    local cursor  = 1
    local rows    = live.list()
    local entries = {}
    local drawn   = nil
    local missing = false
    local remote  = false
    local search

    local function down_text()
        return lang.t(missing and "devices_no_daemon" or "devices_daemon_down")
    end

    local function visible()
        return ui.visible(#rows, function(i) return search.keep(rows[i].name) end)
    end

    local function state_text(row)
        local kind, name = live.pending()
        if kind == "pair" and name == row.name then return string.format(" %s%s", theme.c("dim_text_color"), theme.escape(lang.t("devices_pairing"))) end
        local entry = entries[row.name]
        local shown = remote or row.name == devices.here
        local now   = shown and row.on and entry and colors[entry.state] and entry.state
        if not now then return "" end
        return string.format(" %s%s", theme.c(colors[now]), theme.escape(lang.t("devices_" .. now)))
    end

    local function details(row)
        local entry = entries[row.name] or {}
        local out   = {}
        if #row.addresses > 0 then out[#out + 1] = lang.t("value_set", { label = lang.t("devices_address"), value = table.concat(row.addresses, ", ") }) end
        if #row.addresses > 1 and entry.address then out[#out + 1] = lang.t("value_set", { label = lang.t("devices_connected"), value = entry.address }) end
        if entry.version then out[#out + 1] = lang.t("value_set", { label = lang.t("devices_version"), value = entry.version }) end
        if entry.warning == "too_old" or entry.warning == "too_new" then out[#out + 1] = lang.t("devices_pair_" .. entry.warning, { name = row.name }) end
        local names = live.encoder_names(entry)
        if #names > 0 then out[#out + 1] = lang.t("value_set", { label = lang.t("devices_encoders"), value = table.concat(names, ", ") }) end
        return out
    end

    local function code_text()
        local code, left = live.code()
        if not code then return "" end
        return ui.gap() .. ui.note(lang.t("devices_code", { code = code, left = string.format("%d:%02d", math.floor(left / 60), left % 60) }))
    end

    local function draw(changed_only)
        if not v.active then return end
        rows      = live.list()
        entries   = live.entries()
        remote    = live.remote()
        local vis = visible()
        if #vis > 0 and ui.position(vis, cursor) == 0 then cursor = vis[1] end
        local all = {}
        for i, row in ipairs(rows) do all[i] = details(row) end
        local body = ui.list(#vis, ui.position(vis, cursor), function(k)
            local row = rows[vis[k]]
            return string.format("%s %s%s%s", theme.escape(row.name), theme.c(row.on and "on_color" or "off_color"), theme.escape(row.on and state.opts.on_text or state.opts.off_text), state_text(row))
        end, ui.tip_lines(all) + 2)
        local hints = {}
        if #vis == 0 then
            body = search.empty()
        elseif rows[cursor].name == devices.here then
            body  = body .. ui.tips(all[cursor])
            hints = { { "Tab/Enter", "toggle" }, { "Shift+Up/Down", "move" } }
        else
            body  = body .. ui.tips(all[cursor])
            hints = { { "Tab", "toggle" }, { "Enter", "edit" }, { "Shift+Up/Down", "move" }, { "p", "pair" }, { "P", "pair_code" }, { "r", "rename" }, { "d", "delete" } }
        end
        if not starting and not daemon.running() then
            body = body .. ui.gap() .. ui.note(down_text())
        elseif not starting and not remote then
            body = body .. ui.gap() .. ui.note(lang.t("devices_remote_off"))
        end
        for _, hint in ipairs({ { "n", "new" }, { "c", "code" }, { "R", "remote" }, { "/", "search" } }) do hints[#hints + 1] = hint end
        local text = search.title(v:path(lang.t("devices_title"))) .. "\\N" .. body .. code_text() .. "\\N" .. ui.tooltip(search.hints(hints))
        if changed_only and text == drawn then return end
        drawn = text
        v:render(text)
    end

    local function move_cursor(delta)
        cursor = ui.step(visible(), cursor, delta)
        draw()
    end

    local function hovered()
        return #visible() > 0 and rows[cursor] or nil
    end

    local function busy(any)
        local kind, name = live.pending()
        if not kind or kind == "pair" and not any then return false end
        notify.show(lang.t(kind == "pair" and "devices_wait_pair" or "devices_wait_rename", { name = name or "" }), true, "warn")
        return true
    end

    local function offline()
        if daemon.running() then return false end
        notify.show(down_text(), true, "warn")
        return true
    end

    local function no_remote()
        if offline() then return true end
        if live.remote() then return false end
        notify.show(lang.t("devices_remote_needed"), true, "warn")
        return true
    end

    local function toggle_remote()
        if offline() then return end
        local on = not live.remote()
        live.set_remote(on)
        notify.show(lang.t(on and "devices_remote_on" or "devices_remote_off"), true)
        if on then firewall.offer() end
    end

    local function is_here(row)
        if row.name ~= devices.here then return false end
        notify.show(lang.t("devices_here", { name = row.name }), true, "warn")
        return true
    end

    local function commit(list)
        if not live.commit(list) then notify.show(lang.t("configs_write_failed", { name = "device_list.json" }), true, "error") end
    end

    local function toggle()
        local row = hovered()
        if not row or busy() then return end
        row.on = not row.on
        commit(rows)
        draw()
    end

    local function move_row(delta)
        local target = cursor + delta
        if search.filtering() or target < 1 or target > #rows or busy() then return end
        rows[cursor], rows[target] = rows[target], rows[cursor]
        cursor = target
        commit(rows)
        draw()
    end

    local function ask_addresses(title, text, on_addresses)
        ui_input.show({
            title     = title,
            text      = text,
            hint      = lang.t("devices_hint_address"),
            on_submit = function(input)
                local list = devices.addresses(input)
                if list then return on_addresses(list, input) end
                if input ~= "" then notify.show(lang.t("value_invalid", { label = lang.t("devices_address"), value = input }), true, "warn") end
                ask_addresses(title, input, on_addresses)
            end
        })
    end

    local function edit()
        local row = hovered()
        if not row then return end
        if row.name == devices.here then return toggle() end
        if busy(true) then return end
        ask_addresses(lang.t("devices_addresses_of", { name = row.name }), table.concat(row.addresses, ", "), function(addresses)
            local list    = live.list()
            local current = devices.find(list, row.name)
            if not current then return end
            local rest    = devices.without(list, row.name)
            local default = not (entries[row.name] or {}).paired and devices.has_default_name(current)
            current.addresses = addresses
            if default then current.name = devices.default_name(addresses[1], rest) or current.name end
            commit(list)
        end)
    end

    local function ask(row)
        live.ask(row)
        watch()
        draw()
    end

    local function create()
        if busy() then return end
        local function add(addresses, input)
            local list        = live.list()
            local name, taken = devices.default_name(addresses[1], list)
            if not name then
                notify.show(lang.t("name_taken", { name = taken }), true, "warn")
                return ask_addresses(lang.t("devices_new"), input, add)
            end
            cursor = math.min(cursor, #list) + 1
            table.insert(list, cursor, { name = name, addresses = addresses, on = true })
            commit(list)
            if daemon.running() and live.remote() and not live.pending() then ask(list[cursor]) end
        end
        ask_addresses(lang.t("devices_new"), nil, add)
    end

    local function ask_name(title, current, hint, taken, on_name)
        local function error_of(name)
            if name ~= "" and not devices.name_ok(name) then return lang.t("devices_bad_name", { name = name }) end
            if name ~= current and taken(name) then return lang.t("name_taken", { name = name }) end
        end
        ui_input.show({
            title     = title,
            current   = current,
            hint      = hint,
            preview   = function(input) return error_of(trim(input)) or "" end,
            on_submit = function(input)
                local name = trim(input)
                local err  = error_of(name)
                if not err then return on_name(name) end
                notify.show(err, true, "warn")
                ask_name(title, current, hint, taken, on_name)
            end
        })
    end

    local function in_list(name)
        return devices.find(live.list(), name) ~= nil
    end

    local function rename()
        local row = hovered()
        if not row or is_here(row) or busy(true) then return end
        local paired = (entries[row.name] or {}).paired
        if not paired and offline() then return end
        ask_name(lang.t("rename_title", { name = row.name }), row.name, lang.t("devices_hint_name"), in_list, function(name)
            if name == row.name then return end
            if paired then return live.rename(row.name, name) end
            local list    = live.list()
            local current = devices.find(list, row.name)
            if not current then return end
            if name == "" then name = devices.default_name(current.addresses[1], devices.without(list, row.name)) or row.name end
            current.name = name
            commit(list)
            notify.show(lang.t("configs_renamed", { from = row.name, to = name }))
        end)
    end

    local function delete()
        local row = hovered()
        if not row or is_here(row) or busy() then return end
        local paired        = (entries[row.name] or {}).paired
        local kind, pairing = live.pending()
        local lines         = { table.concat(row.addresses, ", ") }
        if paired then
            lines[2] = lang.t("devices_unpairs")
        elseif kind and pairing == row.name then
            lines[2] = lang.t("devices_stops_pairing")
        end
        ui_confirm.show(lang.t("delete_confirm", { name = row.name }), "", function()
            live.cancel(row.name)
            if not devices.find(live.list(), row.name) then return end
            if (live.entries()[row.name] or {}).paired then daemon.send("unpair", { name = row.name }) end
            commit(devices.without(live.list(), row.name))
            cursor = math.max(1, math.min(cursor, #rows - 1))
            notify.show(lang.t("configs_deleted", { name = row.name }))
        end, nil, lines)
    end

    local function pair()
        if ui_request.reopen() then return end
        local row = hovered()
        if not row or is_here(row) or no_remote() or busy(true) then return end
        ask(row)
    end

    local function pair_code()
        local row = hovered()
        if not row or is_here(row) or no_remote() or busy(true) then return end
        ui_input.show({
            title     = lang.t("devices_pair_title", { name = row.name }),
            hint      = lang.t("devices_hint_code"),
            on_submit = function(input)
                if input == "" then return end
                if not input:find("^%d%d%d%d%d%d$") then return notify.show(lang.t("devices_bad_code"), true, "warn") end
                live.pair(row, input)
            end
        })
    end

    local function show_code()
        if no_remote() then return end
        live.show_code()
    end

    local function ask_taken(name)
        ui_choice.show_exists("", function()
            ask_name(lang.t("rename_title", { name = name }), nil, lang.t("devices_hint_new_name"), function(new)
                return new == name or (entries[new] or {}).paired
            end, function(new)
                if new ~= "" then live.keep(new) end
            end)
        end, function() live.keep(name, true) end, live.drop, lang.t("devices_taken", { name = name }))
    end

    local function ask_replace(name)
        ui_choice.show(lang.t("devices_taken", { name = name }), "", {
            { label = lang.t("choice_overwrite") },
            { label = lang.t("choice_cancel") }
        }, 2, function(idx)
            local event = live.replace(idx == 1)
            if event then report(event) end
        end, { lang.t("devices_replaces") })
    end

    local function handled(event)
        if not v.active then return end
        if event and event.kind == "taken" then return ask_taken(event.name) end
        if event and event.kind == "replace" then return ask_replace(event.name) end
        draw(true)
    end

    search = list_search.new({
        prefix = "dev",
        labels = function()
            local out = {}
            for i, row in ipairs(rows) do out[i] = row.name end
            return out
        end,
        redraw = draw,
        move   = move_cursor,
        pick   = function(i)
            cursor = i
            toggle()
        end
    })
    v:on_hide(search.close)

    local function close()
        handle = nil
        v:close()
    end

    v:on_open(function()
        v:bind("UP", "dev-up", function() move_cursor(-1) end, {repeatable = true})
        v:bind("DOWN", "dev-down", function() move_cursor(1) end, {repeatable = true})
        v:bind("j", "dev-j", function() move_cursor(1) end, {repeatable = true})
        v:bind("k", "dev-k", function() move_cursor(-1) end, {repeatable = true})
        v:bind("shift+UP", "dev-move-up", function() move_row(-1) end, {repeatable = true})
        v:bind("shift+DOWN", "dev-move-down", function() move_row(1) end, {repeatable = true})
        v:bind("K", "dev-K", function() move_row(-1) end, {repeatable = true})
        v:bind("J", "dev-J", function() move_row(1) end, {repeatable = true})
        v:bind("TAB", "dev-tab", toggle)
        v:bind("ENTER", "dev-enter", edit)
        v:bind("n", "dev-new", create)
        v:bind("p", "dev-pair", pair)
        v:bind("P", "dev-pair-code", pair_code)
        v:bind("r", "dev-rename", rename)
        v:bind("d", "dev-delete", delete)
        v:bind("c", "dev-code", show_code)
        v:bind("R", "dev-remote", toggle_remote)
        v:bind("/", "dev-search", search.start)
        v:bind("ESC", "dev-esc", function()
            if search.filtering() then return search.clear() end
            close()
        end)
        handle = handled
        watch()
        draw()
        local event = live.resume()
        if event and event.kind == "paired" then report(event) end
        handled(event)
    end)

    starting = true
    view.push(v)
    local function start(offer)
        daemon.ensure(function(up)
            starting = false
            missing  = not up and not daemon.binary()
            if up then daemon.attach() end
            if view.top() ~= v then return end
            if v.active then draw() end
            if missing and offer then return deps.offer_daemon(start) end
            if up and v.active and live.remote() then firewall.offer() end
        end)
    end
    start(true)
end

return M
