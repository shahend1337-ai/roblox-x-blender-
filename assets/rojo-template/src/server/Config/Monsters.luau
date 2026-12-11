--!strict
-- One entry per monster type. A Model in ServerStorage.Monsters named exactly like the key is the
-- template MonsterService:Spawn clones. Models placed in Workspace with CollectionService tag
-- "Monster" and attribute MonsterType = "<key>" are adopted automatically.
-- Animation ids: publish animations in Studio (Animation Editor -> Publish), paste the ids here.
-- "rbxassetid://0" = not made yet; the AI runs fine and simply plays nothing.

export type MonsterConfig = {
	WalkSpeed: number,
	ChaseSpeed: number,
	DetectRange: number, -- studs: start chasing inside this
	LoseRange: number, -- studs: give up outside this
	FieldOfView: number, -- degrees, full cone; 360 = senses all around
	AttackRange: number,
	AttackDamage: number,
	AttackWindup: number, -- seconds between swing start and damage
	AttackCooldown: number,
	LoseSightTime: number, -- seconds without line of sight before searching ends
	PatrolRadius: number,
	PatrolWait: { number }, -- {min, max} idle seconds between patrol points
	TickRate: number, -- AI decisions per second (5-10 is plenty)
	AgentRadius: number,
	AgentHeight: number,
	AgentCanJump: boolean,
	Animations: { [string]: string },
}

local Monsters: { [string]: MonsterConfig } = {
	Shambler = {
		WalkSpeed = 8,
		ChaseSpeed = 18,
		DetectRange = 70,
		LoseRange = 110,
		FieldOfView = 140,
		AttackRange = 6,
		AttackDamage = 35,
		AttackWindup = 0.35,
		AttackCooldown = 1.6,
		LoseSightTime = 6,
		PatrolRadius = 60,
		PatrolWait = { 2, 5 },
		TickRate = 8,
		AgentRadius = 3,
		AgentHeight = 8,
		AgentCanJump = true,
		Animations = {
			Idle = "rbxassetid://0",
			Walk = "rbxassetid://0",
			Run = "rbxassetid://0",
			Jump = "rbxassetid://0",
			Attack = "rbxassetid://0",
			Jumpscare = "rbxassetid://0",
			Death = "rbxassetid://0",
		},
	},
}

return Monsters
