local ui = lib.ui
local opened = false

---@return SurvivorHud?
local function survivor()
    local game = lib.cache.game
    if not game or game.mode ~= 'zombies' or game.state ~= 'running' then return end
    local state = game.data and game.data.zombies
    return state and state.players[tostring(lib.cache.serverId)]
end

---@return MenuOptions?
local function catalog()
    local me = survivor()
    if not me or me.down then return end
    local upgrade = me.upgrade
    ---@type MenuRow[]
    local rows = {}
    if upgrade then
        rows[1] = {
            label = lib.locale('zombies.weapons.' .. upgrade.hash),
            value = function() return lib.locale('zombies.points', upgrade.price) end,
            select = function()
                ui.closeMenu()
                lib.callback.trigger(lib.CALLBACK.ZOMBIES_BUY, function(ok)
                    if ok then ui.sound('upgrade') end
                end, upgrade.hash)
            end,
        }
    else
        rows[1] = { label = lib.locale('zombies.maxTier'), select = ui.closeMenu }
    end
    rows[#rows + 1] = { label = lib.locale('zombies.close'), select = ui.closeMenu }
    opened = true
    return {
        title = lib.locale('zombies.shop') .. '  /  ' .. lib.locale('zombies.points', me.points),
        rows = rows,
        onClose = function() opened = false end,
    }
end

if core.weaponshop and core.weaponshop.registerMenu then
    core.weaponshop.registerMenu('zombies', catalog)
else
    lib.addKeybind({
        name = 'zombies_shop',
        description = lib.locale('zombies.shop'),
        defaultKey = 'F6',
        onPressed = function()
            if opened then return ui.closeMenu() end
            if ui.isMenuOpen() then return end
            local options = catalog()
            if options then ui.openMenu(options) end
        end,
    })
end

return function()
    if opened then ui.closeMenu() end
end
