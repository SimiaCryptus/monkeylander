--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Constants = require(ReplicatedStorage.Shared.Constants)
local EssenceCalculator = require(ReplicatedStorage.Shared.EssenceCalculator)
local LimbBudget = require(ReplicatedStorage.Shared.LimbBudget)
local Types = require(ReplicatedStorage.Shared.Types)
local NetServer = require(script.Parent.NetServer)

type PlayerProfile = Types.PlayerProfile

local PlayerDataService = {}

local STORE_NAME = "MonkeylanderProfiles_v1"
local SESSION_LOCK_TTL_SEC = 300
local AUTO_SAVE_INTERVAL_SEC = 120

local profiles: { [number]: PlayerProfile } = {}
local pvpKillHistory: { [string]: number } = {}
local profileStore: DataStore? = nil
local dataStoreDisabledForSession = false
local onProfileChangedCallbacks: { (Player, PlayerProfile) -> () } = {}

local function tryGetStore(): DataStore?
	if dataStoreDisabledForSession then
		return nil
	end
	if game.GameId == 0 then
		dataStoreDisabledForSession = true
		return nil
	end
	if profileStore then
		return profileStore
	end
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok and store then
		profileStore = store
		return store
	end
	dataStoreDisabledForSession = true
	return nil
end

local function reconcileProfile(raw: any): PlayerProfile
	local base = EssenceCalculator.createDefaultProfile()
	if type(raw) ~= "table" then
		return base
	end

	if type(raw.totalEssence) == "number" then
		base.totalEssence = math.max(Constants.STARTER_ESSENCE, math.floor(raw.totalEssence))
	end
	if type(raw.corpseCredits) == "number" then
		base.corpseCredits = math.max(0, math.floor(raw.corpseCredits))
	end
	if type(raw.bananaCredits) == "number" then
		base.bananaCredits = math.max(0, math.floor(raw.bananaCredits))
	end
	if type(raw.lifetimeMonkeysSupplied) == "number" then
		base.lifetimeMonkeysSupplied = math.max(0, math.floor(raw.lifetimeMonkeysSupplied))
	end
	if type(raw.lifetimeMonkeysConsumed) == "number" then
		base.lifetimeMonkeysConsumed = math.max(0, math.floor(raw.lifetimeMonkeysConsumed))
	end
	if type(raw.aspectPoints) == "table" then
		for _, key in { "Martial", "Acrobatics", "Philosophy", "Royalty" } do
			local v = raw.aspectPoints[key]
			if type(v) == "number" then
				(base.aspectPoints :: any)[key] = math.max(0, math.floor(v))
			end
		end
	end
	if type(raw.unlockedTechniques) == "table" then
		for k, v in raw.unlockedTechniques do
			if type(k) == "string" and v == true then
				base.unlockedTechniques[k] = true
			end
		end
	end
	if type(raw.ownedWeapons) == "table" then
		for k, v in raw.ownedWeapons do
			if type(k) == "string" and type(v) == "number" and Constants.WEAPONS[k] and v > 0 then
				base.ownedWeapons[k] = math.floor(v)
			end
		end
	end
	base.ownedWeapons.RustedRebar = math.max(1, base.ownedWeapons.RustedRebar or 1)

	if type(raw.ownedGear) == "table" then
		for k, v in raw.ownedGear do
			if type(k) == "string" and v == true and Constants.GEAR[k] then
				base.ownedGear[k] = true
			end
		end
	end
	if type(raw.equippedLoadout) == "table" then
		base.equippedLoadout = LimbBudget.sanitizeLoadout(raw.equippedLoadout, base.ownedWeapons)
	end
	if type(raw.equippedArmor) == "string" and base.ownedGear[raw.equippedArmor] then
		base.equippedArmor = raw.equippedArmor
	end
	if type(raw.equippedCrown) == "string" and base.ownedGear[raw.equippedCrown] then
		base.equippedCrown = raw.equippedCrown
	end
	if type(raw.claimedKingdoms) == "table" then
		for k, v in raw.claimedKingdoms do
			if type(k) == "string" and v == true then
				base.claimedKingdoms[k] = true
			end
		end
	end

	EssenceCalculator.recomputeDerivedUnlocks(base)
	return base
end

