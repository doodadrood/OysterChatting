local addonName, ns = ...
ns = ns or {}

local KeywordMatcher = {}
KeywordMatcher.__index = KeywordMatcher

local type = type
local pcall = pcall
local ipairs = ipairs
local string_find = string.find
local string_lower = string.lower
local string_match = string.match
local string_sub = string.sub
local table_insert = table.insert
local table_sort = table.sort
local table_concat = table.concat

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
	return string_match(str, "^%s*(.-)%s*$")
end

local function compileEntries(list, isSecretFn)
	local compiled = {}
	if checkSecret(isSecretFn, list) or type(list) ~= "table" then
		return compiled
	end
	for _, item in ipairs(list) do
		if not checkSecret(isSecretFn, item) and type(item) == "string" then
			local trimmed = trim(item)
			if trimmed ~= "" then
				table_insert(compiled, {
					original = trimmed,
					lower = string_lower(trimmed),
				})
			end
		end
	end
	return compiled
end

local function isWordBoundaryChar(ch)
	if ch == "" then
		return true
	end
	return string_match(ch, "[%w_]") == nil
end

local function hasWordBoundedMatch(lowerText, lowerTerm)
	local textLen = #lowerText
	local termLen = #lowerTerm
	local searchFrom = 1
	while searchFrom <= textLen do
		local startIdx, endIdx = string_find(lowerText, lowerTerm, searchFrom, true)
		if not startIdx then
			return false
		end
		local beforeChar = startIdx > 1 and string_sub(lowerText, startIdx - 1, startIdx - 1) or ""
		local afterChar = endIdx < textLen and string_sub(lowerText, endIdx + 1, endIdx + 1) or ""
		if isWordBoundaryChar(beforeChar) and isWordBoundaryChar(afterChar) then
			return true
		end
		searchFrom = startIdx + 1
	end
	return false
end

--- Create a secret-safe, case-insensitive keyword and mention matcher.
function KeywordMatcher.New(opts)
	opts = opts or {}
	local enabled = true
	if opts.enabled ~= nil then
		enabled = opts.enabled and true or false
	end
	local instance = {
		enabled = enabled,
		isSecretFn = opts.isSecretFn,
		keywords = {},
		mentions = {},
	}
	setmetatable(instance, KeywordMatcher)
	instance:SetKeywords(opts.keywords)
	instance:SetMentions(opts.mentions)
	return instance
end

function KeywordMatcher:SetEnabled(enabled)
	self.enabled = enabled and true or false
end

function KeywordMatcher:IsEnabled()
	return self.enabled
end

function KeywordMatcher:SetKeywords(list)
	self.keywords = compileEntries(list, self.isSecretFn)
end

function KeywordMatcher:SetMentions(list)
	self.mentions = compileEntries(list, self.isSecretFn)
end

function KeywordMatcher:GetKeywords()
	local out = {}
	for _, entry in ipairs(self.keywords) do
		table_insert(out, entry.original)
	end
	return out
end

function KeywordMatcher:GetMentions()
	local out = {}
	for _, entry in ipairs(self.mentions) do
		table_insert(out, entry.original)
	end
	return out
end

--- Check if non-secret World/Trade text matches any configured keyword (plain substring, case-insensitive).
function KeywordMatcher:MatchKeyword(text)
	if not self.enabled then
		return false, nil
	end
	if checkSecret(self.isSecretFn, text) or type(text) ~= "string" then
		return false, nil
	end
	if #self.keywords == 0 then
		return false, nil
	end
	local lowerText = string_lower(text)
	for _, entry in ipairs(self.keywords) do
		if string_find(lowerText, entry.lower, 1, true) ~= nil then
			return true, entry.original
		end
	end
	return false, nil
end

