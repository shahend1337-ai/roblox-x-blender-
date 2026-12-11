--!nocheck
-- (run through run_tests.sh, which copies the libs next to this file with a `task` shim prepended)
-- Offline logic tests for the pure-Luau libs (Signal, Janitor, RateLimiter) using the stock
-- `luau` CLI with a tiny `task` shim. Run:  luau scripts/tests/test_lib.luau
-- These cover logic only; anything touching Instances/DataStore must be tested in Studio.

local base = "./lib/"
local Signal = require(base .. "Signal")
local Janitor = require(base .. "Janitor")
local RateLimiter = require(base .. "RateLimiter")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then passed += 1 else failed += 1; print("FAIL: " .. name) end
end

-- Signal
do
	local s = Signal.new()
	local got = {}
	local c1 = s:Connect(function(a, b) table.insert(got, a + b) end)
	s:Fire(1, 2)
	check("signal fires", got[1] == 3)
	c1:Disconnect()
	s:Fire(5, 5)
	check("disconnect stops handler", #got == 1)
	local n = 0
	s:Once(function() n += 1 end)
	s:Fire(); s:Fire()
	check("once fires once", n == 1)
	-- disconnect during fire must not skip or crash
	local order = {}
	local a; a = s:Connect(function() table.insert(order, "a"); a:Disconnect() end)
	s:Connect(function() table.insert(order, "b") end)
	s:Fire()
	check("mutation during fire", order[1] == "a" and order[2] == "b")
	-- an erroring handler is isolated? (spawn shim propagates; real task.spawn does not) -> skip
	s:DisconnectAll()
	local m = 0
	s:Connect(function() m += 1 end)
	s:DisconnectAll(); s:Fire()
	check("disconnectAll", m == 0)
end

-- Janitor (non-Instance items only; Instances need Roblox)
do
	local j = Janitor.new()
	local log = {}
	j:Give(function() table.insert(log, 1) end)
	j:Give(function() table.insert(log, 2) end)
	j:GiveNamed("x", function() table.insert(log, "x") end)
	j:Give({ Destroy = function() table.insert(log, "tbl") end })
	j:Cleanup()
	check("LIFO order for items", log[1] == "tbl" and log[2] == 2 and log[3] == 1)
	check("named cleaned", table.find(log, "x") ~= nil)
	local called = 0
	j:Give(function() called += 1 end)
	j:Destroy()
	check("destroy runs items", called == 1 and j:IsDestroyed())
	j:Give(function() called += 1 end)
	check("give after destroy disposes immediately", called == 2)
	local j2 = Janitor.new()
	local x = 0
	j2:GiveNamed("k", function() x += 1 end)
	j2:GiveNamed("k", function() x += 10 end)
	check("GiveNamed replaces and disposes old", x == 1)
	j2:Remove("k")
	check("Remove disposes", x == 11)
end

-- RateLimiter
do
	local rl = RateLimiter.new(3, 0) -- burst 3, no refill
	check("take 1", rl:Take("p"))
	check("take 2", rl:Take("p"))
	check("take 3", rl:Take("p"))
	check("burst exhausted", not rl:Take("p"))
	check("separate keys independent", rl:Take("q"))
	rl:Clear("p")
	check("clear refills", rl:Take("p"))
	local rl2 = RateLimiter.new(5, 0)
	check("cost > tokens fails", not rl2:Take("a", 6))
	check("cost == tokens ok", rl2:Take("a", 5))
end

print(("tests: %d passed, %d failed"):format(passed, failed))
if failed > 0 then error("tests failed") end
