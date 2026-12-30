local addonName, ns = ...
ns = ns or {}

local AutoComplete = {}
AutoComplete.__index = AutoComplete

AutoComplete.SOURCE_PRIORITY = {
	RECENT = 1,
	GROUP = 2,
	BNET = 3,
	FRIEND = 4,
	GUILD = 5,
	CHAT = 6,
}

local WHISPER_COMMANDS = {
	w = true,
	whisper = true,
	t = true,
	tell = true,
}

local INVITE_COMMANDS = {
	inv = true,
	invite = true,
	ginv = true,
	ginvite = true,
	guildinvite = true,
}

local type = type
local pcall = pcall
local ipairs = ipairs
local string_find = string.find
local string_gsub = string.gsub
local string_lower = string.lower
local string_match = string.match
local string_sub = string.sub
local table_insert = table.insert
local table_sort = table.sort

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

local function trim(str)
	return string_match(str, "^%s*(.-)%s*$") or ""
end

local function foldWhisperName(str)
	if type(str) ~= "string" then
		return ""
	end
	return trim(string_gsub(string_lower(str), "[%s%-]+", " "))
end

local function isSafeString(isSecretFn, val)
	return not checkSecret(isSecretFn, val) and type(val) == "string" and val ~= ""
end

local function sanitizeCandidate(cand, isSecretFn)
	if checkSecret(isSecretFn, cand) or type(cand) ~= "table" then
		return nil
	end
	local name = cand.name
	local displayName = cand.displayName
	local searchAlias = cand.searchAlias
	local battleTag = cand.battleTag
	local subText = cand.subText
	local bnetID = cand.bnetID
	local chatType = cand.chatType
	local source = cand.source
	local classFile = cand.classFile
	local online = cand.online

	if checkSecret(isSecretFn, name)
		or checkSecret(isSecretFn, displayName)
		or checkSecret(isSecretFn, searchAlias)
		or checkSecret(isSecretFn, battleTag)
		or checkSecret(isSecretFn, subText)
		or checkSecret(isSecretFn, bnetID)
		or checkSecret(isSecretFn, chatType)
		or checkSecret(isSecretFn, source)
		or checkSecret(isSecretFn, classFile)
		or checkSecret(isSecretFn, online)
	then
		return nil
	end

	if type(name) ~= "string" or name == "" then
		return nil
	end

	local resolvedChatType = (chatType == "BN_WHISPER") and "BN_WHISPER" or "WHISPER"
	local resolvedDisplay = isSafeString(isSecretFn, displayName) and displayName or name
	local prio = AutoComplete.SOURCE_PRIORITY[source] or 99

	return {
		name = name,
		displayName = resolvedDisplay,
		searchAlias = isSafeString(isSecretFn, searchAlias) and searchAlias or nil,
		battleTag = isSafeString(isSecretFn, battleTag) and battleTag or nil,
		subText = isSafeString(isSecretFn, subText) and subText or nil,
		bnetID = bnetID,
		chatType = resolvedChatType,
		source = type(source) == "string" and source or "CHAT",
		classFile = isSafeString(isSecretFn, classFile) and classFile or nil,
		online = online and true or false,
		priority = prio,
		lowerName = string_lower(name),
		lowerDisplay = string_lower(resolvedDisplay),
		foldedName = foldWhisperName(name),
		foldedDisplay = foldWhisperName(resolvedDisplay),
		hasSpace = (string_find(name, " ", 1, true) ~= nil),
		hasHyphen = (string_find(name, "-", 1, true) ~= nil),
		lowerAlias = isSafeString(isSecretFn, searchAlias) and string_lower(searchAlias) or nil,
		lowerTag = isSafeString(isSecretFn, battleTag) and string_lower(battleTag) or nil,
	}
end

