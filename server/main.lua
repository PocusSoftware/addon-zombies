local config = require('addons.zombies.config.server')
local horde = require('addons.zombies.server.horde')
local games = core.game
---@class Survivor
---@field kills integer
---@field maxWave integer
---@field tier integer
---@field points integer
---@field spawning? integer
---@field lastInside? vector3
---@field returnAt? integer
---@field down? vector3
---@field helper? integer
---@field readyAt? integer

---@class Zombie
---@field ready? boolean
---@field initialized? boolean
---@field target? integer
---@field check? integer
---@field pos? vector3
---@field deadAt? integer

---@class ZombieMatch
---@field id integer
---@field players table<integer, Survivor>
---@field peds table<integer, Zombie>
---@field bucket integer
---@field wave integer
---@field active integer
---@field pending integer
---@field failures integer
---@field nextSpawn integer
---@field startsAt? integer
---@field seconds? integer
---@field dirty? boolean
---@field ended? boolean
---@field running? boolean

---@type table<integer, ZombieMatch>
local matches = {}
local center = config.center
local RETURN_DELAY <const> = 5000
---@type vector4[]
local spawns = {}
for i = 1, 4 do
    spawns[i] = vec4(center.x + (i - 2.5) * 2, center.y, center.z, 0.0)
end

---@param id integer
---@param src integer
local function loadout(id, src)
    local player = matches[id].players[src]
    return { config.weapons[player.tier].hash }
end

