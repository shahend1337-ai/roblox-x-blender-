--!strict
-- Server bootstrap. Every ModuleScript in ./Services is a service with optional Init() and Start().
--   Init  : runs for all services first, in Order then name order. Wire dependencies, no yielding work.
--   Start : runs for all services after every Init finished, each in its own thread, so one service
--           blocking on a DataStore call can't delay the others.
-- Add `Order = n` (lower first) to a service that others depend on.

type Service = {
	Order: number?,
	Init: (() -> ())?,
	Start: (() -> ())?,
}

local services: { { name: string, svc: Service } } = {}

local function protectedCall(fn: () -> ()): (boolean, any)
	return pcall(function(): any
		fn()
		return nil
	end)
end

for _, child in script.Services:GetChildren() do
	if child:IsA("ModuleScript") then
		local ok, result = pcall(require, child)
		if ok and typeof(result) == "table" then
			table.insert(services, { name = child.Name, svc = result :: Service })
		else
			warn(`[Server] failed to require {child.Name}: {result}`)
		end
	end
end

table.sort(services, function(a, b)
	local ao, bo = a.svc.Order or 100, b.svc.Order or 100
	if ao ~= bo then
		return ao < bo
	end
	return a.name < b.name
end)

for _, entry in services do
	local init = entry.svc.Init
	if init then
		local ok, err = protectedCall(init)
		if not ok then
			warn(`[Server] {entry.name}.Init failed: {err}`)
		end
	end
end

for _, entry in services do
	local start = entry.svc.Start
	if start then
		task.spawn(function()
			local ok, err = protectedCall(start)
			if not ok then
				warn(`[Server] {entry.name}.Start failed: {err}`)
			end
		end)
	end
end

print(`[Server] {#services} service(s) started`)
