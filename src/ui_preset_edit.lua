local ui_preset_save = require 'src.ui_preset_save'
local ui_confirm     = require 'src.ui_confirm'
local state          = require 'src.state'
local theme          = require 'src.theme'
local lang           = require 'src.lang'

local M = {}

local labels = {
    name = "presets_name",
    file = "presets_file",
    desc = "presets_description"
}

function M.new(opts)
    local kind = opts.kind
    local p    = opts.preset
    local e    = {
        name = p and p.name,
        file = p and p.file or ui_preset_save.last_file(kind.ext),
        desc = p and ui_preset_save.description(kind, p) or ""
    }
    local orig = { name = e.name, file = e.file, desc = e.desc }

    local function title(field)
        return string.format("%s %s %s", opts.title, state.opts.menu_path_separator, lang.t(labels[field]))
    end

    local function chain()
        return opts.chain and opts.chain() or ""
    end

    function e.fields()
        if p then return { "name", "desc" } end
        return { "name", "file", "desc" }
    end

    function e.line(field)
        local value = nil
        if field == "name" then
            value = e.name
        elseif field == "file" then
            value = e.file .. "." .. kind.ext
        elseif e.desc ~= "" then
            value = e.desc:match("^[^\n]*") .. (e.desc:find("\n") and " ..." or "")
        end
        local shown = value and theme.c("value_color") .. theme.escape(value) or theme.c("dim_text_color") .. theme.escape(lang.t("presets_not_set"))
        return string.format("%s > %s", theme.escape(lang.t(labels[field])), shown)
    end

    function e.edit(field)
        if field == "name" then
            return ui_preset_save.ask_name({
                title   = title("name"),
                kind    = kind,
                current = e.name,
                file    = e.file,
                chain   = chain(),
                self    = p and p.name,
                on_name = function(n) e.name = n end
            })
        end
        if field == "file" then
            return ui_preset_save.ask_file({
                title   = title("file"),
                kind    = kind,
                current = e.file,
                on_file = function(f) e.file = f end
            })
        end
        ui_preset_save.ask_desc({
            title   = title("desc"),
            current = e.desc,
            on_desc = function(d) e.desc = d end
        })
    end

    function e.changed()
        return e.name ~= orig.name or e.file ~= orig.file or e.desc ~= orig.desc
    end

    function e.leave(was, now, save, discard, close)
        was         = was:match("^%s*(.-)%s*$")
        now         = now:match("^%s*(.-)%s*$")
        local none  = lang.t("value_none")
        local lines = {}
        if opts.chain and was ~= now then lines[1] = string.format("%s -> %s", was ~= "" and was or none, now ~= "" and now or none) end
        ui_preset_save.leave(p and p.id, was ~= now or e.changed(), lines, save, discard, close)
    end

    function e.save(content, done)
        if not e.name then
            return ui_preset_save.ask_name({
                title   = title("name"),
                kind    = kind,
                file    = e.file,
                chain   = content.chain,
                on_name = function(n)
                    e.name = n
                    e.save(content, done)
                end
            })
        end
        local replace = not p and ui_preset_save.find(kind, e.file, e.name)
        local function write()
            local ok = ui_preset_save.write({
                kind    = kind,
                file    = e.file,
                name    = e.name,
                chain   = content.chain,
                block   = content.block,
                desc    = e.desc ~= orig.desc and e.desc or nil,
                preset  = p,
                replace = replace or nil
            })
            if ok then done() end
        end
        if not replace then return write() end
        ui_confirm.show(lang.t("presets_replace", { name = e.file .. "/" .. e.name }), replace.chain or "", write)
    end

    return e
end

return M
