local addonName, ns = ...
ns = ns or {}

local Router = {}
Router.__index = Router

Router.DEFAULT_HOME_CHANNELS = {
	GUILD = true,
	PARTY = true,
	RAID = true,
	SAY = true,
	YELL = true,
}

Router.HOME_CHANNEL_ORDER = { "GUILD", "PARTY", "RAID", "SAY", "YELL" }

local QUICK_STRIP_MAP = {
	G = { "GUILD" },
	GUILD = { "GUILD" },
	P = { "PARTY" },
	PARTY = { "PARTY" },
	R = { "RAID" },
	RAID = { "RAID" },
	S = { "SAY", "YELL" },
	SAY_YELL = { "SAY", "YELL" },
	SAY = { "SAY" },
	YELL = { "YELL" },
}

local SOCIAL_EVENT_MAP = {
	CHAT_MSG_GUILD = { channelId = "GUILD", sidebarId = "GUILD" },
	CHAT_MSG_OFFICER = { channelId = "GUILD", sidebarId = "GUILD" },
	CHAT_MSG_PARTY = { channelId = "PARTY", sidebarId = "PARTY_RAID" },
	CHAT_MSG_PARTY_LEADER = { channelId = "PARTY", sidebarId = "PARTY_RAID" },
	CHAT_MSG_RAID = { channelId = "RAID", sidebarId = "PARTY_RAID" },
	CHAT_MSG_RAID_LEADER = { channelId = "RAID", sidebarId = "PARTY_RAID" },
	CHAT_MSG_RAID_WARNING = { channelId = "RAID", sidebarId = "PARTY_RAID" },
	CHAT_MSG_INSTANCE_CHAT = { channelId = "RAID", sidebarId = "PARTY_RAID" },
	CHAT_MSG_INSTANCE_CHAT_LEADER = { channelId = "RAID", sidebarId = "PARTY_RAID" },
	CHAT_MSG_SAY = { channelId = "SAY", sidebarId = "SAY_YELL" },
	CHAT_MSG_YELL = { channelId = "YELL", sidebarId = "SAY_YELL" },
}

local UTILITY_EVENTS = {
	CHAT_MSG_LOOT = true,
	CHAT_MSG_COMBAT_XP_GAIN = true,
	CHAT_MSG_MONEY = true,
	CHAT_MSG_SKILL = true,
	CHAT_MSG_SYSTEM = true,
	CHAT_MSG_COMBAT_FACTION_CHANGE = true,
}

local type = type
local pcall = pcall
local pairs = pairs
local ipairs = ipairs
local tostring = tostring
local string_sub = string.sub
local string_lower = string.lower
local string_find = string.find
local table_insert = table.insert

local function checkSecret(isSecretFn, val)
	if val == nil then
		return false
	end
	local fn = isSecretFn or (_G and _G.issecretvalue)
	if type(fn) == "function" then
		local ok, res = pcall(fn, val)
		if ok and res then
			return true
		end
	end
	return false
end

local function copyBoolMap(src, defaults)
	local out = {}
	if type(defaults) == "table" then
		for k, v in pairs(defaults) do
			if v then
				out[k] = true
			end
		end
	end
	if type(src) == "table" then
		for k in pairs(out) do
			out[k] = nil
		end
		for k, v in pairs(src) do
			if v then
				out[k] = true
			end
		end
	end
	return out
end

