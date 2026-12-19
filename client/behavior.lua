---@type integer[]
local ids = {}
---@type table<integer, integer>
local owned = {}
---@type TickTask?
local task

---@param ped integer
local function configure(ped)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAttributes(ped, 5, true)
    SetPedCombatAttributes(ped, 17, false)
    SetPedCombatAttributes(ped, 58, true)
    SetPedCombatAttributes(ped, 78, true)
    SetPedDropsWeaponsWhenDead(ped, false)
    SetPedKeepTask(ped, true)
end

local function refresh()
    ---@type table<integer, integer>
    local current = {}
    for _, id in ipairs(ids) do
        if NetworkDoesEntityExistWithNetworkId(id) then
            local ped = NetToPed(id)
            if ped ~= 0 and DoesEntityExist(ped) and not IsPedAPlayer(ped)
            and NetworkHasControlOfEntity(ped) and not IsEntityDead(ped) then
                if owned[id] ~= ped or IsPedFleeing(ped) then configure(ped) end
                current[id] = ped
            end
        end
    end
    owned = current
end

---@param list? integer[]
return function(list)
    ids = list or {}
    if #ids == 0 then
        if task then task:stop() end
        owned, task = {}, nil
    elseif not task then
        task = lib.tick.add(refresh, 500)
    end
end
