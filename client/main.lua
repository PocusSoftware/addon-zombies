local syncHorde = require('addons.zombies.client.behavior')
local closeShop = require('addons.zombies.client.shop')

---@class ZombieSupply
---@field slot integer
---@field kind string
---@field coords vector3

---@type ZombieSupply[]
local supplies = {}
local colors = { medkit = { 76, 222, 120 }, armor = { 78, 159, 255 }, ammo = { 255, 190, 64 } }

---@type table<integer, string>
local pending = {}
---@type table<integer, boolean>
local consumed = {}
local activeMatch, activeWave = 0, 0

lib.onClient(lib.CLIENT_EVENT.ZOMBIES_SUPPLY, function(item)
    if source ~= 65535 or type(item) ~= 'table' then return end
    local game = lib.cache.game
    if not game or game.mode ~= 'zombies' or game.state ~= 'running' then return end
    if item.matchId ~= activeMatch or item.wave ~= activeWave or not item.kind or pending[item.slot] ~= item.kind then return end
    local ped = lib.cache.ped
    if not ped or IsEntityDead(ped) then return end
    consumed[item.slot] = true
    pending[item.slot] = nil
    if item.kind == 'medkit' then
        SetEntityHealth(ped, GetEntityMaxHealth(ped))
    elseif item.kind == 'ammo' then
        AddAmmoToPed(ped, math.floor(joaat(item.weapon)), 90)
    elseif item.kind ~= 'armor' then
        return
    end
    lib.ui.sound('pickup')
    lib.ui.feed(lib.locale('zombies.' .. item.kind))
end)

local function reset()
    syncHorde()
    closeShop()
    supplies, pending, consumed = {}, {}, {}
    activeMatch, activeWave = 0, 0
end

---@class SurvivorHud
---@field points integer
---@field upgrade? {hash: string, price: integer}
---@field down? vector3

---@class ZombieHud
---@field matchId integer
---@field players table<string, SurvivorHud>
---@field supplies ZombieSupply[]
---@field hordeIds integer[]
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
    for _, item in ipairs(supplies) do
        local pos, color = item.coords, colors[item.kind]
        DrawMarker(1, pos.x, pos.y, pos.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
            1.6, 1.6, 0.35, color[1], color[2], color[3], 175, false, false, 2, false, '', '', false)
        DrawMarker(2, pos.x, pos.y, pos.z + 0.25, 0.0, 0.0, 0.0, 0.0, 180.0, 0.0,
            0.35, 0.35, 0.35, color[1], color[2], color[3], 225, true, true, 2, false, '', '', false)
    end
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
        reset()
        return
    end
    syncHorde(state.hordeIds)
    supplies = me.down and {} or state.supplies
    if activeMatch ~= state.matchId or activeWave ~= state.wave then consumed = {} end
    activeMatch, activeWave = state.matchId, state.wave
    pending = {}
    for _, item in ipairs(supplies) do
        if not consumed[item.slot] then pending[item.slot] = item.kind end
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
        closeShop()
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
    onLeave = function()
        wave = nil
        reset()
    end,
})
