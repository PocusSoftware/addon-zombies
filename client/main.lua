local syncHorde = require('addons.zombies.client.behavior')
local closeShop = require('addons.zombies.client.shop')

---@type vector3[]
local revives = {}
local arrowsEnabled = true

---@param pos vector3
local function reviveArrow(pos)
    local ok, err = pcall(DrawMarker, 0, pos.x, pos.y, pos.z + 1.2, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        0.45, 0.45, 0.35, 75, 235, 145, 175, false, false, 2, false, nil, nil, false)
    if not ok then
        arrowsEnabled = false
        print(('Zombies: revive arrows disabled (%s)'):format(err))
    end
end

local draw = lib.activeLoop(function() return arrowsEnabled and #revives > 0 end, function()
    local here = GetEntityCoords(lib.cache.ped)
    local visible = false
    for _, pos in ipairs(revives) do
        if arrowsEnabled and #(here - pos) <= 75.0 then
            visible = true
            reviveArrow(pos)
        end
    end
    if not visible then return 250 end
end)

---@type string?, string?, string?, string?
local lastWave, lastStatus, lastHint, lastBalance

local function reset()
    if lastWave then lib.ui.modeHud() end
    lastWave, lastStatus, lastHint, lastBalance = nil, nil, nil, nil
    revives = {}
    syncHorde()
    closeShop()
end

---@class SurvivorHud
---@field points integer
---@field upgrade? {hash: string, price: integer}
---@field down? vector3

---@class ZombieHud
---@field players table<string, SurvivorHud>
---@field hordeIds integer[]
---@field wave integer
---@field remaining integer
---@field seconds? integer
---@field reviveSeconds number

---@param game ClientPayload.GameState
local function update(game)
    ---@type ZombieHud?
    local state = game.data and game.data.zombies
    local me = state and state.players[tostring(lib.cache.serverId)]
    if not state or not me or game.state ~= 'running' then
        reset()
        return
    end
    syncHorde(state.hordeIds, state.players)
    revives = {}
    local wave = state.seconds and lib.locale('zombies.break', state.wave, state.seconds)
      or lib.locale('zombies.wave', state.wave, state.remaining)
    local balance = lib.locale('zombies.points', me.points)
    ---@type string?
    local status
    if me.upgrade then
        local name = lib.locale('zombies.weapons.' .. me.upgrade.hash)
        status = lib.locale('zombies.upgrade', name, me.upgrade.price)
    end
    ---@type string?
    local hint
    if me.down then
        closeShop()
        hint = lib.locale('zombies.down')
    else
        for _, player in pairs(state.players) do
            if player.down then
                revives[#revives + 1] = player.down
                hint = lib.locale('zombies.revive', state.reviveSeconds)
            end
        end
    end
    if lastWave ~= wave or lastStatus ~= status or lastHint ~= hint or lastBalance ~= balance then
        lastWave, lastStatus, lastHint, lastBalance = wave, status, hint, balance
        lib.ui.modeHud(wave, status, hint, balance)
    end
    draw()
end

core.gamemode.registerClient('zombies', {
    onEnter = update,
    onUpdate = update,
    onLeave = reset,
})