local function deduplicateCandidates(candidates, isSecretFn)
	local deduped = {}
	local byKey = {}
	for _, raw in ipairs(candidates) do
		local c = sanitizeCandidate(raw, isSecretFn)
		if c then
			local key = (c.chatType == "WHISPER")
				and ("WHISPER:" .. c.foldedName)
				or (c.chatType .. ":" .. c.lowerName)
			local existingIdx = byKey[key]
			if not existingIdx then
				table_insert(deduped, c)
				byKey[key] = #deduped
			else
				local existing = deduped[existingIdx]
				local winner = existing
				local loser = c
				local existingSpaced = existing.hasSpace and not existing.hasHyphen
				local cSpaced = c.hasSpace and not c.hasHyphen
				local existingHyphen = existing.hasHyphen and not existing.hasSpace
				local cHyphen = c.hasHyphen and not c.hasSpace
				if c.chatType == "WHISPER" and cSpaced and existingHyphen then
					winner = c
					loser = existing
				elseif c.chatType == "WHISPER" and existingSpaced and cHyphen then
					winner = existing
					loser = c
				else
					local betterOnline = c.online and not existing.online
					local sameOnlineBetterPrio = (c.online == existing.online) and (c.priority < existing.priority)
					if betterOnline or sameOnlineBetterPrio then
						winner = c
						loser = existing
					end
				end
				winner.online = existing.online or c.online
				if loser.priority < winner.priority then
					winner.priority = loser.priority
				end
				if not winner.classFile then
					winner.classFile = loser.classFile
				end
				deduped[existingIdx] = winner
			end
		end
	end
	return deduped
end

local function computeMatchScore(c, lowerQuery)
	if lowerQuery == "" then
		return 1
	end
	local qLen = #lowerQuery
	if string_sub(c.lowerName, 1, qLen) == lowerQuery then
		return 1
	end
	if string_find(c.lowerName, " " .. lowerQuery, 1, true) ~= nil then
		return 2
	end
	if string_sub(c.lowerDisplay, 1, qLen) == lowerQuery then
		return 2
	end
	if c.lowerAlias and string_sub(c.lowerAlias, 1, qLen) == lowerQuery then
		return 2
	end
	if c.chatType == "WHISPER" then
		local foldedQuery = foldWhisperName(lowerQuery)
		if foldedQuery ~= "" then
			local fqLen = #foldedQuery
			if string_sub(c.foldedName, 1, fqLen) == foldedQuery then
				return 1
			end
			if string_find(c.foldedName, " " .. foldedQuery, 1, true) ~= nil then
				return 2
			end
			if string_find(c.foldedName, foldedQuery, 1, true) ~= nil then
				return 3
			end
		end
	end
	if string_find(c.lowerName, lowerQuery, 1, true) ~= nil
		or string_find(c.lowerDisplay, lowerQuery, 1, true) ~= nil
		or (c.lowerAlias and string_find(c.lowerAlias, lowerQuery, 1, true) ~= nil)
		or (c.lowerTag and string_find(c.lowerTag, lowerQuery, 1, true) ~= nil)
	then
		return 3
	end
	return nil
end

--- Extract an active whisper query when the user is typing `/w ...`, `/whisper ...`, `/t ...`, `/tell ...`.
--- Returns nil if secret, non-string, or not a whisper prefix with space.
function AutoComplete.ExtractWhisperQuery(text, isSecretFn)
	if checkSecret(isSecretFn, text) or type(text) ~= "string" then
		return nil
	end
	local rawCmd, rest = string_match(text, "^/(%a+)%s+(.*)$")
	if not rawCmd then
		return nil
	end
	local lowerCmd = string_lower(rawCmd)
	if not WHISPER_COMMANDS[lowerCmd] then
		return nil
	end
	return {
		command = "/" .. lowerCmd,
		query = rest or "",
	}
end

--- Extract an active player-name autocomplete query for whisper (`/w`, `/t`, ...) or invite (`/inv`, `/invite`) commands.
function AutoComplete.ExtractSlashNameQuery(text, isSecretFn)
	if checkSecret(isSecretFn, text) or type(text) ~= "string" then
		return nil
	end
	local rawCmd, rest = string_match(text, "^/(%a+)%s+(.*)$")
	if not rawCmd then
		return nil
	end
	local lowerCmd = string_lower(rawCmd)
	if WHISPER_COMMANDS[lowerCmd] then
		return {
			kind = "WHISPER",
			command = "/" .. lowerCmd,
			query = rest or "",
		}
	end
	if INVITE_COMMANDS[lowerCmd] then
		return {
			kind = "INVITE",
			command = "/" .. lowerCmd,
			query = rest or "",
		}
	end
	return nil