---@param match ZombieMatch
---@param seconds integer?
local function publish(match, seconds)
    if not match.dirty and match.seconds == seconds then return end
    match.seconds, match.dirty = seconds, false
    ---@type table<string, SurvivorHud>
    local players = {}
    for src, player in pairs(match.players) do
        players[tostring(src)] = {
            points = player.points, upgrade = config.weapons[player.tier + 1], down = player.down,
        }
    end
    ---@type integer[]
    local hordeIds = {}
    for ped in pairs(match.peds) do
        if games.getPedOwner(match.id, ped) then
            hordeIds[#hordeIds + 1] = NetworkGetNetworkIdFromEntity(ped)
        end
    end
    games.setState(match.id, 'zombies', {
        hordeIds = hordeIds,
        wave = match.wave, remaining = match.active + match.pending, seconds = seconds,
        players = players, reviveSeconds = config.reviveTime / 1000,
    })
end

---@param match ZombieMatch
---@param failed boolean
local function finish(match, failed)
    match.ended = true
    horde.clear(match)
    games.endGame(match.id, {
        winners = {},
        notify = function(src)
            return {
                title = lib.locale('zombies.label'),
                description = failed and lib.locale('zombies.failed')
                  or lib.locale('zombies.over', match.wave, match.players[src].kills),
                type = 'info',
            }
        end,
    })
end

---@param match ZombieMatch
---@param src integer
---@param player Survivor
local function revive(match, src, player)
    local down = player.down
    if down and #(down - center) > config.radius then down = player.lastInside end
    ---@type vector4?
    local coords
    if down and #(down - center) <= config.radius then
        coords = vec4(down.x, down.y, down.z, 0.0)
    end
    player.down, player.helper, player.readyAt, player.returnAt = nil, nil, nil, nil
    player.spawning = GetGameTimer() + 10000
    games.respawn(match.id, src, coords)
    match.dirty = true
end

---@param match ZombieMatch
---@param now integer
local function survivors(match, now)
    ---@type table<integer, vector3>, boolean
    local targets, waiting = {}, false
    for src, player in pairs(match.players) do
        if not player.down then
            local ped = GetPlayerPed(tostring(src))
            if ped ~= 0 and DoesEntityExist(ped) and GetEntityHealth(ped) > 0 then
                local pos = GetEntityCoords(ped)
                if #(pos - center) <= config.radius then
                    targets[ped] = pos
                    player.lastInside, player.spawning, player.returnAt = pos, nil, nil
                elseif not player.spawning then
                    targets[ped] = pos
                end
            end
            if player.spawning and now < player.spawning then waiting = true end
        end
    end
    return targets, waiting
end

---@param match ZombieMatch
---@param targets table<integer, vector3>
---@param now integer
local function checkBoundary(match, targets, now)
    for ped, pos in pairs(targets) do
        if #(pos - center) > config.radius then
            local src = NetworkGetEntityOwner(ped)
            local player = match.players[src]
            if player and not player.down and GetPlayerPed(tostring(src)) == ped then
                local dest = player.lastInside
                if not player.returnAt then
                    player.returnAt = now + RETURN_DELAY
                    lib.notify(src, {
                        title = lib.locale('zombies.label'), type = 'warning',
                        description = lib.locale('zombies.boundary', RETURN_DELAY // 1000),
                    })
                elseif now >= player.returnAt and dest then
                    SetEntityCoords(ped, dest.x, dest.y, dest.z, false, false, false, false)
                    player.returnAt = nil
                end
            end
        end
    end
end

---@param match ZombieMatch
---@param now integer
---@param targets table<integer, vector3>
local function checkRevives(match, now, targets)
    for src, player in pairs(match.players) do
        if player.down then
            ---@type integer?
            local helper
            for ped, pos in pairs(targets) do
                if #(pos - player.down) <= 2.5 then
                    helper = ped
                    if helper == player.helper then break end
                end
            end
            if helper ~= player.helper then
                player.helper, player.readyAt = helper, now + config.reviveTime
            elseif helper and now >= player.readyAt then
                revive(match, src, player)
            end
        end
    end
end

---@param match ZombieMatch
local function stock(match)
    local function weapon(src)
        return config.weapons[match.players[src].tier].hash
    end
    ---@type GamePickup[]
    local items = {}
    for i, item in ipairs(config.supplies) do
        items[i] = { kind = item.kind, coords = center + item.offset, weapon = item.kind == 'ammo' and weapon or nil }
    end
    games.setPickups(match.id, 'zombies', items, function(src, ped)
        local player = match.players[src]
        return not match.ended and player ~= nil and not player.down and not player.spawning
          and #(GetEntityCoords(ped) - center) <= config.radius
    end)
    match.dirty = true
end

---@param match ZombieMatch
local function recordWave(match)
    for src, player in pairs(match.players) do
        if match.wave > player.maxWave then
            local data = games.getData(match.id, src)
            player.maxWave = math.max(match.wave, data and data.maxWave or 0)
            if data and player.maxWave > (data.maxWave or 0) then
                data.maxWave = player.maxWave
                games.saveData(match.id, src)
            end
        end
    end
end

---@class ScoreboardRow
---@field maxWave? integer

---@param src integer
---@param row ScoreboardRow
local function addRecord(src, row)
    local id = games.getFromPlayer(src)
    if not id then return end
    local match = matches[id]
    local player = match and match.players[src]
    if player then row.maxWave = player.maxWave end
end

lib.hook.on('scoreboard:row', addRecord)

---@param match ZombieMatch
local function tick(match)
    if match.ended then return end
    local now = GetGameTimer()
    local targets, waiting = survivors(match, now)
    if not next(targets) then
        if not waiting then finish(match, false) end
        return
    end
    checkRevives(match, now, targets)
    if match.startsAt then
        if now < match.startsAt then
            publish(match, math.ceil((match.startsAt - now) / 1000))
            return
        end
        match.startsAt = nil
        recordWave(match)
        match.dirty = true
        match.pending = 4 + 2 * match.wave + 3 * (#games.getPlayers(match.id) - 1)
    end
    horde.update(match, now, targets)
    if match.failures >= 5 then return finish(match, true) end
    if match.pending + match.active == 0 then
        match.wave = match.wave + 1
        stock(match)
        match.startsAt = now + config.intermission
        for src, player in pairs(match.players) do
            player.returnAt = nil
            if player.down then revive(match, src, player) end
        end
    else
        checkBoundary(match, targets, now)
    end
    publish(match, match.startsAt and math.ceil(config.intermission / 1000))
end

lib.callback.register(lib.CALLBACK.ZOMBIES_BUY, function(src, weapon)
    local id = games.getFromPlayer(src)
    if not id then return false end
    local match = matches[id]
    if not match or not match.running or match.ended then return false end
    local player = match.players[src]
    if not player or player.down then return false end
    local ped = GetPlayerPed(tostring(src))
    if ped == 0 or not DoesEntityExist(ped) or GetEntityHealth(ped) <= 0 then return false end
    local upgrade = config.weapons[player.tier + 1]
    if not upgrade or weapon ~= upgrade.hash then return false end
    if player.points < upgrade.price then
        lib.notify(src, {
            title = lib.locale('zombies.label'),
            description = lib.locale('zombies.short', upgrade.price - player.points), type = 'info',
        })
        return false
    end
    player.points = player.points - upgrade.price
    player.tier = player.tier + 1
    games.setLoadout(src, loadout(id, src))
    match.dirty = true
    return true
end)

core.gamemode.register({
    id = 'zombies',
    label = lib.locale('zombies.label'),
    requiredPlayers = 1, maxPlayers = 4, lobby = true, joinPolicy = 'lobby',
    teams = { { id = 'survivors', label = lib.locale('zombies.team') } },
    spawnPoints = spawns, loadout = loadout, onDeath = 'none', hud = false,
    options = { fallbackRespawn = false, radioAnimation = false, time = 22, weather = 'HALLOWEEN', infiniteAmmo = false },
    scoreboard = function(id, src)
        local player = matches[id].players[src]
        return { text = tostring(player.kills) }
    end,
    events = {
        gameCreated = function(id)
            local bucket = assert(games.getBucket(id))
            SetRoutingBucketEntityLockdownMode(bucket, 'strict')
            matches[id] = {
                id = id, bucket = bucket, players = {}, peds = {},
                wave = 1, active = 0, pending = 0, nextSpawn = 0, failures = 0,
            }
        end,
        playerJoined = function(id, src)
            local data = games.getData(id, src)
            matches[id].players[src] = { kills = 0, points = 0, tier = 1, maxWave = data and data.maxWave or 0 }
        end,
        gameStarted = function(id)
            local match = matches[id]
            match.running = true
            stock(match)
            publish(match, math.ceil(config.intermission / 1000))
            match.startsAt = GetGameTimer() + config.intermission
            for _, player in pairs(match.players) do player.spawning = match.startsAt + 5000 end
            games.addTick(id, 250, function() tick(match) end)
        end,
        playerDied = function(id, src)
            local match = matches[id]
            if match.ended then return end
            if not match.running then return games.respawn(id, src) end
            local player = match.players[src]
            if player.down then return end
            player.down = GetEntityCoords(GetPlayerPed(tostring(src)))
            match.dirty = true
        end,
        playerLeft = function(id, src)
            local match = matches[id]
            match.players[src] = nil
            match.dirty = true
        end,
        gameEnded = function(id)
            horde.clear(matches[id])
            matches[id] = nil
        end,
    },
})
