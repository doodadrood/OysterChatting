local addonName, ns = ...
ns = ns or {}

local History = {}
History.__index = History
History.DEFAULT_MAX_PER_CHANNEL = 50

local type = type
local pcall = pcall
local pairs = pairs
local ipairs = ipairs
local table_insert = table.insert
local table_remove = table.remove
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

local function isValidChannelId(isSecretFn, channelId)
	if checkSecret(isSecretFn, channelId) then
		return false
	end
	return type(channelId) == "string" and channelId ~= ""
end

local function normalizeLimit(limit, fallback)
	if type(limit) == "number" and limit >= 1 and limit == math.floor(limit) then
		return limit
	end
	return fallback
end

local function copyColor(isSecretFn, color)
	if color == nil or checkSecret(isSecretFn, color) or type(color) ~= "table" then
		return nil
	end
	local r = color.r
	local g = color.g
	local b = color.b
	if checkSecret(isSecretFn, r) or checkSecret(isSecretFn, g) or checkSecret(isSecretFn, b) then
		return nil
	end
	if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
		return nil
	end
	return { r = r, g = g, b = b }
end

local function copyReactions(isSecretFn, reactions)
	if reactions == nil or checkSecret(isSecretFn, reactions) or type(reactions) ~= "table" then
		return nil
	end
	local copy = nil
	for k, v in pairs(reactions) do
		if not checkSecret(isSecretFn, k)
			and not checkSecret(isSecretFn, v)
			and type(k) == "string"
			and k ~= ""
			and type(v) == "string"
			and v ~= ""
		then
			copy = copy or {}
			copy[k] = v
		end
	end
	return copy
end

local function copyRecord(record)
	if type(record) ~= "table" then
		return nil
	end
	local copy = {
		ts = record.ts,
		author = record.author,
		text = record.text,
		event = record.event,
		bnetID = record.bnetID,
		channelId = record.channelId,
		channelName = record.channelName,
		channelIndex = record.channelIndex,
		sourceChannel = record.sourceChannel,
		classFile = record.classFile,
		languageName = record.languageName,
		lineID = record.lineID,
		isCensored = record.isCensored,
		clubMsgKey = record.clubMsgKey,
		rxKey = record.rxKey,
	}
	if type(record.color) == "table" then
		copy.color = {
			r = record.color.r,
			g = record.color.g,
			b = record.color.b,
		}
	end
	if type(record.reactions) == "table" then
		local rCopy = nil
		for k, v in pairs(record.reactions) do
			if type(k) == "string" and k ~= "" and type(v) == "string" and v ~= "" then
				rCopy = rCopy or {}
				rCopy[k] = v
			end
		end
		copy.reactions = rCopy
	end
	return copy
end

--- Create a new secret-safe per-channel ring buffer history store.
function History.New(opts)
	opts = opts or {}
	local storage = type(opts.storage) == "table" and opts.storage or {}
	local instance = {
		storage = storage,
		maxPerChannel = normalizeLimit(opts.maxPerChannel, History.DEFAULT_MAX_PER_CHANNEL),
		isSecretFn = opts.isSecretFn,
	}
	setmetatable(instance, History)
	return instance
end

function History:GetMaxPerChannel()
	return self.maxPerChannel
end

function History:SetMaxPerChannel(limit)
	if checkSecret(self.isSecretFn, limit) then
		return false
	end
	if type(limit) ~= "number" or limit < 1 or limit ~= math.floor(limit) then
		return false
	end
	self.maxPerChannel = limit
	for _, list in pairs(self.storage) do
		if type(list) == "table" then
			while #list > limit do
				table_remove(list, 1)
			end
		end
	end
	return true
end