local function collectMentionTerms(self, extraNames)
	local terms = {}
	local seen = {}
	for _, entry in ipairs(self.mentions) do
		if not seen[entry.lower] then
			seen[entry.lower] = true
			table_insert(terms, entry)
		end
	end
	if extraNames ~= nil and not checkSecret(self.isSecretFn, extraNames) then
		local extras = (type(extraNames) == "string") and { extraNames } or (type(extraNames) == "table" and extraNames or nil)
		if extras then
			for _, item in ipairs(extras) do
				if not checkSecret(self.isSecretFn, item) and type(item) == "string" then
					local trimmed = trim(item)
					if trimmed ~= "" then
						local low = string_lower(trimmed)
						if not seen[low] then
							seen[low] = true
							table_insert(terms, { original = trimmed, lower = low })
						end
					end
				end
			end
		end
	end
	if #terms > 1 then
		table_sort(terms, function(a, b)
			if #a.lower ~= #b.lower then
				return #a.lower > #b.lower
			end
			return a.lower < b.lower
		end)
	end
	return terms
end

local function highlightPlainSegment(seg, terms, colorHex)
	if seg == "" then
		return seg, false
	end
	local lowerSeg = string_lower(seg)
	local segLen = #seg
	local out = {}
	local pos = 1
	local matchedAny = false

	while pos <= segLen do
		local bestStart, bestEnd = nil, nil
		for _, entry in ipairs(terms) do
			local searchFrom = pos
			while searchFrom <= segLen do
				local sIdx, eIdx = string_find(lowerSeg, entry.lower, searchFrom, true)
				if not sIdx then
					break
				end
				local beforeChar = sIdx > 1 and string_sub(lowerSeg, sIdx - 1, sIdx - 1) or ""
				local afterChar = eIdx < segLen and string_sub(lowerSeg, eIdx + 1, eIdx + 1) or ""
				if isWordBoundaryChar(beforeChar) and isWordBoundaryChar(afterChar) then
					if not bestStart or sIdx < bestStart or (sIdx == bestStart and eIdx > bestEnd) then
						bestStart = sIdx
						bestEnd = eIdx
					end
					break
				end
				searchFrom = sIdx + 1
			end
		end

		if not bestStart then
			table_insert(out, string_sub(seg, pos))
			break
		end

		matchedAny = true
		if bestStart > pos then
			table_insert(out, string_sub(seg, pos, bestStart - 1))
		end
		table_insert(out, "|c" .. colorHex .. string_sub(seg, bestStart, bestEnd) .. "|r")
		pos = bestEnd + 1
	end

	if not matchedAny then
		return seg, false
	end
	return table_concat(out), true
end

local ESCAPE_PATTERNS = {
	"^|H[^|]*|h.-|h",
	"^|c%x%x%x%x%x%x%x%x",
	"^|cn[^:]+:",
	"^|r",
	"^|T[^|]*|t",
	"^|A[^|]*|a",
	"^||",
}

local function matchEscapeToken(text, pipePos)
	for _, pat in ipairs(ESCAPE_PATTERNS) do
		local s, e = string_find(text, pat, pipePos)
		if s == pipePos then
			return e
		end
	end
	return nil
end

--- Check if non-secret social text mentions a configured character name/nickname (word-bounded, case-insensitive).
function KeywordMatcher:MatchMention(text, extraNames)
	if checkSecret(self.isSecretFn, text) or type(text) ~= "string" then
		return false, nil
	end
	local terms = collectMentionTerms(self, extraNames)
	if #terms == 0 then
		return false, nil
	end
	local lowerText = string_lower(text)
	for _, entry in ipairs(terms) do
		if hasWordBoundedMatch(lowerText, entry.lower) then
			return true, entry.original
		end
	end
	return false, nil
end

