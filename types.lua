---@meta
---@diagnostic disable: undefined-doc-name

---@class ServerEventNames

---@class ClientEventNames

---@class CallbackNames
---@field ZOMBIES_BUY 'pocus_framework:zombiesBuy'

---@param name never
---@param handler never
function lib.onServer(name, handler) end

---@param name never
---@param payload never
function lib.emitServer(name, payload) end

---@param name never
---@param handler never
function lib.onClient(name, handler) end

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