end

--- Filter and rank autocomplete candidates safely (skipping any secret values).
function AutoComplete.FilterCandidates(candidates, query, opts, isSecretFn)
	if checkSecret(isSecretFn, candidates) or checkSecret(isSecretFn, query) or type(candidates) ~= "table" then
		return {}
	end
	if query ~= nil and type(query) ~= "string" then
		return {}
	end

	opts = type(opts) == "table" and opts or {}
	local maxResults = (type(opts.maxResults) == "number" and opts.maxResults >= 1) and opts.maxResults or 8
	local excludeBNet = opts.excludeBNet == true
	local trimmed = query and trim(query) or ""
	local lowerQuery = string_lower(trimmed)

	local deduped = deduplicateCandidates(candidates, isSecretFn)
	local scored = {}
	for _, c in ipairs(deduped) do
		if not (excludeBNet and c.chatType == "BN_WHISPER") then
			local score = computeMatchScore(c, lowerQuery)
			if score ~= nil then
				c.matchScore = score
				table_insert(scored, c)
			end
		end
	end

	table_sort(scored, function(a, b)
		if a.online ~= b.online then
			return a.online
		end
		if a.matchScore ~= b.matchScore then
			return a.matchScore < b.matchScore
		end
		if a.priority ~= b.priority then
			return a.priority < b.priority
		end
		return a.lowerName < b.lowerName
	end)

	local out = {}
	local limit = math.min(maxResults, #scored)
	for i = 1, limit do
		local item = scored[i]
		table_insert(out, {
			name = item.name,
			displayName = item.displayName,
			searchAlias = item.searchAlias,
			battleTag = item.battleTag,
			subText = item.subText,
			bnetID = item.bnetID,
			chatType = item.chatType,
			source = item.source,
			classFile = item.classFile,
			online = item.online,
		})
	end
	return out
end

--- Find an exact target match (case-insensitive) and whether any candidate has a longer multi-word prefix (`name .. " "`).
function AutoComplete.FindExactTarget(candidates, nameStr, isSecretFn)
	if checkSecret(isSecretFn, candidates) or checkSecret(isSecretFn, nameStr) then
		return nil, false
	end
	if type(candidates) ~= "table" or type(nameStr) ~= "string" then
		return nil, false
	end
	local trimmed = trim(nameStr)
	if trimmed == "" then
		return nil, false
	end

	local lowerTarget = string_lower(trimmed)
	local foldedTarget = foldWhisperName(trimmed)
	local prefixWithSpace = lowerTarget .. " "
	local prefixLen = #prefixWithSpace

	local deduped = deduplicateCandidates(candidates, isSecretFn)
	local bestExact = nil
	local bestIsExact = false
	local hasLongerPrefix = false

	for _, c in ipairs(deduped) do
		local isExact = (c.lowerName == lowerTarget or c.lowerDisplay == lowerTarget)
		local isFolded = (not isExact)
			and c.chatType == "WHISPER"
			and foldedTarget ~= ""
			and (c.foldedName == foldedTarget or c.foldedDisplay == foldedTarget)
		if isExact or isFolded then
			if not bestExact
				or (isExact and not bestIsExact)
				or (isExact == bestIsExact and c.online and not bestExact.online)
				or (isExact == bestIsExact and c.online == bestExact.online and c.priority < bestExact.priority)
			then
				bestExact = c
				bestIsExact = isExact
			end
		end
		if string_sub(c.lowerName, 1, prefixLen) == prefixWithSpace
			or string_sub(c.lowerDisplay, 1, prefixLen) == prefixWithSpace
		then
			hasLongerPrefix = true
		end
	end

	if bestExact then
		bestExact = {
			name = bestExact.name,
			displayName = bestExact.displayName,
			bnetID = bestExact.bnetID,
			chatType = bestExact.chatType,
		}
	end
	return bestExact, hasLongerPrefix
end

ns.AutoComplete = AutoComplete
return AutoComplete