local function normalizeAuthorName(name, playerRealm)
	if type(name) ~= "string" or name == "" then
		return nil
	end
	if type(playerRealm) == "string" and playerRealm ~= "" then
		local suffix = "-" .. playerRealm
		if #name > #suffix and string_sub(name, -#suffix) == suffix then
			return string_sub(name, 1, #name - #suffix)
		end
	end
	return name
end

local function classifyWorldChannel(channelName)
	if type(channelName) ~= "string" or channelName == "" then
		return "CHANNEL"
	end
	local lower = string_lower(channelName)
	-- Check Services before Trade because Retail/Forever names it "Trade (Services) - City"
	if string_find(lower, "services", 1, true) then
		return "SERVICES"
	elseif string_find(lower, "trade", 1, true) then
		return "TRADE"
	elseif string_find(lower, "lookingforgroup", 1, true) or string_find(lower, "lfg", 1, true) then
		return "LFG"
	elseif string_find(lower, "general", 1, true) then
		return "GENERAL"
	end
	return "CHANNEL"
end

--- Create a new chat event router.
function Router.New(opts)
	opts = opts or {}
	local instance = {
		homeChannels = copyBoolMap(opts.homeChannels, Router.DEFAULT_HOME_CHANNELS),
		excluded = copyBoolMap(opts.excluded, nil),
		playerRealm = type(opts.playerRealm) == "string" and opts.playerRealm or nil,
		isSecretFn = opts.isSecretFn,
	}
	setmetatable(instance, Router)
	return instance
end

function Router:SetHomeChannels(tbl)
	self.homeChannels = copyBoolMap(tbl, Router.DEFAULT_HOME_CHANNELS)
end

function Router:GetHomeChannels()
	local copy = {}
	for k, v in pairs(self.homeChannels) do
		if v then
			copy[k] = true
		end
	end
	return copy
end

function Router:SetChannelExcluded(channelId, isExcluded)
	if checkSecret(self.isSecretFn, channelId) or type(channelId) ~= "string" or channelId == "" then
		return false
	end
	if isExcluded then
		self.excluded[channelId] = true
	else
		self.excluded[channelId] = nil
	end
	return true
end

function Router:IsChannelExcluded(channelId)
	if checkSecret(self.isSecretFn, channelId) or type(channelId) ~= "string" then
		return false
	end
	return self.excluded[channelId] == true
end

function Router:SetQuickStripExcluded(key, isExcluded)
	if checkSecret(self.isSecretFn, key) or type(key) ~= "string" then
		return false
	end
	local channels = QUICK_STRIP_MAP[key]
	if not channels then
		return false
	end
	for _, channelId in ipairs(channels) do
		self:SetChannelExcluded(channelId, isExcluded)
	end
	return true
end

function Router:IsQuickStripExcluded(key)
	if checkSecret(self.isSecretFn, key) or type(key) ~= "string" then
		return false
	end
	local channels = QUICK_STRIP_MAP[key]
	if not channels then
		return false
	end
	for _, channelId in ipairs(channels) do
		if self.excluded[channelId] ~= true then
			return false
		end
	end
	return true
end

function Router:ToggleQuickStrip(key)
	local nextExcluded = not self:IsQuickStripExcluded(key)
	self:SetQuickStripExcluded(key, nextExcluded)
	return nextExcluded
end

function Router:GetActiveHomeChannels()
	local active = {}
	for _, channelId in ipairs(Router.HOME_CHANNEL_ORDER) do
		if self.homeChannels[channelId] and not self.excluded[channelId] then
			table_insert(active, channelId)
		end
	end
	return active
end

--- Route a WoW chat event and optional metadata to target channels.
function Router:Route(event, meta)
	if checkSecret(self.isSecretFn, event) or type(event) ~= "string" then
		return nil
	end
	meta = type(meta) == "table" and meta or {}

	local social = SOCIAL_EVENT_MAP[event]
	if social then
		local channelId = social.channelId
		local isHomeEligible = self.homeChannels[channelId] == true
		local isExcluded = self.excluded[channelId] == true
		local includeInHome = isHomeEligible and not isExcluded
		local targets = { channelId }
		if includeInHome then
			table_insert(targets, "HOME")
		end
		return {
			event = event,
			kind = "SOCIAL",
			channelId = channelId,
			sidebarId = social.sidebarId,
			targets = targets,
			includeInHome = includeInHome,
			strippedFromHome = isHomeEligible and isExcluded,
		}
	end

	if event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM" then
		local direction = (event == "CHAT_MSG_WHISPER_INFORM") and "OUT" or "IN"
		local rawAuthor = meta.author
		if checkSecret(self.isSecretFn, rawAuthor) then
			return {
				event = event,
				kind = "DM",
				isBNet = false,
				direction = direction,
				channelId = "WHISPER:SECRET",
				sidebarId = "WHISPER:SECRET",
				targets = { "WHISPER:SECRET" },
				includeInHome = false,
				isSecretAuthor = true,
			}
		end
		local author = normalizeAuthorName(rawAuthor, self.playerRealm)
		if not author then
			return nil
		end
		local channelId = "WHISPER:" .. author
		return {
			event = event,
			kind = "DM",
			isBNet = false,
			direction = direction,
			author = author,
			channelId = channelId,
			sidebarId = channelId,
			targets = { channelId },
			includeInHome = false,
			isSecretAuthor = false,
		}
	end

	if event == "CHAT_MSG_BN_WHISPER" or event == "CHAT_MSG_BN_WHISPER_INFORM" then
		local direction = (event == "CHAT_MSG_BN_WHISPER_INFORM") and "OUT" or "IN"
		local bnetID = meta.bnetID
		local rawAuthor = meta.author
		if checkSecret(self.isSecretFn, bnetID) then
			return {
				event = event,
				kind = "DM",
				isBNet = true,
				direction = direction,
				channelId = "BN:SECRET",
				sidebarId = "BN:SECRET",
				targets = { "BN:SECRET" },
				includeInHome = false,
				isSecretAuthor = true,
			}
		end
		local key
		local isSecretAuthor = false
		if type(bnetID) == "number" or (type(bnetID) == "string" and bnetID ~= "") then
			key = tostring(bnetID)
		elseif checkSecret(self.isSecretFn, rawAuthor) then
			key = "SECRET"
			isSecretAuthor = true
		elseif type(rawAuthor) == "string" and rawAuthor ~= "" then
			key = rawAuthor
		else
			return nil
		end
		local channelId = "BN:" .. key
		return {
			event = event,
			kind = "DM",
			isBNet = true,
			direction = direction,
			bnetID = bnetID,
			author = (not checkSecret(self.isSecretFn, rawAuthor) and type(rawAuthor) == "string") and rawAuthor or nil,
			channelId = channelId,
			sidebarId = channelId,
			targets = { channelId },
			includeInHome = false,
			isSecretAuthor = isSecretAuthor,
		}
	end

	if event == "CHAT_MSG_CHANNEL" then
		local rawChannelName = meta.channelName
		local safeChannelName = nil
		local worldCategory = "CHANNEL"
		if not checkSecret(self.isSecretFn, rawChannelName) and type(rawChannelName) == "string" then
			safeChannelName = rawChannelName
			worldCategory = classifyWorldChannel(rawChannelName)
		end
		return {
			event = event,
			kind = "WORLD",
			channelId = "WORLD",
			sidebarId = "WORLD",
			targets = { "WORLD" },
			includeInHome = false,
			channelName = safeChannelName,
			worldCategory = worldCategory,
		}
	end

	if UTILITY_EVENTS[event] then
		return {
			event = event,
			kind = "UTILITY",
			channelId = "UTILITY",
			sidebarId = "UTILITY",
			targets = { "UTILITY" },
			includeInHome = false,
		}
	end

	return nil
end

ns.Router = Router
return Router