local function validateAndBuildRecord(isSecretFn, channelId, entry)
	if entry == nil or checkSecret(isSecretFn, entry) or type(entry) ~= "table" then
		return nil
	end

	local text = entry.text
	local author = entry.author
	local event = entry.event
	local bnetID = entry.bnetID
	local ts = entry.ts
	local channelName = entry.channelName
	local channelIndex = entry.channelIndex
	local sourceChannel = entry.sourceChannel
	local classFile = entry.classFile
	local languageName = entry.languageName
	local rawColor = entry.color
	local lineID = entry.lineID
	local isCensored = entry.isCensored
	local clubMsgKey = entry.clubMsgKey
	local rxKey = entry.rxKey
	local rawReactions = entry.reactions

	if checkSecret(isSecretFn, text)
		or checkSecret(isSecretFn, author)
		or checkSecret(isSecretFn, event)
		or checkSecret(isSecretFn, bnetID)
		or checkSecret(isSecretFn, ts)
		or checkSecret(isSecretFn, channelName)
		or checkSecret(isSecretFn, channelIndex)
		or checkSecret(isSecretFn, sourceChannel)
		or checkSecret(isSecretFn, classFile)
		or checkSecret(isSecretFn, languageName)
		or checkSecret(isSecretFn, rawColor)
		or checkSecret(isSecretFn, lineID)
		or checkSecret(isSecretFn, isCensored)
		or checkSecret(isSecretFn, clubMsgKey)
		or checkSecret(isSecretFn, rxKey)
	then
		return nil
	end

	if type(text) ~= "string" then
		return nil
	end
	if author ~= nil and type(author) ~= "string" then
		return nil
	end
	if event ~= nil and type(event) ~= "string" then
		return nil
	end
	if ts ~= nil and type(ts) ~= "number" then
		return nil
	end
	if channelName ~= nil and type(channelName) ~= "string" then
		return nil
	end
	if channelIndex ~= nil and type(channelIndex) ~= "number" then
		return nil
	end
	if sourceChannel ~= nil and type(sourceChannel) ~= "string" then
		return nil
	end
	if classFile ~= nil and type(classFile) ~= "string" then
		return nil
	end
	if languageName ~= nil and type(languageName) ~= "string" then
		return nil
	end
	if lineID ~= nil and type(lineID) ~= "number" then
		return nil
	end
	if isCensored ~= nil and type(isCensored) ~= "boolean" then
		return nil
	end
	if clubMsgKey ~= nil and type(clubMsgKey) ~= "string" then
		return nil
	end
	if rxKey ~= nil and type(rxKey) ~= "string" then
		return nil
	end

	local colorCopy = nil
	if rawColor ~= nil then
		if type(rawColor) ~= "table" then
			return nil
		end
		colorCopy = copyColor(isSecretFn, rawColor)
		if colorCopy == nil then
			return nil
		end
	end

	local reactionsCopy = copyReactions(isSecretFn, rawReactions)

	return {
		ts = ts,
		author = author,
		text = text,
		event = event,
		color = colorCopy,
		bnetID = bnetID,
		channelId = channelId,
		channelName = channelName,
		channelIndex = channelIndex,
		sourceChannel = sourceChannel,
		classFile = classFile,
		languageName = languageName,
		lineID = lineID,
		isCensored = isCensored or nil,
		clubMsgKey = clubMsgKey,
		rxKey = rxKey,
		reactions = reactionsCopy,
	}
end

local function normalizeAuthorShort(author)
	if type(author) ~= "string" or author == "" then
		return ""
	end
	local short = string.match(author, "^([^%-]+)") or author
	return string.lower(short)
end

local function normalizeMsgText(text)
	if type(text) ~= "string" then
		return ""
	end
	local cleaned = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
	cleaned = string.gsub(cleaned, "|r", "")
	return cleaned
end

--- Persist a non-secret message into the channel's ring buffer.
--- Returns true if stored, false if skipped (e.g., secret payload or invalid input).
function History:Add(channelId, entry)
	if not isValidChannelId(self.isSecretFn, channelId) then
		return false
	end
	local record = validateAndBuildRecord(self.isSecretFn, channelId, entry)
	if not record then
		return false
	end

	local list = self.storage[channelId]
	if type(list) ~= "table" then
		list = {}
		self.storage[channelId] = list
	end

	table_insert(list, record)

	while #list > self.maxPerChannel do
		table_remove(list, 1)
	end

	return true
end

