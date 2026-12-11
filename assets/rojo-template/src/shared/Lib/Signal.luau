--!strict
-- Minimal, allocation-light signal. Handlers run in their own thread so an error or yield in
-- one handler never blocks the others.

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

type Handler = (...any) -> ()

type ConnectionImpl = {
	Connected: boolean,
	Disconnect: (self: ConnectionImpl) -> (),
	_signal: any,
	_handler: Handler,
}

export type Signal = {
	Connect: (self: Signal, handler: Handler) -> Connection,
	Once: (self: Signal, handler: Handler) -> Connection,
	Wait: (self: Signal) -> ...any,
	Fire: (self: Signal, ...any) -> (),
	DisconnectAll: (self: Signal) -> (),
	Destroy: (self: Signal) -> (),
}

local Signal = {}
Signal.__index = Signal

local ConnectionClass = {}
ConnectionClass.__index = ConnectionClass

function ConnectionClass.Disconnect(self: ConnectionImpl)
	if not self.Connected then
		return
	end
	self.Connected = false
	local list = self._signal._connections :: { ConnectionImpl }
	local idx = table.find(list, self)
	if idx then
		table.remove(list, idx)
	end
end

function Signal.new(): Signal
	local self = setmetatable({
		_connections = {} :: { ConnectionImpl },
	}, Signal)
	return (self :: any) :: Signal
end

function Signal.Connect(self: any, handler: Handler): Connection
	local conn = setmetatable({
		Connected = true,
		_signal = self,
		_handler = handler,
	}, ConnectionClass)
	table.insert(self._connections, conn)
	return (conn :: any) :: Connection
end

function Signal.Once(self: any, handler: Handler): Connection
	local conn: Connection
	conn = self:Connect(function(...)
		conn:Disconnect()
		handler(...)
	end)
	return conn
end

function Signal.Wait(self: any): ...any
	local thread = coroutine.running()
	local conn: Connection
	conn = self:Connect(function(...)
		conn:Disconnect()
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

function Signal.Fire(self: any, ...: any)
	-- iterate a snapshot: handlers may connect/disconnect while we fire
	local snapshot = table.clone(self._connections :: { ConnectionImpl })
	for _, conn in snapshot do
		if conn.Connected then
			task.spawn(conn._handler, ...)
		end
	end
end

function Signal.DisconnectAll(self: any)
	local list = self._connections :: { ConnectionImpl }
	for _, conn in table.clone(list) do
		conn.Connected = false
	end
	table.clear(list)
end

function Signal.Destroy(self: any)
	Signal.DisconnectAll(self)
end

return Signal
