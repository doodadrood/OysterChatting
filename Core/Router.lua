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
	CHAT_MSG_EMOTE = { channelId = "SAY", sidebarId = "SAY_YELL" },
	CHAT_MSG_TEXT_EMOTE = { channelId = "SAY", sidebarId = "SAY_YELL" },
	CHAT_MSG_MONSTER_EMOTE = { channelId = "SAY", sidebarId = "SAY_YELL", isNpcEmote = true },
	CHAT_MSG_RAID_BOSS_EMOTE = { channelId = "SAY", sidebarId = "SAY_YELL", isNpcEmote = true },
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
local string_upper = string.upper
local string_find = string.find
local string_match = string.match
local string_gsub = string.gsub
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

local function trim(str)
	return string_match(str, "^%s*(.-)%s*$") or ""
end

local function copyTriStateMap(src)
	local out = {}
	if type(src) == "table" then
		for k, v in pairs(src) do
			if type(k) == "string" and (v == true or v == false) then
				out[k] = v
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

local function formatStringToPattern(fmt)
	if type(fmt) ~= "string" or fmt == "" then
		return nil
	end
	local escaped = string_gsub(fmt, "([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
	escaped = string_gsub(escaped, "%%%%%d+%%%$s", "(.-)")
	escaped = string_gsub(escaped, "%%%%s", "(.-)")
	escaped = string_gsub(escaped, "%%%%%d+%%%$d", "(%%d+)")
	escaped = string_gsub(escaped, "%%%%d", "(%%d+)")
	return "^" .. escaped .. "$"
end

local function cleanExtractedPlayer(raw, playerRealm)
	if type(raw) ~= "string" or raw == "" then
		return nil
	end
	local linkBracket = string_match(raw, "|Hplayer:[^|]*|h%[(.-)%]|h")
	local val = linkBracket or raw
	local beforeColon = string_match(val, "^([^:]+)")
	if beforeColon then
		val = beforeColon
	end
	val = string_gsub(val, "^%[", "")
	val = string_gsub(val, "%]$", "")
	val = trim(val)
	if val == "" then
		return nil
	end
	return normalizeAuthorName(val, playerRealm)
end

local WORLD_OTHER_CHANNELS = {
	["localdefense"] = true,
	["worlddefense"] = true,
	["guildrecruitment"] = true,
	["newcomer chat"] = true,
}

--- Strip leading WoW channel numbers (e.g. "5. WarlockRaiders" -> "WarlockRaiders") and trim.
function Router.NormalizeCustomChannelName(rawName, isSecretFn)
	if checkSecret(isSecretFn, rawName) or type(rawName) ~= "string" then
		return nil
	end
	local clean = string_gsub(rawName, "^%d+%.%s*", "")
	clean = trim(clean)
	if clean == "" then
		return nil
	end
	return clean
end

--- Build the canonical sidebar/history key for a custom channel ("CUSTOM:<lowercase>").
function Router.MakeCustomChannelId(rawName, isSecretFn)
	local clean = Router.NormalizeCustomChannelName(rawName, isSecretFn)
	if not clean then
		return nil
	end
	return "CUSTOM:" .. string_lower(clean)
end

--- Classify a raw WoW channel name as World/Trade vs Custom/Private.
function Router.ClassifyChannel(rawName, isSecretFn)
	if checkSecret(isSecretFn, rawName) or type(rawName) ~= "string" then
		return {
			isWorld = true,
			isCustom = false,
			worldCategory = "CHANNEL",
			worldChannelId = nil,
			shortName = nil,
			cleanName = nil,
			channelId = "WORLD",
		}
	end
	local cleanName = Router.NormalizeCustomChannelName(rawName, isSecretFn)
	if not cleanName then
		return {
			isWorld = true,
			isCustom = false,
			worldCategory = "CHANNEL",
			worldChannelId = nil,
			shortName = nil,
			cleanName = nil,
			channelId = "WORLD",
		}
	end

	local lower = string_lower(cleanName)
	local base = trim(string_match(lower, "^(.-)%s+%-%s+") or lower)

	-- Check Services before Trade because Retail/Forever names it "Trade (Services) - City"
	if string_find(lower, "services", 1, true) then
		return {
			isWorld = true,
			isCustom = false,
			worldCategory = "SERVICES",
			worldChannelId = "WORLD:SERVICES",
			shortName = "Services",
			cleanName = cleanName,
			channelId = "WORLD",
		}
	elseif string_find(lower, "trade", 1, true) then
		return {
			isWorld = true,
			isCustom = false,
			worldCategory = "TRADE",
			worldChannelId = "WORLD:TRADE",
			shortName = "Trade",
			cleanName = cleanName,
			channelId = "WORLD",
		}
	elseif string_find(lower, "lookingforgroup", 1, true) or base == "lfg" or string_find(lower, "lfg", 1, true) then
		return {
			isWorld = true,
			isCustom = false,
			worldCategory = "LFG",
			worldChannelId = "WORLD:LFG",
			shortName = "LFG",
			cleanName = cleanName,
			channelId = "WORLD",
		}
	elseif string_find(lower, "general", 1, true) then
		return {
			isWorld = true,
			isCustom = false,
			worldCategory = "GENERAL",
			worldChannelId = "WORLD:GENERAL",
			shortName = "General",
			cleanName = cleanName,
			channelId = "WORLD",
		}
	elseif WORLD_OTHER_CHANNELS[base] or string_find(lower, "localdefense", 1, true)
		or string_find(lower, "worlddefense", 1, true)
		or string_find(lower, "guildrecruitment", 1, true)
		or string_find(lower, "newcomer chat", 1, true)
	then
		local short = trim(string_match(cleanName, "^(.-)%s+%-%s+") or cleanName)
		local suffix = base ~= "" and string_upper(base) or "OTHER"
		return {
			isWorld = true,
			isCustom = false,
			worldCategory = "WORLD_OTHER",
			worldChannelId = "WORLD:" .. suffix,
			shortName = short ~= "" and short or cleanName,
			cleanName = cleanName,
			channelId = "WORLD",
		}
	end

	return {
		isWorld = false,
		isCustom = true,
		worldCategory = nil,
		worldChannelId = nil,
		shortName = cleanName,
		cleanName = cleanName,
		channelId = "CUSTOM:" .. lower,
	}
end

--- Extract player name and ONLINE/OFFLINE status from a CHAT_MSG_SYSTEM string (secret-safe).
function Router.ExtractOnlineOfflinePlayer(text, onlineFormat, offlineFormat, playerRealm, isSecretFn)
	if checkSecret(isSecretFn, text) or type(text) ~= "string" or text == "" then
		return nil, nil
	end

	local onlineFmt = (not checkSecret(isSecretFn, onlineFormat) and type(onlineFormat) == "string") and onlineFormat
		or (_G and not checkSecret(isSecretFn, _G.ERR_FRIEND_ONLINE_SS) and _G.ERR_FRIEND_ONLINE_SS)
	local offlineFmt = (not checkSecret(isSecretFn, offlineFormat) and type(offlineFormat) == "string") and offlineFormat
		or (_G and not checkSecret(isSecretFn, _G.ERR_FRIEND_OFFLINE_S) and _G.ERR_FRIEND_OFFLINE_S)

	local patOnline = formatStringToPattern(onlineFmt)
	if patOnline then
		local c1, c2 = string_match(text, patOnline)
		if c1 then
			local picked = (c2 and c2 ~= "") and c2 or c1
			local name = cleanExtractedPlayer(picked, playerRealm)
			if name then
				return name, "ONLINE"
			end
		end
	end

	local l1, l2 = string_match(text, "^|Hplayer:([^|:]+)[^|]*|h%[([^%]]+)%]|h has come online%.?$")
	if l1 or l2 then
		local name = cleanExtractedPlayer((l2 and l2 ~= "") and l2 or l1, playerRealm)
		if name then
			return name, "ONLINE"
		end
	end

	local rawOnline = string_match(text, "^(.+) has come online%.?$")
	if rawOnline then
		local name = cleanExtractedPlayer(rawOnline, playerRealm)
		if name then
			return name, "ONLINE"
		end
	end

	local patOffline = formatStringToPattern(offlineFmt)
	if patOffline then
		local o1, o2 = string_match(text, patOffline)
		if o1 then
			local picked = (o2 and o2 ~= "") and o2 or o1
			local name = cleanExtractedPlayer(picked, playerRealm)
			if name then
				return name, "OFFLINE"
			end
		end
	end

	local lo1, lo2 = string_match(text, "^|Hplayer:([^|:]+)[^|]*|h%[([^%]]+)%]|h has gone offline%.?$")
	if lo1 or lo2 then
		local name = cleanExtractedPlayer((lo2 and lo2 ~= "") and lo2 or lo1, playerRealm)
		if name then
			return name, "OFFLINE"
		end
	end

	local rawOffline = string_match(text, "^(.+) has gone offline%.?$")
	if rawOffline then
		local name = cleanExtractedPlayer(rawOffline, playerRealm)
		if name then
			return name, "OFFLINE"
		end
	end

	return nil, nil
end

--- Extract target player name and error kind ("OFFLINE"|"IGNORED"|"AMBIGUOUS") from whisper error CHAT_MSG_SYSTEM text (secret-safe).
function Router.ExtractWhisperError(text, playerRealm, isSecretFn, formats)
	if checkSecret(isSecretFn, text) or type(text) ~= "string" or text == "" then
		return nil, nil
	end
	formats = type(formats) == "table" and formats or {}

	local function matchFmt(fmtOverride, globalKey, fallbackPattern)
		local fmt = (not checkSecret(isSecretFn, fmtOverride) and type(fmtOverride) == "string") and fmtOverride
			or (_G and not checkSecret(isSecretFn, _G[globalKey]) and _G[globalKey])
		local pat = formatStringToPattern(fmt)
		if pat then
			local m1, m2 = string_match(text, pat)
			if m1 then
				local picked = (m2 and m2 ~= "") and m2 or m1
				local name = cleanExtractedPlayer(picked, playerRealm)
				if name then
					return name
				end
			end
		end
		if fallbackPattern then
			local fb = string_match(text, fallbackPattern)
			if fb then
				local name = cleanExtractedPlayer(fb, playerRealm)
				if name then
					return name
				end
			end
		end
		return nil
	end

	local notFound = matchFmt(formats.notFound, "ERR_CHAT_PLAYER_NOT_FOUND_S", "^No player named '(.+)' is currently playing%.?$")
	if notFound then
		return notFound, "OFFLINE"
	end

	local ignored = matchFmt(formats.ignored, "CHAT_IGNORED", "^(.+) is ignoring you%.?$")
	if ignored then
		return ignored, "IGNORED"
	end

	local ambiguous = matchFmt(formats.ambiguous, "ERR_CHAT_PLAYER_AMBIGUOUS_S", "^More than one player matches '(.+)'")
	if ambiguous then
		return ambiguous, "AMBIGUOUS"
	end

	return nil, nil
end

--- Detect interactive/important system chat lines (/who results, /roll, /played, Auction House notices) that should also echo into the main chat pane.
function Router.IsMainChatSystemNotice(text, isSecretFn, formats)
	if checkSecret(isSecretFn, text) or type(text) ~= "string" or text == "" then
		return false
	end
	formats = type(formats) == "table" and formats or {}

	local function matchesGlobalFmt(overrideVal, globalKey)
		local fmt = (not checkSecret(isSecretFn, overrideVal) and type(overrideVal) == "string") and overrideVal
			or (_G and not checkSecret(isSecretFn, _G[globalKey]) and _G[globalKey])
		local pat = formatStringToPattern(fmt)
		if pat and string_match(text, pat) then
			return true
		end
		return false
	end

	if matchesGlobalFmt(formats.whoList, "WHO_LIST_FORMAT")
		or matchesGlobalFmt(formats.whoListGuild, "WHO_LIST_GUILD_FORMAT")
		or matchesGlobalFmt(formats.whoNumResults, "WHO_NUM_RESULTS")
		or matchesGlobalFmt(formats.whoNumResultsP1, "WHO_NUM_RESULTS_P1")
		or matchesGlobalFmt(formats.whoNumResultsP1P2, "WHO_NUM_RESULTS_P1_P2")
	then
		return true
	end
	if string_match(text, "^|Hplayer:[^|]+|h%[[^%]]+%]|h:%s+Level%s+%d+")
		or string_match(text, "^%[[^%]]+%]:%s+Level%s+%d+")
		or string_match(text, "^%d+%s+players?%s+total")
	then
		return true
	end

	if matchesGlobalFmt(formats.randomRoll, "RANDOM_ROLL_RESULT")
		or string_match(text, "^.+%s+rolls%s+%d+%s+%(%d+%-%d+%)%.?$")
	then
		return true
	end

	if matchesGlobalFmt(formats.timePlayedTotal, "TIME_PLAYED_TOTAL")
		or matchesGlobalFmt(formats.timePlayedLevel, "TIME_PLAYED_LEVEL")
		or string_match(text, "^Total time played:")
		or string_match(text, "^Time played this level:")
	then
		return true
	end

	if matchesGlobalFmt(formats.auctionSold, "ERR_AUCTION_SOLD_S")
		or matchesGlobalFmt(formats.auctionWon, "ERR_AUCTION_WON_S")
		or matchesGlobalFmt(formats.auctionOutbid, "ERR_AUCTION_OUTBID_S")
		or matchesGlobalFmt(formats.auctionExpired, "ERR_AUCTION_EXPIRED_S")
		or matchesGlobalFmt(formats.auctionRemovedBySeller, "ERR_AUCTION_REMOVED_S")
		or matchesGlobalFmt(formats.auctionStarted, "ERR_AUCTION_STARTED")
		or matchesGlobalFmt(formats.auctionRemoved, "ERR_AUCTION_REMOVED")
		or matchesGlobalFmt(formats.auctionBidPlaced, "ERR_AUCTION_BID_PLACED")
		or string_match(text, "^A buyer has been found for your auction of .+")
		or string_match(text, "^You won an auction for .+")
		or string_match(text, "^You have been outbid on .+")
		or string_match(text, "^Your auction of .+ has expired%.?$")
		or string_match(text, "^Your auction of .+ has been cancelled")
		or string_match(text, "^Auction created%.?$")
		or string_match(text, "^Auction cancelled%.?$")
		or string_match(text, "^Bid accepted%.?$")
	then
		return true
	end

	return false
end

--- Create a new chat event router.
function Router.New(opts)
	opts = opts or {}
	local instance = {
		homeChannels = copyBoolMap(opts.homeChannels, Router.DEFAULT_HOME_CHANNELS),
		excluded = copyBoolMap(opts.excluded, nil),
		autoIncludeCustomInHome = (opts.autoIncludeCustomInHome ~= false),
		customChannelHome = copyTriStateMap(opts.customChannelHome),
		knownCustomChannels = {},
		knownCustomSet = {},
		guildNotificationsInGuildChat = (opts.guildNotificationsInGuildChat ~= false),
		playerRealm = type(opts.playerRealm) == "string" and opts.playerRealm or nil,
		isSecretFn = opts.isSecretFn,
	}
	setmetatable(instance, Router)
	if type(opts.knownCustomChannels) == "table" then
		instance:SetKnownCustomChannels(opts.knownCustomChannels)
	end
	return instance
end

function Router:SetAutoIncludeCustomInHome(enabled)
	self.autoIncludeCustomInHome = enabled and true or false
end

function Router:SetCustomChannelHomeMap(tbl)
	self.customChannelHome = copyTriStateMap(tbl)
end

function Router:SetCustomChannelInHome(channelId, enabledOrNil)
	if checkSecret(self.isSecretFn, channelId) or type(channelId) ~= "string" or channelId == "" then
		return false
	end
	if enabledOrNil == nil then
		self.customChannelHome[channelId] = nil
	elseif enabledOrNil then
		self.customChannelHome[channelId] = true
	else
		self.customChannelHome[channelId] = false
	end
	return true
end

function Router:IsCustomChannelInHome(channelId)
	if checkSecret(self.isSecretFn, channelId) or type(channelId) ~= "string" then
		return false
	end
	local override = self.customChannelHome[channelId]
	if override ~= nil then
		return override == true
	end
	return self.autoIncludeCustomInHome == true
end

function Router:RegisterCustomChannel(channelId)
	if checkSecret(self.isSecretFn, channelId) or type(channelId) ~= "string" or channelId == "" then
		return false
	end
	if not self.knownCustomSet[channelId] then
		self.knownCustomSet[channelId] = true
		table_insert(self.knownCustomChannels, channelId)
	end
	return true
end

function Router:SetKnownCustomChannels(list)
	self.knownCustomChannels = {}
	self.knownCustomSet = {}
	if type(list) == "table" then
		for _, id in ipairs(list) do
			self:RegisterCustomChannel(id)
		end
	end
end

function Router:SetGuildNotificationsInGuildChat(enabled)
	self.guildNotificationsInGuildChat = enabled and true or false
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
	local seen = {}
	for _, channelId in ipairs(Router.HOME_CHANNEL_ORDER) do
		if self.homeChannels[channelId] and not self.excluded[channelId] then
			seen[channelId] = true
			table_insert(active, channelId)
		end
	end
	for _, customId in ipairs(self.knownCustomChannels) do
		if not seen[customId] and self:IsCustomChannelInHome(customId) and not self.excluded[customId] then
			seen[customId] = true
			table_insert(active, customId)
		end
	end
	for customId, enabled in pairs(self.customChannelHome) do
		if enabled == true and not seen[customId] and not self.excluded[customId] then
			seen[customId] = true
			table_insert(active, customId)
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
			isNpcEmote = social.isNpcEmote or nil,
		}
	end

	if event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM" or event == "CHAT_MSG_AFK" or event == "CHAT_MSG_DND" then
		local direction = (event == "CHAT_MSG_WHISPER_INFORM") and "OUT" or "IN"
		local isStatusReply = (event == "CHAT_MSG_AFK" or event == "CHAT_MSG_DND")
		local rawAuthor = meta.author
		if checkSecret(self.isSecretFn, rawAuthor) then
			return {
				event = event,
				kind = "DM",
				isBNet = false,
				direction = direction,
				isStatusReply = isStatusReply,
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
		if meta.inChatLockdown == true then
			return {
				event = event,
				kind = "DM",
				isBNet = false,
				direction = direction,
				isStatusReply = isStatusReply,
				author = author,
				channelId = "WHISPER:SECRET",
				sidebarId = "WHISPER:SECRET",
				targets = { "WHISPER:SECRET" },
				includeInHome = false,
				isSecretAuthor = false,
			}
		end
		local channelId = "WHISPER:" .. author
		return {
			event = event,
			kind = "DM",
			isBNet = false,
			direction = direction,
			isStatusReply = isStatusReply,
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

	if event == "CHAT_MSG_CHANNEL" or event == "CHAT_MSG_COMMUNITIES_CHANNEL" then
		local rawChannelName = meta.channelName
		if checkSecret(self.isSecretFn, rawChannelName) or type(rawChannelName) ~= "string" or rawChannelName == "" then
			return {
				event = event,
				kind = "WORLD",
				channelId = "WORLD",
				sidebarId = "WORLD",
				targets = { "WORLD" },
				includeInHome = false,
				channelName = nil,
				worldCategory = "CHANNEL",
			}
		end

		local cls = Router.ClassifyChannel(rawChannelName, self.isSecretFn)
		if cls.isWorld then
			return {
				event = event,
				kind = "WORLD",
				channelId = "WORLD",
				sidebarId = "WORLD",
				targets = { "WORLD" },
				includeInHome = false,
				channelName = cls.cleanName,
				worldCategory = cls.worldCategory,
				worldChannelId = cls.worldChannelId,
			}
		end

		self:RegisterCustomChannel(cls.channelId)
		local isHomeEligible = self:IsCustomChannelInHome(cls.channelId)
		local isExcluded = self.excluded[cls.channelId] == true
		local includeInHome = isHomeEligible and not isExcluded
		local targets = { cls.channelId }
		if includeInHome then
			table_insert(targets, "HOME")
		end
		return {
			event = event,
			kind = "SOCIAL",
			isCustomChannel = true,
			channelId = cls.channelId,
			sidebarId = cls.channelId,
			channelName = cls.cleanName,
			targets = targets,
			includeInHome = includeInHome,
			strippedFromHome = isHomeEligible and isExcluded,
		}
	end

	if event == "CHAT_MSG_SYSTEM" and self.guildNotificationsInGuildChat and meta.text ~= nil and type(meta.isGuildMemberFn) == "function" then
		local memberName, status = Router.ExtractOnlineOfflinePlayer(
			meta.text,
			meta.onlineFormat,
			meta.offlineFormat,
			self.playerRealm,
			self.isSecretFn
		)
		if memberName and meta.isGuildMemberFn(memberName) then
			local isHomeEligible = self.homeChannels["GUILD"] == true
			local isExcluded = self.excluded["GUILD"] == true
			local includeInHome = isHomeEligible and not isExcluded
			local targets = { "GUILD" }
			if includeInHome then
				table_insert(targets, "HOME")
			end
			return {
				event = event,
				kind = "SOCIAL",
				channelId = "GUILD",
				sidebarId = "GUILD",
				targets = targets,
				includeInHome = includeInHome,
				strippedFromHome = isHomeEligible and isExcluded,
				isGuildSystemNotice = true,
				guildNoticeStatus = status,
				guildNoticePlayer = memberName,
				sourceChannel = "GUILD_NOTICE",
			}
		end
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