--- Merge backfilled entries into a channel's ring buffer in chronological order.
--- Deduplicates by exact clubMsgKey and 1-to-1 fuzzy match against existing live entries.
--- Returns addedCount (surviving new entries after trimming) and newestAddedTs (or nil).
function History:MergeBackfill(channelId, entries, opts)
	if not isValidChannelId(self.isSecretFn, channelId) then
		return 0, nil
	end
	if entries == nil or checkSecret(self.isSecretFn, entries) or type(entries) ~= "table" then
		return 0, nil
	end

	local dedupeWindowSec = 30
	if opts ~= nil and not checkSecret(self.isSecretFn, opts) and type(opts) == "table" then
		if not checkSecret(self.isSecretFn, opts.dedupeWindowSec)
			and type(opts.dedupeWindowSec) == "number"
			and opts.dedupeWindowSec >= 0
		then
			dedupeWindowSec = opts.dedupeWindowSec
		end
	end

	local existing = self.storage[channelId]
	local existingList = (type(existing) == "table") and existing or {}

	-- Self-heal any pre-existing (live without clubMsgKey, backfilled with clubMsgKey) duplicate pairs.
	local existingClubBuckets = {}
	for i = 1, #existingList do
		local rec = existingList[i]
		if type(rec) == "table" and type(rec.clubMsgKey) == "string" and rec.clubMsgKey ~= "" then
			local evKey = type(rec.event) == "string" and rec.event or ""
			local authKey = normalizeAuthorShort(rec.author)
			local textKey = normalizeMsgText(rec.text)
			existingClubBuckets[evKey] = existingClubBuckets[evKey] or {}
			existingClubBuckets[evKey][authKey] = existingClubBuckets[evKey][authKey] or {}
			existingClubBuckets[evKey][authKey][textKey] = existingClubBuckets[evKey][authKey][textKey] or {}
			table_insert(existingClubBuckets[evKey][authKey][textKey], {
				ts = type(rec.ts) == "number" and rec.ts or 0,
				consumed = false,
			})
		end
	end

	local dropExisting = {}
	local healedCount = 0
	for i = 1, #existingList do
		local rec = existingList[i]
		if type(rec) == "table" and (type(rec.clubMsgKey) ~= "string" or rec.clubMsgKey == "") then
			local evKey = type(rec.event) == "string" and rec.event or ""
			local authKey = normalizeAuthorShort(rec.author)
			local textKey = normalizeMsgText(rec.text)
			local clubMatches = existingClubBuckets[evKey]
				and existingClubBuckets[evKey][authKey]
				and existingClubBuckets[evKey][authKey][textKey]
			if clubMatches then
				local recTs = type(rec.ts) == "number" and rec.ts or 0
				local bestIdx = nil
				local bestDiff = dedupeWindowSec + 1
				for idx = 1, #clubMatches do
					local item = clubMatches[idx]
					if not item.consumed then
						local diff = math.abs(recTs - item.ts)
						if diff <= dedupeWindowSec and diff < bestDiff then
							bestDiff = diff
							bestIdx = idx
						end
					end
				end
				if bestIdx then
					clubMatches[bestIdx].consumed = true
					dropExisting[i] = true
					healedCount = healedCount + 1
				end
			end
		end
	end

	local seenKeys = {}
	local fuzzyBuckets = {}
	local combined = {}

	for i = 1, #existingList do
		local rec = existingList[i]
		if type(rec) == "table" and not dropExisting[i] then
			table_insert(combined, {
				ts = type(rec.ts) == "number" and rec.ts or 0,
				origin = 0,
				seq = i,
				rec = rec,
			})
			if type(rec.clubMsgKey) == "string" and rec.clubMsgKey ~= "" then
				seenKeys[rec.clubMsgKey] = true
			end
			local evKey = type(rec.event) == "string" and rec.event or ""
			local authKey = normalizeAuthorShort(rec.author)
			local textKey = normalizeMsgText(rec.text)
			fuzzyBuckets[evKey] = fuzzyBuckets[evKey] or {}
			fuzzyBuckets[evKey][authKey] = fuzzyBuckets[evKey][authKey] or {}
			fuzzyBuckets[evKey][authKey][textKey] = fuzzyBuckets[evKey][authKey][textKey] or {}
			table_insert(fuzzyBuckets[evKey][authKey][textKey], {
				ts = type(rec.ts) == "number" and rec.ts or 0,
				hasClubKey = (type(rec.clubMsgKey) == "string" and rec.clubMsgKey ~= ""),
				matched = false,
				rec = rec,
			})
		end
	end

	local newSeq = 0
	for j = 1, #entries do
		local built = validateAndBuildRecord(self.isSecretFn, channelId, entries[j])
		if built then
			local skip = false
			local hasCandKey = (type(built.clubMsgKey) == "string" and built.clubMsgKey ~= "")
			if hasCandKey and seenKeys[built.clubMsgKey] then
				skip = true
			end

			if not skip then
				local evKey = type(built.event) == "string" and built.event or ""
				local authKey = normalizeAuthorShort(built.author)
				local textKey = normalizeMsgText(built.text)
				local candidates = fuzzyBuckets[evKey]
					and fuzzyBuckets[evKey][authKey]
					and fuzzyBuckets[evKey][authKey][textKey]
				if candidates then
					local candTs = type(built.ts) == "number" and built.ts or 0
					local bestIdx = nil
					local bestDiff = dedupeWindowSec + 1
					for idx = 1, #candidates do
						local item = candidates[idx]
						if not item.matched and (not hasCandKey or not item.hasClubKey) then
							local diff = math.abs(candTs - item.ts)
							if diff <= dedupeWindowSec and diff < bestDiff then
								bestDiff = diff
								bestIdx = idx
							end
						end
					end
					if bestIdx then
						candidates[bestIdx].matched = true
						if hasCandKey then
							seenKeys[built.clubMsgKey] = true
							if not candidates[bestIdx].hasClubKey then
								candidates[bestIdx].rec.clubMsgKey = built.clubMsgKey
								candidates[bestIdx].hasClubKey = true
							end
						end
						skip = true
					end
				end
			end

			if not skip then
				if hasCandKey then
					seenKeys[built.clubMsgKey] = true
				end
				newSeq = newSeq + 1
				table_insert(combined, {
					ts = type(built.ts) == "number" and built.ts or 0,
					origin = 1,
					seq = newSeq,
					rec = built,
				})
			end
		end
	end

	if newSeq == 0 and healedCount == 0 then
		return 0, nil, 0
	end

	table_sort(combined, function(a, b)
		if a.ts ~= b.ts then
			return a.ts < b.ts
		end
		if a.origin ~= b.origin then
			return a.origin < b.origin
		end
		return a.seq < b.seq
	end)

	local startIdx = 1
	if #combined > self.maxPerChannel then
		startIdx = #combined - self.maxPerChannel + 1
	end

	local finalList = {}
	local addedCount = 0
	local newestAddedTs = nil
	for k = startIdx, #combined do
		local item = combined[k]
		table_insert(finalList, item.rec)
		if item.origin == 1 then
			addedCount = addedCount + 1
			if type(item.rec.ts) == "number" and (newestAddedTs == nil or item.rec.ts > newestAddedTs) then
				newestAddedTs = item.rec.ts
			end
		end
	end

	self.storage[channelId] = finalList
	return addedCount, newestAddedTs, healedCount
