local config = require('addons.zombies.config.server')
local horde = require('addons.zombies.server.horde')
local games = core.game
---@class Survivor
---@field kills integer
---@field tier integer
---@field points integer
---@field nextSupplyAt? integer
---@field spawning? integer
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
---@field supplies ZombieSupply[]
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
        matchId = match.id, supplies = match.supplies, hordeIds = hordeIds,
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
    player.down, player.helper, player.readyAt = nil, nil, nil
    player.spawning = GetGameTimer() + 10000
    games.respawn(match.id, src)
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
                    player.spawning = nil
                elseif not player.spawning then
                    SetEntityCoords(ped, center.x, center.y, center.z, false, false, false, false)
                    player.spawning = now + 3000
                end
            end
            if player.spawning and now < player.spawning then waiting = true end
        end
    end
    return targets, waiting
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
---@param targets table<integer, vector3>
---@param now integer
local function collect(match, targets, now)
    if not match.running or match.ended then return end
    for i = #match.supplies, 1, -1 do
        local item = match.supplies[i]
        for ped, coords in pairs(targets) do
            if #(coords - item.coords) <= 1.8 then
                local src = NetworkGetEntityOwner(ped)
                local player = match.players[src]
                if player and not player.down and not player.spawning and now >= (player.nextSupplyAt or 0)
                and games.getFromPlayer(src) == match.id and GetPlayerPed(tostring(src)) == ped
                and GetPlayerRoutingBucket(tostring(src)) == match.bucket and GetEntityRoutingBucket(ped) == match.bucket
                and (item.kind ~= 'medkit' or GetEntityHealth(ped) < GetEntityMaxHealth(ped))
                and (item.kind ~= 'armor' or GetPedArmour(ped) < 100) then
                    table.remove(match.supplies, i)
                    player.nextSupplyAt = now + 1000
                    match.dirty = true
                    if item.kind == 'armor' then SetPedArmour(ped, 100) end
                    lib.emitClient(src, lib.CLIENT_EVENT.ZOMBIES_SUPPLY, {
                        matchId = match.id, wave = match.wave, slot = item.slot,
                        kind = item.kind, weapon = config.weapons[player.tier].hash,
                    })
                    break
                end
            end
        end
    end
end

---@param match ZombieMatch
local function stock(match)
    match.supplies = {}
    for i, item in ipairs(config.supplies) do
        match.supplies[i] = { slot = i, kind = item.kind, coords = center + item.offset }
    end
    match.dirty = true
end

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
    collect(match, targets, now)
    if match.startsAt then
        if now < match.startsAt then
            publish(match, math.ceil((match.startsAt - now) / 1000))
            return
        end
        match.startsAt = nil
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
            if player.down then revive(match, src, player) end
        end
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
        return { text = lib.locale('zombies.points', player.points) }
    end,
    events = {
        gameCreated = function(id)
            local bucket = assert(games.getBucket(id))
            SetRoutingBucketEntityLockdownMode(bucket, 'strict')
            matches[id] = {
                id = id, bucket = bucket, players = {}, peds = {}, supplies = {},
                wave = 1, active = 0, pending = 0, nextSpawn = 0, failures = 0,
            }
        end,
        playerJoined = function(id, src)
            matches[id].players[src] = { kills = 0, points = 0, tier = 1 }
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
