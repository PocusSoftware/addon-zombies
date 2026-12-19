return {
    center = vec3(1690.0, 3250.0, 40.9),
    radius = 75,
    model = 'u_m_y_zombie_01',
    maxActive = 24,
    intermission = 8000,
    reviveTime = 3000,
    pointsPerKill = 100,
    supplies = {
        { kind = 'medkit', offset = vec3(14.0, 3.0, 0.0) },
        { kind = 'armor', offset = vec3(-12.0, 10.0, 0.0) },
        { kind = 'ammo', offset = vec3(-5.0, -14.0, 0.0) },
    },
    weapons = {
        { hash = 'weapon_pistol', price = 0 },
        { hash = 'weapon_smg', price = 750 },
        { hash = 'weapon_carbinerifle', price = 1500 },
        { hash = 'weapon_combatmg', price = 3000 },
    },
}