end

--- Return true if channelId already contains a club-backfilled record matching entry within windowSec.
function History:HasRecentClubDuplicate(channelId, entry, windowSec)
	if not isValidChannelId(self.isSecretFn, channelId) then
		return false
	end
	if entry == nil or checkSecret(self.isSecretFn, entry) or type(entry) ~= "table" then
		return false
	end
	if checkSecret(self.isSecretFn, entry.text)
		or checkSecret(self.isSecretFn, entry.author)
		or checkSecret(self.isSecretFn, entry.event)
		or checkSecret(self.isSecretFn, entry.ts)
	then
		return false
	end
	if type(entry.text) ~= "string" then
		return false
	end

	local list = self.storage[channelId]
	if type(list) ~= "table" or #list == 0 then
		return false
	end

	local win = 30
	if windowSec ~= nil and not checkSecret(self.isSecretFn, windowSec) and type(windowSec) == "number" and windowSec >= 0 then
		win = windowSec
	end

	local evKey = type(entry.event) == "string" and entry.event or ""
	local authKey = normalizeAuthorShort(entry.author)
	local textKey = normalizeMsgText(entry.text)
	local entryTs = type(entry.ts) == "number" and entry.ts or 0

	for i = #list, 1, -1 do
		local rec = list[i]
		if type(rec) == "table" and type(rec.clubMsgKey) == "string" and rec.clubMsgKey ~= "" then
			local recEv = type(rec.event) == "string" and rec.event or ""
			if recEv == evKey
				and normalizeAuthorShort(rec.author) == authKey
				and normalizeMsgText(rec.text) == textKey
			then
				local recTs = type(rec.ts) == "number" and rec.ts or 0
				if math.abs(entryTs - recTs) <= win then
					return true
				end
			end
		end
	end

	return false
