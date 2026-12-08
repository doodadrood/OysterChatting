local addonName, ns = ...
ns = ns or {}

local ChannelOrganizer = {}
ns.ChannelOrganizer = ChannelOrganizer

local type = type
local pcall = pcall
local pairs = pairs
local ipairs = ipairs
local tostring = tostring
local math_floor = math.floor
local string_gsub = string.gsub
local string_lower = string.lower
local string_match = string.match
local table_concat = table.concat
local table_insert = table.insert
local table_sort = table.sort

local BASE_PRIORITIES = {
	["general"] = 1,
	["trade"] = 2,
	["localdefense"] = 3,
	["lookingforgroup"] = 4,
	["trade (services)"] = 5,
	["services"] = 5,
	["worlddefense"] = 6,
	["guildrecruitment"] = 7,
	["newcomer chat"] = 8,
}

local LOCALIZED_GLOBAL_RANKS = {
	{ key = "GENERAL", rank = 1 },
	{ key = "TRADE", rank = 2 },
	{ key = "LOCAL_DEFENSE", rank = 3 },
	{ key = "LOOKING", rank = 4 },
	{ key = "LOOKING_FOR_GROUP", rank = 4 },
	{ key = "GUILD_RECRUITMENT", rank = 7 },
}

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

local function extractBaseLower(rawName, isSecretFn)
	if checkSecret(isSecretFn, rawName) or type(rawName) ~= "string" then
		return nil
	end
	local clean = string_gsub(rawName, "^%d+%.%s*", "")
	clean = trim(clean)
	if clean == "" then
		return nil
	end
	local lower = string_lower(clean)
	local base = trim(string_match(lower, "^(.-)%s+%-%s+") or lower)
	if base == "" then
		return nil
	end
	return base
end

--- Return canonical priority rank (1..8) for Blizzard default channels, or nil for custom/addon channels.
function ChannelOrganizer.GetChannelPriority(rawName, isSecretFn, localizedGlobals)
	local base = extractBaseLower(rawName, isSecretFn)
	if not base then
		return nil
	end

	local direct = BASE_PRIORITIES[base]
	if direct then
		return direct
	end

	local globalsTbl = (type(localizedGlobals) == "table" and not checkSecret(isSecretFn, localizedGlobals))
		and localizedGlobals
		or _G
	if type(globalsTbl) == "table" then
		for _, entry in ipairs(LOCALIZED_GLOBAL_RANKS) do
			local locVal = globalsTbl[entry.key]
			local locBase = extractBaseLower(locVal, isSecretFn)
			if locBase and locBase == base then
				return entry.rank
			end
		end
	end

	return nil
end

--- Parse GetChannelList() triples (index, name, disabled) into a sorted array of channel entries.
function ChannelOrganizer.ParseChannelList(rawList, isSecretFn)
	local channels = {}
	if checkSecret(isSecretFn, rawList) or type(rawList) ~= "table" then
		return channels
	end

	local seenIndex = {}
	for i = 1, #rawList, 3 do
		local idx = rawList[i]
		local name = rawList[i + 1]
		local disabled = rawList[i + 2]
		if not checkSecret(isSecretFn, idx)
			and type(idx) == "number"
			and idx > 0
			and math_floor(idx) == idx
			and not seenIndex[idx]
			and not checkSecret(isSecretFn, name)
			and type(name) == "string"
			and name ~= ""
		then
			seenIndex[idx] = true
			local isDisabled = (not checkSecret(isSecretFn, disabled) and disabled == true)
			table_insert(channels, {
				index = idx,
				name = name,
				disabled = isDisabled,
			})
		end
	end

	table_sort(channels, function(a, b)
		return a.index < b.index
	end)

	return channels
end

--- Build a deterministic signature string for loop-prevention checks.
function ChannelOrganizer.BuildSignature(channels, isSecretFn)
	if checkSecret(isSecretFn, channels) or type(channels) ~= "table" then
		return ""
	end
	local copy = {}
	for _, ch in ipairs(channels) do
		if not checkSecret(isSecretFn, ch) and type(ch) == "table" then
			local idx = ch.index
			local name = ch.name
			if not checkSecret(isSecretFn, idx)
				and type(idx) == "number"
				and not checkSecret(isSecretFn, name)
				and type(name) == "string"
			then
				table_insert(copy, { index = idx, name = name })
			end
		end
	end
	table_sort(copy, function(a, b)
		return a.index < b.index
	end)
	local parts = {}
	for _, ch in ipairs(copy) do
		table_insert(parts, tostring(ch.index) .. ":" .. ch.name)
	end
	return table_concat(parts, "|")
end

--- Compute the minimal list of occupied-slot swaps { slotA, slotB } to restore canonical channel order.
function ChannelOrganizer.PlanSwaps(channels, isSecretFn, localizedGlobals)
	if checkSecret(isSecretFn, channels) or type(channels) ~= "table" then
		return {}, {}
	end

	local valid = {}
	local seenIndex = {}
	for _, ch in ipairs(channels) do
		if not checkSecret(isSecretFn, ch) and type(ch) == "table" then
			local idx = ch.index
			local name = ch.name
			if not checkSecret(isSecretFn, idx)
				and type(idx) == "number"
				and idx > 0
				and math_floor(idx) == idx
				and not seenIndex[idx]
				and not checkSecret(isSecretFn, name)
				and type(name) == "string"
				and name ~= ""
			then
				seenIndex[idx] = true
				local prio = ChannelOrganizer.GetChannelPriority(name, isSecretFn, localizedGlobals)
				local isDisabled = (not checkSecret(isSecretFn, ch.disabled) and ch.disabled == true)
				table_insert(valid, {
					index = idx,
					name = name,
					disabled = isDisabled,
					priority = prio,
				})
			end
		end
	end

	if #valid <= 1 then
		return {}, valid
	end

	table_sort(valid, function(a, b)
		return a.index < b.index
	end)

	local slots = {}
	local atSlot = {}
	local slotOf = {}
	local desired = {}
	for i, item in ipairs(valid) do
		slots[i] = item.index
		atSlot[item.index] = item
		slotOf[item] = item.index
		desired[i] = item
	end

	table_sort(desired, function(a, b)
		local pa = a.priority or 1000
		local pb = b.priority or 1000
		if pa ~= pb then
			return pa < pb
		end
		return a.index < b.index
	end)

	local swaps = {}
	for i = 1, #slots do
		local targetSlot = slots[i]
		local wantedItem = desired[i]
		local currentSlot = slotOf[wantedItem]
		if currentSlot ~= targetSlot then
			local displacedItem = atSlot[targetSlot]
			table_insert(swaps, { targetSlot, currentSlot })
			atSlot[targetSlot] = wantedItem
			atSlot[currentSlot] = displacedItem
			slotOf[wantedItem] = targetSlot
			slotOf[displacedItem] = currentSlot
		end
	end

	local desiredOut = {}
	for i, item in ipairs(desired) do
		table_insert(desiredOut, {
			index = slots[i],
			originalIndex = item.index,
			name = item.name,
			disabled = item.disabled,
			priority = item.priority,
		})
	end

	return swaps, desiredOut
end