function PlayerDataService.onProfileChanged(callback: (Player, PlayerProfile) -> ())
	table.insert(onProfileChangedCallbacks, callback)
end

function PlayerDataService.syncToClient(player: Player)
	local profile = profiles[player.UserId]
	if not profile then
		return
	end

	local tierInfo = EssenceCalculator.getTierInfo(profile.totalEssence)
	local armorPenalty = 0
	if profile.equippedArmor and Constants.GEAR[profile.equippedArmor] then
		armorPenalty = Constants.GEAR[profile.equippedArmor].climbSpeedPenalty
	end
	local budget = LimbBudget.evaluate(
		profile.equippedLoadout,
		profile.unlockedTechniques,
		math.floor(profile.aspectPoints.Acrobatics * 0.05),
		tierInfo.coordinationChannels,
		armorPenalty
	)

	player:SetAttribute("TotalEssence", profile.totalEssence)
	player:SetAttribute("EssenceTier", tierInfo.tier)
	player:SetAttribute("EssenceTitle", tierInfo.title)
	player:SetAttribute("StanceId", budget.stanceId)
	player:SetAttribute("LiteracyTier", profile.literacyTier)
	player:SetAttribute("CorpseCredits", profile.corpseCredits)
	player:SetAttribute("BananaCredits", profile.bananaCredits)
	player:SetAttribute("LifetimeSupplied", profile.lifetimeMonkeysSupplied)

	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats and leaderstats:IsA("Folder") then
		local essVal = leaderstats:FindFirstChild("Essence")
		if essVal and essVal:IsA("IntValue") then
			essVal.Value = profile.totalEssence
		end
		local corpVal = leaderstats:FindFirstChild("Monkeys")
		if corpVal and corpVal:IsA("IntValue") then
			corpVal.Value = profile.corpseCredits
		end
		local tierVal = leaderstats:FindFirstChild("Stance")
		if tierVal and tierVal:IsA("StringValue") then
			tierVal.Value = budget.stanceId
		end
	end

	local net = NetServer.init()
	net.ProfileSync:FireClient(player, profile, budget, tierInfo)

	for _, cb in onProfileChangedCallbacks do
		task.spawn(cb, player, profile)
	end
end

function PlayerDataService.getProfile(player: Player): PlayerProfile?
	return profiles[player.UserId]
end

function PlayerDataService.loadPlayer(player: Player): PlayerProfile
	local key = `Player_{player.UserId}`
	local store = tryGetStore()
	local loadedData: any = nil

	if store and not RunService:IsStudio() then
		pcall(function()
			store:UpdateAsync(key, function(oldRecord: any)
				local now = os.time()
				if
					type(oldRecord) == "table"
					and oldRecord.lockJobId
					and oldRecord.lockJobId ~= game.JobId
				then
					local lockAge = now - (oldRecord.lockTime or 0)
					if lockAge < SESSION_LOCK_TTL_SEC then
						-- Soft takeover if same player rejoins quickly
						loadedData = oldRecord.profile
					end
				end
				local currentProfile = if type(oldRecord) == "table" and oldRecord.profile
					then oldRecord.profile
					else oldRecord
				loadedData = currentProfile
				return {
					profile = reconcileProfile(currentProfile),
					lockJobId = game.JobId,
					lockTime = now,
				}
			end)
		end)
	elseif store and RunService:IsStudio() then
		local ok, err = pcall(function()
			local raw = store:GetAsync(key)
			if type(raw) == "table" and raw.profile then
				loadedData = raw.profile
			else
				loadedData = raw
			end
		end)
		if
			not ok
			and type(err) == "string"
			and string.find(err, "StudioAccessToApisNotAllowed")
		then
			dataStoreDisabledForSession = true
			profileStore = nil
		end
	end

	local profile = reconcileProfile(loadedData)
	profiles[player.UserId] = profile

	-- Setup Roblox leaderboard folder
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	leaderstats.Parent = player

	local essenceStat = Instance.new("IntValue")
	essenceStat.Name = "Essence"
	essenceStat.Value = profile.totalEssence
	essenceStat.Parent = leaderstats

	local corpseStat = Instance.new("IntValue")
	corpseStat.Name = "Monkeys"
	corpseStat.Value = profile.corpseCredits
	corpseStat.Parent = leaderstats

	local stanceStat = Instance.new("StringValue")
	stanceStat.Name = "Stance"
	stanceStat.Value = "SingleBladeAcrobat"
	stanceStat.Parent = leaderstats

	PlayerDataService.syncToClient(player)
	return profile
