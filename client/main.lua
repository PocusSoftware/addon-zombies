---@class SurvivorHud
---@field points integer
---@field upgrade? {hash: string, price: integer}
---@field down? vector3

---@class ZombieHud
---@field players table<string, SurvivorHud>
---@field wave integer
---@field remaining integer
---@field seconds? integer
---@field reviveSeconds number

---@type string?, string, string?, vector3[]
local wave, status, hint, markers

local function text(value, y, scale)
    SetTextFont(4)
    SetTextScale(scale, scale)
    SetTextCentre(true)
    SetTextOutline()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(value)
    EndTextCommandDisplayText(0.5, y)
end

local draw = lib.activeLoop(function() return wave ~= nil end, function()
    text(wave, 0.045, 0.55)
    text(status, 0.084, 0.38)
    if hint then text(hint, 0.83, 0.42) end
    for _, pos in ipairs(markers) do
        DrawMarker(0, pos.x, pos.y, pos.z + 1.2, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
            0.45, 0.45, 0.45, 75, 235, 145, 210, true, true, 2, false, '', '', false)
    end
end)

---@param game ClientPayload.GameState
local function update(game)
    ---@type ZombieHud?
    local state = game.data and game.data.zombies
    local me = state and state.players[tostring(lib.cache.serverId)]
    if not state or not me or game.state ~= 'running' then
        wave = nil
        return
    end
    wave = state.seconds and lib.locale('zombies.break', state.wave, state.seconds)
      or lib.locale('zombies.wave', state.wave, state.remaining)
    status = lib.locale('zombies.points', me.points)
    if me.upgrade then
        local name = lib.locale('zombies.weapons.' .. me.upgrade.hash)
        status = status .. lib.locale('zombies.upgrade', name, me.upgrade.price)
    end
    markers, hint = {}, nil
    if me.down then
        hint = lib.locale('zombies.down')
    else
        for _, player in pairs(state.players) do
            if player.down then markers[#markers + 1] = player.down end
        end
        if #markers > 0 then hint = lib.locale('zombies.revive', state.reviveSeconds) end
    end
    draw()
end

core.gamemode.registerClient('zombies', {
    onEnter = update,
    onUpdate = update,
    onLeave = function() wave = nil end,
})
