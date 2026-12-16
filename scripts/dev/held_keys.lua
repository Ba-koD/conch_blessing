-- Benches press fire keys that a module reads itself with
-- Input.IsActionPressed, which MC_INPUT_ACTION does not reach (Mjolnir tells
-- two opposite keys apart). While dev code is loaded the function is wrapped,
-- answering "held" for the keys a bench holds. The game's own function is
-- kept in a global across reloads and put back on unload: a reload used to
-- wrap the old wrapper, whose bench was still holding a key, so the holder's
-- fire key read as held for good and the hammer could not be called back
-- until the game restarted (user: "지금 수동으로 묠니르 수거가안되는데 버근가",
-- then "재시작하니깐 된다").
local Keys = {}
local RAW = "ConchBlessingDevRawIsActionPressed"

function Keys.install(isHeld)
    if type(Input) ~= "table" and type(Input) ~= "userdata" then return false end
    if type(Input.IsActionPressed) ~= "function" then return false end
    local raw = rawget(_G, RAW) or Input.IsActionPressed
    rawset(_G, RAW, raw)
    return (pcall(function()
        Input.IsActionPressed = function(action, index, ...)
            if isHeld(action, index) then return true end
            return raw(action, index, ...)
        end
    end))
end

function Keys.uninstall()
    local raw = rawget(_G, RAW)
    if raw == nil or Input == nil then return false end
    return (pcall(function() Input.IsActionPressed = raw end))
end

return Keys