end

function PlayerDataService.savePlayer(player: Player, releaseLock: boolean)
	local profile = profiles[player.UserId]
	if not profile then
		return
	end

	-- Server-unique Sword of Kings does not persist across servers in equipped slots
	local sanitizedWeapons = table.clone(profile.ownedWeapons)
	sanitizedWeapons.SwordOfKings = nil
	local savedClone = table.clone(profile)
	savedClone.ownedWeapons = sanitizedWeapons
	savedClone.equippedLoadout =
		LimbBudget.sanitizeLoadout(profile.equippedLoadout, sanitizedWeapons)

	local store = tryGetStore()
	if not store then
		return
	end

	local key = `Player_{player.UserId}`
	pcall(function()
		store:SetAsync(key, {
			profile = savedClone,
			lockJobId = if releaseLock then nil else game.JobId,
			lockTime = os.time(),
		})
	end)
end

function PlayerDataService.getLastPvpKillTimestamp(
	attackerUserId: number,
	victimUserId: number
): number?
	return pvpKillHistory[`{attackerUserId}_{victimUserId}`]
end

function PlayerDataService.recordPvpKillTimestamp(
	attackerUserId: number,
	victimUserId: number,
	now: number
)
	pvpKillHistory[`{attackerUserId}_{victimUserId}`] = now
end

function PlayerDataService.init()
	local net = NetServer.init()

	-- Handle 6-Slot Limb Loadout equipping requests
	net.LoadoutRequest.OnServerEvent:Connect(function(player: Player, payload: any)
		if not NetServer.checkRateLimit(player, "LoadoutRequest", 10) then
			return
		end
		local profile = profiles[player.UserId]
		if not profile or type(payload) ~= "table" then
			return
		end

		if payload.kind == "EquipSlot" then
			local slot = payload.slot
			local weaponId = payload.weaponId
			if type(slot) == "string" then
				local candidate = table.clone(profile.equippedLoadout)
				if weaponId == nil or weaponId == "" then
					(candidate :: any)[slot] = nil
				elseif type(weaponId) == "string" then
					-- If total owned quantity is already allocated in other slots, free one slot first
					local ownedCount = profile.ownedWeapons[weaponId] or 0
					if
						ownedCount > 0 and LimbBudget.isWeaponAllowedInSlot(weaponId, slot :: any)
					then
						local currentlyEquippedCount = 0
						for _, s in Constants.LIMB_SLOTS do
							if s ~= slot and (candidate :: any)[s] == weaponId then
								currentlyEquippedCount += 1
							end
						end
						if currentlyEquippedCount >= ownedCount then
							for _, s in Constants.LIMB_SLOTS do
								if s ~= slot and (candidate :: any)[s] == weaponId then
									(candidate :: any)[s] = nil
									break
								end
							end
						end
						(candidate :: any)[slot] = weaponId
					end
				end
				profile.equippedLoadout =
					LimbBudget.sanitizeLoadout(candidate, profile.ownedWeapons)
				PlayerDataService.syncToClient(player)
			end
		elseif payload.kind == "ToggleGear" then
			local gearId = payload.gearId
			if type(gearId) == "string" and profile.ownedGear[gearId] then
				local def = Constants.GEAR[gearId]
				if def and def.slot == "Torso" then
					profile.equippedArmor = if profile.equippedArmor == gearId then nil else gearId
				elseif def and def.slot == "Head" then
					profile.equippedCrown = if profile.equippedCrown == gearId then nil else gearId
				end
				PlayerDataService.syncToClient(player)
			end
		elseif payload.kind == "SheatheAll" then
			profile.equippedLoadout = {}
			PlayerDataService.syncToClient(player)
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		PlayerDataService.savePlayer(player, true)
		profiles[player.UserId] = nil
		NetServer.cleanupPlayer(player)
	end)

	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			PlayerDataService.savePlayer(player, true)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(AUTO_SAVE_INTERVAL_SEC)
			for _, player in Players:GetPlayers() do
				PlayerDataService.savePlayer(player, false)
			end
		end
	end)
end

return PlayerDataService
