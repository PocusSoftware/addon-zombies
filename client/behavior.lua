local IDLE_MS <const> = 1000
local RETRY_MS <const> = 1500

---@class ZombieControl
---@field ped integer
---@field retryAt integer
---@field anchor? vector3
---@field since? integer
---@field chasing? integer
---@field fleeRetry? integer

---@type integer[]
local ids = {}
---@type table<string, SurvivorHud>
local survivors = {}
---@type table<integer, ZombieControl>
local owned = {}
---@type TickTask?
local task

---@param ped integer
local function configure(ped)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedConfigFlag(ped, 294, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAttributes(ped, 5, true)
    SetPedCombatAttributes(ped, 17, false)
    SetPedCombatAttributes(ped, 46, true)
    SetPedCombatAttributes(ped, 58, true)
    SetPedCombatAttributes(ped, 78, true)
    SetPedDropsWeaponsWhenDead(ped, false)
    SetPedKeepTask(ped, true)
end

---@param pos vector3
---@return integer?, number
local function nearestSurvivor(pos)
    ---@type integer?, number
    local nearest, best = nil, math.huge
    for id, survivor in pairs(survivors) do
        if not survivor.down then
            local player = GetPlayerFromServerId(math.tointeger(id) or -1)
            if player ~= -1 and NetworkIsPlayerActive(player) then
                local target = GetPlayerPed(player)
                if target ~= 0 and DoesEntityExist(target) and not IsEntityDead(target) then
                    local distance = #(GetEntityCoords(target) - pos)
                    if distance < best then nearest, best = target, distance end
                end
            end
        end
    end
    return nearest, best
end

---@param entry ZombieControl
---@param now integer
local function recover(entry, now)
    local ped = entry.ped
    local fleeing = IsPedFleeing(ped)
    if not entry.chasing and now < entry.retryAt and not fleeing then return end
    if IsPedRagdoll(ped) or IsPedGettingUp(ped) or IsPedFalling(ped) or IsPedClimbing(ped)
    or IsPedJumping(ped) or IsPedPerformingMeleeAction(ped) then
        entry.anchor, entry.chasing = nil, nil
        return
    end

    local pos = GetEntityCoords(ped)
    if not entry.anchor or #(pos - entry.anchor) >= 0.3 then
        entry.anchor, entry.since = pos, now
    end
    local stalled = now - entry.since >= IDLE_MS
    if not fleeing and not entry.chasing and not stalled then return end

    local target, distance = nearestSurvivor(pos)
    if not target then
        entry.chasing = nil
        return
    end
    if fleeing then
        if entry.fleeRetry and now < entry.fleeRetry then return end
        ClearPedTasksImmediately(ped)
        entry.fleeRetry = now + RETRY_MS
    end
    if distance > 2.0 and (fleeing or entry.chasing ~= target) then
        TaskGoToEntity(ped, target, -1, 1.5, 3.0, 0.0, 0)
        entry.chasing, entry.anchor, entry.since = target, pos, now
    elseif distance <= 2.0 or stalled then
        TaskCombatPed(ped, target, 0, 16)
        entry.chasing, entry.anchor = nil, nil
        entry.retryAt = now + RETRY_MS
    else
        return
    end
    SetPedKeepTask(ped, true)
end

local function refresh()
    local now = GetGameTimer()
    ---@type table<integer, ZombieControl>
    local current = {}
    for _, id in ipairs(ids) do
        if NetworkDoesEntityExistWithNetworkId(id) then
            local ped = NetToPed(id)
            if ped ~= 0 and DoesEntityExist(ped) and not IsPedAPlayer(ped)
            and NetworkHasControlOfEntity(ped) and not IsEntityDead(ped) then
                local entry = owned[id]
                if not entry or entry.ped ~= ped then
                    configure(ped)
                    entry = { ped = ped, retryAt = now }
                end
                recover(entry, now)
                current[id] = entry
            end
        end
    end
    owned = current
end

---@param list? integer[]
---@param players? table<string, SurvivorHud>
return function(list, players)
    ids, survivors = list or {}, players or {}
    if #ids == 0 then
        if task then task:stop() end
        owned, task = {}, nil
    elseif not task then
        task = lib.tick.add(refresh, 500)
    end
end
