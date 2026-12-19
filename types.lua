---@meta
---@diagnostic disable: undefined-doc-name

---@class ServerEventNames

---@class ClientEventNames
---@field ZOMBIES_SUPPLY 'pocus_framework:client:zombiesSupply'

---@class CallbackNames
---@field ZOMBIES_BUY 'pocus_framework:zombiesBuy'

---@class ClientPayload.ZombiesSupply
---@field kind string
---@field matchId integer
---@field slot integer
---@field wave integer
---@field weapon string

---@param name never
---@param handler never
function lib.onServer(name, handler) end

---@param name never
---@param payload never
function lib.emitServer(name, payload) end

---@overload fun(name: 'pocus_framework:client:zombiesSupply', handler: fun(payload: ClientPayload.ZombiesSupply))
---@param name never
---@param handler never
function lib.onClient(name, handler) end

---@overload fun(target: integer|string, name: 'pocus_framework:client:zombiesSupply', payload: ClientPayload.ZombiesSupply)
---@param target never
---@param name never
---@param payload never
function lib.emitClient(target, name, payload) end

---@overload fun(name: 'pocus_framework:zombiesBuy', cb: fun(source: integer, weapon: string): boolean)
---@param name never
---@param cb never
function lib.callback.register(name, cb) end

---@overload fun(name: 'pocus_framework:zombiesBuy', weapon: string): boolean
---@param name never
function lib.callback.await(name, ...) end

---@overload fun(name: 'pocus_framework:zombiesBuy', cb: fun(result: boolean), weapon: string)
---@param name never
function lib.callback.trigger(name, ...) end
