---@type integer[]
local ids = {}
---@type table<string, SurvivorHud>
local survivors = {}
---@type table<integer, {ped:integer, retryAt:integer}>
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

---@param ped integer
---@return integer?
local function nearestSurvivor(ped)
    local pos = GetEntityCoords(ped)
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
    return nearest
end

local function refresh()
    local now = GetGameTimer()
    ---@type table<integer, {ped:integer, retryAt:integer}>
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
                if now >= entry.retryAt and IsPedFleeing(ped) then
                    local target = nearestSurvivor(ped)
                    if target then
                        ClearPedTasksImmediately(ped)
                        TaskCombatPed(ped, target, 0, 16)
                        SetPedKeepTask(ped, true)
                        entry.retryAt = now + 1500
                    end
                end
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