end

function History:Get(channelId)
	if not isValidChannelId(self.isSecretFn, channelId) then
		return {}
	end
	local list = self.storage[channelId]
	if type(list) ~= "table" then
		return {}
	end
	local result = {}
	for i = 1, #list do
		local copied = copyRecord(list[i])
		if copied then
			table_insert(result, copied)
		end
	end
	return result
end

function History:Count(channelId)
	if not isValidChannelId(self.isSecretFn, channelId) then
		return 0
	end
	local list = self.storage[channelId]
	if type(list) ~= "table" then
		return 0
	end
	return #list
end

function History:Clear(channelId)
	if not isValidChannelId(self.isSecretFn, channelId) then
		return false
	end
	self.storage[channelId] = nil
	return true
end

function History:ClearAll()
	for k in pairs(self.storage) do
		self.storage[k] = nil
	end
end

--- Remove any stored records in channelId that came from C_Club (non-empty clubMsgKey).
--- Returns the number of purged entries.
function History:PurgeClubEntries(channelId)
	if not isValidChannelId(self.isSecretFn, channelId) then
		return 0
	end
	local list = self.storage[channelId]
	if type(list) ~= "table" or #list == 0 then
		return 0
	end
	local kept = {}
	local purged = 0
	for i = 1, #list do
		local rec = list[i]
		if type(rec) == "table" and type(rec.clubMsgKey) == "string" and rec.clubMsgKey ~= "" then
			purged = purged + 1
		else
			table_insert(kept, rec)
		end
	end
	if purged > 0 then
		self.storage[channelId] = kept
	end
	return purged
end

function History:GetChannels()
	local channels = {}
	for k, v in pairs(self.storage) do
		if type(k) == "string" and type(v) == "table" and #v > 0 then
			table_insert(channels, k)
		end
	end
	table_sort(channels)
	return channels
end

function History:GetMerged(channelIds, limit)
	if type(channelIds) ~= "table" then
		return {}
	end
	local collected = {}
	local seq = 0
	for _, channelId in ipairs(channelIds) do
		if isValidChannelId(self.isSecretFn, channelId) then
			local list = self.storage[channelId]
			if type(list) == "table" then
				for i = 1, #list do
					local copied = copyRecord(list[i])
					if copied then
						seq = seq + 1
						table_insert(collected, {
							ts = type(copied.ts) == "number" and copied.ts or 0,
							seq = seq,
							record = copied,
						})
					end
				end
			end
		end
	end

	table_sort(collected, function(a, b)
		if a.ts == b.ts then
			return a.seq < b.seq
		end
		return a.ts < b.ts
	end)

	local maxItems = normalizeLimit(limit, self.maxPerChannel)
	local startIdx = 1
	if #collected > maxItems then
		startIdx = #collected - maxItems + 1
	end

	local result = {}
	for i = startIdx, #collected do
		table_insert(result, collected[i].record)
	end
	return result
end

--- Replace the text of censored history records matching lineID with revealed text.
--- Returns updatedCount and a set of modified channelIds.
function History:UpdateTextByLineID(lineID, newText)
	if checkSecret(self.isSecretFn, lineID)
		or type(lineID) ~= "number"
		or checkSecret(self.isSecretFn, newText)
		or type(newText) ~= "string"
		or newText == ""
	then
		return 0, {}
	end

	local idStr = tostring(lineID)
	local exactToken = "|Hcensoredmessage:" .. idStr .. "|"
	local colonToken = "|Hcensoredmessage:" .. idStr .. ":"
	local updatedCount = 0
	local changedChannels = {}

	for channelId, list in pairs(self.storage) do
		if type(list) == "table" then
			for i = #list, 1, -1 do
				local rec = list[i]
				if type(rec) == "table" then
					local hasLink = type(rec.text) == "string"
						and (string.find(rec.text, exactToken, 1, true) ~= nil
							or string.find(rec.text, colonToken, 1, true) ~= nil)
					local matchesFlag = (rec.lineID == lineID and rec.isCensored == true)
					if hasLink or matchesFlag then
						rec.text = newText
						rec.isCensored = nil
						updatedCount = updatedCount + 1
						changedChannels[channelId] = true
					end
				end
			end
		end
	end

	return updatedCount, changedChannels
