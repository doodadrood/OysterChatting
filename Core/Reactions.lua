local addonName, ns = ...
ns = ns or {}

local Reactions = {}
Reactions.PREFIX = "OYSTER_RX"

Reactions.LIST = {
	{ id = "up", icon = 456032, label = "Thumbs Up" },
	{ id = "down", icon = 456031, label = "Thumbs Down" },
	{ id = "stronk", icon = 236314, label = "Stronk" },
	{ id = "confused", icon = 575588, label = "Confused" },
	{ id = "bomb", icon = 133715, label = "Bomb" },
	{ id = "rip", icon = 237272, label = "RIP" },
}

Reactions.BY_ID = {}
for i = 1, #Reactions.LIST do
	local item = Reactions.LIST[i]
	Reactions.BY_ID[item.id] = item
end

Reactions.BLIZZARD_EMOTES = {
	{ tag = "star", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1", label = "Star" },
	{ tag = "circle", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_2", label = "Circle" },
	{ tag = "diamond", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_3", label = "Diamond" },
	{ tag = "triangle", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_4", label = "Triangle" },
	{ tag = "moon", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_5", label = "Moon" },
	{ tag = "square", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_6", label = "Square" },
	{ tag = "cross", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_7", label = "Cross" },
	{ tag = "skull", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", label = "Skull" },
}

Reactions.OYSTER_EMOTES = {
	{ tag = "thumbsup", icon = 456032, label = "Thumbs Up" },
	{ tag = "thumbsdown", icon = 456031, label = "Thumbs Down" },
	{ tag = "stronk", icon = 236314, label = "Stronk" },
	{ tag = "confused", icon = 575588, label = "Confused" },
	{ tag = "bomb", icon = 133715, label = "Bomb" },
	{ tag = "rip", icon = 237272, label = "RIP" },
	{ tag = "oyster", icon = "Interface\\Icons\\INV_Misc_Shell_03", label = "Oyster" },
	{ tag = "pearl", icon = "Interface\\Icons\\INV_Misc_Gem_Pearl_02", label = "Pearl" },
	{ tag = "murloc", icon = "Interface\\Icons\\INV_Misc_MonsterHead_02", label = "Murloc" },
	{ tag = "tank", icon = "Interface\\Icons\\INV_Shield_06", label = "Tank" },
	{ tag = "healer", icon = "Interface\\Icons\\Spell_Holy_FlashHeal", label = "Healer" },
	{ tag = "dps", icon = "Interface\\Icons\\Ability_DualWield", label = "DPS" },
	{ tag = "hearth", icon = "Interface\\Icons\\INV_Misc_Rune_01", label = "Hearthstone" },
	{ tag = "loot", icon = "Interface\\Icons\\INV_Misc_Coin_02", label = "Loot" },
	{ tag = "sheep", icon = "Interface\\Icons\\Spell_Nature_Polymorph", label = "Polymorph" },
	{ tag = "oom", icon = "Interface\\Icons\\INV_Potion_76", label = "Out of Mana" },
	{ tag = "rez", icon = "Interface\\Icons\\Spell_Holy_Resurrection", label = "Resurrection" },
	{ tag = "wipe", icon = "Interface\\Icons\\Ability_Rogue_FeignDeath", label = "Wipe / Dead" },
	{ tag = "cheers", icon = "Interface\\Icons\\INV_Drink_05", label = "Cheers" },
	{ tag = "fish", icon = "Interface\\Icons\\Trade_Fishing", label = "Fishing" },
	{ tag = "water", icon = "Interface\\Icons\\INV_Drink_18", label = "Water" },
	{ tag = "dragon", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", label = "Dragon" },
	{ tag = "question", icon = "Interface\\Icons\\INV_Misc_QuestionMark", label = "Question" },
}

local EVENT_SCOPE = {
	CHAT_MSG_GUILD = "G",
	CHAT_MSG_OFFICER = "O",
	CHAT_MSG_PARTY = "P",
	CHAT_MSG_PARTY_LEADER = "P",
	CHAT_MSG_RAID = "R",
	CHAT_MSG_RAID_LEADER = "R",
	CHAT_MSG_RAID_WARNING = "R",
	CHAT_MSG_INSTANCE_CHAT = "I",
	CHAT_MSG_INSTANCE_CHAT_LEADER = "I",
	CHAT_MSG_WHISPER = "W",
	CHAT_MSG_WHISPER_INFORM = "W",
	CHAT_MSG_BN_WHISPER = "B",
	CHAT_MSG_BN_WHISPER_INFORM = "B",
}

local SCOPE_TRANSPORT = {
	G = "GUILD",
	O = "OFFICER",
	P = "PARTY",
	R = "RAID",
	I = "INSTANCE_CHAT",
	W = "WHISPER",
	B = "BN",
}

local type = type
local pcall = pcall
local pairs = pairs
local string_byte = string.byte
local string_find = string.find
local string_format = string.format
local string_gsub = string.gsub
local string_lower = string.lower
local string_match = string.match
local string_sub = string.sub
local table_insert = table.insert
local table_concat = table.concat

local function checkSecret(val, isSecretFn)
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

local function normalizeShortAuthor(author)
	if type(author) ~= "string" or author == "" then
		return ""
	end
	local short = string_match(author, "^([^%-]+)") or author
	return string_lower(short)
end

local function normalizeText(text)
	if type(text) ~= "string" then
		return ""
	end
	local cleaned = string_gsub(text, "|c%x%x%x%x%x%x%x%x", "")
	cleaned = string_gsub(cleaned, "|r", "")
	cleaned = string_match(cleaned, "^%s*(.-)%s*$") or ""
	return cleaned
end

local function hash32(str)
	local h = 5381
	for i = 1, #str do
		h = (h * 33 + string_byte(str, i)) % 4294967296
	end
	return string_format("%08x", h)
end

function Reactions.GetScopeForEvent(event, isSecretFn)
	if checkSecret(event, isSecretFn) or type(event) ~= "string" then
		return nil
	end
	return EVENT_SCOPE[event]
end

function Reactions.GetTransportForScope(scope, isSecretFn)
	if checkSecret(scope, isSecretFn) or type(scope) ~= "string" then
		return nil
	end
	return SCOPE_TRANSPORT[scope]
end

function Reactions.GetTransportForRxKey(rxKey, isSecretFn)
	if checkSecret(rxKey, isSecretFn) or type(rxKey) ~= "string" then
		return nil
	end
	local scope = string_match(rxKey, "^([GOPRIWB]):%x%x%x%x%x%x%x%x$")
	if not scope then
		return nil
	end
	return SCOPE_TRANSPORT[scope]
end

function Reactions.GetIconInfo(reactionId)
	if type(reactionId) ~= "string" then
		return nil
	end
	return Reactions.BY_ID[reactionId]
end

function Reactions.FormatIcon(reactionId, size)
	local info = Reactions.BY_ID[reactionId]
	if not info then
		return ""
	end
	local px = (type(size) == "number" and size > 0) and size or 14
	return string_format("|T%d:%d:%d:0:0:64:64:5:59:5:59|t", info.icon, px, px)
end

function Reactions.ComputeMsgKey(event, author, text, isSecretFn)
	if checkSecret(event, isSecretFn)
		or checkSecret(author, isSecretFn)
		or checkSecret(text, isSecretFn)
	then
		return nil
	end
	local scope = EVENT_SCOPE[event]
	if not scope or type(text) ~= "string" then
		return nil
	end
	local normText = normalizeText(text)
	if normText == "" then
		return nil
	end
	local material
	if scope == "W" or scope == "B" then
		-- 1-on-1 messages store different authors on sender vs recipient sides.
		material = normText
	else
		local normAuthor = normalizeShortAuthor(author)
		material = normAuthor .. "\0" .. normText
	end
	return scope .. ":" .. hash32(material)
end

function Reactions.IsValidRxKey(rxKey, isSecretFn)
	if checkSecret(rxKey, isSecretFn) or type(rxKey) ~= "string" then
		return false
	end
	return string_match(rxKey, "^[GOPRIWB]:%x%x%x%x%x%x%x%x$") ~= nil
end

local function sanitizeSenderName(senderName, isSecretFn)
	if checkSecret(senderName, isSecretFn) or type(senderName) ~= "string" then
		return nil
	end
	local cleaned = string_gsub(senderName, "[|~%c]", "")
	cleaned = string_match(cleaned, "^%s*(.-)%s*$") or ""
	if cleaned == "" then
		return nil
	end
	if #cleaned > 48 then
		cleaned = string_sub(cleaned, 1, 48)
		cleaned = string_match(cleaned, "^%s*(.-)%s*$") or ""
	end
	if cleaned == "" then
		return nil
	end
	return cleaned
end

function Reactions.EncodePayload(rxKey, reactionId, isSecretFn, senderName)
	if not Reactions.IsValidRxKey(rxKey, isSecretFn) then
		return nil
	end
	local wireId
	if reactionId == nil then
		wireId = "0"
	else
		if checkSecret(reactionId, isSecretFn) or not Reactions.BY_ID[reactionId] then
			return nil
		end
		wireId = reactionId
	end
	local base = "R1|" .. rxKey .. "|" .. wireId
	local cleanSender = sanitizeSenderName(senderName, isSecretFn)
	if cleanSender then
		return base .. "|" .. cleanSender
	end
	return base
end

function Reactions.DecodePayload(payload, isSecretFn)
	if checkSecret(payload, isSecretFn) or type(payload) ~= "string" then
		return nil, nil, nil
	end
	local rxKey, rawId, rawSender = string_match(payload, "^R1|([GOPRIWB]:%x%x%x%x%x%x%x%x)|([%w_]+)|(.+)$")
	if not rxKey then
		rxKey, rawId = string_match(payload, "^R1|([GOPRIWB]:%x%x%x%x%x%x%x%x)|([%w_]+)$")
	end
	if not rxKey or not rawId then
		return nil, nil, nil
	end
	local decodedId = nil
	if rawId ~= "0" then
		if not Reactions.BY_ID[rawId] then
			return nil, nil, nil
		end
		decodedId = rawId
	end
	local cleanSender = rawSender and sanitizeSenderName(rawSender, isSecretFn) or nil
	return rxKey, decodedId, cleanSender
end

--- Wrap only plain-text segments outside existing |H...|h...|h hyperlinks.
--- Never nests hyperlinks.
function Reactions.WrapPlainSegments(displayText, linkData, isSecretFn)
	if checkSecret(displayText, isSecretFn) or checkSecret(linkData, isSecretFn) then
		return displayText
	end
	if type(displayText) ~= "string" or displayText == "" or type(linkData) ~= "string" or linkData == "" then
		return displayText
	end

	local parts = {}
	local pos = 1
	local len = #displayText
	local openTag = "|H" .. linkData .. "|h"

	while pos <= len do
		local hStart = string_find(displayText, "|H", pos, true)
		if not hStart then
			local tail = string_sub(displayText, pos)
			if tail ~= "" then
				table_insert(parts, openTag .. tail .. "|h")
			end
			break
		end

		if hStart > pos then
			local seg = string_sub(displayText, pos, hStart - 1)
			if seg ~= "" then
				table_insert(parts, openTag .. seg .. "|h")
			end
		end

		local _, hMidEnd = string_find(displayText, "|h", hStart + 2, true)
		if not hMidEnd then
			local rest = string_sub(displayText, hStart)
			if rest ~= "" then
				table_insert(parts, rest)
			end
			break
		end

		local _, hCloseEnd = string_find(displayText, "|h", hMidEnd + 1, true)
		if not hCloseEnd then
			local rest = string_sub(displayText, hStart)
			if rest ~= "" then
				table_insert(parts, rest)
			end
			break
		end

		table_insert(parts, string_sub(displayText, hStart, hCloseEnd))
		pos = hCloseEnd + 1
	end

	return table_concat(parts)
end

--- Format inline reaction badges using '~' delimiter so channelId colons (e.g. DM:W:name) never collide.
function Reactions.FormatBadges(reactions, channelId, rxKey, ts, selfShortName, isSecretFn)
	if type(reactions) ~= "table"
		or checkSecret(channelId, isSecretFn)
		or checkSecret(rxKey, isSecretFn)
		or checkSecret(ts, isSecretFn)
	then
		return ""
	end
	if type(channelId) ~= "string" or channelId == "" or not Reactions.IsValidRxKey(rxKey, isSecretFn) then
		return ""
	end
	local tsNum = (type(ts) == "number") and ts or 0
	local selfLower = (not checkSecret(selfShortName, isSecretFn) and type(selfShortName) == "string" and selfShortName ~= "")
		and normalizeShortAuthor(selfShortName)
		or nil

	local counts = {}
	local hasSelf = {}
	for reactor, rxId in pairs(reactions) do
		if not checkSecret(reactor, isSecretFn)
			and not checkSecret(rxId, isSecretFn)
			and type(reactor) == "string"
			and Reactions.BY_ID[rxId]
		then
			counts[rxId] = (counts[rxId] or 0) + 1
			if selfLower and normalizeShortAuthor(reactor) == selfLower then
				hasSelf[rxId] = true
			end
		end
	end

	local badges = {}
	for i = 1, #Reactions.LIST do
		local item = Reactions.LIST[i]
		local count = counts[item.id]
		if count and count > 0 then
			local color = hasSelf[item.id] and "|cffffd200" or "|cffb8c0cc"
			local icon = Reactions.FormatIcon(item.id, 13)
			local link = "oysterrx:" .. rxKey .. "~" .. tostring(tsNum) .. "~" .. item.id .. "~" .. channelId
			table_insert(badges, "|H" .. link .. "|h" .. color .. "[" .. icon .. " " .. tostring(count) .. "]|r|h")
		end
	end

	if #badges == 0 then
		return ""
	end
	return " " .. table_concat(badges, " ")
end

ns.Reactions = Reactions
return Reactions
