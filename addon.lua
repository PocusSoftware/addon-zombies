core.addon.define({
    name = 'zombies',
    version = '1.1.0',
    type = 'gamemode',
    netevents = true,
    optionalDependencies = { menu_weaponshop = '>=1.0.0' },
    client = { 'client/main' },
    server = { 'server/main' },
})
