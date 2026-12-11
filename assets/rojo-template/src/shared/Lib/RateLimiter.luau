--!strict
-- Token bucket. capacity = burst size, refillPerSecond = sustained rate.
-- Key it by Player (remotes) or by any string/instance (abilities, chat, purchases).

export type RateLimiter = {
	Take: (self: RateLimiter, key: any, cost: number?) -> boolean,
	Clear: (self: RateLimiter, key: any) -> (),
	Reset: (self: RateLimiter) -> (),
}

type Bucket = { tokens: number, last: number }

local RateLimiter = {}
RateLimiter.__index = RateLimiter

function RateLimiter.new(capacity: number, refillPerSecond: number): RateLimiter
	local self = setmetatable({
		_capacity = capacity,
		_refill = refillPerSecond,
		_buckets = {} :: { [any]: Bucket },
	}, RateLimiter)
	return (self :: any) :: RateLimiter
end

function RateLimiter.Take(self: any, key: any, cost: number?): boolean
	local now = os.clock()
	local bucket: Bucket? = self._buckets[key]
	if not bucket then
		bucket = { tokens = self._capacity, last = now }
		self._buckets[key] = bucket
	end
	local b = bucket :: Bucket
	b.tokens = math.min(self._capacity, b.tokens + (now - b.last) * self._refill)
	b.last = now
	local c = cost or 1
	if b.tokens >= c then
		b.tokens -= c
		return true
	end
	return false
end

function RateLimiter.Clear(self: any, key: any)
	self._buckets[key] = nil
end

function RateLimiter.Reset(self: any)
	table.clear(self._buckets)
end

return RateLimiter
