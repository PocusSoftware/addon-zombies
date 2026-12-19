return {
    client = {
        ZOMBIES_SUPPLY = {
            name = 'pocus_framework:client:zombiesSupply',
            payload = { kind = 'string', weapon = 'string' },
        },
    },
    callbacks = {
        ZOMBIES_BUY = {
            name = 'pocus_framework:zombiesBuy',
            args = { { 'weapon', 'string' } },
            returns = 'boolean',
        },
    },
}
