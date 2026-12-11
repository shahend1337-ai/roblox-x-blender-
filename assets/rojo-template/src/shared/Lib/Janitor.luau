--!strict
-- Janitor: owns connections, instances, threads, functions and nested cleanables.
-- Give() everything that must die with an owner (a player's session, a monster, a UI screen).

export type Janitor = {
	Give: <T>(self: Janitor, item: T) -> T,
	GiveNamed: <T>(self: Janitor, name: string, item: T) -> T,
	Remove: (self: Janitor, name: string) -> (),
	Cleanup: (self: Janitor) -> (),
	Destroy: (self: Janitor) -> (),
	IsDestroyed: (self: Janitor) -> boolean,
}

local Janitor = {}
Janitor.__index = Janitor

local function dispose(item: any)
	local t = typeof(item)
	if t == "RBXScriptConnection" then
		item:Disconnect()
	elseif t == "Instance" then
		item:Destroy()
	elseif t == "function" then
		item()
	elseif t == "thread" then
		if coroutine.status(item) ~= "dead" and item ~= coroutine.running() then
			task.cancel(item)
		end
	elseif t == "table" then
		if typeof(item.Destroy) == "function" then
			item:Destroy()
		elseif typeof(item.Disconnect) == "function" then
			item:Disconnect()
		end
	end
end

function Janitor.new(): Janitor
	local self = setmetatable({
		_items = {} :: { any },
		_named = {} :: { [string]: any },
		_destroyed = false,
	}, Janitor)
	return (self :: any) :: Janitor
end

function Janitor.Give(self: any, item: any): any
	if self._destroyed then
		dispose(item)
		return item
	end
	table.insert(self._items, item)
	return item
end

function Janitor.GiveNamed(self: any, name: string, item: any): any
	local old = self._named[name]
	if old ~= nil then
		dispose(old)
	end
	self._named[name] = item
	return item
end

function Janitor.Remove(self: any, name: string)
	local old = self._named[name]
	if old ~= nil then
		self._named[name] = nil
		dispose(old)
	end
end

function Janitor.Cleanup(self: any)
	-- LIFO: later dependencies die first
	for i = #self._items, 1, -1 do
		local item = self._items[i]
		self._items[i] = nil
		dispose(item)
	end
	for name, item in self._named do
		self._named[name] = nil
		dispose(item)
	end
end

function Janitor.Destroy(self: any)
	if self._destroyed then
		return
	end
	self._destroyed = true
	Janitor.Cleanup(self)
end

function Janitor.IsDestroyed(self: any): boolean
	return self._destroyed
end

return Janitor
