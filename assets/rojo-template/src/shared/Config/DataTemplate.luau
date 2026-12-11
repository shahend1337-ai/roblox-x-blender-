--!strict
-- Default save data for a brand-new player. Must be JSON-serializable: strings, numbers,
-- booleans, arrays, string-keyed dictionaries. No Instances, Vector3, CFrame, Color3, nil holes,
-- or mixed array/dictionary tables. Add new keys freely: DataService reconciles old saves.
return {
	Coins = 0,
	Level = 1,
	Xp = 0,
	Inventory = {} :: { [string]: number }, -- itemId -> count
	Receipts = {} :: { [string]: boolean }, -- Developer Product PurchaseIds already granted
	Settings = {
		MusicVolume = 0.7,
		SfxVolume = 1,
	},
	Stats = {
		Deaths = 0,
		PlayTimeSeconds = 0,
	},
}
