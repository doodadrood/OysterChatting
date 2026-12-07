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
		lineID = record.lineID,
		isCensored = record.isCensored,
	}
	if type(record.color) == "table" then
		copy.color = {
			r = record.color.r,
			g = record.color.g,
			b = record.color.b,
		}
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

--- Persist a non-secret message into the channel's ring buffer.
--- Returns true if stored, false if skipped (e.g., secret payload or invalid input).
function History:Add(channelId, entry)
	if not isValidChannelId(self.isSecretFn, channelId) then
		return false
	end
	if entry == nil or checkSecret(self.isSecretFn, entry) or type(entry) ~= "table" then
		return false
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
	local rawColor = entry.color
	local lineID = entry.lineID
	local isCensored = entry.isCensored

	if checkSecret(self.isSecretFn, text)
		or checkSecret(self.isSecretFn, author)
		or checkSecret(self.isSecretFn, event)
		or checkSecret(self.isSecretFn, bnetID)
		or checkSecret(self.isSecretFn, ts)
		or checkSecret(self.isSecretFn, channelName)
		or checkSecret(self.isSecretFn, channelIndex)
		or checkSecret(self.isSecretFn, sourceChannel)
		or checkSecret(self.isSecretFn, classFile)
		or checkSecret(self.isSecretFn, rawColor)
		or checkSecret(self.isSecretFn, lineID)
		or checkSecret(self.isSecretFn, isCensored)
	then
		return false
	end

	if type(text) ~= "string" then
		return false
	end
	if author ~= nil and type(author) ~= "string" then
		return false
	end
	if event ~= nil and type(event) ~= "string" then
		return false
	end
	if ts ~= nil and type(ts) ~= "number" then
		return false
	end
	if channelName ~= nil and type(channelName) ~= "string" then
		return false
	end
	if channelIndex ~= nil and type(channelIndex) ~= "number" then
		return false
	end
	if sourceChannel ~= nil and type(sourceChannel) ~= "string" then
		return false
	end
	if classFile ~= nil and type(classFile) ~= "string" then
		return false
	end
	if lineID ~= nil and type(lineID) ~= "number" then
		return false
	end
	if isCensored ~= nil and type(isCensored) ~= "boolean" then
		return false
	end

	local colorCopy = nil
	if rawColor ~= nil then
		if type(rawColor) ~= "table" then
			return false
		end
		colorCopy = copyColor(self.isSecretFn, rawColor)
		if colorCopy == nil then
			return false
		end
	end

	local list = self.storage[channelId]
	if type(list) ~= "table" then
		list = {}
		self.storage[channelId] = list
	end

	table_insert(list, {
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
		lineID = lineID,
		isCensored = isCensored or nil,
	})

	while #list > self.maxPerChannel do
		table_remove(list, 1)
	end

	return true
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

ns.History = History
return History