end

--- Find the most recent stored record matching rxKey in channelId.
--- Prefers exact targetTs match when provided.
function History:FindEntryByRxKey(channelId, rxKey, targetTs)
	if not isValidChannelId(self.isSecretFn, channelId)
		or checkSecret(self.isSecretFn, rxKey)
		or type(rxKey) ~= "string"
		or rxKey == ""
		or checkSecret(self.isSecretFn, targetTs)
	then
		return nil
	end
	local list = self.storage[channelId]
	if type(list) ~= "table" then
		return nil
	end
	local hasTs = (type(targetTs) == "number" and targetTs > 0)
	local fallback = nil
	for i = #list, 1, -1 do
		local rec = list[i]
		if type(rec) == "table" and rec.rxKey == rxKey then
			if hasTs and rec.ts == targetTs then
				return copyRecord(rec)
			end
			if not fallback then
				fallback = rec
			end
		end
	end
	return fallback and copyRecord(fallback) or nil
end

--- Set or clear a single user's reaction on the matching message across candidate channelIds.
--- Enforces one reaction per reactorName per message.
--- Returns matchedChannelId, recordCopy (or nil).
function History:SetReaction(channelIds, rxKey, reactorName, reactionId, targetTs)
	if type(channelIds) ~= "table"
		or checkSecret(self.isSecretFn, rxKey)
		or type(rxKey) ~= "string"
		or rxKey == ""
		or checkSecret(self.isSecretFn, reactorName)
		or type(reactorName) ~= "string"
		or reactorName == ""
		or checkSecret(self.isSecretFn, reactionId)
		or (reactionId ~= nil and (type(reactionId) ~= "string" or reactionId == ""))
		or checkSecret(self.isSecretFn, targetTs)
	then
		return nil, nil
	end

	local hasTs = (type(targetTs) == "number" and targetTs > 0)
	local matchedChannel = nil
	local matchedRec = nil

	-- First pass: exact (rxKey, ts) match if targetTs is supplied.
	if hasTs then
		for _, channelId in ipairs(channelIds) do
			if isValidChannelId(self.isSecretFn, channelId) then
				local list = self.storage[channelId]
				if type(list) == "table" then
					for i = #list, 1, -1 do
						local rec = list[i]
						if type(rec) == "table" and rec.rxKey == rxKey and rec.ts == targetTs then
							matchedChannel = channelId
							matchedRec = rec
							break
						end
					end
				end
			end
			if matchedRec then
				break
			end
		end
	end

	-- Second pass: newest rxKey match across candidate channels.
	if not matchedRec then
		for _, channelId in ipairs(channelIds) do
			if isValidChannelId(self.isSecretFn, channelId) then
				local list = self.storage[channelId]
				if type(list) == "table" then
					for i = #list, 1, -1 do
						local rec = list[i]
						if type(rec) == "table" and rec.rxKey == rxKey then
							matchedChannel = channelId
							matchedRec = rec
							break
						end
					end
				end
			end
			if matchedRec then
				break
			end
		end
	end

	if not matchedRec then
		return nil, nil
	end

	if reactionId == nil then
		if type(matchedRec.reactions) == "table" then
			matchedRec.reactions[reactorName] = nil
			if next(matchedRec.reactions) == nil then
				matchedRec.reactions = nil
			end
		end
	else
		if type(matchedRec.reactions) ~= "table" then
			matchedRec.reactions = {}
		end
		matchedRec.reactions[reactorName] = reactionId
	end

	return matchedChannel, copyRecord(matchedRec)
end

ns.History = History
return History
