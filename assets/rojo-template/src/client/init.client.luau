--!strict
-- Client bootstrap: same lifecycle as the server (Init, then Start) for ./Controllers.

type Controller = {
	Order: number?,
	Init: (() -> ())?,
	Start: (() -> ())?,
}

local controllers: { { name: string, ctl: Controller } } = {}

local function protectedCall(fn: () -> ()): (boolean, any)
	return pcall(function(): any
		fn()
		return nil
	end)
end

for _, child in script.Controllers:GetChildren() do
	if child:IsA("ModuleScript") then
		local ok, result = pcall(require, child)
		if ok and typeof(result) == "table" then
			table.insert(controllers, { name = child.Name, ctl = result :: Controller })
		else
			warn(`[Client] failed to require {child.Name}: {result}`)
		end
	end
end

table.sort(controllers, function(a, b)
	local ao, bo = a.ctl.Order or 100, b.ctl.Order or 100
	if ao ~= bo then
		return ao < bo
	end
	return a.name < b.name
end)

for _, entry in controllers do
	local init = entry.ctl.Init
	if init then
		local ok, err = protectedCall(init)
		if not ok then
			warn(`[Client] {entry.name}.Init failed: {err}`)
		end
	end
end

for _, entry in controllers do
	local start = entry.ctl.Start
	if start then
		task.spawn(function()
			local ok, err = protectedCall(start)
			if not ok then
				warn(`[Client] {entry.name}.Start failed: {err}`)
			end
		end)
	end
end
