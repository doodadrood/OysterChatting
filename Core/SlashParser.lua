local addonName, ns = ...
ns = ns or {}

local SlashParser = {}
SlashParser.__index = SlashParser

local type = type
local pcall = pcall
local tonumber = tonumber
local tostring = tostring
local string_find = string.find
local string_lower = string.lower
local string_match = string.match
local string_sub = string.sub

local SIMPLE_COMMANDS = {
	g = { chatType = "GUILD", channelId = "GUILD", label = "Guild" },
	guild = { chatType = "GUILD", channelId = "GUILD", label = "Guild" },
	o = { chatType = "OFFICER", channelId = "GUILD", label = "Officer" },
	officer = { chatType = "OFFICER", channelId = "GUILD", label = "Officer" },
	p = { chatType = "PARTY", channelId = "PARTY", label = "Party" },
	party = { chatType = "PARTY", channelId = "PARTY", label = "Party" },
	ra = { chatType = "RAID", channelId = "RAID", label = "Raid" },
	raid = { chatType = "RAID", channelId = "RAID", label = "Raid" },
	rw = { chatType = "RAID_WARNING", channelId = "RAID", label = "Raid Warning" },
	i = { chatType = "INSTANCE_CHAT", channelId = "RAID", label = "Instance" },
	instance = { chatType = "INSTANCE_CHAT", channelId = "RAID", label = "Instance" },
	bg = { chatType = "INSTANCE_CHAT", channelId = "RAID", label = "Instance" },
	battleground = { chatType = "INSTANCE_CHAT", channelId = "RAID", label = "Instance" },
	s = { chatType = "SAY", channelId = "SAY", label = "Say" },
	say = { chatType = "SAY", channelId = "SAY", label = "Say" },
	y = { chatType = "YELL", channelId = "YELL", label = "Yell" },
	yell = { chatType = "YELL", channelId = "YELL", label = "Yell" },
	e = { chatType = "EMOTE", channelId = "SAY", label = "Emote" },
	em = { chatType = "EMOTE", channelId = "SAY", label = "Emote" },
	emote = { chatType = "EMOTE", channelId = "SAY", label = "Emote" },
	me = { chatType = "EMOTE", channelId = "SAY", label = "Emote" },
	h = { chatType = "HOME", channelId = "HOME", label = "Home", isViewOnly = true },
	home = { chatType = "HOME", channelId = "HOME", label = "Home", isViewOnly = true },
}

local WHISPER_COMMANDS = {
	w = true,
	whisper = true,
	t = true,
	tell = true,
}

