--!strict
-- AnimationUtil: name -> AnimationTrack cache on one Animator (Humanoid rigs, AnimationController
-- monsters, skinned meshes - all use an Animator).
--
--   local anims = AnimationUtil.new(animator, { Idle = "rbxassetid://123", Run = "rbxassetid://456" })
--   anims:Play("Run", { fade = 0.15, speed = 1.2 })
--   anims:OnMarker("Attack", "Hit", function() ... end)   -- AnimationEvent keyframe markers
--   anims:Destroy()
--
-- Animation priority is set in the Animation Editor when publishing, but can be overridden per
-- play via opts.priority. Load tracks once (here) and reuse; calling LoadAnimation every play
-- leaks tracks and causes stutter.

local Janitor = require(script.Parent.Janitor)

export type PlayOptions = {
	fade: number?,
	speed: number?,
	weight: number?,
	looped: boolean?,
	priority: Enum.AnimationPriority?,
}

export type AnimationSet = {
	Play: (self: AnimationSet, name: string, opts: PlayOptions?) -> AnimationTrack?,
	Stop: (self: AnimationSet, name: string, fade: number?) -> (),
	StopAll: (self: AnimationSet, fade: number?) -> (),
	Get: (self: AnimationSet, name: string) -> AnimationTrack?,
	IsPlaying: (self: AnimationSet, name: string) -> boolean,
	OnMarker: (self: AnimationSet, name: string, marker: string, fn: () -> ()) -> RBXScriptConnection?,
	Destroy: (self: AnimationSet) -> (),
}

local AnimationUtil = {}
AnimationUtil.__index = AnimationUtil

function AnimationUtil.new(animator: Animator, ids: { [string]: string }): AnimationSet
	local self = setmetatable({
		_animator = animator,
		_ids = ids,
		_tracks = {} :: { [string]: AnimationTrack },
		_janitor = Janitor.new(),
	}, AnimationUtil)
	return (self :: any) :: AnimationSet
end

function AnimationUtil.Get(self: any, name: string): AnimationTrack?
	local cached = self._tracks[name]
	if cached then
		return cached
	end
	local id = self._ids[name]
	if not id or id == "" or id == "rbxassetid://0" then
		return nil -- unset placeholder: stay silent so the game runs before animations exist
	end
	local anim = Instance.new("Animation")
	anim.Name = name
	anim.AnimationId = id
	local ok, track = pcall(function()
		return (self._animator :: Animator):LoadAnimation(anim)
	end)
	if not ok then
		warn(`AnimationUtil: failed to load '{name}' ({id}): {track}`)
		anim:Destroy()
		return nil
	end
	self._janitor:Give(anim)
	self._janitor:Give(track)
	self._tracks[name] = track
	return track
end

function AnimationUtil.Play(self: any, name: string, opts: PlayOptions?): AnimationTrack?
	local track: AnimationTrack? = AnimationUtil.Get(self, name)
	if not track then
		return nil
	end
	local o: PlayOptions = opts or {}
	if o.looped ~= nil then
		track.Looped = o.looped
	end
	if o.priority then
		track.Priority = o.priority
	end
	track:Play(o.fade or 0.1, o.weight or 1, o.speed or 1)
	return track
end

function AnimationUtil.Stop(self: any, name: string, fade: number?)
	local track = self._tracks[name]
	if track then
		track:Stop(fade or 0.1)
	end
end

function AnimationUtil.StopAll(self: any, fade: number?)
	for _, track in self._tracks do
		track:Stop(fade or 0.1)
	end
end

function AnimationUtil.IsPlaying(self: any, name: string): boolean
	local track = self._tracks[name]
	return track ~= nil and track.IsPlaying
end

function AnimationUtil.OnMarker(self: any, name: string, marker: string, fn: () -> ()): RBXScriptConnection?
	local track: AnimationTrack? = AnimationUtil.Get(self, name)
	if not track then
		return nil
	end
	local conn = track:GetMarkerReachedSignal(marker):Connect(fn)
	self._janitor:Give(conn)
	return conn
end

function AnimationUtil.Destroy(self: any)
	for _, track in self._tracks do
		track:Stop(0)
	end
	table.clear(self._tracks)
	self._janitor:Destroy()
end

return AnimationUtil
