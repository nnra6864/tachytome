local t        = ...
local platform = require 'src.platform'

t.test("ps_quote doubles every kind of single quote", function()
    t.eq(platform.ps_quote("C:\\a.mkv"), "'C:\\a.mkv'")
    t.eq(platform.ps_quote("Don't.mkv"), "'Don''t.mkv'")
    t.eq(platform.ps_quote("Don\226\128\153t \226\128\152x\226\128\154\226\128\155.mkv"), "'Don\226\128\153\226\128\153t \226\128\152\226\128\152x\226\128\154\226\128\154\226\128\155\226\128\155.mkv'")
end)