local REPLY_COMMANDS = {
	r = true,
	reply = true,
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

local function buildReplyResult(cmd, remainder, context, isSecretFn)
	local reply = type(context) == "table" and context.lastReply or nil
	if type(reply) == "table" and not checkSecret(isSecretFn, reply) then
		local chatType = reply.chatType
		local target = reply.target
		local bnetID = reply.bnetID
		if not checkSecret(isSecretFn, chatType)
			and not checkSecret(isSecretFn, target)
			and not checkSecret(isSecretFn, bnetID)
		then
			if chatType == "REPLY" and (reply.channelId == "BN:SECRET" or reply.channelId == "WHISPER:SECRET") then
				-- Last sender was hidden by BG lockdown: hand off to native /r in the consolidated DM.
				return {
					command = "/" .. cmd,
					chatType = "REPLY",
					channelId = reply.channelId,
					target = nil,
					bnetID = nil,
					label = "Reply (/r)",
					remainder = remainder,
					isReply = true,
				}
			elseif chatType == "BN_WHISPER" and (bnetID ~= nil or (type(target) == "string" and target ~= "")) then
				local displayName = (type(target) == "string" and target ~= "") and target or tostring(bnetID)
				local channelId = bnetID ~= nil and ("BN:" .. tostring(bnetID)) or ("BN:" .. displayName)
				return {
					command = "/" .. cmd,
					chatType = "BN_WHISPER",
					channelId = channelId,
					target = target,
					bnetID = bnetID,
					label = "BNet: " .. displayName,
					remainder = remainder,
					isReply = true,
				}
			elseif type(target) == "string" and target ~= "" then
				return {
					command = "/" .. cmd,
					chatType = "WHISPER",
					channelId = "WHISPER:" .. target,
					target = target,
					bnetID = nil,
					label = "Whisper: " .. target,
					remainder = remainder,
					isReply = true,
				}
			end
		end
	end

	local fallbackTarget = type(context) == "table" and context.lastWhisperTarget or nil
	if not checkSecret(isSecretFn, fallbackTarget) and type(fallbackTarget) == "string" and fallbackTarget ~= "" then
		return {
			command = "/" .. cmd,
			chatType = "WHISPER",
			channelId = "WHISPER:" .. fallbackTarget,
			target = fallbackTarget,
			bnetID = nil,
			label = "Whisper: " .. fallbackTarget,
			remainder = remainder,
			isReply = true,
		}
	end

	return {
		command = "/" .. cmd,
		chatType = "REPLY",
		channelId = nil,
		target = nil,
		bnetID = nil,
		label = "Reply",
		remainder = remainder,
		isReply = true,
	}
end

function SlashParser.New(opts)
	opts = opts or {}
	local instance = {
		isSecretFn = opts.isSecretFn,
	}
	setmetatable(instance, SlashParser)
	return instance
end

--- Parse a leading chat-target slash override (`/g `, `/p `, `/ra `, `/rw `, `/s `, `/y `, `/r `, `/w Name `).
--- Returns nil if text is secret, non-string, lacks trailing whitespace, or is an unrelated slash command.
local function parseImpl(text, context, isSecretFn)
	if checkSecret(isSecretFn, text) or type(text) ~= "string" then
		return nil
	end

	local numStr, afterNum = string_match(text, "^/(%d+)%s+(.*)$")
	if numStr then
		local num = tonumber(numStr)
		local label = "Channel " .. numStr
		local channelId = "WORLD"
		local isWorldChannel = true
		local worldChannelId = nil
		local channelName = nil

		if type(context) == "table" and type(context.resolveChannel) == "function" then
			local ok, resolved = pcall(context.resolveChannel, num)
			if ok and type(resolved) == "table" and not checkSecret(isSecretFn, resolved) then
				local shortName = resolved.shortName
				if checkSecret(isSecretFn, shortName) or type(shortName) ~= "string" or shortName == "" then
					shortName = resolved.name
				end
				if not checkSecret(isSecretFn, shortName) and type(shortName) == "string" and shortName ~= "" then
					channelName = shortName
					label = "Channel " .. numStr .. " (" .. shortName .. ")"
				end
				if not checkSecret(isSecretFn, resolved.channelId) and type(resolved.channelId) == "string" and resolved.channelId ~= "" then
					channelId = resolved.channelId
				end
				if not checkSecret(isSecretFn, resolved.isWorld) and resolved.isWorld ~= nil then
					isWorldChannel = (resolved.isWorld == true)
				end
				if not checkSecret(isSecretFn, resolved.worldChannelId) and type(resolved.worldChannelId) == "string" and resolved.worldChannelId ~= "" then
					worldChannelId = resolved.worldChannelId
				end
			end
		end

		return {
			command = "/" .. numStr,
			chatType = "CHANNEL",
			channelId = channelId,
			target = num,
			bnetID = nil,
			label = label,
			channelName = channelName,
			isWorldChannel = isWorldChannel,
			worldChannelId = worldChannelId,
			remainder = afterNum,
			isReply = false,
		}
	end

	local rawCmd, afterCmd = string_match(text, "^/(%a+)%s+(.*)$")
	if not rawCmd then
		return nil
	end

	local cmd = string_lower(rawCmd)
	local simple = SIMPLE_COMMANDS[cmd]
	if simple then
		return {
			command = "/" .. cmd,
			chatType = simple.chatType,
			channelId = simple.channelId,
			target = nil,
			bnetID = nil,
			label = simple.label,
			remainder = afterCmd,
			isReply = false,
			isViewOnly = simple.isViewOnly == true,
		}
	end

	if REPLY_COMMANDS[cmd] then
		return buildReplyResult(cmd, afterCmd, context, isSecretFn)
	end

	if WHISPER_COMMANDS[cmd] then
		local function findCandidateMatch(targetStr)
			local cands = type(context) == "table" and context.candidates or nil
			if not cands or checkSecret(isSecretFn, cands) or type(cands) ~= "table" then
				return nil, false
			end
			if ns and ns.AutoComplete and ns.AutoComplete.FindExactTarget then
				return ns.AutoComplete.FindExactTarget(cands, targetStr, isSecretFn)
			end
			local lowerTarget = string_lower(targetStr)
			local prefix = lowerTarget .. " "
			local best, hasLonger = nil, false
			for _, c in ipairs(cands) do
				if not checkSecret(isSecretFn, c) and type(c) == "table"
					and not checkSecret(isSecretFn, c.name) and type(c.name) == "string"
				then
					local ln = string_lower(c.name)
					if ln == lowerTarget and not best then
						best = c
					end
					if string_sub(ln, 1, #prefix) == prefix then
						hasLonger = true
					end
				end
			end
			return best, hasLonger
		end

		local function buildCandidateWhisper(cand, fallbackTarget, rem)
			if cand and cand.chatType == "BN_WHISPER" and cand.bnetID ~= nil then
				local disp = cand.displayName or cand.name or fallbackTarget
				return {
					command = "/" .. cmd,
					chatType = "BN_WHISPER",
					channelId = "BN:" .. tostring(cand.bnetID),
					target = disp,
					bnetID = cand.bnetID,
					label = disp .. " (BN)",
					remainder = rem,
					isReply = false,
				}
			end
			local finalTarget = (cand and cand.name) or fallbackTarget
			return {
				command = "/" .. cmd,
				chatType = "WHISPER",
				channelId = "WHISPER:" .. finalTarget,
				target = finalTarget,
				bnetID = nil,
				label = "Whisper: " .. finalTarget,
				remainder = rem,
				isReply = false,
			}
		end

		-- 1. Quoted target: /w "Any Name" message
		local quotedTarget, quotedRest = string_match(afterCmd, '^"([^"]+)"%s+(.*)$')
		if quotedTarget and quotedTarget ~= "" then
			local exactQ = findCandidateMatch(quotedTarget)
			return buildCandidateWhisper(exactQ, quotedTarget, quotedRest)
		end

		-- Extract first word + trailing whitespace
		local word1, afterWord1 = string_match(afterCmd, "^(%S+)%s+(.*)$")
		if not word1 then
			return nil
		end

		-- 2. Single-word Name-Realm (e.g. /w Thrall-Stormrage Need a port?)
		if string_find(word1, "-", 1, true) then
			local exactHyphen = findCandidateMatch(word1)
			return buildCandidateWhisper(exactHyphen, word1, afterWord1)
		end

		-- 3. Known exact single-word candidate with NO longer multi-word prefix (e.g. BNet "Jaina")
		local exact1, hasLonger1 = findCandidateMatch(word1)
		if exact1 and not hasLonger1 then
			return buildCandidateWhisper(exact1, word1, afterWord1)
		end

		-- 4. Two-word WoW: Forever name (`First Last` or `First Last-Realm`) followed by space
		local fullTarget, remainder = string_match(afterCmd, "^(%S+%s+%S+)%s+(.*)$")
		if fullTarget then
			local exact2 = findCandidateMatch(fullTarget)
			return buildCandidateWhisper(exact2, fullTarget, remainder)
		end

		-- 5. Single word + space with no second word yet: wait for Surname (WoW: Forever) or autocomplete selection
		return nil
	end

	return nil
end

function SlashParser:ParseText(text, context)
	return parseImpl(text, context, self.isSecretFn)
end

function SlashParser.Parse(first, second, third)
	if not checkSecret(nil, first) and type(first) == "table" and getmetatable(first) == SlashParser then
		return parseImpl(second, third, first.isSecretFn)
	end
	return parseImpl(first, second, third)
end

ns.SlashParser = SlashParser
return SlashParser
