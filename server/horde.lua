local config = require('addons.zombies.config.server')
local games = core.game
local STALL_CHECK_MS <const> = 5000
---@type table<integer, ZombieMatch>
local tracked = {}

---@param match ZombieMatch
---@param ped integer
local function remove(match, ped)
    match.dirty = true
    tracked[ped] = nil
    match.peds[ped] = nil
    match.active = match.active - 1
    games.deletePed(match.id, ped)
end

---@param match ZombieMatch
local function clear(match)
    for ped in pairs(match.peds) do remove(match, ped) end
end

AddEventHandler('onPedDeath', function(ped, attacker)
    local match = tracked[ped]
    if not match or games.getPedOwner(match.id, ped) == nil then return end
    if attacker and attacker ~= 0 and DoesEntityExist(attacker) and IsPedAPlayer(attacker) then
        local player = match.players[NetworkGetEntityOwner(attacker)]
        if player then
            player.kills = player.kills + 1
            player.points = player.points + config.pointsPerKill
        end
    end
    remove(match, ped)
    match.dirty = true
end)

---@param pos vector3
---@param targets table<integer, vector3>
local function nearest(pos, targets)
    ---@type integer?, number
    local target, distance = nil, math.huge
    for ped, coords in pairs(targets) do
        local d = #(pos - coords)
        if d < distance then target, distance = ped, d end
    end
    return target, distance
end

---@param ped integer
local function replace(ped)
    local match = tracked[ped]
    if not match then return end
    remove(match, ped)
    match.pending = match.pending + 1
end

---@param ped integer
---@param owner integer
local function ownerChanged(ped, owner)
    local match = tracked[ped]
    if not match then return end
    local zombie = match.peds[ped]
    zombie.ready = owner > 0
    if zombie.ready then
        zombie.check = GetGameTimer() + STALL_CHECK_MS
        zombie.pos = GetEntityCoords(ped)
    end
end

---@param match ZombieMatch
---@param targets table<integer, vector3>
local function spawn(match, targets)
    local center = config.center
    local angle = math.random() * math.pi * 2
    ---@type vector3
    local pos
    for _ = 1, 8 do
        angle = angle + math.pi / 4
        pos = center + vec3(math.cos(angle) * 34, math.sin(angle) * 34, 0.5)
        local _, distance = nearest(pos, targets)
        if distance >= 12 then break end
    end

    local ped = games.spawnPed(match.id, {
        model = config.model, coords = vec4(pos.x, pos.y, pos.z, 0.0),
        onOwnerChanged = ownerChanged,
        onOwnerTimeout = replace,
        onLost = replace,
    })
    if not ped then return false end
    match.dirty = true
    tracked[ped] = match
    match.peds[ped] = {}
    match.active = match.active + 1
    match.pending = match.pending - 1
    return true
end

---@param ped integer
local function attack(ped)
    local match = tracked[ped]
    if not match then return end
    local target = match.peds[ped].target
    if not target or GetEntityHealth(ped) <= 0 or not DoesEntityExist(target) or not IsPedAPlayer(target) then return end
    local survivor = match.players[NetworkGetEntityOwner(target)]
    if survivor and not survivor.down and GetEntityHealth(target) > 0 then
        TaskCombatPed(ped, target, 0, 16)
    end
end

---@param match ZombieMatch
---@param ped integer
---@param zombie Zombie
---@param now integer
---@param targets table<integer, vector3>
local function pursue(match, ped, zombie, now, targets)
    ---@type vector3
    local pos = GetEntityCoords(ped)
    local target, distance = nearest(pos, targets)
    local refresh = false
    if now >= zombie.check then
        refresh = distance > 2 and #(pos - zombie.pos) < 0.8
        zombie.check, zombie.pos = now + STALL_CHECK_MS, pos
    end
    if target == zombie.target and not refresh then return end
    if not zombie.initialized then
        zombie.initialized = true
        SetPedArmour(ped, math.min(100, (match.wave - 1) * 10))
    end
    zombie.target = target
    if not games.setPedTask(match.id, ped, attack) then zombie.target = nil end
end

---@param match ZombieMatch
---@param now integer
---@param targets table<integer, vector3>
local function update(match, now, targets)
    for ped, zombie in pairs(match.peds) do
        if DoesEntityExist(ped) then
            if GetEntityHealth(ped) <= 0 then
                zombie.deadAt = zombie.deadAt or now
                if now - zombie.deadAt >= 1500 then
                    remove(match, ped)
                    match.dirty = true
                end
            elseif zombie.ready then
                pursue(match, ped, zombie, now, targets)
            end
        end
    end

    if match.pending > 0 and match.active < config.maxActive and now >= match.nextSpawn then
        if spawn(match, targets) then
            match.failures = 0
            match.nextSpawn = now + math.max(250, 1100 - match.wave * 75)
        else
            match.failures = match.failures + 1
            match.nextSpawn = now + 1000
        end
    end
end

return { update = update, clear = clear }
