local ui_preset_save = require 'src.ui_preset_save'
local ui_confirm     = require 'src.ui_confirm'
local ui_choice      = require 'src.ui_choice'
local preset_refs    = require 'src.preset_refs'
local notify         = require 'src.notify'
local theme          = require 'src.theme'
local lang           = require 'src.lang'

local M = {}

local labels = {
    name = "field_name",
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
    if opts.draft then
        e.name = opts.draft.name
        e.file = opts.draft.file or e.file
        e.desc = opts.draft.desc or e.desc
    end

    local function title(field)
        return lang.t(labels[field])
    end

    local function chain()
        return opts.chain and opts.chain() or ""
    end

    function e.fields()
        if p then return { "name", "desc" } end
        return { "name", "file", "desc" }
    end

    local function value(field)
        if field == "name" then return e.name end
        if field == "file" then return e.file .. "." .. kind.ext end
        if e.desc ~= "" then return e.desc:match("^[^\n]*") .. (e.desc:find("\n") and " ..." or "") end
        return nil
    end

    function e.line(field)
        local shown = value(field)
        shown       = shown and theme.c("value_color") .. theme.escape(shown) or theme.c("dim_text_color") .. theme.escape(lang.t("presets_not_set"))
        return string.format("%s > %s", theme.escape(lang.t(labels[field])), shown)
    end

    function e.text(field)
        return string.format("%s %s", lang.t(labels[field]), value(field) or "")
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

    function e.values()
        return { name = e.name, file = e.file, desc = e.desc }
    end

    function e.preset()
        return p and { file = p.file, name = p.name }
    end

    function e.label()
        return e.name and e.file .. "/" .. e.name or lang.t("presets_new")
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
            return ui_preset_save.write({
                kind    = kind,
                file    = e.file,
                name    = e.name,
                chain   = content.chain,
                block   = content.block,
                desc    = e.desc ~= orig.desc and e.desc or nil,
                preset  = p,
                replace = replace or nil
            })
        end
        local function finish()
            if write() then done() end
        end
        local refs = p and e.name ~= p.name and preset_refs.collect(kind, p, e.name) or {}
        if #refs > 0 then
            local lines = {}
            for i, ref in ipairs(refs) do lines[i] = ref.where end
            return ui_choice.show(lang.t("presets_rename_refs", { name = p.id }), "", {
                { key = "1", alt = "ENTER", label = lang.t("choice_update_uses") },
                { key = "2", label = lang.t("choice_rename_only") },
                { key = "3", label = lang.t("choice_cancel") }
            }, 3, function(idx)
                if idx == 2 then return finish() end
                if idx ~= 1 or not write() then return end
                local count  = 0
                local failed = nil
                for _, ref in ipairs(refs) do
                    if ref.apply() then
                        count = count + 1
                    else
                        failed = ref.file
                    end
                end
                kind.reload()
                done()
                if failed then return notify.show(lang.t("write_failed", { file = failed }), true, "error") end
                notify.show(lang.t("presets_refs_updated", { count = count }), true)
            end, lines)
        end
        if not replace then return finish() end
        ui_confirm.show(lang.t("presets_replace", { name = e.file .. "/" .. e.name }), replace.chain or "", finish)
    end

    return e
end

return M