--- Highlight any word-bounded mention matches in plain-text segments without touching WoW escape sequences.
function KeywordMatcher:HighlightMentions(text, extraNames, colorHex)
	if checkSecret(self.isSecretFn, text) or type(text) ~= "string" or text == "" then
		return text, false
	end
	local terms = collectMentionTerms(self, extraNames)
	if #terms == 0 then
		return text, false
	end
	local hex = (type(colorHex) == "string" and #colorHex == 8) and colorHex or "ffff5533"
	local out = {}
	local pos = 1
	local len = #text
	local matchedAny = false

	while pos <= len do
		local pipePos = string_find(text, "|", pos, true)
		if not pipePos then
			local seg, hit = highlightPlainSegment(string_sub(text, pos), terms, hex)
			if hit then
				matchedAny = true
			end
			table_insert(out, seg)
			break
		end
		if pipePos > pos then
			local seg, hit = highlightPlainSegment(string_sub(text, pos, pipePos - 1), terms, hex)
			if hit then
				matchedAny = true
			end
			table_insert(out, seg)
		end
		local escEnd = matchEscapeToken(text, pipePos)
		if escEnd then
			table_insert(out, string_sub(text, pipePos, escEnd))
			pos = escEnd + 1
		else
			table_insert(out, "|")
			pos = pipePos + 1
		end
	end

	if not matchedAny then
		return text, false
	end
	return table_concat(out), true
end

--- Filter non-secret scrollback lines against a live search query.
--- Secret text or secret query always returns false without inspecting strings.
function KeywordMatcher:MatchesFilter(text, query)
	if checkSecret(self.isSecretFn, text) or checkSecret(self.isSecretFn, query) then
		return false
	end
	if type(text) ~= "string" then
		return false
	end
	if query == nil then
		return true
	end
	if type(query) ~= "string" then
		return false
	end
	local trimmed = trim(query)
	if trimmed == "" then
		return true
	end
	return string_find(string_lower(text), string_lower(trimmed), 1, true) ~= nil
end

--- Check if a non-secret history entry matches a live search query across text, author, or channel fields.
function KeywordMatcher:MatchesEntry(entry, query)
	if checkSecret(self.isSecretFn, entry) or checkSecret(self.isSecretFn, query) or type(entry) ~= "table" then
		return false
	end
	local text = entry.text
	local author = entry.author
	local channelName = entry.channelName
	local sourceChannel = entry.sourceChannel
	if checkSecret(self.isSecretFn, text)
		or checkSecret(self.isSecretFn, author)
		or checkSecret(self.isSecretFn, channelName)
		or checkSecret(self.isSecretFn, sourceChannel)
	then
		return false
	end
	if type(text) ~= "string" then
		return false
	end
	if query == nil then
		return true
	end
	if type(query) ~= "string" then
		return false
	end
	if trim(query) == "" then
		return true
	end
	if self:MatchesFilter(text, query) then
		return true
	end
	if type(author) == "string" and self:MatchesFilter(author, query) then
		return true
	end
	if type(channelName) == "string" and self:MatchesFilter(channelName, query) then
		return true
	end
	if type(sourceChannel) == "string" and self:MatchesFilter(sourceChannel, query) then
		return true
	end
	return false
end

--- Filter an array of non-secret history entries by a live search query.
function KeywordMatcher:FilterEntries(entries, query)
	if checkSecret(self.isSecretFn, entries) or checkSecret(self.isSecretFn, query) or type(entries) ~= "table" then
		return {}
	end
	local filtered = {}
	for i = 1, #entries do
		local entry = entries[i]
		if self:MatchesEntry(entry, query) then
			table_insert(filtered, entry)
		end
	end
	return filtered
end

function KeywordMatcher.MatchesAnyKeyword(text, keywords, isSecretFn)
	local matcher = KeywordMatcher.New({
		keywords = keywords,
		enabled = true,
		isSecretFn = isSecretFn,
	})
	return matcher:MatchKeyword(text)
end

function KeywordMatcher.MatchesAnyMention(text, mentions, isSecretFn)
	local matcher = KeywordMatcher.New({
		mentions = mentions,
		enabled = true,
		isSecretFn = isSecretFn,
	})
	return matcher:MatchMention(text)
end

ns.KeywordMatcher = KeywordMatcher
return KeywordMatcher
