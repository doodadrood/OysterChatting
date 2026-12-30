-- Offline unit tests for OysterChat Core modules (Lua 5.1 / LuaJIT)
-- Run with: luajit tests/test_core.lua

local passed = 0
local failed = 0
local failures = {}

local function assertEqual(actual, expected, msg)
	if actual ~= expected then
		error(string.format("%s (expected %s, got %s)", msg or "assertEqual failed", tostring(expected), tostring(actual)), 2)
	end
end

local function assertTrue(val, msg)
	if not val then
		error(msg or "expected truthy value", 2)
	end
end

local function assertFalse(val, msg)
	if val then
		error(msg or "expected falsy value", 2)
	end
end

local function assertNil(val, msg)
	if val ~= nil then
		error(string.format("%s (expected nil, got %s)", msg or "assertNil failed", tostring(val)), 2)
	end
end

local function assertNotNil(val, msg)
	if val == nil then
		error(msg or "expected non-nil value", 2)
	end
end

local function runTest(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed = passed + 1
		print(string.format("PASS  %s", name))
	else
		failed = failed + 1
		local line = string.format("FAIL  %s: %s", name, tostring(err))
		print(line)
		table.insert(failures, line)
	end
end

local function loadCoreModules()
	local before = {}
	for k in pairs(_G) do
		before[k] = true
	end

	local ns = {}
	local files = {
		"Core/History.lua",
		"Core/Reactions.lua",
		"Core/Router.lua",
		"Core/ChannelOrganizer.lua",
		"Core/SlashParser.lua",
		"Core/KeywordMatcher.lua",
		"Core/AutoComplete.lua",
	}
	for _, path in ipairs(files) do
		local chunk, err = loadfile(path)
		assertNotNil(chunk, "failed to load " .. path .. ": " .. tostring(err))
		chunk("OysterChat", ns)
	end

	local leaked = {}
	for k in pairs(_G) do
		if not before[k] then
			table.insert(leaked, tostring(k))
		end
	end
	return ns, leaked
end

-- Helper to build a Midnight-like secret value proxy that explodes if indexed/iterated/stringified
local function makeSecretProxy(label)
	local proxy = {}
	setmetatable(proxy, {
		__index = function() error("secret value indexed: " .. tostring(label)) end,
		__newindex = function() error("secret value mutated: " .. tostring(label)) end,
		__tostring = function() error("secret value converted to string: " .. tostring(label)) end,
		__len = function() error("secret value length taken: " .. tostring(label)) end,
		__concat = function() error("secret value concatenated: " .. tostring(label)) end,
	})
	return proxy
end

local function withGlobalSecretMock(isSecretImpl, fn)
	local prev = _G.issecretvalue
	_G.issecretvalue = isSecretImpl
	local ok, err = pcall(fn)
	_G.issecretvalue = prev
	if not ok then
		error(err, 2)
	end
end

-- Load modules once to test namespace hygiene & get module tables
local ns, leakedGlobals = loadCoreModules()
local History = ns.History
local Router = ns.Router
local ChannelOrganizer = ns.ChannelOrganizer
local SlashParser = ns.SlashParser
local KeywordMatcher = ns.KeywordMatcher
local AutoComplete = ns.AutoComplete

--------------------------------------------------------------------------------
-- 1. Namespace Hygiene
--------------------------------------------------------------------------------
runTest("Core modules load cleanly with zero global pollution", function()
	assertEqual(#leakedGlobals, 0, "unexpected globals leaked: " .. table.concat(leakedGlobals, ", "))
	assertNotNil(History, "ns.History missing")
	assertNotNil(Router, "ns.Router missing")
	assertNotNil(ChannelOrganizer, "ns.ChannelOrganizer missing")
	assertNotNil(SlashParser, "ns.SlashParser missing")
	assertNotNil(KeywordMatcher, "ns.KeywordMatcher missing")
	assertNotNil(AutoComplete, "ns.AutoComplete missing")
end)

--------------------------------------------------------------------------------
-- 2. Core/History.lua Tests
--------------------------------------------------------------------------------
runTest("History: basic Add, Get, Count, chronological order", function()
	local h = History.New()
	assertTrue(h:Add("GUILD", { ts = 100, author = "Tankbro", text = "Anyone up for Strat?" }))
	assertTrue(h:Add("GUILD", { ts = 101, author = "Healer", text = "I can heal!" }))
	assertEqual(h:Count("GUILD"), 2, "guild count")

	local rows = h:Get("GUILD")
	assertEqual(#rows, 2, "returned row count")
	assertEqual(rows[1].author, "Tankbro", "oldest first")
	assertEqual(rows[1].text, "Anyone up for Strat?", "first message text")
	assertEqual(rows[2].author, "Healer", "newest second")
end)

runTest("History: ring buffer evicts oldest beyond 50 messages", function()
	local backing = {}
	local h = History.New({ storage = backing })
	for i = 1, 60 do
		assertTrue(h:Add("GUILD", { ts = i, author = "Player" .. i, text = "msg " .. i }))
	end
	assertEqual(h:Count("GUILD"), 50, "ring buffer capped at 50")
	assertEqual(#backing["GUILD"], 50, "backing storage capped at 50")
	local rows = h:Get("GUILD")
	assertEqual(rows[1].text, "msg 11", "oldest remaining should be #11")
	assertEqual(rows[50].text, "msg 60", "newest remaining should be #60")
end)

runTest("History: custom limit and SetMaxPerChannel trimming", function()
	local h = History.New({ maxPerChannel = 5 })
	for i = 1, 8 do
		h:Add("PARTY", { ts = i, author = "A", text = "p" .. i })
	end
	assertEqual(h:Count("PARTY"), 5, "custom cap 5")
	assertEqual(h:Get("PARTY")[1].text, "p4", "oldest is p4")

	assertTrue(h:SetMaxPerChannel(3), "SetMaxPerChannel(3)")
	assertEqual(h:Count("PARTY"), 3, "trimmed to 3")
	assertEqual(h:Get("PARTY")[1].text, "p6", "oldest after trim is p6")
	assertEqual(h:Get("PARTY")[3].text, "p8", "newest after trim is p8")
	assertFalse(h:SetMaxPerChannel(0), "reject invalid limit 0")
	assertFalse(h:SetMaxPerChannel(-2), "reject negative limit")
end)

runTest("History: multi-channel isolation, defensive copy, Clear and ClearAll", function()
	local backing = {}
	local h = History.New({ storage = backing })
	h:Add("GUILD", { ts = 1, author = "A", text = "g1", color = { r = 0.25, g = 1.0, b = 0.25 } })
	h:Add("WHISPER:Thrall", { ts = 2, author = "Thrall", text = "Lok'tar" })

	assertEqual(h:Count("GUILD"), 1)
	assertEqual(h:Count("WHISPER:Thrall"), 1)

	local copy = h:Get("GUILD")
	copy[1].text = "MUTATED"
	copy[1].color.r = 0
	assertEqual(h:Get("GUILD")[1].text, "g1", "Get returns defensive copy")
	assertEqual(h:Get("GUILD")[1].color.r, 0.25, "Get copies nested color table")

	local channels = h:GetChannels()
	assertEqual(#channels, 2, "two active channels")

	h:Clear("GUILD")
	assertEqual(h:Count("GUILD"), 0, "guild cleared")
	assertEqual(h:Count("WHISPER:Thrall"), 1, "whisper untouched")

	h:ClearAll()
	assertEqual(h:Count("WHISPER:Thrall"), 0, "all cleared")
	assertEqual(backing["WHISPER:Thrall"], nil, "backing table cleared in-place")
end)

runTest("History: GetMerged merges chronologically and respects limit", function()
	local h = History.New()
	h:Add("GUILD", { ts = 10, author = "G1", text = "first" })
	h:Add("SAY", { ts = 20, author = "S1", text = "second" })
	h:Add("PARTY", { ts = 15, author = "P1", text = "middle" })
	h:Add("GUILD", { ts = 30, author = "G2", text = "fourth" })

	local merged = h:GetMerged({ "GUILD", "PARTY", "SAY" }, 3)
	assertEqual(#merged, 3, "merged limited to 3")
	assertEqual(merged[1].text, "middle")
	assertEqual(merged[2].text, "second")
	assertEqual(merged[3].text, "fourth")
end)

runTest("History: silently skips secret text, author, channelId, and bnetID", function()
	local secretString = "__SECRET_PAYLOAD__"
	local secretProxy = makeSecretProxy("history")
	local isSecret = function(v)
		return v == secretString or v == secretProxy
	end

	local h = History.New({ isSecretFn = isSecret })
	assertFalse(h:Add("GUILD", { ts = 1, author = "Bob", text = secretString }), "skip secret string text")
	assertFalse(h:Add("GUILD", { ts = 2, author = secretString, text = "Hello" }), "skip secret string author")
	assertFalse(h:Add("GUILD", { ts = 3, author = "Bob", text = secretProxy }), "skip secret proxy text")
	assertFalse(h:Add("GUILD", { ts = 4, author = secretProxy, text = "Hello" }), "skip secret proxy author")
	assertFalse(h:Add(secretString, { ts = 5, author = "Bob", text = "Hello" }), "skip secret channelId")
	assertFalse(h:Add("BN:123", { ts = 6, author = "Jaina", text = "Hi", bnetID = secretString }), "skip secret bnetID")
	assertEqual(h:Count("GUILD"), 0, "no secret rows leaked into GUILD")
	assertEqual(h:Count("BN:123"), 0, "no secret rows leaked into BN:123")

	-- Also verify global _G.issecretvalue fallback when isSecretFn is omitted
	withGlobalSecretMock(isSecret, function()
		local hGlobal = History.New()
		assertFalse(hGlobal:Add("GUILD", { ts = 10, author = "Bob", text = secretString }), "global issecretvalue blocks secret text")
		assertTrue(hGlobal:Add("GUILD", { ts = 11, author = "Bob", text = "Clean message" }), "non-secret message still saved")
		assertEqual(hGlobal:Count("GUILD"), 1)
	end)
end)

--------------------------------------------------------------------------------
-- 3. Core/Router.lua Tests
--------------------------------------------------------------------------------
runTest("Router: routes all 15 specified WoW chat events accurately", function()
	local r = Router.New({ playerRealm = "Stormrage" })

	local socialCases = {
		{ event = "CHAT_MSG_GUILD", channelId = "GUILD", sidebarId = "GUILD" },
		{ event = "CHAT_MSG_PARTY", channelId = "PARTY", sidebarId = "PARTY_RAID" },
		{ event = "CHAT_MSG_RAID", channelId = "RAID", sidebarId = "PARTY_RAID" },
		{ event = "CHAT_MSG_SAY", channelId = "SAY", sidebarId = "SAY_YELL" },
		{ event = "CHAT_MSG_YELL", channelId = "YELL", sidebarId = "SAY_YELL" },
	}
	for _, c in ipairs(socialCases) do
		local res = r:Route(c.event)
		assertNotNil(res, c.event)
		assertEqual(res.kind, "SOCIAL", c.event .. " kind")
		assertEqual(res.channelId, c.channelId, c.event .. " channelId")
		assertEqual(res.sidebarId, c.sidebarId, c.event .. " sidebarId")
		assertTrue(res.includeInHome, c.event .. " includeInHome")
		assertEqual(res.targets[1], c.channelId)
		assertEqual(res.targets[2], "HOME")
	end

	-- Whispers (same-realm normalization + cross-realm preservation)
	local wIn = r:Route("CHAT_MSG_WHISPER", { author = "Thrall-Stormrage" })
	assertEqual(wIn.kind, "DM")
	assertEqual(wIn.direction, "IN")
	assertEqual(wIn.author, "Thrall")
	assertEqual(wIn.channelId, "WHISPER:Thrall")
	assertFalse(wIn.includeInHome)

	local wOut = r:Route("CHAT_MSG_WHISPER_INFORM", { author = "Sylvanas-Area52" })
	assertEqual(wOut.kind, "DM")
	assertEqual(wOut.direction, "OUT")
	assertEqual(wOut.channelId, "WHISPER:Sylvanas-Area52")

	-- Battle.net whispers
	local bnIn = r:Route("CHAT_MSG_BN_WHISPER", { bnetID = 42, author = "Jaina" })
	assertEqual(bnIn.kind, "DM")
	assertTrue(bnIn.isBNet)
	assertEqual(bnIn.direction, "IN")
	assertEqual(bnIn.channelId, "BN:42")

	local bnOut = r:Route("CHAT_MSG_BN_WHISPER_INFORM", { bnetID = 42, author = "Jaina" })
	assertEqual(bnOut.direction, "OUT")
	assertEqual(bnOut.channelId, "BN:42")

	-- World / Trade channel
	local world = r:Route("CHAT_MSG_CHANNEL", { channelName = "2. Trade - City" })
	assertEqual(world.kind, "WORLD")
	assertEqual(world.channelId, "WORLD")
	assertEqual(world.worldCategory, "TRADE")

	-- Utility events
	local utilEvents = {
		"CHAT_MSG_LOOT",
		"CHAT_MSG_COMBAT_XP_GAIN",
		"CHAT_MSG_MONEY",
		"CHAT_MSG_SKILL",
		"CHAT_MSG_SYSTEM",
	}
	for _, ev in ipairs(utilEvents) do
		local u = r:Route(ev)
		assertNotNil(u, ev)
		assertEqual(u.kind, "UTILITY", ev)
		assertEqual(u.channelId, "UTILITY", ev)
		assertFalse(u.includeInHome, ev)
	end

	assertNil(r:Route("UNKNOWN_EVENT"), "unknown event returns nil")
end)

runTest("Router: Home quick-strip toggles exclude from Home while keeping individual channel", function()
	local r = Router.New()
	assertTrue(r:ToggleQuickStrip("G"), "toggle G on (excluded)")
	assertTrue(r:IsQuickStripExcluded("G"))

	local guildRoute = r:Route("CHAT_MSG_GUILD")
	assertEqual(guildRoute.channelId, "GUILD")
	assertFalse(guildRoute.includeInHome, "GUILD excluded from Home")
	assertTrue(guildRoute.strippedFromHome, "marked as strippedFromHome")
	assertEqual(#guildRoute.targets, 1, "only individual GUILD target")
	assertEqual(guildRoute.targets[1], "GUILD")

	local partyRoute = r:Route("CHAT_MSG_PARTY")
	assertTrue(partyRoute.includeInHome, "PARTY still included in Home")
	assertEqual(#partyRoute.targets, 2)

	-- [S] quick-strip excludes both SAY and YELL
	assertTrue(r:ToggleQuickStrip("S"))
	assertFalse(r:Route("CHAT_MSG_SAY").includeInHome, "SAY excluded via [S]")
	assertFalse(r:Route("CHAT_MSG_YELL").includeInHome, "YELL excluded via [S]")

	local active = r:GetActiveHomeChannels()
	assertEqual(#active, 2, "only PARTY and RAID active")
	assertEqual(active[1], "PARTY")
	assertEqual(active[2], "RAID")

	-- Toggle G back off
	assertFalse(r:ToggleQuickStrip("G"))
	assertTrue(r:Route("CHAT_MSG_GUILD").includeInHome, "GUILD restored to Home")
end)

runTest("Router: handles secret whisper author, bnetID, and channelName safely", function()
	local secretAuthor = makeSecretProxy("author")
	local secretBNet = makeSecretProxy("bnetID")
	local secretChannel = makeSecretProxy("channelName")
	local isSecret = function(v)
		return v == secretAuthor or v == secretBNet or v == secretChannel
	end

	local r = Router.New({ isSecretFn = isSecret })

	local w = r:Route("CHAT_MSG_WHISPER", { author = secretAuthor })
	assertNotNil(w)
	assertEqual(w.channelId, "WHISPER:SECRET")
	assertTrue(w.isSecretAuthor)

	local bn = r:Route("CHAT_MSG_BN_WHISPER", { bnetID = secretBNet, author = secretAuthor })
	assertNotNil(bn)
	assertEqual(bn.channelId, "BN:SECRET")
	assertTrue(bn.isSecretAuthor)

	local ch = r:Route("CHAT_MSG_CHANNEL", { channelName = secretChannel })
	assertNotNil(ch)
	assertEqual(ch.channelId, "WORLD")
	assertNil(ch.channelName)
end)

--------------------------------------------------------------------------------
-- 4. Core/SlashParser.lua Tests
--------------------------------------------------------------------------------
runTest("SlashParser: parses channel overrides and preserves remainder text", function()
	local p = SlashParser.New()

	local g = p:Parse("/g hello guildies")
	assertNotNil(g)
	assertEqual(g.chatType, "GUILD")
	assertEqual(g.channelId, "GUILD")
	assertEqual(g.remainder, "hello guildies")

	local party = p:Parse("/P   ready?")
	assertEqual(party.chatType, "PARTY")
	assertEqual(party.remainder, "ready?")

	local ra = p:Parse("/ra pull in 5")
	assertEqual(ra.chatType, "RAID")
	assertEqual(ra.remainder, "pull in 5")

	local rw = p:Parse("/rw Stack on skull")
	assertEqual(rw.chatType, "RAID_WARNING")
	assertEqual(rw.channelId, "RAID")
	assertEqual(rw.remainder, "Stack on skull")

	local s = p:Parse("/s local")
	assertEqual(s.chatType, "SAY")
	assertEqual(s.remainder, "local")

	local y = p:Parse("/y FOR THE HORDE")
	assertEqual(y.chatType, "YELL")
	assertEqual(y.remainder, "FOR THE HORDE")

	local w = p:Parse("/w Thrall-Stormrage Need a port?")
	assertNotNil(w)
	assertEqual(w.chatType, "WHISPER")
	assertEqual(w.target, "Thrall-Stormrage")
	assertEqual(w.channelId, "WHISPER:Thrall-Stormrage")
	assertEqual(w.remainder, "Need a port?")
end)

runTest("SlashParser: /r resolves lastReply for Whisper and Battle.net", function()
	local p = SlashParser.New()

	local rWhisper = p:Parse("/r omw", {
		lastReply = { chatType = "WHISPER", target = "Thrall" },
	})
	assertTrue(rWhisper.isReply)
	assertEqual(rWhisper.chatType, "WHISPER")
	assertEqual(rWhisper.target, "Thrall")
	assertEqual(rWhisper.channelId, "WHISPER:Thrall")
	assertEqual(rWhisper.remainder, "omw")

	local rBNet = p:Parse("/r sounds good", {
		lastReply = { chatType = "BN_WHISPER", target = "Jaina", bnetID = 99 },
	})
	assertTrue(rBNet.isReply)
	assertEqual(rBNet.chatType, "BN_WHISPER")
	assertEqual(rBNet.bnetID, 99)
	assertEqual(rBNet.channelId, "BN:99")
	assertEqual(rBNet.remainder, "sounds good")

	local rEmpty = p:Parse("/r ")
	assertTrue(rEmpty.isReply)
	assertEqual(rEmpty.chatType, "REPLY")
	assertNil(rEmpty.channelId)
end)

runTest("SlashParser: ignores incomplete commands, normal text, and Blizzard commands", function()
	assertNil(SlashParser.Parse("/g"), "/g without space")
	assertNil(SlashParser.Parse("/ra"), "/ra without space")
	assertNil(SlashParser.Parse("/r"), "/r without space")
	assertNil(SlashParser.Parse("/w"), "/w without target")
	assertNil(SlashParser.Parse("/w Thrall"), "/w Name without trailing space")
	assertNil(SlashParser.Parse("/reload"), "Blizzard /reload")
	assertNil(SlashParser.Parse("/who Thrall"), "Blizzard /who")
	assertNil(SlashParser.Parse("/roll 100"), "Blizzard /roll")
	assertNil(SlashParser.Parse("/invite Bob"), "Blizzard /invite")
	assertNil(SlashParser.Parse("/oyster show"), "Addon /oyster")
	assertNil(SlashParser.Parse("hello /g world"), "slash not at start")
end)

runTest("SlashParser: skips string operations on secret input", function()
	local secretInput = makeSecretProxy("slash")
	local p = SlashParser.New({
		isSecretFn = function(v) return v == secretInput end,
	})
	assertNil(p:Parse(secretInput), "secret proxy returns nil safely")

	withGlobalSecretMock(function(v) return v == "/g secret" end, function()
		assertNil(SlashParser.Parse("/g secret"), "global issecretvalue blocks string parsing")
	end)
end)

--------------------------------------------------------------------------------
-- 5. Core/KeywordMatcher.lua Tests
--------------------------------------------------------------------------------
runTest("KeywordMatcher: case-insensitive keywords, magic chars, and toggle", function()
	local km = KeywordMatcher.New({
		keywords = { "strat", "Enchant", "+15", "100%", "[Scholo]", "  " },
	})

	local hit, kw = km:MatchKeyword("LFM Tank for STRAT live!")
	assertTrue(hit)
	assertEqual(kw, "strat")

	local hit2, kw2 = km:MatchKeyword("LF blacksmith for +15 agi")
	assertTrue(hit2)
	assertEqual(kw2, "+15")

	local hit3, kw3 = km:MatchKeyword("Need [scholo] key run 100% legit")
	assertTrue(hit3)
	assertEqual(kw3, "100%")

	local hit4, kw4 = km:MatchKeyword("WTB ENCHANT crusader")
	assertTrue(hit4)
	assertEqual(kw4, "Enchant")

	assertFalse(km:MatchKeyword("WTS Copper Ore"))

	km:SetEnabled(false)
	assertFalse(km:MatchKeyword("LFM Strat"), "disabled matcher returns false")
end)

runTest("KeywordMatcher: word-boundary mention matching", function()
	local km = KeywordMatcher.New({
		keywords = { "strat" },
		mentions = { "Pulleda", "Al" },
		enabled = false, -- Mentions remain active even when keyword watcher is toggled off
	})

	local hit1, m1 = km:MatchMention("Hey pulleda, need a spot?")
	assertTrue(hit1)
	assertEqual(m1, "Pulleda")

	local hit2, m2 = km:MatchMention("@Pulleda!")
	assertTrue(hit2)
	assertEqual(m2, "Pulleda")

	assertFalse(km:MatchMention("Selling alchemy flasks and always online"), "'Al' should not match 'alchemy' or 'always'")

	local hit3, m3 = km:MatchMention("Hey Al, ready?")
	assertTrue(hit3)
	assertEqual(m3, "Al")
end)

runTest("KeywordMatcher: live search filter handles plain text and whitespace", function()
	local km = KeywordMatcher.New()
	assertTrue(km:MatchesFilter("LFM Stratholme UD", ""), "empty query matches all non-secret lines")
	assertTrue(km:MatchesFilter("LFM Stratholme UD", "   "), "whitespace query matches all non-secret lines")
	assertTrue(km:MatchesFilter("LFM Stratholme UD", "STRAT"))
	assertFalse(km:MatchesFilter("LFM Stratholme UD", "Scholo"))
end)

runTest("KeywordMatcher: secret values return false with zero string calls", function()
	local secretProxy = makeSecretProxy("kw")
	local secretStr = "__SECRET_CHAT_LINE__"

	local origLower = string.lower
	local origFind = string.find
	local origMatch = string.match
	local stringCalls = 0

	string.lower = function(...)
		stringCalls = stringCalls + 1
		return origLower(...)
	end
	string.find = function(...)
		stringCalls = stringCalls + 1
		return origFind(...)
	end
	string.match = function(...)
		stringCalls = stringCalls + 1
		return origMatch(...)
	end

	-- Reload KeywordMatcher inside the spy so cached string.* locals are also spied
	local ok, err = pcall(function()
		local spyNs = {}
		local chunk, loadErr = loadfile("Core/KeywordMatcher.lua")
		assertNotNil(chunk, loadErr)
		local SpiedKM = chunk("OysterChat", spyNs)

		local spyMatcher = SpiedKM.New({
			keywords = { "strat" },
			mentions = { "Pulleda" },
			isSecretFn = function(v)
				return v == secretProxy or v == secretStr
			end,
		})
		-- Reset counter after constructor compiled keywords/mentions
		stringCalls = 0

		assertFalse(spyMatcher:MatchKeyword(secretProxy), "MatchKeyword secret proxy")
		assertFalse(spyMatcher:MatchKeyword(secretStr), "MatchKeyword secret string")
		assertFalse(spyMatcher:MatchMention(secretProxy), "MatchMention secret proxy")
		assertFalse(spyMatcher:MatchMention(secretStr), "MatchMention secret string")
		assertFalse(spyMatcher:MatchesFilter(secretProxy, "strat"), "MatchesFilter secret text proxy")
		assertFalse(spyMatcher:MatchesFilter(secretStr, "strat"), "MatchesFilter secret text string")
		assertFalse(spyMatcher:MatchesFilter("LFM Strat", secretStr), "MatchesFilter secret query")
		assertEqual(stringCalls, 0, "zero string operations should be called on secret values")

		withGlobalSecretMock(function(v) return v == secretStr end, function()
			stringCalls = 0
			local hit = SpiedKM.MatchesAnyKeyword(secretStr, { "strat" })
			assertFalse(hit, "static MatchesAnyKeyword secret string")
			local mhit = SpiedKM.MatchesAnyMention(secretStr, { "Pulleda" })
			assertFalse(mhit, "static MatchesAnyMention secret string")
			-- Compiling { "strat" } and { "Pulleda" } does string_match/string_lower on the config terms,
			-- so verify MatchKeyword/MatchMention directly on a pre-built global-secret matcher as well:
			local gm = SpiedKM.New({ keywords = { "strat" }, mentions = { "Pulleda" } })
			stringCalls = 0
			assertFalse(gm:MatchKeyword(secretStr), "global MatchKeyword secret string")
			assertFalse(gm:MatchMention(secretStr), "global MatchMention secret string")
			assertEqual(stringCalls, 0, "zero string operations on global secret values")
		end)
	end)

	string.lower = origLower
	string.find = origFind
	string.match = origMatch

	if not ok then
		error(err, 2)
	end
end)

--------------------------------------------------------------------------------
-- 6. Phase 3 Core Refinements Tests
--------------------------------------------------------------------------------
runTest("Router: classifies General, Trade, Trade (Services), and LFG channels accurately", function()
	local r = Router.New()
	local services = r:Route("CHAT_MSG_CHANNEL", { channelName = "4. Trade (Services) - City" })
	assertEqual(services.worldCategory, "SERVICES", "Services must precede Trade")

	local trade = r:Route("CHAT_MSG_CHANNEL", { channelName = "2. Trade - Stormwind City" })
	assertEqual(trade.worldCategory, "TRADE")

	local general = r:Route("CHAT_MSG_CHANNEL", { channelName = "1. General - Elwynn Forest" })
	assertEqual(general.worldCategory, "GENERAL")

	local lfg = r:Route("CHAT_MSG_CHANNEL", { channelName = "LookingForGroup" })
	assertEqual(lfg.worldCategory, "LFG")
end)

runTest("SlashParser: parses numbered channel overrides (/1, /2) only after space", function()
	local p = SlashParser.New()
	assertNil(p:Parse("/2"), "/2 without trailing space should not trigger")
	assertNil(p:Parse("/10"), "/10 without trailing space should not trigger")

	local ch1 = p:Parse("/1 LFM Hogger")
	assertNotNil(ch1)
	assertEqual(ch1.chatType, "CHANNEL")
	assertEqual(ch1.channelId, "WORLD")
	assertEqual(ch1.target, 1)
	assertEqual(ch1.label, "Channel 1")
	assertEqual(ch1.remainder, "LFM Hogger")

	local ch2 = p:Parse("/2 WTS Enchant")
	assertNotNil(ch2)
	assertEqual(ch2.chatType, "CHANNEL")
	assertEqual(ch2.target, 2)
	assertEqual(ch2.remainder, "WTS Enchant")
end)

runTest("KeywordMatcher: MatchesEntry and FilterEntries search text, author, channel, and guard secrets", function()
	local secretProxy = makeSecretProxy("entry")
	local secretStr = "__SECRET_WORLD_MSG__"

	local origLower = string.lower
	local origFind = string.find
	local origMatch = string.match
	local stringCalls = 0

	string.lower = function(...)
		stringCalls = stringCalls + 1
		return origLower(...)
	end
	string.find = function(...)
		stringCalls = stringCalls + 1
		return origFind(...)
	end
	string.match = function(...)
		stringCalls = stringCalls + 1
		return origMatch(...)
	end

	local ok, err = pcall(function()
		local spyNs = {}
		local chunk, loadErr = loadfile("Core/KeywordMatcher.lua")
		assertNotNil(chunk, loadErr)
		local SpiedKM = chunk("OysterChat", spyNs)

		local km = SpiedKM.New({
			enabled = false, -- Live manual search still works when background keyword watcher is disabled
			isSecretFn = function(v)
				return v == secretProxy or v == secretStr
			end,
		})

		local entries = {
			{ author = "Tankbro", text = "LFM Strat UD need heals", channelName = "LookingForGroup", sourceChannel = "LFG" },
			{ author = "Magegirl", text = "WTS portals +15g", channelName = "2. Trade - City", sourceChannel = "TRADE" },
			{ author = "Enchanter", text = "Free +15 agi tips welcome", channelName = "Trade (Services) - City", sourceChannel = "SERVICES" },
			{ author = "Shady", text = secretProxy, channelName = "General", sourceChannel = "GENERAL" },
			{ author = secretStr, text = "Hello world", channelName = "General", sourceChannel = "GENERAL" },
		}

		local allSafe = km:FilterEntries(entries, "")
		assertEqual(#allSafe, 3, "empty query returns only the 3 non-secret entries")

		local byText = km:FilterEntries(entries, "+15")
		assertEqual(#byText, 2, "matches magic +15 in text")

		local byAuthor = km:FilterEntries(entries, "tankbro")
		assertEqual(#byAuthor, 1, "matches author case-insensitively")
		assertEqual(byAuthor[1].author, "Tankbro")

		local byChannel = km:FilterEntries(entries, "services")
		assertEqual(#byChannel, 1, "matches channelName/sourceChannel")
		assertEqual(byChannel[1].author, "Enchanter")

		-- Verify secret entries and secret queries trigger zero string operations
		stringCalls = 0
		assertFalse(km:MatchesEntry({ author = "A", text = secretProxy }, "strat"))
		assertFalse(km:MatchesEntry({ author = "A", text = secretStr }, "strat"))
		assertFalse(km:MatchesEntry({ author = secretStr, text = "strat" }, "strat"))
		assertFalse(km:MatchesEntry(secretProxy, "strat"))
		assertFalse(km:MatchesEntry(entries[1], secretStr))
		assertEqual(#km:FilterEntries(entries, secretStr), 0)
		assertEqual(#km:FilterEntries(secretProxy, "strat"), 0)
		assertEqual(stringCalls, 0, "zero string operations on secret entry or secret query")
	end)

	string.lower = origLower
	string.find = origFind
	string.match = origMatch

	if not ok then
		error(err, 2)
	end
end)

--------------------------------------------------------------------------------
-- 7. Phase 4 Config & Toast Combat Safety Tests
--------------------------------------------------------------------------------
runTest("Config: ParseCommand and ParseCommaList handle normal and secret inputs", function()
	local cfgNs = {}
	local cfgChunk, cfgErr = loadfile("Config.lua")
	assertNotNil(cfgChunk, cfgErr)
	cfgChunk("OysterChat", cfgNs)
	local Config = cfgNs.Config
	assertNotNil(Config, "ns.Config missing")

	local c1 = Config.ParseCommand("show")
	assertEqual(c1.action, "show")
	assertEqual(c1.rest, "")

	local c2 = Config.ParseCommand("  KEYWORDS   add   strat  ")
	assertEqual(c2.action, "keywords")
	assertEqual(c2.rest, "add   strat")

	local c3 = Config.ParseCommand("")
	assertEqual(c3.action, "help")

	local secretProxy = makeSecretProxy("cmd")
	local isSecret = function(v) return v == secretProxy end
	local cSecret = Config.ParseCommand(secretProxy, isSecret)
	assertEqual(cSecret.action, "help")

	local list = Config.ParseCommaList(" strat , Enchant , STRAT , , +15 , enchant ", isSecret)
	assertEqual(#list, 3, "deduplicated case-insensitively")
	assertEqual(list[1], "strat")
	assertEqual(list[2], "Enchant")
	assertEqual(list[3], "+15")

	local secretList = Config.ParseCommaList(secretProxy, isSecret)
	assertEqual(#secretList, 0, "secret list input returns empty")
end)

runTest("Config: StripWoWEscapes and BuildCopyText produce clean copyable text and skip secrets", function()
	local cfgNs = {}
	local cfgChunk, cfgErr = loadfile("Config.lua")
	assertNotNil(cfgChunk, cfgErr)
	cfgChunk("OysterChat", cfgNs)
	local Config = cfgNs.Config

	local secretProxy = makeSecretProxy("copy")
	local isSecret = function(v) return v == secretProxy end

	local stripped = Config.StripWoWEscapes(
		"|TInterface\\Icons\\INV_Misc_Shell_03:12:12|t |cff0070dd|Hitem:5758::::::::60:::::|h[Thorium Lockbox]|h|r and |Hplayer:Kess|h[Kess]|h",
		isSecret
	)
	assertEqual(stripped, " [Thorium Lockbox] and [Kess]", "strips textures/colors while keeping link labels")
	assertEqual(Config.StripWoWEscapes(secretProxy, isSecret), "", "secret string returns empty safely")

	local entries = {
		{ author = "Tankbro", text = "Need |cff1eff00|Hitem:1234|h[Strat Key]|h|r", event = "CHAT_MSG_GUILD" },
		{ author = "Shady", text = secretProxy, event = "CHAT_MSG_GUILD" },
		{ author = "Dealer", text = "WTS Portals", event = "CHAT_MSG_CHANNEL", sourceChannel = "TRADE" },
	}
	local copyText = Config.BuildCopyText(entries, isSecret)
	assertEqual(copyText, "[G] Tankbro: Need [Strat Key]\n[Trade] Dealer: WTS Portals")
end)

runTest("UI/Toast: enforces click-through during combat and handles secret payloads", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedCTimer = _G.C_Timer

	local inCombat = false
	local framesByName = {}

	local function makeMockFrame(frameType, name)
		local scripts = {}
		local f = {
			frameType = frameType,
			name = name,
			shown = false,
			mouseEnabled = true,
			alpha = 1,
			scripts = scripts,
			textValue = "",
		}
		function f:SetSize() end
		function f:SetMovable() end
		function f:SetClampedToScreen() end
		function f:SetFrameStrata() end
		function f:SetBackdrop() end
		function f:SetBackdropColor() end
		function f:SetBackdropBorderColor() end
		function f:RegisterForDrag() end
		function f:RegisterForClicks() end
		function f:ClearAllPoints() end
		function f:SetPoint() end
		function f:StartMoving() end
		function f:StopMovingOrSizing() end
		function f:SetAlpha(a) self.alpha = a end
		function f:Show() self.shown = true end
		function f:Hide() self.shown = false end
		function f:IsShown() return self.shown end
		function f:EnableMouse(flag) self.mouseEnabled = flag and true or false end
		function f:SetScript(ev, fn) scripts[ev] = fn end
		function f:Click(btn)
			if not self.mouseEnabled then
				return
			end
			if scripts.OnClick then
				scripts.OnClick(self, btn or "LeftButton")
			end
		end
		function f:CreateTexture()
			return {
				SetWidth = function() end,
				SetSize = function() end,
				SetPoint = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetColorTexture = function() end,
			}
		end
		function f:CreateFontString()
			local fs = { text = "" }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetJustifyV() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			return fs
		end
		function f:CreateAnimationGroup()
			local ag = { playing = false, onFinished = nil }
			function ag:CreateAnimation()
				return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end }
			end
			function ag:SetScript(ev, fn)
				if ev == "OnFinished" then self.onFinished = fn end
			end
			function ag:Play() self.playing = true end
			function ag:Stop() self.playing = false end
			function ag:IsPlaying() return self.playing end
			return ag
		end
		if name then
			framesByName[name] = f
		end
		return f
	end

	_G.UIParent = {}
	_G.InCombatLockdown = function() return inCombat end
	_G.CreateFrame = function(frameType, name)
		return makeMockFrame(frameType, name)
	end
	_G.C_Timer = {
		NewTimer = function(_, fn)
			return { cancelled = false, Cancel = function(self) self.cancelled = true end, fn = fn }
		end,
	}

	local ok, err = pcall(function()
		local toastNs = {}
		local toastChunk, toastErr = loadfile("UI/Toast.lua")
		assertNotNil(toastChunk, toastErr)
		toastChunk("OysterChat", toastNs)
		local Toast = toastNs.UI.Toast

		local selectedChannel = nil
		local inputFocused = false
		local windowsShown = false
		local secretProxy = makeSecretProxy("toastBody")

		local mockAddon = {
			IsSecret = function(v) return v == secretProxy end,
			GetToastDuration = function() return 5 end,
			ShowWindows = function() windowsShown = true end,
			SelectChannel = function(_, ch) selectedChannel = ch end,
			RestoreFramePosition = function() end,
			SaveFramePosition = function() end,
			inputBar = {
				Focus = function() inputFocused = true end,
			},
		}

		Toast:Create(mockAddon)
		local card1 = Toast:ShowToast({
			channelId = "WHISPER:Thrall",
			title = "Whisper from Thrall",
			body = "Ready for Strat?",
			color = { r = 1, g = 0.5, b = 1 },
		})
		assertNotNil(card1)
		assertTrue(card1:IsShown(), "toast shown out of combat")
		assertTrue(card1.mouseEnabled, "mouse enabled out of combat")

		-- Enter combat: all pool cards become click-through
		inCombat = true
		Toast:OnCombatStart()
		assertFalse(card1.mouseEnabled, "card1 click-through during combat")
		assertEqual(card1.hintText:GetText(), "In Combat")

		-- New toast spawned during combat must also be click-through immediately
		local card2 = Toast:ShowToast({
			channelId = "GUILD",
			title = "Mention in Guild",
			body = secretProxy,
			isSecretBody = true,
			color = { r = 0.25, g = 1, b = 0.25 },
		})
		assertNotNil(card2)
		assertFalse(card2.mouseEnabled, "new card click-through while in combat")
		assertEqual(card2.bodyText:GetText(), "New message received - click to view")

		-- Leave combat: mouse interaction restored and click navigates + focuses input
		inCombat = false
		Toast:OnCombatEnd()
		assertTrue(card1.mouseEnabled, "card1 mouse restored after combat")
		assertTrue(card2.mouseEnabled, "card2 mouse restored after combat")
		assertEqual(card1.hintText:GetText(), "Click to reply")

		card1:Click("LeftButton")
		assertTrue(windowsShown, "clicking toast shows main window")
		assertEqual(selectedChannel, "WHISPER:Thrall", "clicking toast selects DM channel")
		assertTrue(inputFocused, "clicking toast focuses input box")
		assertFalse(card1:IsShown(), "toast dismissed on click")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.C_Timer = savedCTimer

	if not ok then
		error(err, 2)
	end
end)

runTest("UI/InputBar: redirects Enter, retains draft on combat, allows combat typing with red outline, and preserves Ctrl native chat", function()
	local savedCreateFrame = _G.CreateFrame
	local savedInCombat = _G.InCombatLockdown
	local savedCtrlDown = _G.IsControlKeyDown
	local savedNativeBox = _G.ChatFrame1EditBox
	local savedDeactivate = _G.ChatEdit_DeactivateChat
	local savedCTimer = _G.C_Timer
	local savedIsInGuild = _G.IsInGuild
	local savedChatFont = _G.ChatFontNormal
	local savedSendChat = _G.SendChatMessage
	local savedChatUtil = _G.ChatFrameUtil
	local savedDefaultChat = _G.DEFAULT_CHAT_FRAME
	local savedReloadUI = _G.ReloadUI
	local savedSlashList = _G.SlashCmdList
	local savedSlashOyster = _G.SLASH_OYSTERCHAT1
	local savedSecureHash = _G.hash_SecureCmdList

	local inCombat = false
	local ctrlDown = false
	local deactivatedCount = 0
	local sentMessages = {}
	local nativeSlashCount = 0
	local nativeOpenedWith = {}
	local reloadCalls = 0
	local oysterSlashArgs = {}
	local printedNotices = {}

	local function makeBox(name)
		local hooks = {}
		local scripts = {}
		local attrs = {}
		local b = {
			name = name,
			text = "",
			alpha = 1,
			shown = false,
			focused = false,
			mouseEnabled = true,
			cursorPos = 0,
			textColor = nil,
			bgColor = nil,
			borderColor = nil,
		}
		function b:SetAutoFocus() end
		function b:SetFontObject() end
		function b:SetHistoryLines() end
		function b:SetMaxLetters() end
		function b:SetAltArrowKeyMode() end
		function b:SetPoint() end
		function b:ClearAllPoints() end
		function b:SetSize() end
		function b:SetHeight() end
		function b:SetWidth() end
		function b:SetAllPoints() end
		function b:GetFrameLevel() return 1 end
		function b:SetFrameLevel() end
		function b:SetBackdrop() end
		function b:SetBackdropColor(r, g, bCol, a) self.bgColor = { r, g, bCol, a } end
		function b:SetBackdropBorderColor(r, g, bCol, a) self.borderColor = { r, g, bCol, a } end
		function b:SetJustifyH() end
		function b:SetTextColor(r, g, bCol) self.textColor = { r, g, bCol } end
		function b:SetFrameStrata() end
		function b:SetClampedToScreen() end
		function b:EnableMouse(flag) self.mouseEnabled = flag and true or false end
		function b:SetAlpha(a) self.alpha = a end
		function b:Show() self.shown = true end
		function b:Hide() self.shown = false end
		function b:IsShown() return self.shown end
		function b:AddHistoryLine() end
		function b:SetText(t) self.text = t or "" end
		function b:GetText() return self.text end
		function b:SetCursorPosition(p) self.cursorPos = p end
		function b:GetAttribute(k) return attrs[k] end
		function b:SetAttribute(k, v) attrs[k] = v end
		function b:HasFocus() return self.focused end
		function b:GetScript(ev) return scripts[ev] end
		function b:CreateTexture()
			local tex = { color = nil }
			function tex:SetAllPoints() end
			function tex:SetHeight() end
			function tex:SetWidth() end
			function tex:SetPoint() end
			function tex:SetColorTexture(r, g, bCol, a) self.color = { r, g, bCol, a } end
			return tex
		end
		function b:CreateAnimationGroup()
			local grp = { playing = false }
			function grp:SetLooping() end
			function grp:IsPlaying() return self.playing end
			function grp:Play() self.playing = true end
			function grp:Stop() self.playing = false end
			function grp:CreateAnimation()
				return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
			end
			return grp
		end
		function b:SetFocus()
			self.focused = true
			if scripts.OnEditFocusGained then
				scripts.OnEditFocusGained(self)
			end
			if hooks.OnEditFocusGained then
				for _, fn in ipairs(hooks.OnEditFocusGained) do
					fn(self)
				end
			end
		end
		function b:ClearFocus()
			self.focused = false
			if scripts.OnEditFocusLost then
				scripts.OnEditFocusLost(self)
			end
			if hooks.OnEditFocusLost then
				for _, fn in ipairs(hooks.OnEditFocusLost) do
					fn(self)
				end
			end
		end
		function b:SetScript(ev, fn) scripts[ev] = fn end
		function b:HookScript(ev, fn)
			hooks[ev] = hooks[ev] or {}
			table.insert(hooks[ev], fn)
		end
		function b:CreateFontString()
			local fs = { text = "", shown = true, color = nil }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor(r, g, bCol) self.color = { r, g, bCol } end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 70 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			function fs:IsShown() return self.shown end
			return fs
		end
		return b
	end

	local nativeBox = makeBox("ChatFrame1EditBox")
	_G.ChatFrame1EditBox = nativeBox
	_G.InCombatLockdown = function() return inCombat end
	_G.IsControlKeyDown = function() return ctrlDown end
	_G.IsInGuild = function() return true end
	_G.ChatFontNormal = {}
	_G.SendChatMessage = function(msg, chatType, _, target)
		table.insert(sentMessages, { msg = msg, chatType = chatType, target = target })
	end
	_G.ChatFrameUtil = {
		SendText = function()
			nativeSlashCount = nativeSlashCount + 1
		end,
		OpenChat = function(msg)
			table.insert(nativeOpenedWith, msg)
		end,
	}
	_G.ReloadUI = function()
		reloadCalls = reloadCalls + 1
	end
	_G.SLASH_OYSTERCHAT1 = "/oyster"
	_G.SlashCmdList = {
		OYSTERCHAT = function(msg)
			table.insert(oysterSlashArgs, msg)
		end,
	}
	_G.hash_SecureCmdList = {
		["/CAST"] = function() end,
	}
	_G.DEFAULT_CHAT_FRAME = {
		AddMessage = function(_, msg)
			table.insert(printedNotices, msg)
		end,
	}
	_G.CreateFrame = function(_, name)
		local box = makeBox(name)
		if name == "OysterChatInputBox" then
			-- Simulate WoW's CreateFrame("EditBox") defaulting to auto-focus on creation
			box.focused = true
		end
		return box
	end
	_G.ChatEdit_DeactivateChat = function(box)
		deactivatedCount = deactivatedCount + 1
		box:SetText("")
		box:ClearFocus()
		box:Hide()
	end
	_G.C_Timer = {
		After = function(_, fn) fn() end,
	}

	local ok, err = pcall(function()
		local barNs = {}
		local barChunk, barErr = loadfile("UI/InputBar.lua")
		assertNotNil(barChunk, barErr)
		barChunk("OysterChat", barNs)
		local InputBar = barNs.UI.InputBar

		local autoCloseOnCombat = false
		local mockAddon = {
			IsSecret = function() return false end,
			IsSuppressDefaultChat = function() return true end,
			IsAutoCloseInputOnCombat = function() return autoCloseOnCombat end,
			mainFrame = {
				IsShown = function() return true end,
			},
			slashParser = SlashParser.New(),
		}

		local parentFrame = makeBox("Parent")
		InputBar:Create(parentFrame, mockAddon)
		assertFalse(InputBar.editBox:HasFocus(), "input box never starts focused on login/reload")
		assertFalse(InputBar.focusOutline:IsShown(), "focus outline starts hidden on login/reload")
		assertFalse(InputBar.typingBadge:IsShown(), "typing badge starts hidden on login/reload")

		-- 1. Out of combat: focusing native ChatFrame1EditBox with "/" redirects to OysterChatInputBox and shows focus indicator
		nativeBox:Show()
		nativeBox:SetText("/")
		nativeBox:SetFocus()
		assertFalse(nativeBox:IsShown(), "native box hidden out of combat")
		assertFalse(nativeBox:HasFocus(), "native box loses focus")
		assertEqual(nativeBox.alpha, 0, "native box stays hidden (alpha 0) after out-of-combat redirect")
		assertTrue(InputBar.editBox:HasFocus(), "OysterChatInputBox receives focus")
		assertEqual(InputBar.editBox:GetText(), "/", "slash prefill preserved")
		assertTrue(InputBar.focusOutline:IsShown(), "focus outline visible while typing out of combat")
		assertTrue(InputBar.typingBadge:IsShown(), "typing badge shown while focused")
		assertEqual(InputBar.typingBadge:GetText(), "[ 1 / 255 ]")

		-- 2. Entering combat mid-draft: default OFF keeps typing focused and highlights bar red; opt-in ON clears focus
		InputBar.editBox:SetText("asdf")
		inCombat = true
		InputBar:OnCombatStart()
		assertTrue(InputBar.editBox:HasFocus(), "default OFF keeps input focused when entering combat")
		assertEqual(InputBar.editBox:GetText(), "asdf", "draft text retained on entering combat")
		assertTrue(InputBar.focusOutline:IsShown(), "red focus outline stays visible when entering combat mid-draft")
		assertTrue(InputBar.focusOutline.pulseAnim:IsPlaying(), "combat focus outline pulses when entering combat mid-draft")
		assertTrue(InputBar.typingBadge:IsShown(), "typing badge stays shown while still focused in combat")
		assertEqual(InputBar.pillText:GetText(), "[Combat -> Home -> Guild] >", "pill keeps real channel in combat")
		assertEqual(InputBar.editBox.textColor[1], 1.0, "bright red editBox text while focused in combat")

		autoCloseOnCombat = true
		InputBar:OnCombatStart()
		assertFalse(InputBar.editBox:HasFocus(), "opt-in auto-close clears focus on combat start")
		assertEqual(InputBar.editBox:GetText(), "asdf", "draft text retained when opt-in auto-close blurs input")
		assertFalse(InputBar.focusOutline:IsShown(), "focus outline hidden when unfocused")
		assertFalse(InputBar.typingBadge:IsShown(), "typing badge hidden when unfocused")
		assertEqual(InputBar.pillText:GetText(), "[Combat -> Home -> Guild] >", "pill keeps real channel in combat")
		assertEqual(InputBar.editBox.textColor[1], 0.92, "editBox text turns muted red when unfocused in combat")
		autoCloseOnCombat = false

		-- 3. Pressing Enter again in combat: redirects to OysterChatInputBox, preserves "asdf", shows red outline + [ 4 / 255 ]
		nativeBox:Show()
		nativeBox:SetText("")
		nativeBox:SetFocus()
		assertFalse(nativeBox:IsShown(), "native box hidden in combat when Ctrl not held")
		assertFalse(nativeBox:HasFocus(), "native box loses focus in combat when Ctrl not held")
		assertEqual(nativeBox.alpha, 0, "native box stays hidden at alpha 0 in combat without Ctrl")
		assertTrue(InputBar.editBox:HasFocus(), "OysterChatInputBox receives focus in combat")
		assertEqual(InputBar.editBox:GetText(), "asdf", "retained draft stays in input box")
		assertEqual(InputBar.editBox.cursorPos, 4, "cursor positioned at end of retained draft")
		assertTrue(InputBar.focusOutline:IsShown(), "red focus outline visible while typing in combat")
		assertTrue(InputBar.focusOutline.pulseAnim:IsPlaying(), "combat focus outline pulses gently")
		assertEqual(InputBar.typingBadge:GetText(), "[ 4 / 255 ]")
		assertEqual(InputBar.editBox.textColor[1], 1.0, "bright red editBox text when typing in combat")

		-- Typing more updates character counter live, and Enter sends chat in combat cleanly
		InputBar.editBox:SetText("asdf incoming")
		InputBar.editBox:GetScript("OnTextChanged")(InputBar.editBox, true)
		assertEqual(InputBar.typingBadge:GetText(), "[ 13 / 255 ]", "live character counter updates on text change")
		InputBar.editBox:GetScript("OnEnterPressed")(InputBar.editBox)
		assertEqual(#sentMessages, 1, "chat message sent during combat")
		assertEqual(sentMessages[1].msg, "asdf incoming")
		assertEqual(sentMessages[1].chatType, "GUILD")
		assertEqual(InputBar.editBox:GetText(), "", "box cleared after sending")
		assertFalse(InputBar.editBox:HasFocus(), "box blurs after sending")
		assertFalse(InputBar.focusOutline:IsShown(), "outline hides after sending")

		-- Safe slash commands in combat: 2-step confirmation (/reload & SlashCmdList /oyster show)
		InputBar:Focus("/reload")
		InputBar.editBox:GetScript("OnEnterPressed")(InputBar.editBox)
		assertEqual(reloadCalls, 0, "1st Enter in combat warns before ReloadUI")
		assertEqual(InputBar.editBox:GetText(), "/reload", "command retained waiting for confirmation")
		assertTrue(string.find(printedNotices[#printedNotices], "You're in combat", 1, true) ~= nil)

		InputBar.editBox:GetScript("OnEnterPressed")(InputBar.editBox)
		assertEqual(reloadCalls, 1, "2nd Enter in combat proceeds with ReloadUI")
		assertEqual(InputBar.editBox:GetText(), "", "box cleared after confirmed combat /reload")

		InputBar:Focus("/oyster show")
		InputBar.editBox:GetScript("OnEnterPressed")(InputBar.editBox)
		assertEqual(#oysterSlashArgs, 0, "1st Enter warns before /oyster show")
		InputBar.editBox:GetScript("OnEnterPressed")(InputBar.editBox)
		assertEqual(#oysterSlashArgs, 1, "2nd Enter executes registered SlashCmdList command directly in combat")
		assertEqual(oysterSlashArgs[1], "show")
		assertEqual(nativeSlashCount, 0, "ChatFrameUtil.SendText not called for safe combat slash commands")

		-- Protected slash command (/cast) in combat warns to use Ctrl+Enter; Ctrl+Enter carries text into native chat
		InputBar:Focus("/cast Fireball")
		InputBar.editBox:GetScript("OnEnterPressed")(InputBar.editBox)
		assertEqual(nativeSlashCount, 0, "protected slash blocked in combat")
		assertTrue(string.find(printedNotices[#printedNotices], "Hold Ctrl+Enter to open native chat", 1, true) ~= nil)
		assertEqual(InputBar.editBox:GetText(), "/cast Fireball", "command stays ready for Ctrl+Enter")

		ctrlDown = true
		InputBar.editBox:GetScript("OnEnterPressed")(InputBar.editBox)
		assertEqual(nativeOpenedWith[#nativeOpenedWith], "/cast Fireball", "Ctrl+Enter opens native chat prefilled with drafted command")
		ctrlDown = false
		InputBar.editBox:ClearFocus()

		-- 4. Exiting combat restores normal channel styling; Ctrl+Enter still opens native chat
		inCombat = false
		InputBar:OnCombatEnd()
		assertEqual(InputBar.pillText:GetText(), "[Home -> Guild] >")
		assertEqual(InputBar.editBox.textColor[2], 1.0, "green Guild color restored after combat")

		ctrlDown = true
		nativeBox:Show()
		nativeBox:SetFocus()
		assertTrue(nativeBox:HasFocus(), "native box stays focused when Ctrl is held")
		assertEqual(nativeBox.alpha, 1, "native box visible on Ctrl+Enter")
		assertFalse(InputBar.editBox:HasFocus(), "custom box stays unfocused when Ctrl is held")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.InCombatLockdown = savedInCombat
	_G.IsControlKeyDown = savedCtrlDown
	_G.ChatFrame1EditBox = savedNativeBox
	_G.ChatEdit_DeactivateChat = savedDeactivate
	_G.C_Timer = savedCTimer
	_G.IsInGuild = savedIsInGuild
	_G.ChatFontNormal = savedChatFont
	_G.SendChatMessage = savedSendChat
	_G.ChatFrameUtil = savedChatUtil
	_G.DEFAULT_CHAT_FRAME = savedDefaultChat
	_G.ReloadUI = savedReloadUI
	_G.SlashCmdList = savedSlashList
	_G.SLASH_OYSTERCHAT1 = savedSlashOyster
	_G.hash_SecureCmdList = savedSecureHash

	if not ok then
		error(err, 2)
	end
end)

--------------------------------------------------------------------------------
-- 8. WoW: Forever Two-Word Whispers & Autocomplete Tests
--------------------------------------------------------------------------------
runTest("SlashParser: supports WoW Forever First Last names without cutting off first name", function()
	local p = SlashParser.New()
	local cands = {
		{ name = "Cabel Senior", displayName = "Cabel Senior", chatType = "WHISPER", source = "GUILD", online = true },
		{ name = "Jaina", displayName = "Jaina", chatType = "BN_WHISPER", bnetID = 77, source = "BNET", online = true },
	}

	-- "/w Cabel " must NOT lock prematurely on first name only
	assertNil(p:Parse("/w Cabel ", { candidates = cands }), "single first name + space waits for surname")
	assertNil(p:Parse("/w Cabel "), "single first name without candidates waits for surname")

	-- "/w Cabel Senior " commits full two-word target
	local twoWord = p:Parse("/w Cabel Senior ", { candidates = cands })
	assertNotNil(twoWord, "two-word Forever name commits after space")
	assertEqual(twoWord.chatType, "WHISPER")
	assertEqual(twoWord.target, "Cabel Senior")
	assertEqual(twoWord.remainder, "")

	local twoWordMsg = p:Parse("/w Cabel Senior hey there", { candidates = cands })
	assertNotNil(twoWordMsg)
	assertEqual(twoWordMsg.target, "Cabel Senior")
	assertEqual(twoWordMsg.remainder, "hey there")

	local crossRealm = p:Parse("/w Cabel Senior-Forever inv pls")
	assertNotNil(crossRealm)
	assertEqual(crossRealm.target, "Cabel Senior-Forever")
	assertEqual(crossRealm.remainder, "inv pls")

	local singleRealm = p:Parse("/w Thrall-Stormrage Need a port?")
	assertNotNil(singleRealm)
	assertEqual(singleRealm.target, "Thrall-Stormrage")
	assertEqual(singleRealm.remainder, "Need a port?")

	local quoted = p:Parse('/w "SoloName" hi there')
	assertNotNil(quoted)
	assertEqual(quoted.target, "SoloName")
	assertEqual(quoted.remainder, "hi there")

	-- Single-word exact BNet candidate with no longer multi-word match commits immediately
	local bn = p:Parse("/w Jaina ", { candidates = cands })
	assertNotNil(bn)
	assertEqual(bn.chatType, "BN_WHISPER")
	assertEqual(bn.bnetID, 77)
end)

runTest("AutoComplete: extracts queries, ranks candidates, and guards secret values", function()
	local q1 = AutoComplete.ExtractWhisperQuery("/w ")
	assertNotNil(q1)
	assertEqual(q1.query, "")

	local q2 = AutoComplete.ExtractWhisperQuery("/tell Cabel S")
	assertNotNil(q2)
	assertEqual(q2.query, "Cabel S")

	assertNil(AutoComplete.ExtractWhisperQuery("/g hello"))
	assertNil(AutoComplete.ExtractWhisperQuery("/w"))

	local secretProxy = makeSecretProxy("ac")
	local isSecret = function(v) return v == secretProxy end
	assertNil(AutoComplete.ExtractWhisperQuery(secretProxy, isSecret))

	local candidates = {
		{ name = "Cantcast Thatyet", chatType = "WHISPER", source = "CHAT", online = true },
		{ name = "Cabel Senior", chatType = "WHISPER", source = "GUILD", online = true },
		{ name = "Cabel Senior", chatType = "WHISPER", source = "RECENT", online = true },
		{ name = "Jaina Proudmoore", displayName = "Jaina Proudmoore", searchAlias = "CabelAlt", chatType = "BN_WHISPER", bnetID = 99, source = "BNET", online = true },
		{ name = "Offline Cabel", chatType = "WHISPER", source = "FRIEND", online = false },
		{ name = secretProxy, chatType = "WHISPER", source = "GUILD", online = true },
		secretProxy,
	}

	-- Prefix + priority + deduplication
	local res1 = AutoComplete.FilterCandidates(candidates, "cabel", { maxResults = 8 }, isSecret)
	assertEqual(#res1, 3, "deduped and skipped secret candidates")
	assertEqual(res1[1].name, "Cabel Senior", "online prefix match ranked first")
	assertEqual(res1[1].source, "RECENT", "higher-priority RECENT wins dedup over GUILD")
	assertEqual(res1[2].chatType, "BN_WHISPER", "BNet matched via character alias")
	assertEqual(res1[3].name, "Offline Cabel", "offline ranked after online")

	-- Surname match
	local res2 = AutoComplete.FilterCandidates(candidates, "senior", nil, isSecret)
	assertEqual(#res2, 1)
	assertEqual(res2[1].name, "Cabel Senior")

	-- Secret query returns empty safely
	assertEqual(#AutoComplete.FilterCandidates(candidates, secretProxy, nil, isSecret), 0)
	assertEqual(#AutoComplete.FilterCandidates(secretProxy, "cabel", nil, isSecret), 0)
end)

runTest("UI/InputBar: whisper autocomplete dropdown cycles with Tab and commits Forever names", function()
	local savedCreateFrame = _G.CreateFrame
	local savedInCombat = _G.InCombatLockdown
	local savedIsShift = _G.IsShiftKeyDown
	local savedIsInGuild = _G.IsInGuild
	local savedChatFont = _G.ChatFontNormal

	local function makeMockWidget(frameType, name)
		local scripts = {}
		local w = {
			name = name,
			text = "",
			shown = false,
			focused = false,
			cursorPos = 0,
			height = 0,
		}
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetPoint() end
		function w:SetSize() end
		function w:SetHeight(h) self.height = h end
		function w:SetWidth() end
		function w:SetAllPoints() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetFrameStrata() end
		function w:SetClampedToScreen() end
		function w:EnableMouse() end
		function w:SetJustifyH() end
		function w:SetTextColor() end
		function w:GetStringWidth() return 80 end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:SetText(t) self.text = t or "" end
		function w:GetText() return self.text end
		function w:SetCursorPosition(p) self.cursorPos = p end
		function w:HasFocus() return self.focused end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return {
				SetAllPoints = function() end,
				SetColorTexture = function() end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "" }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 70 end
			return fs
		end
		return w
	end

	_G.InCombatLockdown = function() return false end
	_G.IsShiftKeyDown = function() return false end
	_G.IsInGuild = function() return true end
	_G.ChatFontNormal = {}
	_G.CreateFrame = function(t, n) return makeMockWidget(t, n) end

	local ok, err = pcall(function()
		local barNs = { AutoComplete = AutoComplete }
		local barChunk, barErr = loadfile("UI/InputBar.lua")
		assertNotNil(barChunk, barErr)
		barChunk("OysterChat", barNs)
		local InputBar = barNs.UI.InputBar

		local sampleCandidates = {
			{ name = "Cabel Senior", displayName = "Cabel Senior", chatType = "WHISPER", source = "GUILD", online = true, subText = "Guild" },
			{ name = "Cantcast Thatyet", displayName = "Cantcast Thatyet", chatType = "WHISPER", source = "CHAT", online = true, subText = "Chat" },
			{ name = "Jaina", displayName = "Jaina", chatType = "BN_WHISPER", bnetID = 77, source = "BNET", online = true, subText = "BNet" },
		}

		local mockAddon = {
			IsSecret = function() return false end,
			slashParser = ns.SlashParser.New(),
			AutoComplete = AutoComplete,
			GetWhisperCandidates = function() return sampleCandidates end,
		}

		local parent = makeMockWidget("Frame", "ParentAC")
		InputBar:Create(parent, mockAddon)
		InputBar:Focus()

		local box = InputBar.editBox
		local onTextChanged = box:GetScript("OnTextChanged")
		local onTabPressed = box:GetScript("OnTabPressed")
		local onEnterPressed = box:GetScript("OnEnterPressed")

		-- 1. Single match "/w Cab" + Tab commits immediately
		box:SetText("/w Cab")
		onTextChanged(box, true)
		assertTrue(InputBar.autoCompleteVisible, "dropdown shown for /w Cab")
		assertEqual(#InputBar.autoCompleteMatches, 1, "one match for Cab")
		onTabPressed(box)
		assertFalse(InputBar.autoCompleteVisible, "dropdown closes on single-match Tab commit")
		assertEqual(InputBar.target.chatType, "WHISPER")
		assertEqual(InputBar.target.target, "Cabel Senior")
		assertEqual(box:GetText(), "", "input cleared ready for message")

		-- 2. Multi-match "/w Ca" -> Tab cycles to row 2 -> Enter commits row 2
		box:SetText("/w Ca")
		onTextChanged(box, true)
		assertTrue(InputBar.autoCompleteVisible, "dropdown shown for /w Ca")
		assertEqual(#InputBar.autoCompleteMatches, 2, "two matches for Ca")
		assertEqual(InputBar.autoCompleteIndex, 1)
		onTabPressed(box)
		assertEqual(InputBar.autoCompleteIndex, 2, "Tab cycles to second candidate")
		onEnterPressed(box)
		assertFalse(InputBar.autoCompleteVisible, "Enter commits selected candidate")
		assertEqual(InputBar.target.target, "Cantcast Thatyet")
		assertEqual(box:GetText(), "")

		-- 3. Selecting BNet friend sets BN_WHISPER + bnetID
		box:SetText("/w Jai")
		onTextChanged(box, true)
		assertEqual(#InputBar.autoCompleteMatches, 1)
		onTabPressed(box)
		assertEqual(InputBar.target.chatType, "BN_WHISPER")
		assertEqual(InputBar.target.bnetID, 77)

		-- 4. /inv and /invite populate non-BNet candidates, exclude BNet-only entries, and commit "/inv <Name>" into editBox
		box:SetText("/inv Ca")
		onTextChanged(box, true)
		assertTrue(InputBar.autoCompleteVisible, "dropdown shown for /inv Ca")
		assertEqual(#InputBar.autoCompleteMatches, 2, "two character matches for /inv Ca")
		onTabPressed(box)
		assertEqual(InputBar.autoCompleteIndex, 2, "Tab cycles /inv matches")
		onEnterPressed(box)
		assertFalse(InputBar.autoCompleteVisible, "Enter commits selected /inv candidate")
		assertEqual(box:GetText(), "/inv Cantcast Thatyet", "/inv commit fills editBox with /inv + Forever name")
		assertEqual(InputBar.target.chatType, "BN_WHISPER", "/inv commit does not overwrite active chat target")

		box:SetText("/invite Cab")
		onTextChanged(box, true)
		assertEqual(#InputBar.autoCompleteMatches, 1)
		onTabPressed(box)
		assertEqual(box:GetText(), "/invite Cabel Senior", "/invite single-match Tab fills /invite + name")

		box:SetText("/inv Jai")
		onTextChanged(box, true)
		assertFalse(InputBar.autoCompleteVisible, "/inv excludes BNet-only candidates")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.InCombatLockdown = savedInCombat
	_G.IsShiftKeyDown = savedIsShift
	_G.IsInGuild = savedIsInGuild
	_G.ChatFontNormal = savedChatFont

	if not ok then
		error(err, 2)
	end
end)

--------------------------------------------------------------------------------
-- 9. Click-to-Whisper, Click-to-Channel & Safe Hyperlink Forwarding Tests
--------------------------------------------------------------------------------
runTest("History: preserves numeric channelIndex and skips secret channelIndex", function()
	local secretIdx = makeSecretProxy("chanIdx")
	local h = History.New({
		isSecretFn = function(v) return v == secretIdx end,
	})
	assertTrue(h:Add("WORLD", { ts = 1, author = "Bob", text = "WTS", channelIndex = 2, sourceChannel = "TRADE" }))
	assertFalse(h:Add("WORLD", { ts = 2, author = "Bob", text = "Secret", channelIndex = secretIdx }))
	local rows = h:Get("WORLD")
	assertEqual(#rows, 1)
	assertEqual(rows[1].channelIndex, 2)
end)

runTest("Init/MessagePane: click-to-whisper, click-to-channel, and SetItemRef editBox safety", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsShift = _G.IsShiftKeyDown
	local savedIsCtrl = _G.IsControlKeyDown
	local savedIsAlt = _G.IsAltKeyDown
	local savedIsMod = _G.IsModifiedClick
	local savedIsInGuild = _G.IsInGuild
	local savedChatFont = _G.ChatFontNormal
	local savedSetItemRef = _G.SetItemRef
	local savedDefaultChatFrame = _G.DEFAULT_CHAT_FRAME
	local savedIsSecret = _G.issecretvalue
	local savedGetRealm = _G.GetNormalizedRealmName

	local setItemRefCalls = {}
	local mockDefaultChat = { editBox = { name = "ChatFrame1EditBox" } }

	local function makePaneWidget(frameType, name)
		local scripts = {}
		local w = {
			name = name,
			text = "",
			shown = true,
			focused = false,
		}
		function w:SetAllPoints() end
		function w:SetHeight() end
		function w:SetWidth() end
		function w:SetSize() end
		function w:SetPoint() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetFontObject() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouseWheel() end
		function w:EnableMouse() end
		function w:SetFrameStrata() end
		function w:SetClampedToScreen() end
		function w:SetAutoFocus() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetAltArrowKeyMode() end
		function w:RegisterEvent() end
		function w:RegisterForClicks() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:SetText(t) self.text = t or "" end
		function w:GetText() return self.text end
		function w:GetStringWidth() return 70 end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:RegisterEvent() end
		function w:RegisterForClicks() end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return {
				SetAllPoints = function() end,
				SetColorTexture = function() end,
				SetSize = function() end,
				SetPoint = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetDesaturated = function() end,
				SetVertexColor = function() end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "" }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 70 end
			return fs
		end
		return w
	end

	_G.UIParent = {}
	_G.InCombatLockdown = function() return false end
	_G.IsShiftKeyDown = function() return false end
	_G.IsControlKeyDown = function() return false end
	_G.IsAltKeyDown = function() return false end
	_G.IsModifiedClick = function() return false end
	_G.IsInGuild = function() return true end
	_G.ChatFontNormal = {}
	_G.DEFAULT_CHAT_FRAME = mockDefaultChat
	_G.issecretvalue = function() return false end
	_G.GetNormalizedRealmName = function() return "Forever" end
	_G.CreateFrame = function(t, n) return makePaneWidget(t, n) end
	_G.SetItemRef = function(link, text, button, chatFrame)
		table.insert(setItemRefCalls, { link = link, text = text, button = button, chatFrame = chatFrame })
	end

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		local barChunk, barErr = loadfile("UI/InputBar.lua")
		assertNotNil(barChunk, barErr)
		barChunk("OysterChat", testNs)

		local paneChunk, paneErr = loadfile("UI/MessagePane.lua")
		assertNotNil(paneChunk, paneErr)
		paneChunk("OysterChat", testNs)

		local initChunk, initErr = loadfile("Init.lua")
		assertNotNil(initChunk, initErr)
		initChunk("OysterChat", testNs)

		testNs.router = Router.New({ playerRealm = "Forever" })
		testNs.inputBar = testNs.UI.InputBar:Create(makePaneWidget("Frame", "InParent"), testNs)
		local pane = testNs.UI.MessagePane:Create(makePaneWidget("Frame", "PaneParent"), testNs)
		local onHyperlinkClick = pane:GetScrollFrame():GetScript("OnHyperlinkClick")
		assertNotNil(onHyperlinkClick, "OnHyperlinkClick registered")

		-- 1. Left-clicking a player name flips inputBar to Whisper + focuses box (no SetItemRef crash)
		onHyperlinkClick(pane:GetScrollFrame(), "player:Cabel Senior-Forever:10:GUILD", "|Hplayer:Cabel Senior-Forever:10:GUILD|h[Cabel Senior]|h", "LeftButton")
		assertEqual(testNs.inputBar.target.chatType, "WHISPER")
		assertEqual(testNs.inputBar.target.target, "Cabel Senior")
		assertTrue(testNs.inputBar.editBox:HasFocus())
		assertEqual(#setItemRefCalls, 0, "left-click player handled directly")

		-- 2. Left-clicking a channel tag flips inputBar to that channel
		onHyperlinkClick(pane:GetScrollFrame(), "oysterchan:GUILD::Guild", "[G]", "LeftButton")
		assertEqual(testNs.inputBar.target.chatType, "GUILD")

		onHyperlinkClick(pane:GetScrollFrame(), "oysterchan:CHANNEL:2:Trade", "[Trade]", "LeftButton")
		assertEqual(testNs.inputBar.target.chatType, "CHANNEL")
		assertEqual(testNs.inputBar.target.target, 2)

		-- 3. Left-clicking a BNet author flips inputBar to BN_WHISPER
		onHyperlinkClick(pane:GetScrollFrame(), "oysterbn:77:Jaina", "[Jaina]", "LeftButton")
		assertEqual(testNs.inputBar.target.chatType, "BN_WHISPER")
		assertEqual(testNs.inputBar.target.bnetID, 77)

		-- 4. Right-clicking a player or clicking an item link forwards DEFAULT_CHAT_FRAME (with .editBox) to SetItemRef
		onHyperlinkClick(pane:GetScrollFrame(), "player:Cabel Senior-Forever:10:GUILD", "[Cabel Senior]", "RightButton")
		onHyperlinkClick(pane:GetScrollFrame(), "item:5758", "[Thorium Lockbox]", "LeftButton")
		assertEqual(#setItemRefCalls, 2)
		assertEqual(setItemRefCalls[1].chatFrame, mockDefaultChat, "right-click player receives DEFAULT_CHAT_FRAME with editBox")
		assertEqual(setItemRefCalls[2].chatFrame, mockDefaultChat, "item link receives DEFAULT_CHAT_FRAME")

		-- 5. FormatEntry emits clickable channel and BNet links
		local formattedGuild = testNs.FormatEntry({ ts = 0, author = "Cabel Senior", text = "hi", event = "CHAT_MSG_GUILD" })
		assertTrue(string.find(formattedGuild, "|Hoysterchan:GUILD::Guild|h[G]|h", 1, true) ~= nil, "guild tag link")
		local formattedTrade = testNs.FormatEntry({ ts = 0, author = "Bob", text = "wts", event = "CHAT_MSG_CHANNEL", sourceChannel = "TRADE", channelIndex = 2 })
		assertTrue(string.find(formattedTrade, "|Hoysterchan:CHANNEL:2:Trade|h[Trade]|h", 1, true) ~= nil, "trade channel link")
		local formattedBN = testNs.FormatEntry({ ts = 0, author = "Jaina", text = "hey", event = "CHAT_MSG_BN_WHISPER", bnetID = 77 })
		assertTrue(string.find(formattedBN, "|Hoysterbn:77:Jaina|h[Jaina]|h", 1, true) ~= nil, "bnet author link")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsShiftKeyDown = savedIsShift
	_G.IsControlKeyDown = savedIsCtrl
	_G.IsAltKeyDown = savedIsAlt
	_G.IsModifiedClick = savedIsMod
	_G.IsInGuild = savedIsInGuild
	_G.ChatFontNormal = savedChatFont
	_G.SetItemRef = savedSetItemRef
	_G.DEFAULT_CHAT_FRAME = savedDefaultChatFrame
	_G.issecretvalue = savedIsSecret
	_G.GetNormalizedRealmName = savedGetRealm

	if not ok then
		error(err, 2)
	end
end)

--------------------------------------------------------------------------------
-- 7. v0.2.0 Tester Feedback Features
--------------------------------------------------------------------------------
runTest("DB Persistence: CopyDefaults and InitializeDB preserve modified or cleared keyword/mention lists", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedUnitName = _G.UnitName
	local savedIsSecret = _G.issecretvalue
	local savedDB = _G.OysterChatDB

	_G.CreateFrame = function()
		return {
			RegisterEvent = function() end,
			SetScript = function() end,
		}
	end
	_G.UIParent = {}
	_G.UnitName = function() return "Pulleda Hammy" end
	_G.issecretvalue = function() return false end
	_G.OysterChatDB = nil

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		local initChunk, initErr = loadfile("Init.lua")
		assertNotNil(initChunk, initErr)
		initChunk("OysterChat", testNs)

		-- 1. First run: loads default keywords + player mention
		testNs:InitializeDB()
		assertEqual(#testNs:GetKeywords(), 3, "initial default keyword count")
		assertEqual(testNs:GetKeywords()[1], "strat")
		assertEqual(#testNs:GetMentions(), 1, "initial default mention populated")

		-- Verify DEFAULT_DB wasn't mutated
		assertEqual(#testNs.DEFAULT_DB.profile.keywords, 3)
		assertEqual(testNs.DEFAULT_DB.profile.keywords[2], "scholo")

		-- 2. User sets fewer keywords (1 item) -> reload -> must NOT refill "scholo", "enchant"
		testNs:SetKeywords({ "onyxia" })
		testNs:InitializeDB()
		local afterShort = testNs:GetKeywords()
		assertEqual(#afterShort, 1, "single keyword preserved across reload")
		assertEqual(afterShort[1], "onyxia")

		-- 3. User clears keywords and mentions completely -> reload -> both stay empty
		testNs:SetKeywords({})
		testNs:SetMentions({})
		testNs:InitializeDB()
		assertEqual(#testNs:GetKeywords(), 0, "empty keywords preserved across reload")
		assertEqual(#testNs:GetMentions(), 0, "empty mentions preserved across reload when mentionsInitialized=true")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.UnitName = savedUnitName
	_G.issecretvalue = savedIsSecret
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("Router: routes guild member login/logout notices to Guild while keeping non-guild system messages in Utility", function()
	local r = Router.New({ playerRealm = "Forever" })
	local guildRoster = {
		["cabel senior"] = true,
		["tankbro"] = true,
	}
	local isGuildFn = function(name)
		return guildRoster[string.lower(name)] == true
	end

	-- Two-word WoW Forever online hyperlink
	local onRes = r:Route("CHAT_MSG_SYSTEM", {
		text = "|Hplayer:Cabel Senior-Forever|h[Cabel Senior]|h has come online.",
		onlineFormat = "|Hplayer:%s|h[%s]|h has come online.",
		offlineFormat = "%s has gone offline.",
		isGuildMemberFn = isGuildFn,
	})
	assertNotNil(onRes)
	assertEqual(onRes.kind, "SOCIAL")
	assertEqual(onRes.channelId, "GUILD")
	assertTrue(onRes.isGuildSystemNotice)
	assertEqual(onRes.guildNoticeStatus, "ONLINE")
	assertEqual(onRes.guildNoticePlayer, "Cabel Senior")
	assertTrue(onRes.includeInHome)

	-- Offline plain text
	local offRes = r:Route("CHAT_MSG_SYSTEM", {
		text = "Tankbro has gone offline.",
		onlineFormat = "|Hplayer:%s|h[%s]|h has come online.",
		offlineFormat = "%s has gone offline.",
		isGuildMemberFn = isGuildFn,
	})
	assertNotNil(offRes)
	assertEqual(offRes.kind, "SOCIAL")
	assertEqual(offRes.channelId, "GUILD")
	assertEqual(offRes.guildNoticeStatus, "OFFLINE")

	-- Respects [G] Home mute
	r:SetQuickStripExcluded("G", true)
	local mutedOn = r:Route("CHAT_MSG_SYSTEM", {
		text = "Tankbro has come online.",
		isGuildMemberFn = isGuildFn,
	})
	assertEqual(mutedOn.channelId, "GUILD")
	assertFalse(mutedOn.includeInHome, "muted guild excludes guild notice from Home")
	r:SetQuickStripExcluded("G", false)

	-- Non-guild friend & general system text stay in UTILITY
	local friendOn = r:Route("CHAT_MSG_SYSTEM", {
		text = "|Hplayer:Random Friend|h[Random Friend]|h has come online.",
		isGuildMemberFn = isGuildFn,
	})
	assertEqual(friendOn.kind, "UTILITY")
	assertEqual(friendOn.channelId, "UTILITY")

	local restartMsg = r:Route("CHAT_MSG_SYSTEM", {
		text = "Server shutdown in 15:00.",
		isGuildMemberFn = isGuildFn,
	})
	assertEqual(restartMsg.kind, "UTILITY")

	-- Secret CHAT_MSG_SYSTEM triggers zero string calls and stays in UTILITY
	local secretStr = "__SECRET_SYSTEM__"
	local secretProxy = makeSecretProxy("sys")
	local origMatch = string.match
	local matchCalls = 0
	string.match = function(...)
		matchCalls = matchCalls + 1
		return origMatch(...)
	end
	local ok, err = pcall(function()
		local spyNs = {}
		local chunk, loadErr = loadfile("Core/Router.lua")
		assertNotNil(chunk, loadErr)
		local SpiedRouter = chunk("OysterChat", spyNs)
		local sr = SpiedRouter.New({
			isSecretFn = function(v) return v == secretStr or v == secretProxy end,
		})
		matchCalls = 0
		local s1 = sr:Route("CHAT_MSG_SYSTEM", { text = secretStr, isGuildMemberFn = isGuildFn })
		local s2 = sr:Route("CHAT_MSG_SYSTEM", { text = secretProxy, isGuildMemberFn = isGuildFn })
		assertEqual(s1.kind, "UTILITY")
		assertEqual(s2.kind, "UTILITY")
		assertEqual(matchCalls, 0, "zero string.match calls on secret system text")
	end)
	string.match = origMatch
	if not ok then
		error(err, 2)
	end
end)

runTest("UI/UtilityFrame: uses BACKGROUND strata, level 1, low default alpha, and clamps ApplyAppearance", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedChatFont = _G.ChatFontNormal

	local created = nil
	local function makeUtilWidget()
		local tex = {
			color = nil,
			SetAllPoints = function() end,
			SetPoint = function() end,
			SetHeight = function() end,
			SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a } end,
		}
		local w = {
			strata = nil,
			level = nil,
			toplevel = nil,
			alpha = nil,
			backdropColor = nil,
			backdropBorder = nil,
		}
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata(s) self.strata = s end
		function w:SetFrameLevel(l) self.level = l end
		function w:SetToplevel(v) self.toplevel = v end
		function w:SetResizeBounds() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterForDrag() end
		function w:SetScript() end
		function w:SetFontObject() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:SetBackdrop(b) self.backdrop = b end
		function w:SetBackdropColor(r, g, b, a) self.backdropColor = { r, g, b, a } end
		function w:SetBackdropBorderColor(r, g, b, a) self.backdropBorder = { r, g, b, a } end
		function w:SetAlpha(a) self.alpha = a end
		function w:CreateTexture() return { SetAllPoints = tex.SetAllPoints, SetPoint = tex.SetPoint, SetHeight = tex.SetHeight, SetColorTexture = tex.SetColorTexture } end
		function w:CreateFontString()
			return { SetPoint = function() end, SetText = function() end, SetTextColor = function() end }
		end
		return w
	end

	_G.UIParent = {}
	_G.ChatFontNormal = {}
	_G.CreateFrame = function(_, name)
		local obj = makeUtilWidget()
		if name == "OysterChatUtilityFrame" then
			created = obj
		end
		return obj
	end

	local ok, err = pcall(function()
		local testNs = { UI = {} }
		local mfChunk = loadfile("UI/MainFrame.lua")
		mfChunk("OysterChat", testNs)
		local ufChunk = loadfile("UI/UtilityFrame.lua")
		ufChunk("OysterChat", testNs)

		local f = testNs.UI.UtilityFrame:Create({ GetUtilityAlpha = function() return 0.40 end })
		assertNotNil(created)
		assertEqual(f.strata, "BACKGROUND")
		assertEqual(f.level, 1)
		assertFalse(f.toplevel)
		assertEqual(f.backdropColor[4], 0.40, "default 0.40 backdrop alpha")

		testNs.UI.UtilityFrame:ApplyAppearance(2.5)
		assertEqual(f.backdropColor[4], 1.0, "clamps alpha > 1")
		testNs.UI.UtilityFrame:ApplyAppearance(-0.5)
		assertEqual(f.backdropColor[4], 0.0, "clamps alpha < 0")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.ChatFontNormal = savedChatFont

	if not ok then
		error(err, 2)
	end
end)

runTest("Router: separates custom channels from World channels and respects Home toggles", function()
	local r = Router.New({ autoIncludeCustomInHome = true })

	-- Custom private channel
	local cust = r:Route("CHAT_MSG_CHANNEL", { channelName = "5. WarlockRaiders" })
	assertNotNil(cust)
	assertEqual(cust.kind, "SOCIAL")
	assertTrue(cust.isCustomChannel)
	assertEqual(cust.channelId, "CUSTOM:warlockraiders")
	assertEqual(cust.channelName, "WarlockRaiders")
	assertTrue(cust.includeInHome, "custom channel auto-included in Home")

	-- Appears in GetActiveHomeChannels
	local active = r:GetActiveHomeChannels()
	local foundCustom = false
	for _, id in ipairs(active) do
		if id == "CUSTOM:warlockraiders" then
			foundCustom = true
		end
	end
	assertTrue(foundCustom, "CUSTOM:warlockraiders in active Home channels")

	-- Per-channel override false excludes it from Home while keeping individual channel
	r:SetCustomChannelInHome("CUSTOM:warlockraiders", false)
	local custMuted = r:Route("CHAT_MSG_CHANNEL", { channelName = "WarlockRaiders" })
	assertFalse(custMuted.includeInHome)
	assertEqual(custMuted.channelId, "CUSTOM:warlockraiders")

	-- Global autoIncludeCustomInHome=false excludes new custom channels
	local r2 = Router.New({ autoIncludeCustomInHome = false })
	local cust2 = r2:Route("CHAT_MSG_CHANNEL", { channelName = "HealerChat" })
	assertEqual(cust2.kind, "SOCIAL")
	assertFalse(cust2.includeInHome)

	-- World channels including LocalDefense stay in WORLD
	local worldCases = {
		"1. General - Duskwood",
		"2. Trade - Stormwind City",
		"4. Trade (Services) - City",
		"LookingForGroup",
		"LocalDefense - Stormwind City",
	}
	for _, chName in ipairs(worldCases) do
		local wr = r:Route("CHAT_MSG_CHANNEL", { channelName = chName })
		assertEqual(wr.kind, "WORLD", chName .. " stays WORLD")
		assertEqual(wr.channelId, "WORLD", chName .. " channelId")
	end
end)

runTest("SlashParser + InputBar + Init: resolves /2 and /5 channel names and auto-flips view", function()
	local p = SlashParser.New()
	local resolver = function(num)
		if num == 2 then
			return { index = 2, name = "Trade - City", shortName = "Trade", isWorld = true, channelId = "WORLD" }
		elseif num == 5 then
			return { index = 5, name = "WarlockRaiders", shortName = "WarlockRaiders", isWorld = false, channelId = "CUSTOM:warlockraiders" }
		end
		return nil
	end

	local p2 = p:Parse("/2 WTS Portal", { resolveChannel = resolver })
	assertNotNil(p2)
	assertEqual(p2.chatType, "CHANNEL")
	assertEqual(p2.target, 2)
	assertEqual(p2.label, "Channel 2 (Trade)")
	assertTrue(p2.isWorldChannel)
	assertEqual(p2.remainder, "WTS Portal")

	local p5 = p:Parse("/5 summons ready", { resolveChannel = resolver })
	assertNotNil(p5)
	assertEqual(p5.chatType, "CHANNEL")
	assertEqual(p5.target, 5)
	assertEqual(p5.channelId, "CUSTOM:warlockraiders")
	assertEqual(p5.label, "Channel 5 (WarlockRaiders)")
	assertFalse(p5.isWorldChannel)

	-- End-to-end with InputBar + Init view flipping and pill text
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedChatFont = _G.ChatFontNormal
	local savedIsSecret = _G.issecretvalue
	local savedGetChanList = _G.GetChannelList
	local savedGetChanName = _G.GetChannelName
	local savedDB = _G.OysterChatDB

	local function makeUIWidget()
		local scripts = {}
		local w = { text = "", cursor = 0, focused = false }
		function w:SetAllPoints() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetHeight() end
		function w:SetWidth() end
		function w:SetSize() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFrameStrata() end
		function w:SetClampedToScreen() end
		function w:SetFontObject() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:Clear() end
		function w:AddMessage() end
		function w:Show() end
		function w:Hide() end
		function w:IsShown() return true end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetCursorPosition(pos) self.cursor = pos end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:RegisterEvent() end
		function w:RegisterForClicks() end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return { SetAllPoints = function() end, SetColorTexture = function() end, SetSize = function() end, SetPoint = function() end, SetTexture = function() end, SetTexCoord = function() end, SetDesaturated = function() end, SetVertexColor = function() end }
		end
		function w:CreateFontString()
			local fs = { text = "" }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 90 end
			return fs
		end
		return w
	end

	_G.UIParent = {}
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.ChatFontNormal = {}
	_G.issecretvalue = function() return false end
	_G.OysterChatDB = nil
	_G.GetChannelList = function()
		return 2, "Trade - City", false, 5, "WarlockRaiders", false
	end
	_G.GetChannelName = function(n)
		if n == 2 then return 2, "Trade - City" end
		if n == 5 then return 5, "WarlockRaiders" end
		return 0, nil
	end
	_G.CreateFrame = function() return makeUIWidget() end

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		loadfile("UI/MessagePane.lua")("OysterChat", testNs)
		loadfile("UI/InputBar.lua")("OysterChat", testNs)
		loadfile("Config.lua")("OysterChat", testNs)
		loadfile("Init.lua")("OysterChat", testNs)

		testNs:InitializeDB()
		testNs.messagePane = testNs.UI.MessagePane:Create(makeUIWidget(), testNs)
		testNs.inputBar = testNs.UI.InputBar:Create(makeUIWidget(), testNs)
		testNs:RefreshJoinedChannels()
		testNs.selectedView = "HOME"
		testNs.worldDrawerOpen = false

		-- Type "/2 "
		testNs.inputBar.editBox:SetText("/2 ")
		testNs.inputBar.editBox:GetScript("OnTextChanged")(testNs.inputBar.editBox, true)
		assertTrue(testNs.worldDrawerOpen, "typing /2 opens World / Trade drawer")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Channel 2 (Trade)] >")

		-- Type "/5 " -> closes World drawer and selects WarlockRaiders custom channel
		testNs.inputBar.editBox:SetText("/5 ")
		testNs.inputBar.editBox:GetScript("OnTextChanged")(testNs.inputBar.editBox, true)
		assertFalse(testNs.worldDrawerOpen, "typing /5 closes World / Trade drawer")
		assertEqual(testNs.selectedView, "CUSTOM:warlockraiders")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Channel 5 (WarlockRaiders)] >")

		-- Type "/2 " then "/g " -> closes World drawer back to social chat
		testNs.inputBar.editBox:SetText("/2 ")
		testNs.inputBar.editBox:GetScript("OnTextChanged")(testNs.inputBar.editBox, true)
		assertTrue(testNs.worldDrawerOpen)
		testNs.inputBar.editBox:SetText("/g ")
		testNs.inputBar.editBox:GetScript("OnTextChanged")(testNs.inputBar.editBox, true)
		assertFalse(testNs.worldDrawerOpen, "typing /g closes World drawer")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Guild] >")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.ChatFontNormal = savedChatFont
	_G.issecretvalue = savedIsSecret
	_G.GetChannelList = savedGetChanList
	_G.GetChannelName = savedGetChanName
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("Init + MainFrame: custom groupings, hidden channels, right-click menu, Blizzard Channels, and collapsible sidebar", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedGetChanList = _G.GetChannelList
	local savedToggleChannelFrame = _G.ToggleChannelFrame
	local savedDB = _G.OysterChatDB

	local toggleChannelCalls = 0
	local inCombat = false

	local function makeCollapsibleWidget(name)
		local w = { name = name, shown = true, anchors = {} }
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:ClearAllPoints() self.anchors = {} end
		function w:SetPoint(...) table.insert(self.anchors, { ... }) end
		function w:EnableMouse() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:RegisterEvent() end
		function w:SetScript() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(self) self.shown = true end,
				Hide = function(self) self.shown = false end,
				IsShown = function(self) return self.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				SetColorTexture = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function() return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end } end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "" }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			return fs
		end
		return w
	end

	_G.UIParent = {}
	_G.InCombatLockdown = function() return inCombat end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.OysterChatDB = nil
	_G.GetChannelList = function()
		return 5, "WarlockRaiders", false
	end
	_G.ToggleChannelFrame = function()
		toggleChannelCalls = toggleChannelCalls + 1
	end
	_G.CreateFrame = function(_, name)
		return makeCollapsibleWidget(name)
	end

	local ok, err = pcall(function()
		local testNs = {
			UI = {},
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		loadfile("UI/MainFrame.lua")("OysterChat", testNs)
		loadfile("Init.lua")("OysterChat", testNs)

		testNs:InitializeDB()
		testNs.mainFrame = testNs.UI.MainFrame:Create(testNs)
		testNs:RefreshJoinedChannels()

		-- 1. Create Custom Channel Grouping "Raids"
		local grp = testNs:SaveCustomGroup(nil, "Raids", {
			RAID = true,
			PARTY = true,
			["CUSTOM:warlockraiders"] = true,
		})
		assertNotNil(grp)
		assertEqual(grp.name, "Raids")

		-- Seed history across member channels + non-member channel
		testNs.history:Add("PARTY", { ts = 10, author = "Healer", text = "p1", event = "CHAT_MSG_PARTY" })
		testNs.history:Add("CUSTOM:warlockraiders", { ts = 20, author = "Lock", text = "banish moon", event = "CHAT_MSG_CHANNEL" })
		testNs.history:Add("RAID", { ts = 30, author = "RL", text = "pulling", event = "CHAT_MSG_RAID" })
		testNs.history:Add("GUILD", { ts = 25, author = "G1", text = "not in raids group", event = "CHAT_MSG_GUILD" })

		testNs.selectedView = grp.id
		local entries, title = testNs:GetCurrentViewEntries()
		assertEqual(#entries, 3, "Raids group merges only member channels")
		assertEqual(entries[1].text, "p1")
		assertEqual(entries[2].text, "banish moon")
		assertEqual(entries[3].text, "pulling")
		assertTrue(string.find(title, "+ Raids", 1, true) ~= nil)

		assertTrue(testNs:IsViewShowingRoute(grp.id, { channelId = "RAID" }))
		assertTrue(testNs:IsViewShowingRoute(grp.id, { channelId = "CUSTOM:warlockraiders" }))
		assertFalse(testNs:IsViewShowingRoute(grp.id, { channelId = "GUILD" }))

		-- 2. Hide / Unhide channels in sidebar (cannot hide HOME)
		assertFalse(testNs:SetChannelHidden("HOME", true), "HOME cannot be hidden")
		assertTrue(testNs:SetChannelHidden("SAY_YELL", true))
		local sidebarList = testNs:GetSidebarChannels()
		local hasSayYell, hasRaids, hasWarlock = false, false, false
		for _, item in ipairs(sidebarList) do
			if item.id == "SAY_YELL" then hasSayYell = true end
			if item.id == grp.id then hasRaids = true end
			if item.id == "CUSTOM:warlockraiders" then hasWarlock = true end
		end
		assertFalse(hasSayYell, "SAY_YELL hidden from sidebar")
		assertTrue(hasRaids, "Raids group shown in sidebar")
		assertTrue(hasWarlock, "WarlockRaiders shown in sidebar")

		-- 3. Right-click context menu items for Custom channel & Group
		local custMenu = testNs:BuildChannelContextMenuItems({ id = "CUSTOM:warlockraiders", kind = "CUSTOM", label = "WarlockRaiders", channelIndex = 5 })
		local foundHomeToggle, foundShowHidden = false, false
		for _, m in ipairs(custMenu) do
			if m.text == "Show in Home Feed" then foundHomeToggle = true end
			if m.text and string.find(m.text, "Show Hidden:", 1, true) then foundShowHidden = true end
		end
		assertTrue(foundHomeToggle)
		assertTrue(foundShowHidden)

		testNs:UnhideAllChannels()
		assertEqual(#testNs:GetHiddenChannels(), 0)

		-- 4. Blizzard Channels button opens ToggleChannelFrame out of combat & blocks in combat
		inCombat = true
		assertFalse(testNs:OpenBlizzardChannelsFrame())
		assertEqual(toggleChannelCalls, 0)
		inCombat = false
		assertTrue(testNs:OpenBlizzardChannelsFrame())
		assertEqual(toggleChannelCalls, 1)

		-- 5. Collapsible sidebar hides sidebar + divider, re-anchors rightContainer, persists DB
		assertTrue(testNs:ToggleSidebarCollapsed())
		assertTrue(testNs:IsSidebarCollapsed())
		assertFalse(testNs.mainFrame.sidebarContainer:IsShown())
		assertFalse(testNs.mainFrame.divider:IsShown())
		assertEqual(testNs.mainFrame.sidebarToggleBtn.labelText:GetText(), ">")
		assertEqual(testNs.mainFrame.rightContainer.anchors[1][2], testNs.mainFrame.body)

		assertFalse(testNs:ToggleSidebarCollapsed())
		assertFalse(testNs:IsSidebarCollapsed())
		assertTrue(testNs.mainFrame.sidebarContainer:IsShown())
		assertTrue(testNs.mainFrame.divider:IsShown())
		assertEqual(testNs.mainFrame.sidebarToggleBtn.labelText:GetText(), "<")
		assertEqual(testNs.mainFrame.rightContainer.anchors[1][2], testNs.mainFrame.divider)

		-- 6. FormatEntry formats GUILD_NOTICE and custom channels with clickable tags
		local fmtNotice = testNs.FormatEntry({
			ts = 0,
			author = nil,
			text = "Cabel Senior has come online.",
			event = "CHAT_MSG_SYSTEM",
			sourceChannel = "GUILD_NOTICE",
		})
		assertTrue(string.find(fmtNotice, "|Hoysterchan:GUILD::Guild|h[G]|h Cabel Senior has come online.", 1, true) ~= nil, "guild notice format")

		local fmtCustom = testNs.FormatEntry({
			ts = 0,
			author = "Lock",
			text = "banish skull",
			event = "CHAT_MSG_CHANNEL",
			channelName = "WarlockRaiders",
			channelIndex = 5,
		})
		assertTrue(string.find(fmtCustom, "|Hoysterchan:CHANNEL:5:WarlockRaiders|h[WarlockRaiders]|h", 1, true) ~= nil, "custom channel tag format")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.GetChannelList = savedGetChanList
	_G.ToggleChannelFrame = savedToggleChannelFrame
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("UI/Sidebar + Config: dynamic custom/group rows, right-click menu, GroupPopup, and slash commands", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedGetChanList = _G.GetChannelList
	local savedToggleChannelFrame = _G.ToggleChannelFrame
	local savedChatFont = _G.ChatFontNormal
	local savedDefaultChat = _G.DEFAULT_CHAT_FRAME
	local savedSlashCmdList = _G.SlashCmdList
	local savedSlashOyster = _G.SLASH_OYSTERCHAT1
	local savedDB = _G.OysterChatDB

	local toggleChannelCalls = 0
	local function makeSidebarConfigWidget(wType, name)
		local scripts = {}
		local w = {
			wType = wType,
			name = name,
			shown = true,
			checked = false,
			text = "",
		}
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetResizeBounds() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:RegisterEvent() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetTextInsets() end
		function w:SetFocus() end
		function w:ClearFocus() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetChecked(v) self.checked = v and true or false end
		function w:GetChecked() return self.checked end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:IsMouseOver() return false end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(self) self.shown = true end,
				Hide = function(self) self.shown = false end,
				IsShown = function(self) return self.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function() return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end } end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			return fs
		end
		return w
	end

	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.DEFAULT_CHAT_FRAME = { AddMessage = function() end }
	_G.SlashCmdList = {}
	_G.SLASH_OYSTERCHAT1 = nil
	_G.OysterChatDB = nil
	_G.GetChannelList = function()
		return 5, "WarlockRaiders", false
	end
	_G.ToggleChannelFrame = function()
		toggleChannelCalls = toggleChannelCalls + 1
	end
	_G.CreateFrame = function(t, n)
		return makeSidebarConfigWidget(t, n)
	end

	local ok, err = pcall(function()
		local testNs = {
			UI = {},
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		loadfile("UI/MainFrame.lua")("OysterChat", testNs)
		loadfile("UI/Sidebar.lua")("OysterChat", testNs)
		loadfile("Config.lua")("OysterChat", testNs)
		loadfile("Init.lua")("OysterChat", testNs)

		testNs:InitializeDB()
		testNs.mainFrame = testNs.UI.MainFrame:Create(testNs)
		testNs.sidebar = testNs.UI.Sidebar:Create(makeSidebarConfigWidget("Frame", "SB"), testNs)
		testNs.Config:RegisterSlashCommands(testNs)
		testNs:RefreshJoinedChannels()

		-- Click Blizzard Channels button and '+' Add Grouping button in sidebar
		testNs.sidebar.blizzChBtn:GetScript("OnClick")(testNs.sidebar.blizzChBtn, "LeftButton")
		assertEqual(toggleChannelCalls, 1, "sidebar Ch button opens Blizzard Channels")

		testNs.sidebar.addGroupBtn:GetScript("OnClick")(testNs.sidebar.addGroupBtn, "LeftButton")
		assertNotNil(testNs.Config.groupPopup, "groupPopup created")
		assertTrue(testNs.Config.groupPopup:IsShown())

		-- GroupPopup validation: empty name rejected
		testNs.Config.groupPopup.nameBox:SetText("   ")
		testNs.Config.groupPopup.saveBtn:GetScript("OnClick")(testNs.Config.groupPopup.saveBtn)
		assertTrue(testNs.Config.groupPopup:IsShown(), "empty name keeps popup open with error")
		assertTrue(testNs.Config.groupPopup.errText:GetText() ~= "")

		-- Enter valid name + check Raid & WarlockRaiders -> Save closes popup and creates group
		testNs.Config.groupPopup.nameBox:SetText("Raids")
		for _, cb in ipairs(testNs.Config.groupPopup.channelCheckPool) do
			if cb:IsShown() and (cb.channelKey == "RAID" or cb.channelKey == "CUSTOM:warlockraiders") then
				cb:SetChecked(true)
			end
		end
		testNs.Config.groupPopup.saveBtn:GetScript("OnClick")(testNs.Config.groupPopup.saveBtn)
		assertFalse(testNs.Config.groupPopup:IsShown(), "valid save closes popup")
		assertEqual(#testNs:GetCustomGroups(), 1)
		assertEqual(testNs:GetCustomGroups()[1].name, "Raids")

		-- Right-clicking a sidebar row opens the Classic context menu populated with items
		local warlockRow = nil
		for _, row in ipairs(testNs.sidebar.channelRows) do
			if row:IsShown() and row.channelId == "CUSTOM:warlockraiders" then
				warlockRow = row
				break
			end
		end
		assertNotNil(warlockRow, "custom channel row rendered in sidebar")
		warlockRow:GetScript("OnClick")(warlockRow, "RightButton")
		assertNotNil(testNs.sidebar.contextMenu, "context menu created")
		assertTrue(testNs.sidebar.contextMenu:IsShown(), "context menu opens on right click")

		-- Slash commands /oyster utilityalpha and /oyster sidebar work
		testNs.Config:HandleSlashCommand("utilityalpha 55")
		assertEqual(math.floor(testNs:GetUtilityAlpha() * 100 + 0.5), 55)
		testNs.Config:HandleSlashCommand("sidebar")
		assertTrue(testNs:IsSidebarCollapsed())
		testNs.Config:HandleSlashCommand("channels")
		assertEqual(toggleChannelCalls, 2)

		-- Friendly Show Hidden labels for PARTY_RAID and custom GROUP:*
		local createdGroupId = testNs:GetCustomGroups()[1].id
		testNs:SetChannelHidden("PARTY_RAID", true)
		testNs:SetChannelHidden(createdGroupId, true)
		local homeMenu = testNs:BuildChannelContextMenuItems({ id = "HOME", kind = "HOME", label = "Home" })
		local sawPartyHidden, sawRaidsHidden, sawAutoCustom = false, false, false
		for _, item in ipairs(homeMenu) do
			if item.text == "Show Hidden: Party / Raid" then sawPartyHidden = true end
			if item.text == "Show Hidden: Raids" then sawRaidsHidden = true end
			if item.text == "Auto-Include Custom Channels" then sawAutoCustom = true end
		end
		assertTrue(sawAutoCustom, "HOME menu includes Auto-Include Custom Channels toggle")
		assertTrue(sawPartyHidden, "friendly label Show Hidden: Party / Raid")
		assertTrue(sawRaidsHidden, "friendly label Show Hidden: Raids")
		testNs:UnhideAllChannels()
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.GetChannelList = savedGetChanList
	_G.ToggleChannelFrame = savedToggleChannelFrame
	_G.ChatFontNormal = savedChatFont
	_G.DEFAULT_CHAT_FRAME = savedDefaultChat
	_G.SlashCmdList = savedSlashCmdList
	_G.SLASH_OYSTERCHAT1 = savedSlashOyster
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("UI/InputBar: matches editBox text color and bar border color to active chat channel", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedChatFont = _G.ChatFontNormal
	local savedChatTypeInfo = _G.ChatTypeInfo

	local function makeColorWidget()
		local scripts = {}
		local w = { text = "", textColor = nil, borderColor = nil }
		function w:SetAllPoints() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor(r, g, b, a) self.borderColor = { r, g, b, a } end
		function w:SetHeight() end
		function w:SetWidth() end
		function w:SetSize() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFrameStrata() end
		function w:SetClampedToScreen() end
		function w:EnableMouse() end
		function w:Show() end
		function w:Hide() end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor(r, g, b) self.textColor = { r, g, b } end
		function w:SetCursorPosition() end
		function w:SetFocus() end
		function w:ClearFocus() end
		function w:HasFocus() return false end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:CreateTexture()
			return { SetAllPoints = function() end, SetColorTexture = function() end }
		end
		function w:CreateFontString()
			local fs = { text = "", textColor = nil }
			function fs:SetPoint() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor(r, g, b) self.textColor = { r, g, b } end
			function fs:SetText(t) self.text = t end
			function fs:GetStringWidth() return 80 end
			return fs
		end
		return w
	end

	_G.UIParent = {}
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.ChatFontNormal = {}
	_G.ChatTypeInfo = nil
	_G.CreateFrame = function() return makeColorWidget() end

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		loadfile("UI/InputBar.lua")("OysterChat", testNs)
		local bar = testNs.UI.InputBar:Create(makeColorWidget(), {
			slashParser = SlashParser.New(),
			IsSecret = function() return false end,
		})

		-- Default Guild (green)
		assertEqual(bar.editBox.textColor[1], 0.25)
		assertEqual(bar.editBox.textColor[2], 1.0)
		assertEqual(bar.editBox.textColor[3], 0.25)
		assertEqual(bar.bar.borderColor[2], 1.0)

		-- Whisper (purple)
		bar:SetTarget("WHISPER", "Cabel Senior", nil, "Cabel Senior", false)
		assertEqual(bar.editBox.textColor[1], 1.0)
		assertEqual(bar.editBox.textColor[2], 0.50)
		assertEqual(bar.editBox.textColor[3], 1.0)
		assertEqual(bar.bar.borderColor[1], 1.0)
		assertEqual(bar.bar.borderColor[3], 1.0)

		-- Battle.net Whisper (blue)
		bar:SetTarget("BN_WHISPER", "Jaina", 42, "Jaina (BN)", false)
		assertEqual(bar.editBox.textColor[1], 0.0)
		assertEqual(bar.editBox.textColor[2], 0.80)
		assertEqual(bar.editBox.textColor[3], 1.0)

		-- ChatTypeInfo overrides (GUILD & CHANNEL2)
		_G.ChatTypeInfo = {
			GUILD = { r = 0.30, g = 0.90, b = 0.40 },
			CHANNEL2 = { r = 0.95, g = 0.75, b = 0.55 },
		}
		bar:SetTarget("GUILD", nil, nil, "Guild", false)
		assertEqual(bar.editBox.textColor[1], 0.30)
		assertEqual(bar.editBox.textColor[2], 0.90)
		assertEqual(bar.editBox.textColor[3], 0.40)

		bar:SetTarget("CHANNEL", 2, nil, "Channel 2 (Trade)", false)
		assertEqual(bar.editBox.textColor[1], 0.95)
		assertEqual(bar.editBox.textColor[2], 0.75)
		assertEqual(bar.editBox.textColor[3], 0.55)
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.ChatFontNormal = savedChatFont
	_G.ChatTypeInfo = savedChatTypeInfo

	if not ok then
		error(err, 2)
	end
end)

runTest("UI/InputBar + Init: forwards third-party slash output silently without showing ChatFrame1EditBox or duplicating CHAT_MSG_*", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedChatFont = _G.ChatFontNormal
	local savedIsSecret = _G.issecretvalue
	local savedHookSecureFunc = _G.hooksecurefunc
	local savedNativeBox = _G.ChatFrame1EditBox
	local savedChatUtil = _G.ChatFrameUtil
	local savedDefaultChat = _G.DEFAULT_CHAT_FRAME
	local savedTime = _G.time
	local savedDB = _G.OysterChatDB

	local secretStr = "__SECRET_ADDON_LINE__"
	local hooks = {}
	local nativeBoxScripts = {}
	local nativeAlphaHistory = {}

	local nativeBox = {
		text = "",
		alpha = 0,
		focused = false,
		SetText = function(self, t) self.text = t end,
		GetText = function(self) return self.text end,
		SetAlpha = function(self, a)
			self.alpha = a
			table.insert(nativeAlphaHistory, a)
		end,
		SetIgnoreParentAlpha = function() end,
		ClearFocus = function(self) self.focused = false end,
		SetFocus = function(self)
			self.focused = true
			if nativeBoxScripts.OnEditFocusGained then
				nativeBoxScripts.OnEditFocusGained(self)
			end
		end,
		HookScript = function(_, ev, fn)
			nativeBoxScripts[ev] = fn
		end,
	}

	local defaultChat = {}
	function defaultChat:AddMessage(text, r, g, b, id)
		if hooks[defaultChat] and hooks[defaultChat].AddMessage then
			hooks[defaultChat].AddMessage(self, text, r, g, b, id)
		end
	end

	local paneMessages = {}
	local utilMessages = {}

	local function makeSlashWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, text = "", focused = false, shown = true }
		function w:SetAllPoints() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetHeight() end
		function w:SetWidth() end
		function w:SetSize() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFrameStrata() end
		function w:SetClampedToScreen() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterEvent() end
		function w:RegisterForClicks() end
		function w:AddHistoryLine() end
		function w:Clear() end
		function w:AddMessage(msg, r, g, b)
			if name == "OysterChatMessageFrame" then
				table.insert(paneMessages, { msg = msg, r = r, g = g, b = b })
			end
		end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor() end
		function w:SetCursorPosition() end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return { SetAllPoints = function() end, SetColorTexture = function() end, SetSize = function() end, SetPoint = function() end, SetTexture = function() end, SetTexCoord = function() end, SetDesaturated = function() end, SetVertexColor = function() end }
		end
		function w:CreateFontString()
			local fs = { text = "" }
			function fs:SetPoint() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetStringWidth() return 80 end
			return fs
		end
		return w
	end

	_G.UIParent = {}
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.ChatFontNormal = {}
	_G.issecretvalue = function(v) return v == secretStr end
	_G.hooksecurefunc = function(tbl, method, fn)
		hooks[tbl] = hooks[tbl] or {}
		hooks[tbl][method] = fn
	end
	_G.ChatFrame1EditBox = nativeBox
	_G.DEFAULT_CHAT_FRAME = defaultChat
	_G.time = os.time
	_G.OysterChatDB = nil
	_G.CreateFrame = function(t, n)
		return makeSlashWidget(t, n)
	end

	local ok, err = pcall(function()
		local testNs = {
			UI = {
				UtilityFrame = {
					AddMessage = function(_, msg, r, g, b)
						table.insert(utilMessages, { msg = msg, r = r, g = g, b = b })
					end,
				},
			},
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		loadfile("UI/MessagePane.lua")("OysterChat", testNs)
		loadfile("UI/InputBar.lua")("OysterChat", testNs)
		loadfile("Config.lua")("OysterChat", testNs)
		loadfile("Init.lua")("OysterChat", testNs)

		testNs:InitializeDB()
		testNs.mainFrame = { IsShown = function() return true end }
		testNs.messagePane = testNs.UI.MessagePane:Create(makeSlashWidget("Frame", "PaneParent"), testNs)
		testNs.inputBar = testNs.UI.InputBar:Create(makeSlashWidget("Frame", "BarParent"), testNs)
		testNs:HookDefaultChatOutput()
		testNs.selectedView = "GUILD"

		local silentDuringSend = nil
		local nativeAllowedDuringSend = nil
		_G.ChatFrameUtil = {
			SendText = function(box)
				silentDuringSend = testNs.inputBar.executingSilentSlash
				nativeAllowedDuringSend = testNs.inputBar:IsNativeChatAllowed()
				-- Simulate addon focusing box or printing synchronous response
				box:SetFocus()
				defaultChat:AddMessage("SimpleHeal v1.0 Commands: /shf toggle", 0.4, 0.9, 1.0, nil)
				defaultChat:AddMessage("Type /help for a list of a few commands.", 1.0, 1.0, 0.0, 1)
			end,
		}

		testNs.inputBar.editBox:SetText("/shf help")
		testNs.inputBar.editBox:GetScript("OnEnterPressed")(testNs.inputBar.editBox)

		-- 1. Silent slash state & hidden native box
		assertTrue(silentDuringSend, "executingSilentSlash true during SendText")
		assertFalse(nativeAllowedDuringSend, "IsNativeChatAllowed stays false during silent slash")
		assertFalse(testNs.inputBar.executingSilentSlash, "executingSilentSlash reset after SendText")
		assertEqual(nativeBox.text, "", "ChatFrame1EditBox cleared")
		assertEqual(nativeBox.alpha, 0, "ChatFrame1EditBox stays hidden at alpha 0")
		for _, a in ipairs(nativeAlphaHistory) do
			assertEqual(a, 0, "ChatFrame1EditBox alpha never set to 1 during silent slash")
		end

		-- 2. Synchronous addon + Blizzard slash output appeared in both UtilityFrame and MessagePane without polluting GUILD history
		assertEqual(#utilMessages, 2, "both lines forwarded to UtilityFrame")
		assertEqual(#paneMessages, 2, "both lines forwarded to active MessagePane")
		assertTrue(string.find(paneMessages[1].msg, "SimpleHeal v1.0 Commands", 1, true) ~= nil)
		assertEqual(testNs.history:Count("UTILITY"), 2, "saved in UTILITY history")
		assertEqual(testNs.history:Count("GUILD"), 0, "did not pollute GUILD channel history")

		-- 3. Async CHAT_MSG_* calls on ChatFrame1 (with numeric id) while NOT executing silent slash are ignored (no duplicates!)
		defaultChat:AddMessage("[G] [Thrall]: For the Horde", 0.25, 1.0, 0.25, 4)
		assertEqual(#utilMessages, 2, "CHAT_MSG_* with id=4 not duplicated")
		assertEqual(#paneMessages, 2, "CHAT_MSG_* with id=4 not added to pane via AddMessage hook")

		-- 4. Standalone async print(...) / addon message (id == nil) IS captured
		defaultChat:AddMessage("Addon loaded cleanly.", 1, 1, 1, nil)
		assertEqual(#utilMessages, 3, "id=nil print output captured")
		assertEqual(#paneMessages, 3)

		-- 5. Copy popup entries include displayed addon output without polluting GUILD history
		local copyEntries = testNs:GetCurrentViewEntries()
		local copyPlain = testNs.Config.BuildCopyText(copyEntries, testNs.IsSecret)
		assertTrue(string.find(copyPlain, "SimpleHeal v1.0 Commands", 1, true) ~= nil, "Copy popup includes addon slash output")
		assertTrue(string.find(copyPlain, "Addon loaded cleanly.", 1, true) ~= nil, "Copy popup includes print output")
		assertEqual(testNs.history:Count("GUILD"), 0, "GUILD history still clean")

		testNs:RenderActiveView()
		local clearedCopyEntries = testNs:GetCurrentViewEntries()
		assertEqual(#clearedCopyEntries, 0, "re-rendering pane clears transient addon outputs")

		-- 6. Secret text never enters UTILITY history
		testNs:HandleDefaultChatAddMessage(secretStr, 1, 1, 1, nil)
		assertEqual(testNs.history:Count("UTILITY"), 3, "secret string excluded from UTILITY history")
		assertEqual(#paneMessages, 4, "secret string still displayed transiently")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.ChatFontNormal = savedChatFont
	_G.issecretvalue = savedIsSecret
	_G.hooksecurefunc = savedHookSecureFunc
	_G.ChatFrame1EditBox = savedNativeBox
	_G.ChatFrameUtil = savedChatUtil
	_G.DEFAULT_CHAT_FRAME = savedDefaultChat
	_G.time = savedTime
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("Sidebar + MainFrame + Init: protects unread/pinned DMs forever, persists across reload, and adds DM context menu", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedTime = _G.time
	local savedDB = _G.OysterChatDB
	local savedFriendList = _G.C_FriendList
	local savedBattleNet = _G.C_BattleNet

	local currentTime = 1000
	local ignoredPlayers = {}

	local function makeDMWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, shown = true, anchors = {} }
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint(...) table.insert(self.anchors, { ... }) end
		function w:ClearAllPoints() self.anchors = {} end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:RegisterEvent() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:IsMouseOver() return false end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(self) self.shown = true end,
				Hide = function(self) self.shown = false end,
				IsShown = function(self) return self.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function() return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end } end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true, color = nil }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor(r, g, b) self.color = { r, g, b } end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			return fs
		end
		return w
	end

	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.time = function() return currentTime end
	_G.OysterChatDB = nil
	_G.C_FriendList = {
		AddIgnore = function(name)
			table.insert(ignoredPlayers, name)
		end,
	}
	_G.C_BattleNet = {
		GetAccountInfoByID = function(id)
			if id == 77 then
				return { accountName = "Jaina" }
			end
			return nil
		end,
	}
	_G.CreateFrame = function(t, n)
		return makeDMWidget(t, n)
	end

	local ok, err = pcall(function()
		local testNs = {
			UI = {},
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		loadfile("UI/MainFrame.lua")("OysterChat", testNs)
		loadfile("UI/Sidebar.lua")("OysterChat", testNs)
		loadfile("Init.lua")("OysterChat", testNs)

		testNs:InitializeDB()
		testNs.mainFrame = testNs.UI.MainFrame:Create(testNs)
		testNs.sidebar = testNs.UI.Sidebar:Create(testNs.mainFrame.sidebarContainer, testNs)

		-- 1. Create a read DM ("WHISPER:ReadFriend"), an unread Whisper ("WHISPER:Cabel Senior"), and an unread BNet DM ("BN:77")
		testNs.sidebar:EnsureDM("WHISPER:ReadFriend", "ReadFriend", false, nil, 1000)
		testNs.sidebar:EnsureDM("WHISPER:Cabel Senior", "Cabel Senior", false, nil, 1000)
		testNs.sidebar:IncrementUnread("WHISPER:Cabel Senior")
		testNs.sidebar:EnsureDM("BN:77", "Jaina", true, 77, 1000)
		testNs.sidebar:IncrementUnread("BN:77")

		assertEqual(testNs:GetDMUnreadCount("WHISPER:Cabel Senior"), 1, "unread Whisper persisted to DB")
		assertEqual(testNs:GetDMUnreadCount("BN:77"), 1, "unread BNet DM persisted to DB")

		-- Seed history so we can test /reload hydration later
		testNs.history:Add("WHISPER:ReadFriend", { ts = 1000, author = "ReadFriend", text = "old read", event = "CHAT_MSG_WHISPER" })
		testNs.history:Add("WHISPER:Cabel Senior", { ts = 1000, author = "Cabel Senior", text = "hey need tank", event = "CHAT_MSG_WHISPER" })
		testNs.history:Add("BN:77", { ts = 1000, author = "Jaina", text = "ping", event = "CHAT_MSG_BN_WHISPER", bnetID = 77 })

		-- 2. Collapsed sidebar shows ">!" while unread DMs exist
		testNs:SetSidebarCollapsed(true)
		assertEqual(testNs.mainFrame.sidebarToggleBtn.labelText:GetText(), ">!", "collapsed toggle warns with >! when DMs unread")
		testNs:SetSidebarCollapsed(false)
		assertEqual(testNs.mainFrame.sidebarToggleBtn.labelText:GetText(), "<")

		-- 3. After 10 hours (currentTime = 37000): ReadFriend expires, unread Cabel Senior & BNet Jaina stay!
		currentTime = 37000
		testNs.sidebar:PruneExpiredDMs(currentTime)
		assertNil(testNs.sidebar:GetDMInfo("WHISPER:ReadFriend"), "read DM expired after timeout")
		assertNotNil(testNs.sidebar:GetDMInfo("WHISPER:Cabel Senior"), "unread Whisper NEVER pruned after 10 hours")
		assertNotNil(testNs.sidebar:GetDMInfo("BN:77"), "unread BNet DM NEVER pruned after 10 hours")

		-- 4. Simulated /reload: re-initialize DB + fresh Sidebar + HydrateDMsFromHistory at currentTime = 37000
		testNs:InitializeDB()
		testNs.sidebar = testNs.UI.Sidebar:Create(testNs.mainFrame.sidebarContainer, testNs)
		testNs:HydrateDMsFromHistory()
		assertNil(testNs.sidebar:GetDMInfo("WHISPER:ReadFriend"), "expired read DM stays hidden on reload")
		assertNotNil(testNs.sidebar:GetDMInfo("WHISPER:Cabel Senior"), "unread Whisper hydrated on reload despite old ts")
		assertNotNil(testNs.sidebar:GetDMInfo("BN:77"), "unread BNet DM hydrated on reload despite old ts")
		assertEqual(testNs.sidebar.unreadCounts["WHISPER:Cabel Senior"], 1, "unread badge restored on reload")
		assertEqual(testNs.sidebar.unreadCounts["BN:77"], 1, "BNet unread badge restored on reload")

		-- 5. Selecting/reading Cabel Senior clears unread & resets grace timer so immediate prune tick doesn't vanish it!
		testNs:SelectChannel("WHISPER:Cabel Senior")
		assertEqual(testNs:GetDMUnreadCount("WHISPER:Cabel Senior"), 0, "persisted unread cleared when read")
		assertEqual(testNs.sidebar.activeDMs["WHISPER:Cabel Senior"].lastActivity, 37000, "reading refreshes lastActivity grace period")
		testNs.sidebar:PruneExpiredDMs(37010)
		assertNotNil(testNs.sidebar:GetDMInfo("WHISPER:Cabel Senior"), "still present right after reading")

		-- Pinning protects even after leaving & timeout elapsing
		testNs:SelectChannel("HOME")
		testNs:SetDMPinned("WHISPER:Cabel Senior", true)
		currentTime = 40000
		testNs.sidebar:PruneExpiredDMs(currentTime)
		assertNotNil(testNs.sidebar:GetDMInfo("WHISPER:Cabel Senior"), "pinned DM never pruned even when read")
		testNs:SetDMPinned("WHISPER:Cabel Senior", false)
		testNs.sidebar:PruneExpiredDMs(currentTime)
		assertNil(testNs.sidebar:GetDMInfo("WHISPER:Cabel Senior"), "unpinned read DM prunes cleanly after timeout")

		-- 6. DM Right-Click context menu: BNet vs Whisper Ignore + Mark as Unread + Dismiss
		local bnMenu = testNs:BuildDMContextMenuItems("BN:77")
		local sawMarkRead, sawPin, sawDismiss, sawIgnore = false, false, false, false
		for _, item in ipairs(bnMenu) do
			if item.text == "Mark as Read" then sawMarkRead = true end
			if item.text == "Pin in Direct Messages" then sawPin = true end
			if item.text == "Dismiss Conversation" then sawDismiss = true end
			if item.text and string.find(item.text, "Ignore", 1, true) then sawIgnore = true end
		end
		assertTrue(sawMarkRead and sawPin and sawDismiss)
		assertFalse(sawIgnore, "BNet DM menu does not show WoW character Ignore")

		testNs.sidebar:EnsureDM("WHISPER:Spammer", "Spammer", false, nil, currentTime)
		local spMenu = testNs:BuildDMContextMenuItems("WHISPER:Spammer")
		local ignoreItem = nil
		for _, item in ipairs(spMenu) do
			if item.text == "Ignore Spammer" then
				ignoreItem = item
			end
		end
		assertNotNil(ignoreItem, "Whisper DM menu offers Ignore Spammer")
		ignoreItem.onClick()
		assertEqual(ignoredPlayers[1], "Spammer")
		assertNil(testNs.sidebar:GetDMInfo("WHISPER:Spammer"), "Ignored DM dismissed immediately")

		-- Mark BN:77 as Read clears collapsed badge back to ">"
		testNs:SetSidebarCollapsed(true)
		assertEqual(testNs.mainFrame.sidebarToggleBtn.labelText:GetText(), ">!")
		testNs:SelectChannel("BN:77")
		assertEqual(testNs.mainFrame.sidebarToggleBtn.labelText:GetText(), ">", "toggle returns to '>' after reading last unread DM")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.time = savedTime
	_G.OysterChatDB = savedDB
	_G.C_FriendList = savedFriendList
	_G.C_BattleNet = savedBattleNet

	if not ok then
		error(err, 2)
	end
end)

--------------------------------------------------------------------------------
-- 8. Phase 5 Features (Minimap, Combat Interactions, Links, Slash Views, Compact Sidebar, Icons)
--------------------------------------------------------------------------------
runTest("UI/MinimapButton: supports standalone OneForAll-compatible button and LibDBIcon", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedMinimap = _G.Minimap
	local savedSettings = _G.Settings
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedLibStub = _G.LibStub
	local savedCompartment = _G.AddonCompartmentFrame
	local savedDB = _G.OysterChatDB

	local createdByName = {}
	local openedCategory = nil
	local compartmentEntry = nil

	local function makeMMWidget(wType, name, parent)
		local scripts = {}
		local w = {
			wType = wType,
			name = name,
			parent = parent,
			shown = true,
			width = 31,
			height = 31,
			strata = "MEDIUM",
			level = 1,
			points = {},
		}
		function w:GetName() return self.name end
		function w:SetParent(p) self.parent = p end
		function w:GetParent() return self.parent end
		function w:SetSize(wi, hi) self.width = wi; self.height = hi end
		function w:GetWidth() return self.width end
		function w:GetHeight() return self.height end
		function w:SetFrameStrata(s) self.strata = s end
		function w:GetFrameStrata() return self.strata end
		function w:SetFrameLevel(l) self.level = l end
		function w:GetFrameLevel() return self.level end
		function w:SetPoint(...) table.insert(self.points, { ... }) end
		function w:ClearAllPoints() self.points = {} end
		function w:GetNumPoints() return #self.points end
		function w:GetPoint(i) return unpack(self.points[i] or {}) end
		function w:RegisterForClicks() end
		function w:RegisterForDrag() end
		function w:RegisterEvent() end
		function w:HookScript() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateMaskTexture()
			return { SetTexture = function() end, SetAllPoints = function() end }
		end
		function w:CreateTexture()
			return {
				SetSize = function() end,
				SetPoint = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				AddMaskTexture = function() end,
			}
		end
		if name then
			createdByName[name] = w
		end
		return w
	end

	local minimapMock = {
		width = 140,
		GetWidth = function(self) return self.width end,
		GetFrameLevel = function() return 2 end,
		GetCenter = function() return 500, 500 end,
		HookScript = function() end,
	}

	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.Minimap = minimapMock
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.LibStub = nil
	_G.OysterChatDB = nil
	_G.Settings = {
		OpenToCategory = function(id) openedCategory = id end,
	}
	_G.AddonCompartmentFrame = {
		RegisterAddon = function(_, entry) compartmentEntry = entry end,
	}
	_G.CreateFrame = function(t, n, p)
		return makeMMWidget(t, n, p)
	end

	local ok, err = pcall(function()
		local testNs = {
			UI = {},
			Config = { categoryID = 42 },
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		loadfile("UI/MinimapButton.lua")("OysterChat", testNs)
		loadfile("Init.lua")("OysterChat", testNs)

		testNs:InitializeDB()
		local mainShown = true
		testNs.mainFrame = {
			IsShown = function() return mainShown end,
			Show = function() mainShown = true end,
			Hide = function() mainShown = false end,
		}
		testNs.utilityFrame = {
			Show = function() end,
			Hide = function() end,
		}

		-- 1. Standalone button compatible with OneForAll's collector
		testNs.minimapButton = testNs.UI.MinimapButton:Create(testNs)
		local btn = createdByName["OysterChatMinimapButton"]
		assertNotNil(btn, "standalone minimap button created")
		assertEqual(btn:GetName(), "OysterChatMinimapButton")
		assertEqual(btn:GetParent(), minimapMock)
		assertEqual(btn:GetWidth(), 31)
		assertEqual(btn:GetHeight(), 31)
		assertTrue(#btn.points > 0, "button anchored to Minimap initially")
		assertNotNil(compartmentEntry, "AddonCompartmentFrame registered")

		-- Left-click opens Settings; Right-click toggles windows
		btn:GetScript("OnClick")(btn, "LeftButton")
		assertEqual(openedCategory, 42, "Left-click opens OysterChat settings")
		btn:GetScript("OnClick")(btn, "RightButton")
		assertFalse(mainShown, "Right-click hides windows")
		btn:GetScript("OnClick")(btn, "RightButton")
		assertTrue(mainShown, "second Right-click shows windows")

		-- Show/Hide persistence
		testNs:SetMinimapButtonShown(false)
		assertFalse(testNs:IsMinimapButtonShown())
		assertFalse(btn:IsShown())
		assertTrue(testNs.db.profile.minimap.hide)
		testNs:SetMinimapButtonShown(true)
		assertTrue(testNs:IsMinimapButtonShown())
		assertTrue(btn:IsShown())

		-- Reparented into OneForAll collector bar -> UpdatePosition must NOT override points
		local collectorBar = { name = "OneForAllMinimapCollectorBar" }
		btn.parent = collectorBar
		btn.points = { { "CENTER", collectorBar, "TOPLEFT", 20, -20 } }
		testNs.minimapButton:UpdatePosition()
		assertEqual(btn.points[1][2], collectorBar, "UpdatePosition leaves collected parent anchor intact")

		-- 2. Optional LibDataBroker / LibDBIcon path
		local registeredObj, registeredName, ldbiAction = nil, nil, nil
		local ldbStub = {
			NewDataObject = function(_, name, obj)
				registeredName = name
				registeredObj = obj
				return obj
			end,
		}
		local ldbiStub = {
			Register = function(_, name, obj)
				registeredName = name
				registeredObj = obj
			end,
			Show = function(_, name) ldbiAction = "SHOW:" .. name end,
			Hide = function(_, name) ldbiAction = "HIDE:" .. name end,
			GetMinimapButton = function() return { name = "LibDBIcon10_OysterChat" } end,
		}
		_G.LibStub = function(libName)
			if libName == "LibDataBroker-1.1" then return ldbStub end
			if libName == "LibDBIcon-1.0" then return ldbiStub end
			return nil
		end
		local ldbNs = { UI = {}, Config = { categoryID = 99 }, History = History, Router = Router, SlashParser = SlashParser, KeywordMatcher = KeywordMatcher, AutoComplete = AutoComplete }
		loadfile("UI/MinimapButton.lua")("OysterChat", ldbNs)
		loadfile("Init.lua")("OysterChat", ldbNs)
		ldbNs:InitializeDB()
		ldbNs.minimapButton = ldbNs.UI.MinimapButton:Create(ldbNs)
		assertEqual(registeredName, "OysterChat", "LibDBIcon registers OysterChat")
		assertEqual(ldbiAction, "SHOW:OysterChat")
		registeredObj.OnClick(nil, "LeftButton")
		assertEqual(openedCategory, 99, "LibDBIcon Left-click opens Settings")
		ldbNs:SetMinimapButtonShown(false)
		assertEqual(ldbiAction, "HIDE:OysterChat")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.Minimap = savedMinimap
	_G.Settings = savedSettings
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.LibStub = savedLibStub
	_G.AddonCompartmentFrame = savedCompartment
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("UI/Toast + Init: respects allowCombatInteractions setting in combat", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedCTimer = _G.C_Timer
	local savedDB = _G.OysterChatDB

	local inCombat = false
	local framesByName = {}

	local function makeCombatToastWidget(frameType, name)
		local scripts = {}
		local f = { frameType = frameType, name = name, shown = false, mouseEnabled = true, scripts = scripts, textValue = "" }
		function f:SetSize() end
		function f:SetMovable() end
		function f:SetClampedToScreen() end
		function f:SetFrameStrata() end
		function f:SetBackdrop() end
		function f:SetBackdropColor() end
		function f:SetBackdropBorderColor() end
		function f:RegisterForDrag() end
		function f:RegisterForClicks() end
		function f:RegisterEvent() end
		function f:ClearAllPoints() end
		function f:SetPoint() end
		function f:SetAlpha() end
		function f:EnableMouse(flag) self.mouseEnabled = flag and true or false end
		function f:Show() self.shown = true end
		function f:Hide() self.shown = false end
		function f:IsShown() return self.shown end
		function f:SetScript(ev, fn) scripts[ev] = fn end
		function f:GetScript(ev) return scripts[ev] end
		function f:CreateTexture()
			return { SetWidth = function() end, SetSize = function() end, SetPoint = function() end, SetColorTexture = function() end, SetTexture = function() end, SetTexCoord = function() end }
		end
		function f:CreateFontString()
			local fs = { text = "" }
			function fs:SetPoint() end
			function fs:SetJustifyH() end
			function fs:SetJustifyV() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			return fs
		end
		if name then
			framesByName[name] = f
		end
		return f
	end

	_G.UIParent = {}
	_G.InCombatLockdown = function() return inCombat end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.C_Timer = nil
	_G.OysterChatDB = nil
	_G.CreateFrame = makeCombatToastWidget

	local ok, err = pcall(function()
		local testNs = { UI = {}, History = History, Router = Router, SlashParser = SlashParser, KeywordMatcher = KeywordMatcher, AutoComplete = AutoComplete }
		loadfile("UI/Toast.lua")("OysterChat", testNs)
		loadfile("Init.lua")("OysterChat", testNs)
		testNs:InitializeDB()

		local focusedCalls = 0
		local selectedChan = nil
		testNs.SelectChannel = function(_, cid) selectedChan = cid end
		testNs.inputBar = { Focus = function() focusedCalls = focusedCalls + 1 end, SetTarget = function() focusedCalls = focusedCalls + 1 end }
		testNs.toast = testNs.UI.Toast:Create(testNs)

		-- Default: combat clicks disabled
		assertFalse(testNs:IsAllowCombatInteractions())
		inCombat = true
		testNs.toast:OnCombatStart()
		local card = testNs.toast:ShowToast({ channelId = "WHISPER:Bob", title = "Whisper from Bob", body = "help!" })
		assertFalse(card.mouseEnabled, "toast click-through in combat by default")
		assertEqual(card.hintText:GetText(), "In Combat")
		card:GetScript("OnClick")(card, "LeftButton")
		assertEqual(focusedCalls, 0, "combat click ignored when setting is off")

		-- Enable combat interactions
		testNs:SetAllowCombatInteractions(true)
		assertTrue(testNs:IsAllowCombatInteractions())
		assertTrue(card.mouseEnabled, "toggling setting ON immediately enables mouse on shown toast")
		assertEqual(card.hintText:GetText(), "Click to reply")
		card:GetScript("OnClick")(card, "LeftButton")
		assertEqual(selectedChan, "WHISPER:Bob")
		assertEqual(focusedCalls, 1, "combat click focuses input when setting is ON")

		-- Hyperlink click in combat obeys setting
		assertTrue(testNs:HandleHyperlinkClick("player:Alice", "|Hplayer:Alice|h[Alice]|h", "LeftButton"))
		assertEqual(focusedCalls, 2, "player link click focuses input in combat when setting is ON")

		-- Toggling OFF again restores click-through in combat
		testNs:SetAllowCombatInteractions(false)
		local card2 = testNs.toast:ShowToast({ channelId = "GUILD", title = "Mention", body = "ping" })
		assertFalse(card2.mouseEnabled, "click-through restored when setting disabled in combat")
		card2:GetScript("OnClick")(card2, "LeftButton")
		assertEqual(focusedCalls, 2, "combat toast click blocked again")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.C_Timer = savedCTimer
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("UI/InputBar + Init: Shift+click item linking works in & out of combat, deduplicates ticks, and guards secrets", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedHookSecureFunc = _G.hooksecurefunc
	local savedChatFrameUtil = _G.ChatFrameUtil
	local savedChatEditInsert = _G.ChatEdit_InsertLink
	local savedHandleMod = _G.HandleModifiedItemClick
	local savedIsModClick = _G.IsModifiedClick
	local savedIsShift = _G.IsShiftKeyDown
	local savedGetTime = _G.GetTime
	local savedStackSplit = _G.StackSplitFrame
	local savedDB = _G.OysterChatDB

	local inCombat = false
	local nowTime = 100.5
	local hooks = {}
	local stackSplitHooks = {}
	local modChatLink = false
	local shiftDown = false
	local secretLink = "__SECRET_LINK__"

	local function makeLinkWidget()
		local scripts = {}
		local w = { text = "", focused = false, shown = true }
		function w:SetAllPoints() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetHeight() end
		function w:SetWidth() end
		function w:SetSize() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFrameStrata() end
		function w:SetClampedToScreen() end
		function w:EnableMouse() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:Insert(t) self.text = (self.text or "") .. t end
		function w:SetCursorPosition() end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:RegisterEvent() end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return { SetAllPoints = function() end, SetColorTexture = function() end }
		end
		function w:CreateFontString()
			local fs = { text = "" }
			function fs:SetPoint() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetStringWidth() return 80 end
			return fs
		end
		return w
	end

	_G.UIParent = {}
	_G.InCombatLockdown = function() return inCombat end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function(v) return v == secretLink end
	_G.ChatFontNormal = {}
	_G.GetTime = function() return nowTime end
	_G.IsModifiedClick = function(action)
		if action == "CHATLINK" then return modChatLink end
		return false
	end
	_G.IsShiftKeyDown = function() return shiftDown end
	_G.OysterChatDB = nil
	_G.hooksecurefunc = function(arg1, arg2, arg3)
		if type(arg1) == "table" then
			hooks[arg2] = arg3
		else
			hooks[arg1] = arg2
		end
	end
	_G.ChatFrameUtil = { InsertLink = function() end }
	_G.ChatEdit_InsertLink = function() end
	_G.HandleModifiedItemClick = function() end
	_G.StackSplitFrame = {
		shown = false,
		Hide = function(self) self.shown = false end,
		HookScript = function(_, ev, fn) stackSplitHooks[ev] = fn end,
	}
	_G.CreateFrame = makeLinkWidget

	local ok, err = pcall(function()
		local testNs = { UI = {}, History = History, Router = Router, SlashParser = SlashParser, KeywordMatcher = KeywordMatcher, AutoComplete = AutoComplete }
		loadfile("UI/InputBar.lua")("OysterChat", testNs)
		loadfile("Init.lua")("OysterChat", testNs)
		testNs:InitializeDB()
		testNs.inputBar = testNs.UI.InputBar:Create(makeLinkWidget(), testNs)

		local thunderfury = "|cffff8000|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r"

		-- 1. Unfocused input box does NOT capture links
		hooks["ChatEdit_InsertLink"](thunderfury)
		assertEqual(testNs.inputBar.editBox:GetText(), "", "unfocused editBox ignores link")

		-- 2. Focused + ChatFrameUtil.InsertLink + same-tick dedup with ChatEdit_InsertLink
		testNs.inputBar:Focus()
		hooks["InsertLink"](thunderfury)
		assertEqual(testNs.inputBar.editBox:GetText(), thunderfury, "ChatFrameUtil.InsertLink inserts link")
		hooks["ChatEdit_InsertLink"](thunderfury)
		assertEqual(testNs.inputBar.editBox:GetText(), thunderfury, "duplicate same-tick ChatEdit_InsertLink ignored")

		-- 3. StackSplitFrame auto-hides on same-tick link out of combat
		_G.StackSplitFrame.shown = true
		stackSplitHooks["OnShow"](_G.StackSplitFrame)
		assertFalse(_G.StackSplitFrame.shown, "StackSplitFrame hidden after Shift+click link")

		-- 4. Next tick + combat lockdown -> still inserts via HandleModifiedItemClick(CHATLINK) and HandleHyperlinkClick
		inCombat = true
		nowTime = 101.0
		modChatLink = true
		local flasks = "|cff1eff00|Hitem:13510::::::::60:::::|h[Flask]|h|r"
		hooks["HandleModifiedItemClick"](flasks)
		assertEqual(testNs.inputBar.editBox:GetText(), thunderfury .. flasks, "HandleModifiedItemClick inserts link in combat")

		nowTime = 102.0
		shiftDown = true
		local lotus = "|cff1eff00|Hitem:13468::::::::60:::::|h[Black Lotus]|h|r"
		assertTrue(testNs:HandleHyperlinkClick("item:13468", lotus, "LeftButton"))
		assertEqual(testNs.inputBar.editBox:GetText(), thunderfury .. flasks .. lotus, "Shift+clicking chat link inserts into editBox")

		-- 5. Secret link safely ignored
		nowTime = 103.0
		assertFalse(testNs.inputBar:InsertLink(secretLink), "secret link rejected safely")
		assertEqual(testNs.inputBar.editBox:GetText(), thunderfury .. flasks .. lotus)
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.hooksecurefunc = savedHookSecureFunc
	_G.ChatFrameUtil = savedChatFrameUtil
	_G.ChatEdit_InsertLink = savedChatEditInsert
	_G.HandleModifiedItemClick = savedHandleMod
	_G.IsModifiedClick = savedIsModClick
	_G.IsShiftKeyDown = savedIsShift
	_G.GetTime = savedGetTime
	_G.StackSplitFrame = savedStackSplit
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("SlashParser + InputBar + Init: slash commands auto-switch views in & out of combat including /r and /h", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedSlashCmdList = _G.SlashCmdList
	local savedSlashOyster = _G.SLASH_OYSTERCHAT1
	local savedDB = _G.OysterChatDB

	local inCombat = false

	local function makeSlashViewWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, text = "", focused = false, shown = true }
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterEvent() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:Clear() end
		function w:AddMessage() end
		function w:AddHistoryLine() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:IsMouseOver() return false end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor() end
		function w:SetCursorPosition() end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			return fs
		end
		return w
	end

	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return inCombat end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.time = function() return 2000 end
	_G.OysterChatDB = nil
	_G.CreateFrame = makeSlashViewWidget

	local ok, err = pcall(function()
		local testNs = { UI = {}, History = History, Router = Router, SlashParser = SlashParser, KeywordMatcher = KeywordMatcher, AutoComplete = AutoComplete }
		loadfile("UI/MainFrame.lua")("OysterChat", testNs)
		loadfile("UI/Sidebar.lua")("OysterChat", testNs)
		loadfile("UI/MessagePane.lua")("OysterChat", testNs)
		loadfile("UI/InputBar.lua")("OysterChat", testNs)
		loadfile("Init.lua")("OysterChat", testNs)

		testNs:InitializeDB()
		testNs.mainFrame = testNs.UI.MainFrame:Create(testNs)
		testNs.sidebar = testNs.UI.Sidebar:Create(testNs.mainFrame.sidebarContainer, testNs)
		testNs.messagePane = testNs.UI.MessagePane:Create(testNs.mainFrame.paneContainer, testNs)
		testNs.inputBar = testNs.UI.InputBar:Create(testNs.mainFrame.inputContainer, testNs)
		testNs.lastReply = { chatType = "WHISPER", target = "Cabel Senior" }
		testNs:SelectChannel("HOME")

		-- 1. /g + space switches view to GUILD
		testNs.inputBar.editBox:SetText("/g ")
		testNs.inputBar.editBox:GetScript("OnTextChanged")(testNs.inputBar.editBox, true)
		assertEqual(testNs.selectedView, "GUILD", "/g switches view to GUILD")
		assertEqual(testNs.inputBar.target.chatType, "GUILD")

		-- 2. /h + space returns to HOME and clears draft
		testNs.inputBar.editBox:SetText("/h ")
		testNs.inputBar.editBox:GetScript("OnTextChanged")(testNs.inputBar.editBox, true)
		assertEqual(testNs.selectedView, "HOME", "/h switches back to HOME")
		assertEqual(testNs.inputBar.editBox:GetText(), "")

		-- 3. In combat: /r + Enter (no trailing space) opens Cabel Senior DM window and keeps focus
		inCombat = true
		testNs.inputBar:OnCombatStart()
		testNs.inputBar:Focus("/r")
		testNs.inputBar.editBox:GetScript("OnEnterPressed")(testNs.inputBar.editBox)
		assertEqual(testNs.selectedView, "WHISPER:Cabel Senior", "/r in combat opens whisper DM window")
		assertNotNil(testNs.sidebar:GetDMInfo("WHISPER:Cabel Senior"), "/r ensures DM row exists")
		assertEqual(testNs.inputBar.target.chatType, "WHISPER")
		assertEqual(testNs.inputBar.editBox:GetText(), "")

		-- 4. /p + Enter in combat opens PARTY_RAID view
		testNs.inputBar.editBox:SetText("/p")
		testNs.inputBar.editBox:GetScript("OnEnterPressed")(testNs.inputBar.editBox)
		assertEqual(testNs.selectedView, "PARTY_RAID", "/p opens Party / Raid window in combat")

		-- 5. /s + space in combat opens SAY_YELL view
		testNs.inputBar.editBox:SetText("/s ")
		testNs.inputBar.editBox:GetScript("OnTextChanged")(testNs.inputBar.editBox, true)
		assertEqual(testNs.selectedView, "SAY_YELL", "/s opens Say / Yell window in combat")

		-- 6. /h + Enter in combat returns to HOME + lastSocialTarget (SAY)
		testNs.inputBar.editBox:SetText("/h")
		testNs.inputBar.editBox:GetScript("OnEnterPressed")(testNs.inputBar.editBox)
		assertEqual(testNs.selectedView, "HOME", "/h returns to Home in combat")
		assertEqual(testNs.inputBar.target.chatType, "SAY", "/h uses lastSocialTarget")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.SlashCmdList = savedSlashCmdList
	_G.SLASH_OYSTERCHAT1 = savedSlashOyster
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("MainFrame + Sidebar + Init: 3-state sidebar (< / > / v), compact DM labels, and mode persistence", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedDB = _G.OysterChatDB

	local function makeModeWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, shown = true, width = 148, height = 20 }
		function w:SetAllPoints() end
		function w:SetSize(wi, hi) self.width = wi; self.height = hi end
		function w:SetWidth(wi) self.width = wi end
		function w:GetWidth() return self.width end
		function w:SetHeight(hi) self.height = hi end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:RegisterEvent() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:IsMouseOver() return false end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			return fs
		end
		return w
	end

	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.OysterChatDB = nil
	_G.CreateFrame = makeModeWidget

	local ok, err = pcall(function()
		local testNs = { UI = {}, History = History, Router = Router, SlashParser = SlashParser, KeywordMatcher = KeywordMatcher, AutoComplete = AutoComplete }
		loadfile("UI/MainFrame.lua")("OysterChat", testNs)
		loadfile("UI/Sidebar.lua")("OysterChat", testNs)
		loadfile("Init.lua")("OysterChat", testNs)

		-- Compact DM helper unit assertions
		assertEqual(testNs.UI.Sidebar.GetCompactDMLabel("Cabel Senior"), "Cabe")
		assertEqual(testNs.UI.Sidebar.GetCompactDMLabel("Al"), "Al")
		assertEqual(testNs.UI.Sidebar.GetCompactDMLabel("Thrall-Stormrage"), "Thra")

		testNs:InitializeDB()
		testNs.mainFrame = testNs.UI.MainFrame:Create(testNs)
		testNs.sidebar = testNs.UI.Sidebar:Create(testNs.mainFrame.sidebarContainer, testNs)
		testNs:SetSidebarMode(testNs:GetSidebarMode())

		testNs.sidebar:EnsureDM("WHISPER:Cabel Senior", "Cabel Senior", false, nil, 100)
		testNs.sidebar:EnsureDM("BN:77", "Al", true, 77, 99)

		-- Initial expanded state
		assertEqual(testNs:GetSidebarMode(), "expanded")
		assertEqual(testNs.mainFrame.sidebarToggleBtn.labelText:GetText(), "<")
		assertEqual(testNs.mainFrame.sidebarContainer:GetWidth(), 148)
		assertEqual(testNs.sidebar.dmHeader:GetText(), "DIRECT MESSAGES")

		-- Right-click toggle -> compact icon strip ("v")
		testNs.mainFrame.sidebarToggleBtn:GetScript("OnClick")(testNs.mainFrame.sidebarToggleBtn, "RightButton")
		assertEqual(testNs:GetSidebarMode(), "compact")
		assertEqual(testNs.mainFrame.sidebarToggleBtn.labelText:GetText(), "v")
		assertEqual(testNs.mainFrame.sidebarContainer:GetWidth(), 42)
		assertTrue(testNs.mainFrame.sidebarContainer:IsShown())
		assertFalse(testNs.sidebar.blizzChBtn:IsShown(), "compact mode hides Ch button")
		assertEqual(testNs.sidebar.dmHeader:GetText(), "DM")
		assertEqual(testNs.sidebar.dmRows[1].label:GetText(), "Al", "most recent DM row stays Al")
		assertEqual(testNs.sidebar.dmRows[2].label:GetText(), "Cabe", "second DM truncated to Cabe")
		assertTrue(string.find(testNs.sidebar.channelRows[1].label:GetText(), "|T", 1, true) ~= nil, "compact home row displays icon tag")

		-- Full simulated reload / login persistence across all 3 states ("compact", "collapsed", "expanded")
		local persistedCompactDB = _G.OysterChatDB
		assertEqual(persistedCompactDB.profile.sidebarMode, "compact")
		local function assertReloadRestores(expectedMode, expectedGlyph, expectedWidth, expectedShown, expectedHeader)
			local freshNs = { UI = {}, History = History, Router = Router, SlashParser = SlashParser, KeywordMatcher = KeywordMatcher, AutoComplete = AutoComplete }
			loadfile("UI/MainFrame.lua")("OysterChat", freshNs)
			loadfile("UI/Sidebar.lua")("OysterChat", freshNs)
			loadfile("Init.lua")("OysterChat", freshNs)
			freshNs:InitializeDB()
			freshNs.mainFrame = freshNs.UI.MainFrame:Create(freshNs)
			freshNs.sidebar = freshNs.UI.Sidebar:Create(freshNs.mainFrame.sidebarContainer, freshNs)
			assertEqual(freshNs:GetSidebarMode(), expectedMode, "reload GetSidebarMode " .. expectedMode)
			assertEqual(freshNs.UI.MainFrame.sidebarMode, expectedMode, "MainFrame starts in " .. expectedMode)
			assertEqual(freshNs.mainFrame.sidebarToggleBtn.labelText:GetText(), expectedGlyph, "toggle glyph on reload " .. expectedGlyph)
			assertEqual(freshNs.mainFrame.sidebarContainer:IsShown(), expectedShown, "container shown on reload " .. expectedMode)
			if expectedShown then
				assertEqual(freshNs.mainFrame.sidebarContainer:GetWidth(), expectedWidth, "container width on reload " .. expectedMode)
			end
			assertEqual(freshNs.sidebar.compactMode, expectedMode == "compact", "sidebar compactMode on reload " .. expectedMode)
			assertEqual(freshNs.sidebar.scrollChild:GetWidth(), expectedWidth, "scrollChild width on reload " .. expectedMode)
			assertEqual(freshNs.sidebar.dmHeader:GetText(), expectedHeader, "dmHeader on reload " .. expectedMode)
		end

		assertReloadRestores("compact", "v", 42, true, "DM")

		_G.OysterChatDB.profile.sidebarMode = "collapsed"
		assertReloadRestores("collapsed", ">", 148, false, "DIRECT MESSAGES")

		_G.OysterChatDB.profile.sidebarMode = "expanded"
		assertReloadRestores("expanded", "<", 148, true, "DIRECT MESSAGES")

		-- Restore testNs back to compact mode before continuing click cycle
		_G.OysterChatDB = persistedCompactDB
		_G.OysterChatDB.profile.sidebarMode = "compact"
		testNs:InitializeDB()
		assertEqual(testNs:GetSidebarMode(), "compact", "compact mode persisted across reload")

		-- Left-click from compact expands back to "<", next Left-click collapses to ">"
		testNs.mainFrame.sidebarToggleBtn:GetScript("OnClick")(testNs.mainFrame.sidebarToggleBtn, "LeftButton")
		assertEqual(testNs:GetSidebarMode(), "expanded")
		assertEqual(testNs.mainFrame.sidebarToggleBtn.labelText:GetText(), "<")
		assertEqual(testNs.mainFrame.sidebarContainer:GetWidth(), 148)

		testNs.mainFrame.sidebarToggleBtn:GetScript("OnClick")(testNs.mainFrame.sidebarToggleBtn, "LeftButton")
		assertEqual(testNs:GetSidebarMode(), "collapsed")
		assertEqual(testNs.mainFrame.sidebarToggleBtn.labelText:GetText(), ">")
		assertFalse(testNs.mainFrame.sidebarContainer:IsShown())
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("Config + Sidebar + Init: channel group & channel icon assignment, FormatIconTag, and reload persistence", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedSlashCmdList = _G.SlashCmdList
	local savedSlashOyster = _G.SLASH_OYSTERCHAT1
	local savedDB = _G.OysterChatDB

	local secretStr = "__SECRET_ICON__"

	local function makeIconWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, shown = true, checked = false, text = "" }
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:RegisterEvent() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetTextInsets() end
		function w:SetFocus() end
		function w:ClearFocus() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetChecked(v) self.checked = v and true or false end
		function w:GetChecked() return self.checked end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:IsMouseOver() return false end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return { shown = true, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end, IsShown = function(s) return s.shown end, ClearAllPoints = function() end, SetAllPoints = function() end, SetPoint = function() end, SetSize = function() end, SetColorTexture = function() end, SetTexture = function() end, SetTexCoord = function() end, SetVertexColor = function() end }
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			return fs
		end
		return w
	end

	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function(v) return v == secretStr end
	_G.ChatFontNormal = {}
	_G.SlashCmdList = {}
	_G.SLASH_OYSTERCHAT1 = nil
	_G.OysterChatDB = nil
	_G.CreateFrame = makeIconWidget

	local ok, err = pcall(function()
		local testNs = { UI = {}, History = History, Router = Router, SlashParser = SlashParser, KeywordMatcher = KeywordMatcher, AutoComplete = AutoComplete }
		loadfile("UI/Sidebar.lua")("OysterChat", testNs)
		loadfile("Config.lua")("OysterChat", testNs)
		loadfile("Init.lua")("OysterChat", testNs)

		-- FormatIconTag formatting & secret safety
		assertEqual(testNs.FormatIconTag("Interface\\TargetingFrame\\UI-RaidTargetingIcon_7", 14), "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_7:14:14|t")
		assertEqual(testNs.FormatIconTag("Interface\\Icons\\INV_Misc_Coin_02", 12), "|TInterface\\Icons\\INV_Misc_Coin_02:12:12:0:0:64:64:4:60:4:60|t")
		assertEqual(testNs.FormatIconTag(secretStr, 12), "")

		testNs:InitializeDB()
		testNs.Config:RegisterSlashCommands(testNs)
		testNs.sidebar = testNs.UI.Sidebar:Create(makeIconWidget("Frame", "SB"), testNs)

		-- Create group via GroupPopup & pick Skull icon
		testNs:OpenGroupPopup(nil)
		local gp = testNs.Config.groupPopup
		assertNotNil(gp.iconGrid)
		assertEqual(#gp.iconGrid.buttons, #testNs.CHANNEL_ICONS)
		gp.nameBox:SetText("Mythic")
		gp.channelCheckPool[1]:SetChecked(true)
		gp.iconGrid.buttons[8]:GetScript("OnClick")(gp.iconGrid.buttons[8]) -- Skull
		gp.saveBtn:GetScript("OnClick")(gp.saveBtn)

		local grp = testNs:GetCustomGroups()[1]
		assertNotNil(grp)
		assertEqual(grp.icon, "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
		assertTrue(testNs:HasCustomChannelIcon(grp.id))
		assertEqual(testNs:GetChannelIcon(grp.id), "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")

		-- Group row in expanded sidebar shows custom icon instead of '+'
		local groupRowText = nil
		for _, row in ipairs(testNs.sidebar.channelRows) do
			if row:IsShown() and row.channelId == grp.id then
				groupRowText = row.label:GetText()
			end
		end
		assertNotNil(groupRowText)
		assertTrue(string.find(groupRowText, "UI-RaidTargetingIcon_8", 1, true) ~= nil, "group row shows assigned icon")

		-- Context menu has Change Icon... and IconPickerPopup updates built-in channel icon
		local guildMenu = testNs:BuildChannelContextMenuItems({ id = "GUILD", kind = "STATIC", label = "Guild" })
		local changeIconItem = nil
		for _, item in ipairs(guildMenu) do
			if item.text == "Change Icon..." then
				changeIconItem = item
			end
		end
		assertNotNil(changeIconItem, "Change Icon... menu item present")
		changeIconItem.onClick()
		local ip = testNs.Config.iconPickerPopup
		assertNotNil(ip)
		assertTrue(ip:IsShown())
		ip.iconGrid.buttons[9]:GetScript("OnClick")(ip.iconGrid.buttons[9]) -- Shell
		assertFalse(ip:IsShown())
		assertEqual(testNs:GetChannelIcon("GUILD"), "Interface\\Icons\\INV_Misc_Shell_03")

		-- Persistence across reload
		testNs:InitializeDB()
		assertEqual(testNs:GetChannelIcon(grp.id), "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
		assertEqual(testNs:GetChannelIcon("GUILD"), "Interface\\Icons\\INV_Misc_Shell_03")

		-- Reset Default restores default GUILD icon
		testNs:OpenIconPickerPopup("GUILD", "Guild")
		testNs.Config.iconPickerPopup.resetBtn:GetScript("OnClick")(testNs.Config.iconPickerPopup.resetBtn)
		assertFalse(testNs:HasCustomChannelIcon("GUILD"))
		assertEqual(testNs:GetChannelIcon("GUILD"), testNs.DEFAULT_CHANNEL_ICONS.GUILD)
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.SlashCmdList = savedSlashCmdList
	_G.SLASH_OYSTERCHAT1 = savedSlashOyster
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("UI/InputBar + Init + Sidebar: Friends right-click BNet Whisper resolves tellTarget, opens BNet DM, and preserves K-strings", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedHookSecureFunc = _G.hooksecurefunc
	local savedNativeBox = _G.ChatFrame1EditBox
	local savedChatUtil = _G.ChatFrameUtil
	local savedBattleNet = _G.C_BattleNet
	local savedBNNum = _G.BNGetNumFriends
	local savedBNetGetID = _G.BNet_GetBNetIDAccount
	local savedGetTime = _G.GetTime
	local savedDB = _G.OysterChatDB

	local hooks = {}
	local nativeBoxScripts = {}
	local nativeAttrs = { chatType = "GUILD", tellTarget = nil }
	local nowTime = 500.0

	local nativeBox = {
		text = "",
		alpha = 0,
		focused = false,
		SetText = function(self, t) self.text = t end,
		GetText = function(self) return self.text end,
		SetAlpha = function(self, a) self.alpha = a end,
		SetIgnoreParentAlpha = function() end,
		GetAttribute = function(_, key) return nativeAttrs[key] end,
		Hide = function() end,
		ClearFocus = function(self) self.focused = false end,
		SetFocus = function(self)
			self.focused = true
			if nativeBoxScripts.OnEditFocusGained then
				nativeBoxScripts.OnEditFocusGained(self)
			end
		end,
		HookScript = function(_, ev, fn)
			nativeBoxScripts[ev] = fn
		end,
	}

	local function makeBNWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, text = "", focused = false, shown = true }
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterEvent() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:Clear() end
		function w:AddMessage() end
		function w:AddHistoryLine() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:IsMouseOver() return false end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor() end
		function w:SetCursorPosition() end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			return fs
		end
		return w
	end

	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.GetTime = function() return nowTime end
	_G.OysterChatDB = nil
	_G.hooksecurefunc = function(arg1, arg2, arg3)
		if type(arg1) == "table" then
			hooks[arg2] = arg3
		else
			hooks[arg1] = arg2
		end
	end
	_G.ChatFrame1EditBox = nativeBox
	_G.ChatFrameUtil = {
		SendBNetTell = function(target)
			nativeAttrs.chatType = "BN_WHISPER"
			nativeAttrs.tellTarget = target
			if hooks.SendBNetTell then
				hooks.SendBNetTell(target)
			end
			nativeBox:SetFocus()
		end,
		SendTell = function(target)
			nativeAttrs.chatType = "WHISPER"
			nativeAttrs.tellTarget = target
			if hooks.SendTell then
				hooks.SendTell(target)
			end
			nativeBox:SetFocus()
		end,
		ReplyTell = function()
			nativeAttrs.chatType = "WHISPER"
			nativeAttrs.tellTarget = "Schmitty"
			if hooks.ReplyTell then
				hooks.ReplyTell()
			end
			nativeBox:SetFocus()
		end,
	}
	_G.BNGetNumFriends = function() return 1 end
	_G.BNet_GetBNetIDAccount = function(token)
		if token == "|Ks12|k" then
			return 42
		end
		return nil
	end
	_G.C_BattleNet = {
		GetAccountInfoByID = function(id)
			if id == 42 then
				return { accountName = "|Ks12|k", battleTag = "Schmitty#1234" }
			elseif id == 88 then
				return { accountName = "Arrgobast", battleTag = "Arrgo#9999" }
			end
			return nil
		end,
		GetFriendAccountInfo = function(idx)
			if idx == 1 then
				return { bnetAccountID = 88, accountName = "|Ks88|k", battleTag = "Arrgo#9999", gameAccountInfo = { characterName = "Arrgorogue" } }
			end
			return nil
		end,
	}
	_G.CreateFrame = makeBNWidget

	local ok, err = pcall(function()
		local testNs = { UI = {}, History = History, Router = Router, SlashParser = SlashParser, KeywordMatcher = KeywordMatcher, AutoComplete = AutoComplete }
		loadfile("UI/MainFrame.lua")("OysterChat", testNs)
		loadfile("UI/Sidebar.lua")("OysterChat", testNs)
		loadfile("UI/MessagePane.lua")("OysterChat", testNs)
		loadfile("UI/InputBar.lua")("OysterChat", testNs)
		loadfile("Init.lua")("OysterChat", testNs)

		testNs:InitializeDB()
		testNs.mainFrame = testNs.UI.MainFrame:Create(testNs)
		testNs.sidebar = testNs.UI.Sidebar:Create(testNs.mainFrame.sidebarContainer, testNs)
		testNs.messagePane = testNs.UI.MessagePane:Create(testNs.mainFrame.paneContainer, testNs)
		testNs.inputBar = testNs.UI.InputBar:Create(testNs.mainFrame.inputContainer, testNs)
		testNs.lastReply = nil
		testNs:SelectChannel("HOME")

		-- 1. Compact DM label must NEVER slice a |K...|k privacy token
		assertEqual(testNs.UI.Sidebar.GetCompactDMLabel("|Ks12|k"), "|Ks12|k", "compact DM preserves K-string intact")

		-- 2. Clicking Whisper on BNet friend Schmitty (|Ks12|k) with NO lastReply switches view, strips #1234, sets pill & focuses input
		_G.ChatFrameUtil.SendBNetTell("|Ks12|k")
		assertEqual(testNs.selectedView, "BN:42", "switches main view to Schmitty BN DM")
		assertNotNil(testNs.sidebar:GetDMInfo("BN:42"), "creates BN:42 row in sidebar")
		assertEqual(testNs.sidebar:GetDMInfo("BN:42").displayName, "Schmitty", "strips #1234 when accountName is K-string")
		assertEqual(testNs.inputBar.target.chatType, "BN_WHISPER")
		assertEqual(testNs.inputBar.target.bnetID, 42)
		assertEqual(testNs.inputBar.pillText:GetText(), "[Schmitty (BN)] >")
		assertTrue(testNs.inputBar.editBox:HasFocus(), "focuses OysterChatInputBox")

		-- 3. Also test fallback via C_BattleNet.GetFriendAccountInfo when BNet_GetBNetIDAccount returns nil
		nowTime = 502.0
		_G.ChatFrameUtil.SendBNetTell("|Ks88|k")
		assertEqual(testNs.selectedView, "BN:88", "resolves K-string via friend scan when BNet_GetBNetIDAccount is nil")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Arrgobast (BN)] >")

		-- 4. Subsequent normal Enter focus on ChatFrame1EditBox (with GUILD) does NOT reuse consumed pendingBNetTellTarget
		testNs:SelectChannel("HOME")
		testNs.inputBar:ClearFocus()
		nativeAttrs.chatType = "GUILD"
		nativeAttrs.tellTarget = nil
		nativeBox:SetFocus()
		assertEqual(testNs.selectedView, "HOME", "normal Enter redirect stays on HOME")
		assertEqual(testNs.inputBar.target.chatType, "GUILD")
		testNs.inputBar:ClearFocus()

		-- 5. Pressing plain Enter while in BN:42 with stale WHISPER + tellTarget on nativeBox stays in BN:42
		testNs:SelectChannel("BN:42")
		assertEqual(testNs.selectedView, "BN:42")
		assertEqual(testNs.inputBar.target.chatType, "BN_WHISPER")
		nativeAttrs.chatType = "WHISPER"
		nativeAttrs.tellTarget = "Schmitty"
		nativeBox:SetFocus()
		assertEqual(testNs.selectedView, "BN:42", "plain Enter with stale WHISPER stays in BN:42")
		assertEqual(testNs.inputBar.target.chatType, "BN_WHISPER", "target stays BN_WHISPER")
		testNs.inputBar:ClearFocus()

		-- 6. Explicit ReplyTell() with WHISPER + tellTarget DOES switch to WHISPER:Schmitty
		_G.ChatFrameUtil.ReplyTell()
		assertEqual(testNs.selectedView, "WHISPER:Schmitty", "explicit ReplyTell switches to WHISPER:Schmitty")
		assertEqual(testNs.inputBar.target.chatType, "WHISPER")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.hooksecurefunc = savedHookSecureFunc
	_G.ChatFrame1EditBox = savedNativeBox
	_G.ChatFrameUtil = savedChatUtil
	_G.C_BattleNet = savedBattleNet
	_G.BNGetNumFriends = savedBNNum
	_G.BNet_GetBNetIDAccount = savedBNetGetID
	_G.GetTime = savedGetTime
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("Router + Init + Sidebar + InputBar: routes whisper errors & AFK/DND into DMs and tracks live Online/Offline status", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedGetNumGuildMembers = _G.GetNumGuildMembers
	local savedGetGuildRosterInfo = _G.GetGuildRosterInfo
	local savedBattleNet = _G.C_BattleNet
	local savedFriendList = _G.C_FriendList
	local savedSendChat = _G.SendChatMessage
	local savedTime = _G.time
	local savedDB = _G.OysterChatDB

	local guildRows = {
		{ name = "GuildPal-Stormrage", online = false },
	}
	local bnetOnline = false
	local secretStr = "__SECRET_ERR__"
	local sentChats = {}

	local function makeStatusWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, text = "", focused = false, shown = true, messages = {}, header = "" }
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterEvent() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:Clear() end
		function w:AddMessage(msg) table.insert(self.messages, msg) end
		function w:AddHistoryLine() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:IsMouseOver() return false end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor() end
		function w:SetCursorPosition() end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			return fs
		end
		return w
	end

	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function(v) return v == secretStr end
	_G.ChatFontNormal = {}
	_G.time = function() return 2000 end
	_G.OysterChatDB = nil
	_G.GetNumGuildMembers = function() return #guildRows end
	_G.GetGuildRosterInfo = function(i)
		local row = guildRows[i]
		if row then
			-- Real WoW 11-value signature: name, rank, rankIndex, level, class, zone, note, officernote (#8), online (#9), status (#10), classFileName (#11)
			return row.name, "Member", 1, 60, "Mage", "Stormwind", "", "", row.online, 0, "MAGE"
		end
	end
	_G.C_BattleNet = {
		GetAccountInfoByID = function(id)
			if id == 77 then
				return { accountName = "Jaina", gameAccountInfo = { isOnline = bnetOnline } }
			end
			return nil
		end,
	}
	_G.C_FriendList = {
		GetFriendInfo = function() return nil end,
	}
	_G.SendChatMessage = function(msg, chatType, _, target)
		table.insert(sentChats, { msg = msg, chatType = chatType, target = target })
	end
	_G.CreateFrame = makeStatusWidget

	local ok, err = pcall(function()
		-- 1. Router.ExtractWhisperError unit assertions & secret guard
		local n1, k1 = Router.ExtractWhisperError("No player named 'So Co' is currently playing.", "Stormrage", function(v) return v == secretStr end)
		assertEqual(n1, "So Co")
		assertEqual(k1, "OFFLINE")

		local n2, k2 = Router.ExtractWhisperError("So Co is ignoring you.", "Stormrage", function(v) return v == secretStr end)
		assertEqual(n2, "So Co")
		assertEqual(k2, "IGNORED")

		local n3, k3 = Router.ExtractWhisperError("More than one player matches 'So'.", "Stormrage", function(v) return v == secretStr end)
		assertEqual(n3, "So")
		assertEqual(k3, "AMBIGUOUS")

		local nSec, kSec = Router.ExtractWhisperError(secretStr, "Stormrage", function(v) return v == secretStr end)
		assertNil(nSec)
		assertNil(kSec)

		-- 2. End-to-end Whisper error routing + DM Offline status across MessagePane, Sidebar, InputBar
		local testNs = { UI = {}, History = History, Router = Router, SlashParser = SlashParser, KeywordMatcher = KeywordMatcher, AutoComplete = AutoComplete }
		loadfile("UI/MainFrame.lua")("OysterChat", testNs)
		loadfile("UI/Sidebar.lua")("OysterChat", testNs)
		loadfile("UI/MessagePane.lua")("OysterChat", testNs)
		loadfile("UI/InputBar.lua")("OysterChat", testNs)
		loadfile("Init.lua")("OysterChat", testNs)

		testNs:InitializeDB()
		testNs.router.playerRealm = "Stormrage"
		testNs.mainFrame = testNs.UI.MainFrame:Create(testNs)
		testNs.sidebar = testNs.UI.Sidebar:Create(testNs.mainFrame.sidebarContainer, testNs)
		testNs.messagePane = testNs.UI.MessagePane:Create(testNs.mainFrame.paneContainer, testNs)
		testNs.inputBar = testNs.UI.InputBar:Create(testNs.mainFrame.inputContainer, testNs)
		testNs:RefreshGuildRosterCache()

		testNs.sidebar:EnsureDM("WHISPER:So Co", "So Co", false, nil, 1990)
		testNs:SelectChannel("WHISPER:So Co")
		assertEqual(testNs.inputBar.pillText:GetText(), "[So Co] >")

		-- Send whisper and receive system error
		testNs.inputBar.editBox:SetText("hell ye")
		testNs.inputBar.editBox:GetScript("OnEnterPressed")(testNs.inputBar.editBox)
		assertEqual(#sentChats, 1)

		testNs:HandleChatEvent("CHAT_MSG_SYSTEM", "No player named 'So Co' is currently playing.")
		local soHistory = testNs.history:Get("WHISPER:So Co")
		assertEqual(#soHistory, 1, "system error saved into WHISPER:So Co DM history")
		assertEqual(soHistory[1].text, "No player named 'So Co' is currently playing.")
		assertEqual(#testNs.messagePane.scrollFrame.messages, 1, "system error displayed directly in active DM pane")
		assertTrue(testNs:IsDMOffline("WHISPER:So Co"), "So Co flagged offline")
		assertEqual(testNs:GetPaneTitle("WHISPER:So Co"), "@ So Co (Offline)")
		assertEqual(testNs.inputBar.pillText:GetText(), "[So Co (Offline)] >")

		-- Check Sidebar DM row shows StatusIcon-Offline & (Off)
		local soRowLabel = nil
		for _, row in ipairs(testNs.sidebar.dmRows) do
			if row:IsShown() and row.channelId == "WHISPER:So Co" then
				soRowLabel = row.label:GetText()
			end
		end
		assertNotNil(soRowLabel)
		assertTrue(string.find(soRowLabel, "StatusIcon-Offline", 1, true) ~= nil, "sidebar DM shows offline icon")
		assertTrue(string.find(soRowLabel, "(Off)", 1, true) ~= nil, "sidebar DM appends (Off)")

		-- AFK reply routes into WHISPER:So Co without setting lastReply
		testNs.lastReply = nil
		testNs:HandleChatEvent("CHAT_MSG_AFK", "Grabbing coffee", "So Co")
		assertEqual(#testNs.history:Get("WHISPER:So Co"), 2, "CHAT_MSG_AFK saved into DM")
		assertNil(testNs.lastReply, "CHAT_MSG_AFK does not overwrite lastReply")

		-- Coming back online via system notice or whisper clears Offline status
		testNs:HandleChatEvent("CHAT_MSG_SYSTEM", "[So Co] has come online.")
		assertFalse(testNs:IsDMOffline("WHISPER:So Co"), "online system notice restores online status")
		assertEqual(testNs.inputBar.pillText:GetText(), "[So Co] >")

		-- 3. Proactive Offline checks for Guild Roster & Battle.net DMs
		testNs.sidebar:EnsureDM("WHISPER:GuildPal", "GuildPal", false, nil, 2001)
		testNs.sidebar:EnsureDM("BN:77", "Jaina", true, 77, 2002)
		assertTrue(testNs:IsDMOffline("WHISPER:GuildPal"), "offline guildie proactively flagged offline")
		assertTrue(testNs:IsDMOffline("BN:77"), "offline BNet friend proactively flagged offline")
		assertEqual(testNs:GetPaneTitle("BN:77"), "@ Jaina (BN - Offline)")

		testNs:SelectChannel("BN:77")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Jaina (BN) (Offline)] >")

		-- Guildie comes online & BNet friend comes online -> Refresh flips them back online
		guildRows[1].online = true
		bnetOnline = true
		testNs:RefreshGuildRosterCache()
		assertFalse(testNs:IsDMOffline("WHISPER:GuildPal"))
		assertFalse(testNs:IsDMOffline("BN:77"))
		assertEqual(testNs.inputBar.pillText:GetText(), "[Jaina (BN)] >")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.GetNumGuildMembers = savedGetNumGuildMembers
	_G.GetGuildRosterInfo = savedGetGuildRosterInfo
	_G.C_BattleNet = savedBattleNet
	_G.C_FriendList = savedFriendList
	_G.SendChatMessage = savedSendChat
	_G.time = savedTime
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("History + Init: clicking [Show Message] (censoredmessage:<lineID>) uncensors line in place and guards secrets/combat", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedIsShift = _G.IsShiftKeyDown
	local savedIsMod = _G.IsModifiedClick
	local savedChatFont = _G.ChatFontNormal
	local savedSetItemRef = _G.SetItemRef
	local savedDefaultChatFrame = _G.DEFAULT_CHAT_FRAME
	local savedChatInfo = _G.C_ChatInfo
	local savedTime = _G.time
	local savedDB = _G.OysterChatDB

	local secretStr = "__SECRET_CENSORED__"
	local inCombat = false
	local shiftDown = false
	local setItemRefCalls = {}
	local uncensoredCalls = {}
	local censoredLines = {
		[42] = { censored = true, revealed = "holy cow what a wild pull!" },
		[99] = { censored = true, revealed = "wts [Thunderfury] cheap!!" },
		[105] = { censored = true, revealed = "system secret message revealed" },
		[200] = { censored = true, revealed = secretStr },
	}

	local function makeCensorWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, text = "", focused = false, shown = true, messages = {} }
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetToplevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterEvent() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:Clear() self.messages = {} end
		function w:AddMessage(msg) table.insert(self.messages, msg) end
		function w:AddHistoryLine() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:IsMouseOver() return false end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor() end
		function w:SetCursorPosition() end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			return fs
		end
		return w
	end

	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return inCombat end
	_G.IsInGuild = function() return false end
	_G.issecretvalue = function(v) return v == secretStr end
	_G.IsShiftKeyDown = function() return shiftDown end
	_G.IsModifiedClick = function(kind) return kind == "CHATLINK" and shiftDown end
	_G.ChatFontNormal = {}
	_G.time = function() return 3000 end
	_G.OysterChatDB = nil
	_G.DEFAULT_CHAT_FRAME = makeCensorWidget("ScrollingMessageFrame", "ChatFrame1")
	_G.SetItemRef = function(link, text, button, chatFrame)
		table.insert(setItemRefCalls, { link = link, text = text, button = button, chatFrame = chatFrame })
	end
	_G.C_ChatInfo = {
		IsChatLineCensored = function(lineID)
			local rec = censoredLines[lineID]
			return rec ~= nil and rec.censored == true
		end,
		UncensorChatLine = function(lineID)
			table.insert(uncensoredCalls, lineID)
			local rec = censoredLines[lineID]
			if rec then
				rec.censored = false
			end
		end,
		GetChatLineText = function(lineID)
			local rec = censoredLines[lineID]
			if not rec or rec.censored then
				return nil
			end
			return rec.revealed
		end,
	}
	_G.CreateFrame = function(wType, name)
		return makeCensorWidget(wType, name)
	end

	local ok, err = pcall(function()
		-- 1. Direct History unit coverage for lineID/isCensored & UpdateTextByLineID
		local hist = History.New({
			isSecretFn = function(v) return v == secretStr end,
		})
		assertFalse(hist:Add("GUILD", { text = "bad line", lineID = secretStr }), "rejects secret lineID")
		assertFalse(hist:Add("GUILD", { text = "bad flag", isCensored = secretStr }), "rejects secret isCensored")
		-- Older uncensored message from previous session sharing numeric lineID 42 must NOT be overwritten
		assertTrue(hist:Add("GUILD", { ts = 100, author = "OldPal", text = "old uncensored msg", lineID = 42 }))
		-- Link fallback without lineID field should still match
		assertTrue(hist:Add("GUILD", { ts = 101, author = "LinkPal", text = "Message |Hcensoredmessage:42|h[Show Message]|h" }))
		local updated, changed = hist:UpdateTextByLineID(42, "revealed link msg")
		assertEqual(updated, 1, "only censored entry updated")
		assertTrue(changed["GUILD"] == true, "GUILD marked changed")
		local gRows = hist:Get("GUILD")
		assertEqual(gRows[1].text, "old uncensored msg", "uncensored message with matching ID untouched")
		assertEqual(gRows[2].text, "revealed link msg", "link-matched entry updated")

		-- 2. End-to-end OysterChat addon test
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
			IsSecret = function(v) return v == secretStr end,
			FormatEntry = function(e)
				return (e.author and (e.author .. ": ") or "") .. tostring(e.text or "")
			end,
			UI = {},
		}
		for _, path in ipairs({ "UI/MainFrame.lua", "UI/Sidebar.lua", "UI/MessagePane.lua", "UI/InputBar.lua", "UI/UtilityFrame.lua", "Init.lua" }) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		-- Censored Whisper arrives on arg11 = 42
		local censoredMsg = "Message from Tobacky Shapapi is potentially inappropriate. |Hcensoredmessage:42|h[Show Message]|h"
		testNs:HandleChatEvent("CHAT_MSG_WHISPER", censoredMsg, "Tobacky Shapapi", "", "", "", "", 0, 0, "", 0, 42, false, nil)
		local dmRows = testNs.history:Get("WHISPER:Tobacky Shapapi")
		assertEqual(#dmRows, 1)
		assertEqual(dmRows[1].lineID, 42)
		assertEqual(dmRows[1].isCensored, true)

		testNs:SelectChannel("WHISPER:Tobacky Shapapi")
		local scrollFrame = testNs.messagePane:GetScrollFrame()
		assertEqual(#scrollFrame.messages, 1)
		assertTrue(string.find(scrollFrame.messages[1], "[Show Message]", 1, true) ~= nil, "censored placeholder shown before click")

		-- Click [Show Message] even while in combat and with Shift held
		inCombat = true
		shiftDown = true
		local onHyperlinkClick = scrollFrame:GetScript("OnHyperlinkClick")
		onHyperlinkClick(scrollFrame, "censoredmessage:42", "[Show Message]", "LeftButton")
		shiftDown = false
		inCombat = false

		assertEqual(#uncensoredCalls, 1)
		assertEqual(uncensoredCalls[1], 42)
		assertEqual(#setItemRefCalls, 0, "censoredmessage handled locally without SetItemRef")

		local dmRowsAfter = testNs.history:Get("WHISPER:Tobacky Shapapi")
		assertEqual(dmRowsAfter[1].text, "holy cow what a wild pull!")
		assertNil(dmRowsAfter[1].isCensored, "isCensored cleared after reveal")
		assertEqual(#scrollFrame.messages, 1, "active MessagePane re-rendered in place")
		assertTrue(string.find(scrollFrame.messages[1], "Tobacky Shapapi", 1, true) ~= nil, "sender shown after reveal")
		assertTrue(string.find(scrollFrame.messages[1], "holy cow what a wild pull!", 1, true) ~= nil, "revealed text shown in pane")
		assertTrue(string.find(scrollFrame.messages[1], "[Show Message]", 1, true) == nil, "censored placeholder replaced")

		-- Switching away and back keeps revealed text from history
		testNs:SelectChannel("HOME")
		testNs:SelectChannel("WHISPER:Tobacky Shapapi")
		assertTrue(string.find(scrollFrame.messages[1], "holy cow what a wild pull!", 1, true) ~= nil, "revealed text persisted across view switch")

		-- Censored World channel message while World drawer is open (arg11 = 99)
		testNs:HandleChatEvent("CHAT_MSG_CHANNEL", "|Hcensoredmessage:99:1|h[Show Message]|h", "Trader", "", "2. Trade - City", "", "", 0, 2, "Trade - City", 0, 99)
		testNs:SetWorldDrawerOpen(true)
		local worldScroll = testNs.messagePane.worldScrollFrame
		assertEqual(#worldScroll.messages, 1)
		assertTrue(string.find(worldScroll.messages[1], "|Hcensoredmessage:99:1|", 1, true) ~= nil)
		onHyperlinkClick(worldScroll, "censoredmessage:99:1", "[Show Message]", "LeftButton")
		assertEqual(testNs.history:Get("WORLD")[1].text, "wts [Thunderfury] cheap!!")
		assertTrue(string.find(worldScroll.messages[1], "Trader", 1, true) ~= nil, "world sender preserved after reveal")
		assertTrue(string.find(worldScroll.messages[1], "wts [Thunderfury] cheap!!", 1, true) ~= nil, "world revealed text shown")
		testNs:SetWorldDrawerOpen(false)

		-- Censored Utility message (arg11 = 105)
		testNs:HandleChatEvent("CHAT_MSG_SYSTEM", "|Hcensoredmessage:105|h[Show Message]|h", "", "", "", "", "", 0, 0, "", 0, 105, false, nil)
		testNs:HandleHyperlinkClick("censoredmessage:105", "[Show Message]", "LeftButton")
		assertEqual(testNs.history:Get("UTILITY")[1].text, "system secret message revealed")
		local utilMsgs = testNs.UI.UtilityFrame.scrollFrame.messages
		assertTrue(#utilMsgs >= 1 and string.find(utilMsgs[1], "system secret message revealed", 1, true) ~= nil, "utility frame updated in place")

		-- Secret GetChatLineText result must NOT corrupt history or crash
		testNs:HandleChatEvent("CHAT_MSG_WHISPER", "|Hcensoredmessage:200|h[Show Message]|h", "SecretPal", "", "", "", "", 0, 0, "", 0, 200, false, nil)
		testNs:HandleHyperlinkClick("censoredmessage:200", "[Show Message]", "LeftButton")
		assertEqual(testNs.history:Get("WHISPER:SecretPal")[1].text, "|Hcensoredmessage:200|h[Show Message]|h", "secret revealed text not persisted to History")

		-- Stale lineID (not in WoW session cache) safely no-ops without error
		testNs:HandleChatEvent("CHAT_MSG_WHISPER", "|Hcensoredmessage:9999|h[Show Message]|h", "StalePal", "", "", "", "", 0, 0, "", 0, 9999, false, nil)
		local prevCount = #uncensoredCalls
		testNs:HandleHyperlinkClick("censoredmessage:9999", "[Show Message]", "LeftButton")
		assertEqual(#uncensoredCalls, prevCount + 1)
		assertEqual(testNs.history:Get("WHISPER:StalePal")[1].text, "|Hcensoredmessage:9999|h[Show Message]|h", "stale line keeps original placeholder safely")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.IsShiftKeyDown = savedIsShift
	_G.IsModifiedClick = savedIsMod
	_G.ChatFontNormal = savedChatFont
	_G.SetItemRef = savedSetItemRef
	_G.DEFAULT_CHAT_FRAME = savedDefaultChatFrame
	_G.C_ChatInfo = savedChatInfo
	_G.time = savedTime
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("Router + SlashParser + Config + Init + InputBar: full player, NPC, and boss emote support", function()
	-- 1. Router routing & [S] quick-strip toggle
	local r = Router.New()
	for _, ev in ipairs({ "CHAT_MSG_EMOTE", "CHAT_MSG_TEXT_EMOTE", "CHAT_MSG_MONSTER_EMOTE", "CHAT_MSG_RAID_BOSS_EMOTE" }) do
		local res = r:Route(ev)
		assertNotNil(res, ev .. " routes")
		assertEqual(res.kind, "SOCIAL", ev .. " kind")
		assertEqual(res.channelId, "SAY", ev .. " channelId")
		assertEqual(res.sidebarId, "SAY_YELL", ev .. " sidebarId")
		assertTrue(res.includeInHome, ev .. " included in Home by default")
		local expectNpc = (ev == "CHAT_MSG_MONSTER_EMOTE" or ev == "CHAT_MSG_RAID_BOSS_EMOTE")
		assertEqual(res.isNpcEmote == true, expectNpc, ev .. " isNpcEmote flag")
	end

	r:ToggleQuickStrip("S")
	assertFalse(r:Route("CHAT_MSG_EMOTE").includeInHome, "CHAT_MSG_EMOTE excluded via [S]")
	assertFalse(r:Route("CHAT_MSG_TEXT_EMOTE").includeInHome, "CHAT_MSG_TEXT_EMOTE excluded via [S]")
	assertFalse(r:Route("CHAT_MSG_MONSTER_EMOTE").includeInHome, "CHAT_MSG_MONSTER_EMOTE excluded via [S]")
	assertFalse(r:Route("CHAT_MSG_RAID_BOSS_EMOTE").includeInHome, "CHAT_MSG_RAID_BOSS_EMOTE excluded via [S]")
	r:ToggleQuickStrip("S")
	assertTrue(r:Route("CHAT_MSG_TEXT_EMOTE").includeInHome, "CHAT_MSG_TEXT_EMOTE restored via [S]")

	-- 2. SlashParser /e, /em, /emote, /me
	for _, cmd in ipairs({ "/e waves", "/em dances", "/emote salutes", "/me cheers" }) do
		local p = SlashParser.Parse(cmd)
		assertNotNil(p, cmd .. " parsed")
		assertEqual(p.chatType, "EMOTE", cmd .. " chatType")
		assertEqual(p.channelId, "SAY", cmd .. " channelId")
		assertEqual(p.label, "Emote", cmd .. " label")
	end

	-- 3. End-to-end Init + Config + InputBar emote formatting, routing, non-sticky target & combat DoEmote
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedSendChat = _G.SendChatMessage
	local savedChatInfo = _G.C_ChatInfo
	local savedHashEmote = _G.hash_EmoteTokenList
	local savedDoEmote = _G.DoEmote
	local savedSlashCmdList = _G.SlashCmdList
	local savedSlashOyster = _G.SLASH_OYSTERCHAT1
	local savedTime = _G.time
	local savedDB = _G.OysterChatDB

	local secretStr = "__SECRET_EMOTE__"
	local inCombat = false
	local sentChats = {}
	local doEmotes = {}

	local function makeEmoteWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, text = "", focused = false, shown = true, messages = {} }
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetToplevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterEvent() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:Clear() self.messages = {} end
		function w:AddMessage(msg) table.insert(self.messages, msg) end
		function w:AddHistoryLine() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:IsMouseOver() return false end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor() end
		function w:SetCursorPosition() end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			return fs
		end
		return w
	end

	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return inCombat end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function(v) return v == secretStr end
	_G.ChatFontNormal = {}
	_G.time = function() return 4000 end
	_G.OysterChatDB = nil
	_G.C_ChatInfo = {
		SendChatMessage = function(msg, chatType, _, target)
			table.insert(sentChats, { msg = msg, chatType = chatType, target = target })
		end,
	}
	_G.SendChatMessage = nil
	_G.hash_EmoteTokenList = { ["/BOW"] = "BOW", ["/THANK"] = "THANK" }
	_G.DoEmote = function(token, target)
		table.insert(doEmotes, { token = token, target = target })
	end
	_G.SlashCmdList = {}
	_G.CreateFrame = function(wType, name)
		return makeEmoteWidget(wType, name)
	end

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
			IsSecret = function(v) return v == secretStr end,
			UI = {},
		}
		for _, path in ipairs({ "UI/MainFrame.lua", "UI/Sidebar.lua", "UI/MessagePane.lua", "UI/InputBar.lua", "UI/UtilityFrame.lua", "Config.lua", "Init.lua" }) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)
		local scrollFrame = testNs.messagePane:GetScrollFrame()

		-- FormatEntry + BuildCopyText for all 4 emote events (plus monster %s / %% / unescaped % / no %s)
		local fmtTextEmote = testNs.FormatEntry({ ts = 0, author = "Player", text = "You bow before Thrall.", event = "CHAT_MSG_TEXT_EMOTE" })
		assertTrue(string.find(fmtTextEmote, "|Hoysterchan:EMOTE::Emote|h[E]|h You bow before Thrall.", 1, true) ~= nil, "TEXT_EMOTE omits author colon prefix")
		assertTrue(string.find(fmtTextEmote, "|Hplayer:", 1, true) == nil, "TEXT_EMOTE has no duplicate player link")

		local fmtCustomEmote = testNs.FormatEntry({ ts = 0, author = "Thrall", text = "raises Doomhammer.", event = "CHAT_MSG_EMOTE" })
		assertTrue(string.find(fmtCustomEmote, "|Hoysterchan:EMOTE::Emote|h[E]|h |Hplayer:Thrall|h[Thrall]|h raises Doomhammer.", 1, true) ~= nil, "EMOTE uses space with no colon")

		local fmtMonster = testNs.FormatEntry({ ts = 0, author = "Onyxia", text = "%s takes in a deep breath...", event = "CHAT_MSG_MONSTER_EMOTE" })
		assertTrue(string.find(fmtMonster, "[E] Onyxia takes in a deep breath...", 1, true) ~= nil, "MONSTER_EMOTE substitutes %s")
		assertTrue(string.find(fmtMonster, "oysterchan:", 1, true) == nil, "MONSTER_EMOTE tag is not clickable send target")

		local fmtBossEscaped = testNs.FormatEntry({ ts = 0, author = "Ragnaros", text = "%s drops to 50%% health!", event = "CHAT_MSG_RAID_BOSS_EMOTE" })
		assertTrue(string.find(fmtBossEscaped, "[Boss] Ragnaros drops to 50% health!", 1, true) ~= nil, "RAID_BOSS_EMOTE handles %%")

		local fmtBossUnescaped = testNs.FormatEntry({ ts = 0, author = "Ragnaros", text = "%s drops to 50% health!", event = "CHAT_MSG_RAID_BOSS_EMOTE" })
		assertTrue(string.find(fmtBossUnescaped, "[Boss] Ragnaros drops to 50% health!", 1, true) ~= nil, "RAID_BOSS_EMOTE handles unescaped % safely")

		local fmtBossNoFmt = testNs.FormatEntry({ ts = 0, author = "Environment", text = "The earth trembles!", event = "CHAT_MSG_RAID_BOSS_EMOTE" })
		assertTrue(string.find(fmtBossNoFmt, "[Boss] The earth trembles!", 1, true) ~= nil, "RAID_BOSS_EMOTE without %s preserved")

		local copyStr = testNs.Config.BuildCopyText({
			{ author = "Player", text = "You bow before Thrall.", event = "CHAT_MSG_TEXT_EMOTE" },
			{ author = "Thrall", text = "raises Doomhammer.", event = "CHAT_MSG_EMOTE" },
			{ author = "Onyxia", text = "%s takes in a deep breath...", event = "CHAT_MSG_MONSTER_EMOTE" },
			{ author = "Ragnaros", text = "%s drops to 50% health!", event = "CHAT_MSG_RAID_BOSS_EMOTE" },
		})
		assertEqual(copyStr, "[E] You bow before Thrall.\n[E] Thrall raises Doomhammer.\n[E] Onyxia takes in a deep breath...\n[Boss] Ragnaros drops to 50% health!", "BuildCopyText formats all 4 emote events")

		-- HandleChatEvent ingestion into HOME & SAY_YELL, [S] mute, recentSpeakers & secret safety
		testNs:SelectChannel("HOME")
		testNs:HandleChatEvent("CHAT_MSG_TEXT_EMOTE", "You thank Jaina.", "Player")
		testNs:HandleChatEvent("CHAT_MSG_EMOTE", "waves happily.", "Jaina")
		testNs:HandleChatEvent("CHAT_MSG_MONSTER_EMOTE", "%s growls menacingly.", "Hogger")
		testNs:HandleChatEvent("CHAT_MSG_RAID_BOSS_EMOTE", "%s begins to cast Flame Wreath!", "Shade of Aran")

		assertEqual(#scrollFrame.messages, 4, "All 4 emotes displayed in HOME")
		assertTrue(string.find(scrollFrame.messages[1], "You thank Jaina.", 1, true) ~= nil)
		assertTrue(string.find(scrollFrame.messages[2], "[Jaina]|h waves happily.", 1, true) ~= nil)
		assertTrue(string.find(scrollFrame.messages[3], "Hogger growls menacingly.", 1, true) ~= nil)
		assertTrue(string.find(scrollFrame.messages[4], "[Boss] Shade of Aran begins to cast Flame Wreath!", 1, true) ~= nil)

		-- NPC/boss names must NOT be added to recentSpeakers, player EMOTE/TEXT_EMOTE can be
		local speakerSet = {}
		for _, sp in ipairs(testNs.recentSpeakersOrder or {}) do
			speakerSet[sp] = true
		end
		assertNil(speakerSet["Hogger"], "MONSTER_EMOTE author excluded from recentSpeakers")
		assertNil(speakerSet["Shade of Aran"], "RAID_BOSS_EMOTE author excluded from recentSpeakers")
		assertTrue(speakerSet["Jaina"] == true, "Player EMOTE speaker recorded")

		-- Muting [S] hides emotes from HOME while keeping them in SAY_YELL
		testNs:ToggleQuickStrip("S")
		assertEqual(#scrollFrame.messages, 0, "Muting [S] hides emotes from HOME")
		testNs:SelectChannel("SAY_YELL")
		assertEqual(#scrollFrame.messages, 4, "Emotes still visible in SAY_YELL when [S] muted from HOME")
		testNs:ToggleQuickStrip("S")
		testNs:SelectChannel("HOME")

		-- Secret emote payload retains [E] tag without crashing or polluting History
		local countBeforeSecret = testNs.history:Count("SAY")
		testNs:HandleChatEvent("CHAT_MSG_TEXT_EMOTE", secretStr, "SecretActor")
		assertEqual(testNs.history:Count("SAY"), countBeforeSecret, "Secret emote not stored in History")
		local lastSecretMsg = scrollFrame.messages[#scrollFrame.messages]
		assertTrue(string.find(lastSecretMsg, "[E]", 1, true) ~= nil, "Secret emote keeps [E] tag")
		assertTrue(string.find(lastSecretMsg, secretStr, 1, true) ~= nil, "Secret emote preserves message body")

		-- InputBar: /e sends EMOTE, resets non-sticky target to SAY in SAY_YELL, preserves lastSocialTarget = GUILD
		testNs:SelectChannel("GUILD")
		testNs:SelectChannel("HOME")
		assertEqual(testNs.inputBar.lastSocialTarget.chatType, "GUILD")
		testNs.inputBar:Focus("/e ")
		testNs.inputBar.editBox:GetScript("OnTextChanged")(testNs.inputBar.editBox, true)
		assertEqual(testNs.selectedView, "SAY_YELL", "/e switches view to SAY_YELL")
		assertEqual(testNs.inputBar.target.chatType, "EMOTE")
		assertEqual(testNs.inputBar.lastSocialTarget.chatType, "GUILD", "EMOTE does not overwrite lastSocialTarget")

		testNs.inputBar.editBox:SetText("salutes smartly.")
		testNs.inputBar.editBox:GetScript("OnEnterPressed")(testNs.inputBar.editBox)
		assertEqual(#sentChats, 1)
		assertEqual(sentChats[1].chatType, "EMOTE")
		assertEqual(sentChats[1].msg, "salutes smartly.")
		assertEqual(testNs.inputBar.target.chatType, "SAY", "Non-sticky EMOTE resets to SAY in SAY_YELL")
		assertEqual(testNs.inputBar.lastSocialTarget.chatType, "GUILD", "lastSocialTarget remains GUILD after EMOTE send")

		-- Switching back to HOME restores GUILD target
		testNs:SelectChannel("HOME")
		assertEqual(testNs.inputBar.target.chatType, "GUILD", "HOME restores GUILD target")

		-- Combat: /bow executes DoEmote("BOW", target) immediately without 2-step confirmation
		inCombat = true
		testNs.inputBar:OnCombatStart()
		testNs.inputBar:Focus("/bow Thrall")
		testNs.inputBar.editBox:GetScript("OnEnterPressed")(testNs.inputBar.editBox)
		assertEqual(#doEmotes, 1, "1st Enter executes DoEmote immediately in combat")
		assertEqual(doEmotes[1].token, "BOW")
		assertEqual(doEmotes[1].target, "Thrall")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.SendChatMessage = savedSendChat
	_G.C_ChatInfo = savedChatInfo
	_G.hash_EmoteTokenList = savedHashEmote
	_G.DoEmote = savedDoEmote
	_G.SlashCmdList = savedSlashCmdList
	_G.SLASH_OYSTERCHAT1 = savedSlashOyster
	_G.time = savedTime
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("Sidebar + Init: aggregate views clear covered channel unreads and skip redundant group unreads", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedTime = _G.time
	local savedDB = _G.OysterChatDB

	local function makeUnreadWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, text = "", focused = false, shown = true, messages = {} }
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetToplevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterEvent() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:Clear() self.messages = {} end
		function w:AddMessage(msg) table.insert(self.messages, msg) end
		function w:AddHistoryLine() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:IsMouseOver() return false end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor() end
		function w:SetCursorPosition() end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			return fs
		end
		return w
	end

	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.time = function() return 5000 end
	_G.OysterChatDB = nil
	_G.CreateFrame = function(wType, name)
		return makeUnreadWidget(wType, name)
	end

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
			IsSecret = function() return false end,
			UI = {},
		}
		for _, path in ipairs({ "UI/MainFrame.lua", "UI/Sidebar.lua", "UI/MessagePane.lua", "UI/InputBar.lua", "UI/UtilityFrame.lua", "Init.lua" }) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		local yellGroup = testNs:SaveCustomGroup(nil, "YellGroup", { YELL = true, SAY = true })
		assertNotNil(yellGroup, "custom group created")

		-- 1. Receiving /yell, emote, and DMs while on GUILD increments SAY_YELL & DMs; clicking HOME clears SAY_YELL while keeping DMs
		testNs:SelectChannel("GUILD")
		testNs:HandleChatEvent("CHAT_MSG_YELL", "WTS ports!", "Money Longer")
		testNs:HandleChatEvent("CHAT_MSG_TEXT_EMOTE", "You moo.", "Player")
		testNs:HandleChatEvent("CHAT_MSG_WHISPER", "hey", "Ripp")
		testNs:HandleChatEvent("CHAT_MSG_BN_WHISPER", "hi", "Jaina", "", "", "", "", 0, 0, "", 0, 0, false, 77)
		assertEqual(testNs.sidebar.unreadCounts["SAY_YELL"], 2, "SAY_YELL unread accumulated while on GUILD")
		assertEqual(testNs.sidebar.unreadCounts[yellGroup.id], 2, "custom group unread accumulated while on GUILD")
		assertEqual(testNs.sidebar.unreadCounts["WHISPER:Ripp"], 1, "Whisper unread incremented")
		assertEqual(testNs.sidebar.unreadCounts["BN:77"], 1, "BNet DM unread incremented")

		testNs:SelectChannel("HOME")
		assertEqual(testNs.sidebar.unreadCounts["SAY_YELL"], 0, "clicking HOME clears SAY_YELL unread")
		assertEqual(testNs.sidebar.unreadCounts[yellGroup.id], 0, "clicking HOME clears covered custom group unread")
		assertEqual(testNs.sidebar.unreadCounts["WHISPER:Ripp"], 1, "Whisper DM unread preserved on HOME")
		assertEqual(testNs.sidebar.unreadCounts["BN:77"], 1, "BNet DM unread preserved on HOME")

		-- 2. While on HOME with [S] enabled, incoming /yell does NOT increment SAY_YELL or custom group containing YELL
		testNs:HandleChatEvent("CHAT_MSG_YELL", "LFM UBRS!", "Burney Cinders")
		assertEqual(testNs.sidebar.unreadCounts["SAY_YELL"], 0, "incoming /yell on HOME does not mark SAY_YELL unread")
		assertEqual(testNs.sidebar.unreadCounts[yellGroup.id], 0, "incoming /yell on HOME does not mark custom group unread")

		-- 3. Partial sub-channel clearing: [P] enabled and [R] muted in HOME
		testNs:ToggleQuickStrip("R") -- mute Raid from HOME
		testNs:SelectChannel("WHISPER:Ripp")
		testNs:HandleChatEvent("CHAT_MSG_PARTY", "ready?", "Tank")
		testNs:HandleChatEvent("CHAT_MSG_RAID", "pulling", "RL")
		assertEqual(testNs.sidebar.unreadCounts["PARTY_RAID"], 2, "PARTY_RAID has 1 Party + 1 Raid unread")

		testNs:SelectChannel("HOME")
		assertEqual(testNs.sidebar.unreadCounts["PARTY_RAID"], 1, "HOME clears Party unread but keeps muted Raid unread")

		testNs:ToggleQuickStrip("R") -- un-mute Raid while on HOME
		assertEqual(testNs.sidebar.unreadCounts["PARTY_RAID"], 0, "un-muting [R] while on HOME clears remaining Raid unread")

		-- 4. Custom group clearing: SAY while on GUILD increments SAY_YELL + custom group; clicking custom group clears both
		testNs:SelectChannel("GUILD")
		testNs:HandleChatEvent("CHAT_MSG_SAY", "hello there", "Snowflakeman Sr")
		assertEqual(testNs.sidebar.unreadCounts["SAY_YELL"], 1, "SAY_YELL incremented on GUILD")
		assertEqual(testNs.sidebar.unreadCounts[yellGroup.id], 1, "custom group incremented on GUILD")

		testNs:SelectChannel(yellGroup.id)
		assertEqual(testNs.sidebar.unreadCounts[yellGroup.id], 0, "selecting custom group clears group unread")
		assertEqual(testNs.sidebar.unreadCounts["SAY_YELL"], 0, "selecting custom group clears SAY_YELL when SAY was the unread channel")

		-- 5. World drawer close: GUILD while on HOME with World drawer open increments GUILD;
		--    closing World drawer clears GUILD, whereas switching to SAY_YELL does NOT clear GUILD.
		testNs:SelectChannel("HOME")
		testNs:SetWorldDrawerOpen(true)
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "summon ready", "Cabel Senior")
		assertEqual(testNs.sidebar.unreadCounts["GUILD"], 1, "GUILD unread incremented while World drawer open")

		testNs:SetWorldDrawerOpen(false)
		assertEqual(testNs.sidebar.unreadCounts["GUILD"], 0, "closing World drawer back to HOME clears GUILD unread")

		testNs:SetWorldDrawerOpen(true)
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "need 1 more", "Cabel Senior")
		assertEqual(testNs.sidebar.unreadCounts["GUILD"], 1, "GUILD unread incremented again while World drawer open")
		testNs:SelectChannel("SAY_YELL")
		assertEqual(testNs.sidebar.unreadCounts["GUILD"], 1, "switching from World drawer to SAY_YELL does not clear GUILD unread")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.time = savedTime
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("InputBar + Sidebar + Init: clickable grouping target dropdown and collapsible channel groupings", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedGetChanList = _G.GetChannelList
	local savedGetChanName = _G.GetChannelName
	local savedTime = _G.time
	local savedDB = _G.OysterChatDB

	local function makeGroupingWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, text = "", focused = false, shown = true, messages = {} }
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetToplevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterEvent() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:Clear() self.messages = {} end
		function w:AddMessage(msg) table.insert(self.messages, msg) end
		function w:AddHistoryLine() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:IsMouseOver() return false end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor() end
		function w:SetCursorPosition() end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			function fs:IsShown() return self.shown end
			return fs
		end
		return w
	end

	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.time = function() return 6000 end
	_G.OysterChatDB = nil
	_G.GetChannelList = function()
		return 5, "WarlockRaiders", false
	end
	_G.GetChannelName = function(n)
		if n == 5 then return 5, "WarlockRaiders" end
		return 0, nil
	end
	_G.CreateFrame = function(wType, name)
		return makeGroupingWidget(wType, name)
	end

	local ok, err = pcall(function()
		local function bootAddon(existingDB)
			_G.OysterChatDB = existingDB
			local n = {
				History = History,
				Router = Router,
				SlashParser = SlashParser,
				KeywordMatcher = KeywordMatcher,
				AutoComplete = AutoComplete,
				IsSecret = function() return false end,
				UI = {},
			}
			for _, path in ipairs({ "UI/MainFrame.lua", "UI/Sidebar.lua", "UI/MessagePane.lua", "UI/InputBar.lua", "UI/UtilityFrame.lua", "Init.lua" }) do
				local chunk, loadErr = loadfile(path)
				assertNotNil(chunk, loadErr)
				chunk("OysterChat", n)
			end
			n:InitializeDB()
			n:InitializeUI()
			n:RefreshJoinedChannels()
			return n
		end

		local testNs = bootAddon(nil)
		testNs:SelectChannel("HOME")

		-- 1. Clicking InputBar.pill on HOME opens dropdown with Guild, Party, Raid, Say, Yell, WarlockRaiders
		assertEqual(testNs.inputBar.pillText:GetText(), "[Home -> Guild] >")
		testNs.inputBar.pill:GetScript("OnClick")(testNs.inputBar.pill, "LeftButton")
		assertTrue(testNs.inputBar.targetDropdownVisible, "clicking Home pill opens target dropdown")

		local shownLabels = {}
		local partyRow = nil
		for _, r in ipairs(testNs.inputBar.targetDropdownRows) do
			if r:IsShown() and r.targetOpt then
				table.insert(shownLabels, r.targetOpt.label)
				if r.targetOpt.chatType == "PARTY" then
					partyRow = r
				end
			end
		end
		assertEqual(#shownLabels, 6, "Home dropdown lists Guild, Party, Raid, Say, Yell, and Channel 5")
		assertNotNil(partyRow, "Party option present in Home dropdown")

		partyRow:GetScript("OnClick")(partyRow, "LeftButton")
		assertFalse(testNs.inputBar.targetDropdownVisible, "selecting option closes dropdown")
		assertEqual(testNs.selectedView, "HOME", "view remains HOME")
		assertEqual(testNs.inputBar.target.chatType, "PARTY", "send target switched to PARTY")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Home -> Party] >", "pill updated to [Home -> Party] >")
		assertTrue(testNs.inputBar.editBox:HasFocus(), "editBox focused after selecting channel")

		-- Muting [G] removes Guild from Home dropdown
		testNs:ToggleQuickStrip("G")
		testNs.inputBar.pill:GetScript("OnClick")(testNs.inputBar.pill, "LeftButton")
		local hasGuild = false
		for _, r in ipairs(testNs.inputBar.targetDropdownRows) do
			if r:IsShown() and r.targetOpt and r.targetOpt.chatType == "GUILD" then
				hasGuild = true
			end
		end
		assertFalse(hasGuild, "muted Guild excluded from Home target dropdown")
		testNs.inputBar:HideTargetDropdown()
		testNs:ToggleQuickStrip("G")

		-- 2. Custom GROUP:* pill dropdown lists only that group's channels and remembers target
		local raidGroup = testNs:SaveCustomGroup(nil, "RaidOps", { PARTY = true, RAID = true })
		testNs:SelectChannel(raidGroup.id)
		testNs.inputBar.pill:GetScript("OnClick")(testNs.inputBar.pill, "LeftButton")
		assertTrue(testNs.inputBar.targetDropdownVisible, "custom group pill opens dropdown")
		local grpOptCount = 0
		local raidRow = nil
		for _, r in ipairs(testNs.inputBar.targetDropdownRows) do
			if r:IsShown() and r.targetOpt then
				grpOptCount = grpOptCount + 1
				if r.targetOpt.chatType == "RAID" then
					raidRow = r
				end
			end
		end
		assertEqual(grpOptCount, 2, "RaidOps dropdown has Party and Raid")
		raidRow:GetScript("OnClick")(raidRow, "LeftButton")
		assertEqual(testNs.inputBar.pillText:GetText(), "[RaidOps -> Raid] >")
		testNs:SelectChannel("HOME")
		testNs:SelectChannel(raidGroup.id)
		assertEqual(testNs.inputBar.pillText:GetText(), "[RaidOps -> Raid] >", "custom group remembers dropdown target")

		-- 3. Context menu offers Collapse/Expand Grouping and collapses HOME cleanly
		testNs:SelectChannel("HOME")
		local homeRow = testNs.sidebar.channelRows[1]
		assertEqual(homeRow.channelId, "HOME")
		assertEqual(homeRow.collapseIndicator:GetText(), "-", "expanded Home shows '-' corner indicator")
		assertTrue(homeRow.collapseIndicator:IsShown(), "Home collapseIndicator shown")

		local homeMenu = testNs:BuildChannelContextMenuItems({ id = "HOME", kind = "HOME", label = "Home" })
		local collapseItem = nil
		for _, item in ipairs(homeMenu) do
			if item.text == "Collapse Grouping" then
				collapseItem = item
				break
			end
		end
		assertNotNil(collapseItem, "HOME context menu includes Collapse Grouping")
		collapseItem.onClick()

		assertTrue(testNs:IsGroupCollapsed("HOME"), "HOME is now collapsed")
		assertTrue(testNs.db.profile.collapsedGroups["HOME"] == true, "collapsed state saved in DB")
		assertEqual(testNs.sidebar.channelRows[1].collapseIndicator:GetText(), "+", "collapsed Home shows '+' corner indicator")

		-- Verify sidebar hides Home-owned GUILD, SAY_YELL, and Home-included WarlockRaiders while keeping HOME + RaidOps (and RaidOps-owned PARTY_RAID)
		local visibleSidebarIds = {}
		local visibleDefsById = {}
		for _, def in ipairs(testNs:GetSidebarChannels()) do
			visibleSidebarIds[def.id] = true
			visibleDefsById[def.id] = def
		end
		assertTrue(visibleSidebarIds["HOME"] == true, "HOME remains visible when collapsed")
		assertTrue(visibleSidebarIds[raidGroup.id] == true, "custom group remains visible when HOME collapsed")
		assertNil(visibleSidebarIds["GUILD"], "GUILD hidden while HOME collapsed")
		assertTrue(visibleSidebarIds["PARTY_RAID"] == true, "PARTY_RAID remains visible under expanded RaidOps")
		assertEqual(visibleDefsById["PARTY_RAID"].parentGroupId, raidGroup.id, "PARTY_RAID belongs to RaidOps section")
		assertNil(visibleSidebarIds["SAY_YELL"], "SAY_YELL hidden while HOME collapsed")
		assertNil(visibleSidebarIds["CUSTOM:warlockraiders"], "Home-included custom channel hidden while HOME collapsed")

		-- Slash commands /p, /g, /y, /e, /5 route into HOME and show [Home -> ...]
		testNs.inputBar:Focus("/p ")
		testNs.inputBar.editBox:GetScript("OnTextChanged")(testNs.inputBar.editBox, true)
		assertEqual(testNs.selectedView, "HOME", "/p stays in collapsed HOME")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Home -> Party] >", "/p sets [Home -> Party] >")

		testNs.inputBar:Focus("/g ")
		testNs.inputBar.editBox:GetScript("OnTextChanged")(testNs.inputBar.editBox, true)
		assertEqual(testNs.selectedView, "HOME", "/g stays in collapsed HOME")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Home -> Guild] >")

		testNs.inputBar:Focus("/y ")
		testNs.inputBar.editBox:GetScript("OnTextChanged")(testNs.inputBar.editBox, true)
		assertEqual(testNs.selectedView, "HOME", "/y stays in collapsed HOME")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Home -> Yell] >")

		testNs.inputBar:Focus("/e ")
		testNs.inputBar.editBox:GetScript("OnTextChanged")(testNs.inputBar.editBox, true)
		assertEqual(testNs.selectedView, "HOME", "/e stays in collapsed HOME")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Home -> Emote] >")

		testNs.inputBar:Focus("/5 ")
		testNs.inputBar.editBox:GetScript("OnTextChanged")(testNs.inputBar.editBox, true)
		assertEqual(testNs.selectedView, "HOME", "/5 stays in collapsed HOME")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Home -> Channel 5 (WarlockRaiders)] >")

		-- Reload persistence: rebooting with saved DB keeps HOME collapsed
		local savedProfileCopy = _G.OysterChatDB
		local reloadedNs = bootAddon(savedProfileCopy)
		assertTrue(reloadedNs:IsGroupCollapsed("HOME"), "HOME collapsed state survives /reload")
		assertEqual(reloadedNs.sidebar.channelRows[1].collapseIndicator:GetText(), "+", "reloaded HOME still shows '+'")

		-- Unread badge on collapsed HOME when viewing another channel/DM
		reloadedNs:HandleChatEvent("CHAT_MSG_WHISPER", "ping", "Ripp")
		reloadedNs:SelectChannel("WHISPER:Ripp")
		reloadedNs:HandleChatEvent("CHAT_MSG_GUILD", "summon ready", "Cabel Senior")
		assertEqual(reloadedNs.sidebar.unreadCounts["HOME"], 1, "collapsed HOME receives unread count when viewing DM")
		reloadedNs:SelectChannel("HOME")
		assertEqual(reloadedNs.sidebar.unreadCounts["HOME"], 0, "clicking collapsed HOME clears its unread count")

		-- Expanding HOME restores child channels and normal /p view switching
		local expandMenu = reloadedNs:BuildChannelContextMenuItems({ id = "HOME", kind = "HOME", label = "Home" })
		local expandItem = nil
		for _, item in ipairs(expandMenu) do
			if item.text == "Expand Grouping" then
				expandItem = item
				break
			end
		end
		assertNotNil(expandItem, "collapsed HOME context menu offers Expand Grouping")
		expandItem.onClick()
		assertFalse(reloadedNs:IsGroupCollapsed("HOME"), "HOME expanded")
		assertEqual(reloadedNs.sidebar.channelRows[1].collapseIndicator:GetText(), "-", "expanded HOME shows '-'")

		reloadedNs.inputBar:Focus("/p ")
		reloadedNs.inputBar.editBox:GetScript("OnTextChanged")(reloadedNs.inputBar.editBox, true)
		assertEqual(reloadedNs.selectedView, "PARTY_RAID", "expanded HOME lets /p switch to PARTY_RAID")
		assertEqual(reloadedNs.inputBar.pillText:GetText(), "[Party] >")

		-- Collapsing a custom GROUP:* hides its member channels and routes /p into [RaidOps -> Party] >
		local grpRowObj = nil
		for _, r in ipairs(reloadedNs.sidebar.channelRows) do
			if r:IsShown() and r.channelId == raidGroup.id then
				grpRowObj = r
				break
			end
		end
		assertNotNil(grpRowObj, "RaidOps sidebar row present")
		assertEqual(grpRowObj.collapseIndicator:GetText(), "-", "expanded custom group shows '-'")

		reloadedNs:SetGroupCollapsed(raidGroup.id, true)
		assertTrue(reloadedNs:IsGroupCollapsed(raidGroup.id), "RaidOps collapsed")
		local postGrpIds = {}
		for _, def in ipairs(reloadedNs:GetSidebarChannels()) do
			postGrpIds[def.id] = true
		end
		assertNil(postGrpIds["PARTY_RAID"], "PARTY_RAID hidden when RaidOps custom group is collapsed")
		assertTrue(postGrpIds["GUILD"] == true, "non-member GUILD remains visible")

		reloadedNs.inputBar:Focus("/p ")
		reloadedNs.inputBar.editBox:GetScript("OnTextChanged")(reloadedNs.inputBar.editBox, true)
		assertEqual(reloadedNs.selectedView, raidGroup.id, "/p routes into collapsed RaidOps custom group")
		assertEqual(reloadedNs.inputBar.pillText:GetText(), "[RaidOps -> Party] >")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.GetChannelList = savedGetChanList
	_G.GetChannelName = savedGetChanName
	_G.time = savedTime
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("Sidebar + Init: collapsed grouping bubbles up unreads, pre-existing unreads, World drawer unreads, and tooltip breakdown", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedTooltip = _G.GameTooltip
	local savedTime = _G.time
	local savedDB = _G.OysterChatDB

	local tooltipLines = {}
	local function makeBubbleWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, text = "", focused = false, shown = true, messages = {} }
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetToplevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterEvent() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:Clear() self.messages = {} end
		function w:AddMessage(msg) table.insert(self.messages, msg) end
		function w:AddHistoryLine() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:IsMouseOver() return false end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor() end
		function w:SetCursorPosition() end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			function fs:IsShown() return self.shown end
			return fs
		end
		return w
	end

	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.time = function() return 7000 end
	_G.OysterChatDB = nil
	_G.GameTooltip = {
		SetOwner = function() tooltipLines = {} end,
		AddLine = function(_, line) table.insert(tooltipLines, line) end,
		Show = function() end,
		Hide = function() end,
	}
	_G.CreateFrame = function(wType, name)
		return makeBubbleWidget(wType, name)
	end

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
			IsSecret = function() return false end,
			UI = {},
		}
		for _, path in ipairs({ "UI/MainFrame.lua", "UI/Sidebar.lua", "UI/MessagePane.lua", "UI/InputBar.lua", "UI/UtilityFrame.lua", "Init.lua" }) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		-- 1. In DM window with HOME collapsed: 2 Guild + 1 Say bubble up to HOME == 3, compact/expanded badges & tooltip breakdown
		testNs:SetGroupCollapsed("HOME", true)
		testNs:HandleChatEvent("CHAT_MSG_WHISPER", "hey", "Ripp")
		testNs:SelectChannel("WHISPER:Ripp")
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "first guild msg", "Cabel Senior")
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "second guild msg", "Musta Void")
		testNs:HandleChatEvent("CHAT_MSG_SAY", "hello nearby", "Jawnny Sneak")

		assertEqual(testNs.sidebar.unreadCounts["HOME"], 3, "HOME bubbles up 2 Guild + 1 Say unread")
		testNs.sidebar:SetCompactMode(true)
		local homeRow = testNs.sidebar.channelRows[1]
		assertEqual(homeRow.channelId, "HOME")
		assertEqual(homeRow.badge:GetText(), "3", "compact HOME badge displays '3'")
		assertTrue(homeRow.badge:IsShown(), "compact HOME badge visible")

		testNs.sidebar:SetCompactMode(false)
		assertEqual(homeRow.badge:GetText(), "(3)", "expanded HOME badge displays '(3)'")

		local breakdown = testNs:GetUnreadBreakdownForView("HOME")
		assertEqual(#breakdown, 2, "breakdown has Guild and Say")
		assertEqual(breakdown[1].label, "Guild")
		assertEqual(breakdown[1].count, 2)
		assertEqual(breakdown[2].label, "Say")
		assertEqual(breakdown[2].count, 1)

		homeRow:GetScript("OnEnter")(homeRow)
		local hasUnreadLine, hasGuildLine, hasSayLine = false, false, false
		for _, line in ipairs(tooltipLines) do
			if line == "Unread: 3" then hasUnreadLine = true end
			if line == "  Guild: 2" then hasGuildLine = true end
			if line == "  Say: 1" then hasSayLine = true end
		end
		assertTrue(hasUnreadLine and hasGuildLine and hasSayLine, "hover tooltip lists total and per-channel unread breakdown")

		testNs:SelectChannel("HOME")
		assertEqual(testNs.sidebar.unreadCounts["HOME"], 0, "clicking HOME clears HOME unread")
		assertEqual(testNs.sidebar.unreadCounts["GUILD"], 0, "clicking HOME clears child GUILD unread")
		assertEqual(testNs.sidebar.unreadCounts["SAY_YELL"], 0, "clicking HOME clears child SAY_YELL unread")

		-- 2. Pre-existing unreads before collapsing: 2 Guild msgs arrive while expanded -> collapse -> HOME == 2 -> 3rd Guild -> HOME == 3 -> expand -> HOME == 0, GUILD == 3
		testNs:SetGroupCollapsed("HOME", false)
		testNs:SelectChannel("WHISPER:Ripp")
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "pre 1", "Cabel Senior")
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "pre 2", "Musta Void")
		assertEqual(testNs.sidebar.unreadCounts["GUILD"], 2, "expanded GUILD has 2 unread")
		assertEqual(testNs.sidebar.unreadCounts["HOME"] or 0, 0, "expanded HOME has 0 unread")

		testNs:SetGroupCollapsed("HOME", true)
		assertEqual(testNs.sidebar.unreadCounts["HOME"], 2, "collapsing HOME immediately bubbles up 2 pre-existing Guild unreads")

		testNs:HandleChatEvent("CHAT_MSG_GUILD", "post 3", "Cabel Senior")
		assertEqual(testNs.sidebar.unreadCounts["HOME"], 3, "new Guild message increments collapsed HOME to 3")

		testNs:SetGroupCollapsed("HOME", false)
		assertEqual(testNs.sidebar.unreadCounts["HOME"], 0, "expanding HOME clears duplicate HOME badge")
		assertEqual(testNs.sidebar.unreadCounts["GUILD"], 3, "expanded GUILD retains 3 unread")
		testNs:SelectChannel("HOME")

		-- 3. World drawer open over collapsed HOME: 2 Guild messages bubble onto HOME badge, closing drawer clears HOME
		testNs:SetGroupCollapsed("HOME", true)
		testNs:SetWorldDrawerOpen(true)
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "drawer 1", "Cabel Senior")
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "drawer 2", "Musta Void")
		assertEqual(testNs.sidebar.unreadCounts["HOME"], 2, "Guild messages while World drawer open bubble onto collapsed HOME")
		assertEqual(testNs.sidebar.channelRows[1].badge:GetText(), "(2)", "HOME badge displays '(2)' while World drawer open")

		testNs:SetWorldDrawerOpen(false)
		assertEqual(testNs.sidebar.unreadCounts["HOME"], 0, "closing World drawer back to collapsed HOME clears HOME unread")

		-- 4. Custom GROUP:* pre-existing unreads merge on collapse without double-counting
		testNs:SetGroupCollapsed("HOME", false)
		local guildGroup = testNs:SaveCustomGroup(nil, "GuildOnly", { GUILD = true })
		testNs:SelectChannel("WHISPER:Ripp")
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "grp 1", "Cabel Senior")
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "grp 2", "Musta Void")
		assertEqual(testNs.sidebar.unreadCounts[guildGroup.id], 2, "custom group already tracks 2 Guild unreads")
		testNs:SetGroupCollapsed(guildGroup.id, true)
		assertEqual(testNs.sidebar.unreadCounts[guildGroup.id], 2, "collapsing custom group preserves count 2 without double-counting")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.GameTooltip = savedTooltip
	_G.time = savedTime
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("Init: FormatEntry and volatile secret history preserve timestamps, tags, and authors across channel switches", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedTime = _G.time
	local savedDate = _G.date
	local savedDB = _G.OysterChatDB

	local secretStrings = {
		["__SECRET_GUILD_TEXT__"] = true,
		["__SECRET_AUTHOR__"] = true,
		["__SECRET_EMOTE__"] = true,
		["__SECRET_BOSS__"] = true,
		["__SECRET_TRADE__"] = true,
		["__SECRET_WHISPER__"] = true,
		["__SECRET_ADDON__"] = true,
	}
	local strictProxy = makeSecretProxy("strict")
	local nowTs = 1000
	local scrollFrame = nil
	local worldScrollFrame = nil

	local function makeTestWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, text = "", focused = false, shown = true, messages = {} }
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetToplevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouseWheel() end
		function w:EnableMouse() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:RegisterEvent() end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:HookScript() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor() end
		function w:SetAlpha() end
		function w:SetIgnoreParentAlpha() end
		function w:SetCursorPosition() end
		function w:AddHistoryLine() end
		function w:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
		function w:GetWidth() return 500 end
		function w:GetHeight() return 300 end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:IsMouseOver() return false end
		function w:Clear() self.messages = {} end
		function w:AddMessage(msg) table.insert(self.messages, msg) end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			function fs:IsShown() return self.shown end
			return fs
		end
		return w
	end

	_G.CreateFrame = function(wType, name)
		local f = makeTestWidget(wType, name)
		if name == "OysterChatMessageFrame" then
			scrollFrame = f
		elseif name == "OysterChatWorldMessageFrame" then
			worldScrollFrame = f
		end
		return f
	end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function(v)
		return secretStrings[v] == true or v == strictProxy
	end
	_G.ChatFontNormal = {}
	_G.time = function() return nowTs end
	_G.date = function(_, ts)
		return string.format("11:%02d", (ts or 0) - 1000)
	end
	_G.OysterChatDB = nil

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
			Config = Config,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		-- 1. FormatEntry with concatenable secret text and/or secret author across event types
		local fGuild = testNs.FormatEntry({ ts = 1045, author = "__SECRET_AUTHOR__", text = "__SECRET_GUILD_TEXT__", event = "CHAT_MSG_GUILD" })
		assertTrue(string.find(fGuild, "[11:45]", 1, true) ~= nil, "secret guild entry retains timestamp")
		assertTrue(string.find(fGuild, "[G]", 1, true) ~= nil, "secret guild entry retains [G] tag")
		assertTrue(string.find(fGuild, "[__SECRET_AUTHOR__]: __SECRET_GUILD_TEXT__", 1, true) ~= nil, "secret guild entry retains plain [Author] without hyperlink")
		assertNil(string.find(fGuild, "|Hplayer:__SECRET_AUTHOR__", 1, true), "secret author never wrapped in |Hplayer hyperlink")

		local fTextEmote = testNs.FormatEntry({ ts = 1046, author = "__SECRET_AUTHOR__", text = "__SECRET_EMOTE__", event = "CHAT_MSG_TEXT_EMOTE" })
		assertTrue(string.find(fTextEmote, "[11:46]", 1, true) ~= nil, "secret text emote retains timestamp")
		assertTrue(string.find(fTextEmote, "[E]", 1, true) ~= nil, "secret text emote retains [E] tag")
		assertTrue(string.find(fTextEmote, "__SECRET_EMOTE__", 1, true) ~= nil, "secret text emote keeps text")

		local fEmote = testNs.FormatEntry({ ts = 1047, author = "__SECRET_AUTHOR__", text = "__SECRET_EMOTE__", event = "CHAT_MSG_EMOTE" })
		assertTrue(string.find(fEmote, "[11:47]", 1, true) ~= nil, "secret player emote retains timestamp")
		assertTrue(string.find(fEmote, "[E]", 1, true) ~= nil, "secret player emote retains [E] tag")
		assertTrue(string.find(fEmote, "[__SECRET_AUTHOR__] __SECRET_EMOTE__", 1, true) ~= nil, "secret player emote keeps author")

		local fMonster = testNs.FormatEntry({ ts = 1048, author = "Onyxia", text = "__SECRET_BOSS__", event = "CHAT_MSG_MONSTER_EMOTE" })
		assertTrue(string.find(fMonster, "[11:48]", 1, true) ~= nil, "secret monster emote retains timestamp")
		assertTrue(string.find(fMonster, "[E]", 1, true) ~= nil, "secret monster emote retains [E] tag")
		assertTrue(string.find(fMonster, "__SECRET_BOSS__", 1, true) ~= nil, "secret monster emote keeps text")

		local fChannel = testNs.FormatEntry({ ts = 1049, author = "__SECRET_AUTHOR__", text = "__SECRET_TRADE__", event = "CHAT_MSG_CHANNEL", sourceChannel = "TRADE", channelIndex = 2 })
		assertTrue(string.find(fChannel, "[11:49]", 1, true) ~= nil, "secret channel entry retains timestamp")
		assertTrue(string.find(fChannel, "[Trade]", 1, true) ~= nil, "secret channel entry retains [Trade] tag")
		assertTrue(string.find(fChannel, "[__SECRET_AUTHOR__]: __SECRET_TRADE__", 1, true) ~= nil, "secret channel entry keeps author")

		local fWhisper = testNs.FormatEntry({ ts = 1050, author = "__SECRET_AUTHOR__", text = "__SECRET_WHISPER__", event = "CHAT_MSG_WHISPER" })
		assertTrue(string.find(fWhisper, "[11:50]", 1, true) ~= nil, "secret whisper retains timestamp")
		assertTrue(string.find(fWhisper, "[W]", 1, true) ~= nil, "secret whisper retains [W] tag")
		assertTrue(string.find(fWhisper, "[__SECRET_AUTHOR__]: __SECRET_WHISPER__", 1, true) ~= nil, "secret whisper keeps author")

		local fAddon = testNs.FormatEntry({ ts = 1051, author = nil, text = "__SECRET_ADDON__", event = "ADDON_OUTPUT" })
		assertTrue(string.find(fAddon, "[11:51]", 1, true) ~= nil, "secret addon output retains timestamp")
		assertTrue(string.find(fAddon, "__SECRET_ADDON__", 1, true) ~= nil, "secret addon output keeps text")

		-- Strict proxy (rejecting concatenation) degrades gracefully without throwing
		local fStrict = testNs.FormatEntry({ ts = 1052, author = strictProxy, text = strictProxy, event = "CHAT_MSG_GUILD" })
		assertEqual(fStrict, strictProxy, "strict proxy falls back cleanly to raw proxy without crashing")

		-- 2. HandleChatEvent with secret guild message renders formatted line, persists across channel switches in volatile memory,
		--    NEVER enters OysterChatDB.history, and NEVER leaks into GetCurrentViewEntries / CopyPopup
		nowTs = 1020
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "public msg before bg", "Cabel Senior")
		nowTs = 1021
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "__SECRET_GUILD_TEXT__", "__SECRET_AUTHOR__")
		nowTs = 1022
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "is 50 gonna be too high for ZF?", "Pulleda Hammy")

		assertEqual(#scrollFrame.messages, 3, "HOME renders all 3 messages including secret guild line")
		assertTrue(string.find(scrollFrame.messages[2], "[11:21]", 1, true) ~= nil, "live secret line has timestamp")
		assertTrue(string.find(scrollFrame.messages[2], "[G]", 1, true) ~= nil, "live secret line has [G] tag")
		assertTrue(string.find(scrollFrame.messages[2], "[__SECRET_AUTHOR__]: __SECRET_GUILD_TEXT__", 1, true) ~= nil, "live secret line has author and body")

		-- Persistent History must contain ONLY the 2 non-secret lines
		assertEqual(testNs.history:Count("GUILD"), 2, "History skips secret line")
		for _, rec in ipairs(_G.OysterChatDB.history["GUILD"]) do
			assertTrue(rec.text ~= "__SECRET_GUILD_TEXT__", "OysterChatDB never persists secret text")
			assertTrue(rec.author ~= "__SECRET_AUTHOR__", "OysterChatDB never persists secret author")
		end

		-- Switching channels (HOME -> SAY_YELL -> GUILD -> HOME) preserves the formatted secret message in volatile memory
		testNs:SelectChannel("SAY_YELL")
		assertEqual(#scrollFrame.messages, 0, "SAY_YELL has no guild messages")
		testNs:SelectChannel("GUILD")
		assertEqual(#scrollFrame.messages, 3, "GUILD view restores both persistent and volatile secret messages")
		assertTrue(string.find(scrollFrame.messages[2], "[11:21]", 1, true) ~= nil, "GUILD view keeps secret timestamp")
		assertTrue(string.find(scrollFrame.messages[2], "[__SECRET_AUTHOR__]: __SECRET_GUILD_TEXT__", 1, true) ~= nil, "GUILD view keeps secret author")
		testNs:SelectChannel("HOME")
		assertEqual(#scrollFrame.messages, 3, "HOME view restores both persistent and volatile secret messages")
		assertTrue(string.find(scrollFrame.messages[2], "[11:21]", 1, true) ~= nil, "HOME view keeps secret timestamp")

		-- CopyPopup entries must NOT contain secret lines
		local copyEntries = testNs:GetCurrentViewEntries()
		assertEqual(#copyEntries, 2, "GetCurrentViewEntries excludes volatile secret history")
		for _, rec in ipairs(copyEntries) do
			assertTrue(rec.text ~= "__SECRET_GUILD_TEXT__", "CopyPopup never sees secret line")
		end

		-- World drawer empty search preserves volatile secret world lines, filtered search never crashes
		nowTs = 1025
		testNs:HandleChatEvent("CHAT_MSG_CHANNEL", "__SECRET_TRADE__", "__SECRET_AUTHOR__", "", "2. Trade - City", "", "", 0, 2, "Trade - City")
		testNs:SetWorldDrawerOpen(true)
		assertEqual(#worldScrollFrame.messages, 1, "World drawer renders volatile secret trade message")
		assertTrue(string.find(worldScrollFrame.messages[1], "[11:25]", 1, true) ~= nil, "World secret line keeps timestamp")
		assertTrue(string.find(worldScrollFrame.messages[1], "[Trade]", 1, true) ~= nil, "World secret line keeps [Trade] tag")
		testNs:RenderWorldView("enchant")
		assertEqual(#worldScrollFrame.messages, 0, "Filtered world search safely skips secret lines")
		testNs:SetWorldDrawerOpen(false)
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.time = savedTime
	_G.date = savedDate
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("Init + SlashParser + InputBar: BG/lockdown hands off to native chat and supports /i and /bg", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedCtrlDown = _G.IsControlKeyDown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedTime = _G.time
	local savedNativeBox = _G.ChatFrame1EditBox
	local savedDeactivate = _G.ChatEdit_DeactivateChat
	local savedCTimer = _G.C_Timer
	local savedChatInfo = _G.C_ChatInfo
	local savedRestricted = _G.C_RestrictedActions
	local savedEnum = _G.Enum
	local savedIsInInstance = _G.IsInInstance
	local savedIsInGroup = _G.IsInGroup
	local savedLeInst = _G.LE_PARTY_CATEGORY_INSTANCE
	local savedChatUtil = _G.ChatFrameUtil
	local savedSendTell = _G.ChatFrame_SendTell
	local savedOpenChat = _G.ChatFrame_OpenChat
	local savedDB = _G.OysterChatDB

	-- 1. SlashParser recognizes /i, /instance, /bg, /battleground
	for _, cmd in ipairs({ "/i ", "/instance ", "/bg ", "/battleground " }) do
		local p = SlashParser.Parse(cmd .. "inc stables")
		assertNotNil(p, "SlashParser parses " .. cmd)
		assertEqual(p.chatType, "INSTANCE_CHAT", cmd .. " sets INSTANCE_CHAT")
		assertEqual(p.channelId, "RAID", cmd .. " maps to RAID channelId")
		assertEqual(p.remainder, "inc stables", cmd .. " preserves remainder")
	end

	local inLockdown = false
	local restrictedChat = false
	local inPvPInstance = false
	local inInstanceGroup = false
	local sentChats = {}
	local openedNative = {}
	local sentTells = {}
	local replyTells = 0
	local deactivatedCount = 0
	local secretVals = {}

	local function makeLockWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, text = "", focused = false, shown = true, alpha = 1, ignoreParentAlpha = false, cursorPos = 0, history = {} }
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetToplevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouseWheel() end
		function w:EnableMouse() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:RegisterEvent() end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:HookScript(ev, fn)
			local prev = scripts[ev]
			scripts[ev] = function(...)
				if prev then prev(...) end
				fn(...)
			end
		end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:SetFocus()
			if not self.focused then
				self.focused = true
				if scripts["OnEditFocusGained"] then
					scripts["OnEditFocusGained"](self)
				end
			end
		end
		function w:ClearFocus()
			if self.focused then
				self.focused = false
				if scripts["OnEditFocusLost"] then
					scripts["OnEditFocusLost"](self)
				end
			end
		end
		function w:HasFocus() return self.focused end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor() end
		function w:SetAlpha(a) self.alpha = a end
		function w:SetIgnoreParentAlpha(v) self.ignoreParentAlpha = v end
		function w:SetCursorPosition(p) self.cursorPos = p end
		function w:AddHistoryLine(l) table.insert(self.history, l) end
		function w:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
		function w:GetWidth() return 500 end
		function w:GetHeight() return 300 end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:IsMouseOver() return false end
		function w:Clear() end
		function w:AddMessage() end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			function fs:IsShown() return self.shown end
			return fs
		end
		return w
	end

	local nativeBox = makeLockWidget("EditBox", "ChatFrame1EditBox")
	_G.ChatFrame1EditBox = nativeBox
	_G.CreateFrame = function(wType, name) return makeLockWidget(wType, name) end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsControlKeyDown = function() return ctrlDown end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function(v) return secretVals[v] == true end
	_G.ChatFontNormal = {}
	_G.time = function() return 2000 end
	_G.OysterChatDB = nil
	_G.C_Timer = { After = function(_, fn) fn() end }
	_G.ChatEdit_DeactivateChat = function(box)
		deactivatedCount = deactivatedCount + 1
		box:SetText("")
		box:ClearFocus()
		box:Hide()
	end
	_G.C_ChatInfo = {
		InChatMessagingLockdown = function() return inLockdown end,
		SendChatMessage = function(msg, chatType, _, target)
			table.insert(sentChats, { msg = msg, chatType = chatType, target = target })
		end,
	}
	_G.Enum = { AddOnRestrictionType = { Chat = 1, PvPMatch = 2 } }
	_G.C_RestrictedActions = {
		IsAddOnRestrictionActive = function(rType)
			return rType == 1 and restrictedChat
		end,
	}
	_G.IsInInstance = function()
		return inPvPInstance, inPvPInstance and "pvp" or "none"
	end
	_G.LE_PARTY_CATEGORY_INSTANCE = 2
	_G.IsInGroup = function(cat)
		return cat == 2 and inInstanceGroup
	end
	_G.ChatFrameUtil = {
		OpenChat = function(prefill)
			table.insert(openedNative, prefill)
			nativeBox:SetText(prefill)
			nativeBox:SetFocus()
		end,
		SendTell = function(target)
			table.insert(sentTells, target)
			nativeBox:SetText("")
			nativeBox:SetFocus()
		end,
		ReplyTell = function()
			replyTells = replyTells + 1
			nativeBox:SetText("")
			nativeBox:SetFocus()
		end,
	}
	_G.ChatFrame_OpenChat = nil
	_G.ChatFrame_SendTell = nil

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
			Config = Config,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		-- Verify all 3 lockdown detection sources
		assertFalse(testNs:IsChatMessagingLockdown(), "lockdown starts false")
		inLockdown = true
		assertTrue(testNs:IsChatMessagingLockdown(), "C_ChatInfo.InChatMessagingLockdown triggers lockdown")
		inLockdown = false
		restrictedChat = true
		assertTrue(testNs:IsChatMessagingLockdown(), "C_RestrictedActions Chat triggers lockdown")
		restrictedChat = false
		inPvPInstance = true
		assertTrue(testNs:IsChatMessagingLockdown(), "IsInInstance('pvp') triggers lockdown")
		inPvPInstance = false

		-- Outside BG/instance group: GetSendTargetsForView omits Instance / BG
		local homeTargetsOut = testNs:GetSendTargetsForView("HOME")
		local prTargetsOut = testNs:GetSendTargetsForView("PARTY_RAID")
		local function hasChatType(list, ct)
			for _, opt in ipairs(list) do
				if opt.chatType == ct then return true end
			end
			return false
		end
		assertFalse(hasChatType(homeTargetsOut, "INSTANCE_CHAT"), "HOME omits INSTANCE_CHAT outside instance group")
		assertFalse(hasChatType(prTargetsOut, "INSTANCE_CHAT"), "PARTY_RAID omits INSTANCE_CHAT outside instance group")

		-- Enter BG lockdown
		inLockdown = true
		inInstanceGroup = true
		testNs:RefreshChatLockdownState()
		assertEqual(testNs.inputBar.pillText:GetText(), "[Native -> Home -> Guild] >", "pill indicates Native handoff in lockdown")
		assertTrue(testNs.inputBar.lockdownHint:IsShown(), "lockdown hint shown when unfocused in lockdown")

		local homeTargetsIn = testNs:GetSendTargetsForView("HOME")
		local prTargetsIn = testNs:GetSendTargetsForView("PARTY_RAID")
		assertTrue(hasChatType(homeTargetsIn, "INSTANCE_CHAT"), "HOME dropdown includes Instance / BG in instance group")
		assertTrue(hasChatType(prTargetsIn, "INSTANCE_CHAT"), "PARTY_RAID dropdown includes Instance / BG in instance group")

		-- 2. Pressing Enter on native ChatFrame1EditBox in BG does NOT redirect to OysterChatInputBox
		nativeBox:Show()
		nativeBox:SetText("")
		nativeBox:SetFocus()
		assertEqual(deactivatedCount, 0, "nativeBox NOT deactivated during BG lockdown")
		assertTrue(nativeBox:HasFocus(), "nativeBox retains focus during BG lockdown")
		assertEqual(nativeBox.alpha, 1, "nativeBox visible at alpha 1 during BG lockdown")
		assertFalse(testNs.inputBar.editBox:HasFocus(), "OysterChatInputBox does not steal focus in lockdown")
		nativeBox:ClearFocus()
		assertEqual(nativeBox.alpha, 0, "nativeBox re-hides cleanly on blur")

		-- 3. Focusing OysterChatInputBox while targeting Guild hands off to OpenChat("/g ")
		testNs.inputBar.editBox:SetFocus()
		assertEqual(openedNative[#openedNative], "/g ", "focusing OysterChatInputBox for Guild opens native /g ")
		assertTrue(nativeBox:HasFocus(), "nativeBox focused after Guild handoff")
		assertFalse(testNs.inputBar.editBox:HasFocus(), "OysterChatInputBox cleared focus after Guild handoff")
		nativeBox:ClearFocus()

		-- 4. Selecting PARTY_RAID while in instance group defaults to INSTANCE_CHAT and hands off to "/i "
		testNs:SelectChannel("PARTY_RAID")
		assertEqual(testNs.inputBar.target.chatType, "INSTANCE_CHAT", "PARTY_RAID defaults to INSTANCE_CHAT in BG")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Native -> Instance / BG] >")
		testNs.inputBar.editBox:SetFocus()
		assertEqual(openedNative[#openedNative], "/i ", "focusing OysterChatInputBox for Instance opens native /i ")
		nativeBox:ClearFocus()

		-- 4b. Secret-author BG whisper creates "Whispers (BG)" DM, hides Ignore, and replies via native ReplyTell
		secretVals["__SECRET_BG_WHISPERER__"] = true
		secretVals["__SECRET_BG_WHISPER_BODY__"] = true
		testNs:HandleChatEvent("CHAT_MSG_WHISPER", "__SECRET_BG_WHISPER_BODY__", "__SECRET_BG_WHISPERER__")
		local secretDmInfo = testNs.sidebar:GetDMInfo("WHISPER:SECRET")
		assertNotNil(secretDmInfo, "WHISPER:SECRET DM created")
		assertEqual(secretDmInfo.displayName, "Whispers (BG)", "WHISPER:SECRET shows friendly Whispers (BG) label")
		local secretMenu = testNs:BuildDMContextMenuItems("WHISPER:SECRET")
		for _, item in ipairs(secretMenu) do
			assertTrue(not item.text or not string.find(item.text, "Ignore ", 1, true), "WHISPER:SECRET menu omits Ignore")
		end
		testNs:SelectChannel("WHISPER:SECRET")
		assertEqual(testNs.inputBar.target.chatType, "REPLY", "WHISPER:SECRET sets target to REPLY")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Native -> Reply (/r)] >", "WHISPER:SECRET shows Reply (/r) pill")
		local tellCountBefore = #sentTells
		testNs.inputBar.editBox:SetFocus()
		assertEqual(replyTells, 1, "WHISPER:SECRET hands off to native ReplyTell")
		assertEqual(#sentTells, tellCountBefore, "WHISPER:SECRET never calls SendTell('WHISPER:SECRET')")
		nativeBox:ClearFocus()
		secretVals["__SECRET_BG_WHISPERER__"] = nil
		secretVals["__SECRET_BG_WHISPER_BODY__"] = nil

		-- 5. Focusing OysterChatInputBox while targeting a WoW: Forever Whisper hands off via SendTell("The Wzrd")
		testNs.inputBar:SetTarget("WHISPER", "The Wzrd", nil, "The Wzrd", false)
		testNs.inputBar.editBox:SetFocus()
		assertEqual(sentTells[#sentTells], "The Wzrd", "Whisper handoff uses SendTell for multi-word Forever names")
		assertTrue(nativeBox:HasFocus(), "nativeBox focused after Whisper handoff")
		nativeBox:ClearFocus()

		-- 6. BN_WHISPER stays inside OysterChatInputBox during lockdown
		testNs.inputBar:SetTarget("BN_WHISPER", "FriendName", 77, "FriendName (BN)", false)
		assertEqual(testNs.inputBar.pillText:GetText(), "[FriendName (BN)] >", "BN_WHISPER does not show Native prefix")
		assertFalse(testNs.inputBar.lockdownHint:IsShown(), "lockdown hint hidden for BN_WHISPER")
		local preOpenCount = #openedNative
		testNs.inputBar.editBox:SetFocus()
		assertEqual(#openedNative, preOpenCount, "BN_WHISPER does not hand off to native chat")
		assertTrue(testNs.inputBar.editBox:HasFocus(), "BN_WHISPER keeps focus in OysterChatInputBox")
		testNs.inputBar.editBox:ClearFocus()

		-- 7. Pressing Enter directly on OysterChatInputBox during lockdown skips SendChatMessage and pre-fills native chat
		testNs:SelectChannel("GUILD")
		testNs.inputBar.editBox:SetText("hello guild from bg")
		testNs.inputBar.editBox:GetScript("OnEnterPressed")(testNs.inputBar.editBox)
		assertEqual(#sentChats, 0, "C_ChatInfo.SendChatMessage NOT called during lockdown")
		assertEqual(openedNative[#openedNative], "/g hello guild from bg", "Enter pre-fills native chat with /g + message")
		assertEqual(nativeBox:GetText(), "/g hello guild from bg")
		nativeBox:ClearFocus()

		-- 8. Leaving BG restores normal OysterChatInputBox behavior
		inLockdown = false
		inInstanceGroup = false
		testNs:RefreshChatLockdownState()
		assertEqual(testNs.inputBar.pillText:GetText(), "[Guild] >", "pill restores normal [Guild] > after BG")
		assertFalse(testNs.inputBar.lockdownHint:IsShown(), "lockdown hint hidden outside BG")
		testNs.inputBar.editBox:SetFocus()
		assertTrue(testNs.inputBar.editBox:HasFocus(), "OysterChatInputBox focuses normally outside BG")
		testNs.inputBar.editBox:SetText("hello guild after bg")
		testNs.inputBar.editBox:GetScript("OnEnterPressed")(testNs.inputBar.editBox)
		assertEqual(#sentChats, 1, "SendChatMessage works normally after BG")
		assertEqual(sentChats[1].chatType, "GUILD")
		assertEqual(sentChats[1].msg, "hello guild after bg")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsControlKeyDown = savedCtrlDown
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.time = savedTime
	_G.ChatFrame1EditBox = savedNativeBox
	_G.ChatEdit_DeactivateChat = savedDeactivate
	_G.C_Timer = savedCTimer
	_G.C_ChatInfo = savedChatInfo
	_G.C_RestrictedActions = savedRestricted
	_G.Enum = savedEnum
	_G.IsInInstance = savedIsInInstance
	_G.IsInGroup = savedIsInGroup
	_G.LE_PARTY_CATEGORY_INSTANCE = savedLeInst
	_G.ChatFrameUtil = savedChatUtil
	_G.ChatFrame_SendTell = savedSendTell
	_G.ChatFrame_OpenChat = savedOpenChat
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("Init + InputBar: docks native ChatFrame1EditBox onto InputBar.bar and restores cleanly", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedCtrlDown = _G.IsControlKeyDown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedNativeBox = _G.ChatFrame1EditBox
	local savedEditMode = _G.EditModeManagerFrame
	local savedCTimer = _G.C_Timer
	local savedChatInfo = _G.C_ChatInfo
	local savedChatUtil = _G.ChatFrameUtil
	local savedDB = _G.OysterChatDB
	local savedNativeLeft = _G.ChatFrame1EditBoxLeft
	local savedNativeMid = _G.ChatFrame1EditBoxMid
	local savedNativeRight = _G.ChatFrame1EditBoxRight

	local inCombat = false
	local inEditMode = false
	local inLockdown = false
	local ctrlDown = false
	local setParentCalls = 0
	local clearPointsCallsInCombat = 0
	local setPointCallsInCombat = 0

	local function makeDockWidget(wType, name)
		local scripts = {}
		local points = {}
		local w = {
			wType = wType,
			name = name,
			text = "",
			focused = false,
			shown = true,
			alpha = 1,
			ignoreParentAlpha = false,
			strata = "MEDIUM",
			level = 5,
			mouseEnabled = true,
			points = points,
		}
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:ClearAllPoints()
			if inCombat and self.name == "ChatFrame1EditBox" then
				clearPointsCallsInCombat = clearPointsCallsInCombat + 1
			end
			self.points = {}
		end
		function w:SetPoint(pt, relTo, relPt, x, y)
			if inCombat and self.name == "ChatFrame1EditBox" then
				setPointCallsInCombat = setPointCallsInCombat + 1
			end
			table.insert(self.points, { pt, relTo, relPt, x or 0, y or 0 })
		end
		function w:GetNumPoints() return #self.points end
		function w:GetPoint(idx)
			local p = self.points[idx]
			if p then return p[1], p[2], p[3], p[4], p[5] end
			return nil
		end
		function w:SetParent()
			if self.name == "ChatFrame1EditBox" then
				setParentCalls = setParentCalls + 1
			end
		end
		function w:GetName() return self.name end
		function w:SetFrameStrata(s) self.strata = s end
		function w:GetFrameStrata() return self.strata end
		function w:SetFrameLevel(l) self.level = l end
		function w:GetFrameLevel() return self.level end
		function w:EnableMouse(flag) self.mouseEnabled = flag and true or false end
		function w:IsMouseEnabled() return self.mouseEnabled end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetToplevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouseWheel() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:RegisterEvent() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:IsMouseOver() return false end
		function w:Clear() end
		function w:AddMessage() end
		function w:AddHistoryLine() end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:HookScript(ev, fn)
			local prev = scripts[ev]
			scripts[ev] = function(...)
				if prev then prev(...) end
				fn(...)
			end
		end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:SetFocus()
			if not self.focused then
				self.focused = true
				if scripts["OnEditFocusGained"] then
					scripts["OnEditFocusGained"](self)
				end
			end
		end
		function w:ClearFocus()
			if self.focused then
				self.focused = false
				if scripts["OnEditFocusLost"] then
					scripts["OnEditFocusLost"](self)
				end
			end
		end
		function w:HasFocus() return self.focused end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor() end
		function w:SetAlpha(a) self.alpha = a end
		function w:GetAlpha() return self.alpha end
		function w:SetIgnoreParentAlpha(v) self.ignoreParentAlpha = v end
		function w:SetCursorPosition() end
		function w:CreateTexture()
			return {
				shown = true,
				alpha = 1,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				SetAlpha = function(s, a) s.alpha = a end,
				GetAlpha = function(s) return s.alpha end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			function fs:IsShown() return self.shown end
			return fs
		end
		return w
	end

	local function makeBorderRegion(initAlpha)
		return {
			alpha = initAlpha,
			SetAlpha = function(s, a) s.alpha = a end,
			GetAlpha = function(s) return s.alpha end,
		}
	end

	local origChatFrame1 = { name = "ChatFrame1" }
	local nativeBox = makeDockWidget("EditBox", "ChatFrame1EditBox")
	nativeBox.strata = "LOW"
	nativeBox.level = 3
	nativeBox:SetPoint("TOPLEFT", origChatFrame1, "BOTTOMLEFT", -5, -2)
	nativeBox:SetPoint("TOPRIGHT", origChatFrame1, "BOTTOMRIGHT", 5, -2)
	nativeBox.focusLeft = makeBorderRegion(0.9)
	local texLeft = makeBorderRegion(0.85)
	local texMid = makeBorderRegion(0.85)
	local texRight = makeBorderRegion(0.85)

	_G.ChatFrame1EditBox = nativeBox
	_G.ChatFrame1EditBoxLeft = texLeft
	_G.ChatFrame1EditBoxMid = texMid
	_G.ChatFrame1EditBoxRight = texRight
	_G.CreateFrame = function(wType, name) return makeDockWidget(wType, name) end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return inCombat end
	_G.IsControlKeyDown = function() return ctrlDown end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.C_Timer = { After = function(_, fn) fn() end }
	_G.EditModeManagerFrame = { IsEditModeActive = function() return inEditMode end }
	_G.C_ChatInfo = {
		InChatMessagingLockdown = function() return inLockdown end,
	}
	_G.ChatFrameUtil = {
		OpenChat = function(prefill)
			nativeBox:SetText(prefill)
			nativeBox:SetFocus()
		end,
	}

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
			Config = Config,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		-- 1. Zero-taint policy: native ChatFrame1EditBox is NEVER docked, re-anchored, or chrome-mutated
		assertFalse(testNs.inputBar.nativeDocked, "native EditBox never docked (zero-taint)")
		assertFalse(testNs.inputBar:ShouldDockNativeEditBox(), "ShouldDockNativeEditBox always false")
		assertEqual(setParentCalls, 0, "SetParent never called on ChatFrame1EditBox")
		assertEqual(#nativeBox.points, 2, "original ChatFrame1 points untouched")
		assertEqual(nativeBox.points[1][2], origChatFrame1, "original anchor target untouched")
		assertEqual(nativeBox.strata, "LOW", "original strata untouched")
		assertEqual(nativeBox.level, 3, "original level untouched")
		assertEqual(texLeft.alpha, 0.85, "native Left chrome alpha untouched")
		assertEqual(nativeBox.focusLeft.alpha, 0.9, "native focusLeft chrome alpha untouched")
		assertTrue(nativeBox:IsMouseEnabled(), "native mouse enabled untouched")
		assertEqual(nativeBox.alpha, 0, "idle nativeBox alpha is 0")

		-- 2. Focusing nativeBox during BG lockdown leaves OysterChat pill/editBox visible and nativeBox alpha 1
		inLockdown = true
		testNs:RefreshChatLockdownState()
		assertTrue(testNs.inputBar.lockdownHint:IsShown(), "lockdown hint visible when idle")
		nativeBox:SetFocus()
		assertFalse(testNs.inputBar.nativeDockedFocused, "nativeDockedFocused remains false without docking")
		assertTrue(testNs.inputBar.nativeBoxActive, "nativeBoxActive set when nativeBox gains focus")
		assertTrue(testNs.inputBar:IsNativeChatAllowed(), "IsNativeChatAllowed true while nativeBoxActive")
		assertEqual(nativeBox.alpha, 1, "nativeBox visible on focus")

		nativeBox:ClearFocus()
		assertFalse(testNs.inputBar.nativeBoxActive, "nativeBoxActive cleared on blur")
		assertTrue(testNs.inputBar.pill:IsShown(), "OysterChat pill visible")
		assertTrue(testNs.inputBar.editBox:IsShown(), "OysterChat editBox visible")
		assertTrue(testNs.inputBar.lockdownHint:IsShown(), "lockdown hint visible")
		assertEqual(nativeBox.alpha, 0, "nativeBox hidden on blur")
		inLockdown = false

		-- 3. HideWindows, Edit Mode, disabling suppressDefaultChat, and combat never mutate nativeBox anchors/chrome
		testNs:HideWindows()
		assertFalse(testNs.inputBar.nativeDocked, "HideWindows keeps nativeDocked false")
		assertEqual(nativeBox.points[1][2], origChatFrame1, "original anchor target untouched on HideWindows")
		assertEqual(texLeft.alpha, 0.85, "original Left chrome alpha untouched")

		testNs:ShowWindows()
		assertFalse(testNs.inputBar.nativeDocked, "ShowWindows keeps nativeDocked false")

		inEditMode = true
		testNs:ApplyDefaultChatSuppression()
		assertFalse(testNs.inputBar.nativeDocked, "Edit Mode keeps nativeDocked false")
		inEditMode = false
		testNs:ApplyDefaultChatSuppression()

		inCombat = true
		testNs:SetSuppressDefaultChat(true)
		testNs.inputBar:SyncNativeEditBoxDock()
		assertEqual(clearPointsCallsInCombat, 0, "ClearAllPoints never called in combat")
		assertEqual(setPointCallsInCombat, 0, "SetPoint never called in combat")
		assertFalse(testNs.inputBar.nativeDocked, "never docks in combat")

		inCombat = false
		testNs.inputBar:OnCombatEnd()
		assertFalse(testNs.inputBar.nativeDocked, "never docks after combat")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsControlKeyDown = savedCtrlDown
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.ChatFrame1EditBox = savedNativeBox
	_G.EditModeManagerFrame = savedEditMode
	_G.C_Timer = savedCTimer
	_G.C_ChatInfo = savedChatInfo
	_G.ChatFrameUtil = savedChatUtil
	_G.OysterChatDB = savedDB
	_G.ChatFrame1EditBoxLeft = savedNativeLeft
	_G.ChatFrame1EditBoxMid = savedNativeMid
	_G.ChatFrame1EditBoxRight = savedNativeRight

	if not ok then
		error(err, 2)
	end
end)

runTest("Router + Init: mirrors /who, /roll, and /played CHAT_MSG_SYSTEM results into Main Chat while guarding secrets", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedTime = _G.time
	local savedDB = _G.OysterChatDB
	local savedWhoList = _G.WHO_LIST_FORMAT
	local savedWhoTotal = _G.WHO_NUM_RESULTS
	local savedFriendList = _G.C_FriendList
	local savedReqPlayed = _G.RequestTimePlayed
	local savedHookSecure = _G.hooksecurefunc

	local secretStr = "__SECRET_SYSTEM__"
	local secretWho = "__SECRET_WHO_BG__"
	local secretPlayed = "__SECRET_PLAYED_BG__"
	local nowTs = 1200
	local scrollFrame = nil
	local utilScrollFrame = nil

	local function makeSysWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, text = "", focused = false, shown = true, messages = {} }
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetToplevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouseWheel() end
		function w:EnableMouse() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:RegisterEvent() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:IsMouseOver() return false end
		function w:SetAlpha() end
		function w:SetIgnoreParentAlpha() end
		function w:SetTextColor() end
		function w:SetCursorPosition() end
		function w:AddHistoryLine() end
		function w:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
		function w:GetWidth() return 500 end
		function w:GetHeight() return 300 end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:HookScript() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:Clear() self.messages = {} end
		function w:AddMessage(msg) table.insert(self.messages, msg) end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			function fs:IsShown() return self.shown end
			return fs
		end
		return w
	end

	_G.CreateFrame = function(wType, name)
		local f = makeSysWidget(wType, name)
		if name == "OysterChatMessageFrame" then
			scrollFrame = f
		elseif name == "OysterChatUtilityMessageFrame" then
			utilScrollFrame = f
		end
		return f
	end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function(v)
		return v == secretStr or v == secretWho or v == secretPlayed
	end
	_G.ChatFontNormal = {}
	_G.time = function() return nowTs end
	_G.OysterChatDB = nil
	_G.WHO_LIST_FORMAT = "|Hplayer:%s|h[%s]|h: Level %d %s %s - %s"
	_G.WHO_NUM_RESULTS = "%d players total"
	_G.hooksecurefunc = function(tblOrName, fnNameOrHook, maybeHook)
		if type(tblOrName) == "string" then
			local orig = _G[tblOrName]
			if type(orig) == "function" then
				_G[tblOrName] = function(...)
					orig(...)
					fnNameOrHook(...)
				end
			end
		elseif type(tblOrName) == "table" and type(tblOrName[fnNameOrHook]) == "function" then
			local orig = tblOrName[fnNameOrHook]
			tblOrName[fnNameOrHook] = function(...)
				orig(...)
				maybeHook(...)
			end
		end
	end
	_G.C_FriendList = { SendWho = function() end }
	_G.RequestTimePlayed = function() end

	local ok, err = pcall(function()
		assertTrue(Router.IsMainChatSystemNotice("|Hplayer:Thrall|h[Thrall]|h: Level 60 Orc Shaman - Orgrimmar", _G.issecretvalue), "matches /who player line")
		assertTrue(Router.IsMainChatSystemNotice("1 player total", _G.issecretvalue), "matches /who singular total")
		assertTrue(Router.IsMainChatSystemNotice("42 players total", _G.issecretvalue), "matches /who plural total")
		assertTrue(Router.IsMainChatSystemNotice("Pulleda Hammy rolls 99 (1-100)", _G.issecretvalue), "matches /roll")
		assertTrue(Router.IsMainChatSystemNotice("Total time played: 12 days, 3 hours, 4 minutes, 5 seconds", _G.issecretvalue), "matches /played total")
		assertTrue(Router.IsMainChatSystemNotice("A buyer has been found for your auction of Linen Cloth.", _G.issecretvalue), "matches auction sold")
		assertTrue(Router.IsMainChatSystemNotice("You won an auction for [Linen Cloth]", _G.issecretvalue), "matches auction won")
		assertTrue(Router.IsMainChatSystemNotice("You have been outbid on [Linen Cloth].", _G.issecretvalue), "matches auction outbid")
		assertTrue(Router.IsMainChatSystemNotice("Your auction of Linen Cloth has expired.", _G.issecretvalue), "matches auction expired")
		assertTrue(Router.IsMainChatSystemNotice("Your auction of Linen Cloth has been cancelled by the seller.", _G.issecretvalue), "matches auction cancelled")
		assertTrue(Router.IsMainChatSystemNotice("Verkauft: Linen Cloth.", _G.issecretvalue, { auctionSold = "Verkauft: %s." }), "matches localized auctionSold format")
		assertFalse(Router.IsMainChatSystemNotice("You receive loot: [Linen Cloth].", _G.issecretvalue), "ignores unrelated system text")
		assertFalse(Router.IsMainChatSystemNotice(secretStr, _G.issecretvalue), "secret system text returns false safely")

		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
			Config = Config,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		testNs:HandleChatEvent("CHAT_MSG_SYSTEM", "|Hplayer:Skor Ne|h[Skor Ne]|h: Level 60 Undead Mage - Orgrimmar")
		testNs:HandleChatEvent("CHAT_MSG_SYSTEM", "1 player total")
		testNs:HandleChatEvent("CHAT_MSG_SYSTEM", "Skor Ne rolls 87 (1-100)")
		testNs:HandleChatEvent("CHAT_MSG_SYSTEM", "Rested bonus updated.")

		assertEqual(#utilScrollFrame.messages, 4, "all 4 system lines routed to UtilityFrame")
		assertEqual(#scrollFrame.messages, 3, "/who player, /who total, and /roll mirrored to Main Chat; unrelated notice excluded")
		assertTrue(string.find(scrollFrame.messages[1], "Level 60 Undead Mage", 1, true) ~= nil)
		assertTrue(string.find(scrollFrame.messages[2], "1 player total", 1, true) ~= nil)
		assertTrue(string.find(scrollFrame.messages[3], "rolls 87", 1, true) ~= nil)

		local copyEntries = testNs:GetCurrentViewEntries()
		assertEqual(#copyEntries, 3, "mirrored system lines also included in CopyPopup entries")

		-- Secret BG CHAT_MSG_SYSTEM: unarmed does NOT mirror to Main Chat; armed by SendWho / RequestTimePlayed DOES mirror
		local mainCountBefore = #scrollFrame.messages
		local utilCountBefore = #utilScrollFrame.messages
		testNs:HandleChatEvent("CHAT_MSG_SYSTEM", secretStr)
		assertEqual(#utilScrollFrame.messages, utilCountBefore + 1, "unarmed secret system msg goes to UtilityFrame")
		assertEqual(#scrollFrame.messages, mainCountBefore, "unarmed secret system msg does not spam Main Chat")

		_G.C_FriendList.SendWho("n-\"Thrall\"")
		testNs:HandleChatEvent("CHAT_MSG_SYSTEM", secretWho)
		assertEqual(#scrollFrame.messages, mainCountBefore + 1, "armed by SendWho mirrors secret /who to Main Chat")
		assertEqual(scrollFrame.messages[#scrollFrame.messages], secretWho)

		nowTs = 1210
		assertFalse(testNs:IsSystemMirrorArmed(nowTs), "mirror window expires after 4s")
		_G.RequestTimePlayed()
		testNs:HandleChatEvent("CHAT_MSG_SYSTEM", secretPlayed)
		assertEqual(#scrollFrame.messages, mainCountBefore + 2, "armed by RequestTimePlayed mirrors secret /played to Main Chat")
		assertEqual(scrollFrame.messages[#scrollFrame.messages], secretPlayed)

		-- Auction House notices mirror to Main Chat in Split Utility mode and when viewing another channel (e.g. GUILD), without duplicating when showUtilityInMain is active
		local preAhMain = #scrollFrame.messages
		testNs:HandleChatEvent("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Linen Cloth.")
		testNs:HandleChatEvent("CHAT_MSG_SYSTEM", "You won an auction for [Linen Cloth]")
		assertEqual(#scrollFrame.messages, preAhMain + 2, "auction sold & won mirror to Main Chat in Split Utility mode")
		assertTrue(string.find(scrollFrame.messages[preAhMain + 1], "buyer has been found", 1, true) ~= nil)
		assertTrue(string.find(scrollFrame.messages[preAhMain + 2], "won an auction", 1, true) ~= nil)

		testNs:SetSplitUtilityWindow(false)
		testNs:SelectChannel("GUILD")
		local preGuildAhMain = #scrollFrame.messages
		testNs:HandleChatEvent("CHAT_MSG_SYSTEM", "You won an auction for [Runecloth]")
		assertEqual(#scrollFrame.messages, preGuildAhMain + 1, "auction won mirrors when viewing GUILD")

		testNs:SelectChannel("HOME")
		local preHomeAhMain = #scrollFrame.messages
		testNs:HandleChatEvent("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Runecloth.")
		assertEqual(#scrollFrame.messages, preHomeAhMain + 1, "auction sold appears once (no duplicate) when Utility is already shown in HOME")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.time = savedTime
	_G.OysterChatDB = savedDB
	_G.WHO_LIST_FORMAT = savedWhoList
	_G.WHO_NUM_RESULTS = savedWhoTotal
	_G.C_FriendList = savedFriendList
	_G.RequestTimePlayed = savedReqPlayed
	_G.hooksecurefunc = savedHookSecure

	if not ok then
		error(err, 2)
	end
end)

runTest("UI/UtilityFrame + Init: Combat tab hooks ChatFrame2, records PLAYER_DEAD markers, switches filters, and copies safely", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedTime = _G.time
	local savedDate = _G.date
	local savedDB = _G.OysterChatDB
	local savedHookSecure = _G.hooksecurefunc
	local savedChatFrame2 = _G.ChatFrame2
	local savedQuickBtn = _G.Blizzard_CombatLog_QuickButton_OnClick
	local savedFilters = _G.Blizzard_CombatLog_Filters
	local savedSlashList = _G.SlashCmdList

	local secretCombat = "__SECRET_COMBAT_LOG__"
	local utilScroll = nil
	local combatScroll = nil
	local quickClicks = {}
	local shownCopyTitle = nil
	local shownCopyText = nil

	local function makeCombatWidget(wType, name)
		local scripts = {}
		local w = { wType = wType, name = name, text = "", focused = false, shown = true, messages = {} }
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetToplevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouseWheel() end
		function w:EnableMouse() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:RegisterEvent() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:IsMouseOver() return false end
		function w:SetAlpha() end
		function w:SetIgnoreParentAlpha() end
		function w:SetTextColor() end
		function w:SetCursorPosition() end
		function w:AddHistoryLine() end
		function w:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
		function w:GetWidth() return 500 end
		function w:GetHeight() return 300 end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:HookScript() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:Clear() self.messages = {} end
		function w:AddMessage(msg, r, g, b) table.insert(self.messages, { msg = msg, r = r, g = g, b = b }) end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			function fs:IsShown() return self.shown end
			return fs
		end
		return w
	end

	local chatFrame2 = {
		AddMessage = function() end,
	}
	_G.ChatFrame2 = chatFrame2
	_G.hooksecurefunc = function(tbl, fnName, hookFn)
		if type(tbl) == "table" and type(tbl[fnName]) == "function" then
			local orig = tbl[fnName]
			tbl[fnName] = function(...)
				orig(...)
				hookFn(...)
			end
		end
	end
	_G.Blizzard_CombatLog_Filters = {
		filters = {
			{ name = "My Actions" },
			{ name = "What Happened to Me?" },
			{ name = "Everything" },
		},
	}
	_G.Blizzard_CombatLog_QuickButton_OnClick = function(idx)
		table.insert(quickClicks, idx)
		chatFrame2:AddMessage("Replayed line for filter " .. tostring(idx), 1, 0.5, 0.5)
	end
	_G.CreateFrame = function(wType, name)
		local f = makeCombatWidget(wType, name)
		if name == "OysterChatUtilityMessageFrame" then
			utilScroll = f
		elseif name == "OysterChatCombatMessageFrame" then
			combatScroll = f
		end
		return f
	end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function(v) return v == secretCombat end
	_G.ChatFontNormal = {}
	_G.time = function() return 1500 end
	_G.date = function() return "12:34:56" end
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.UnitIsUnit = function(u1, u2)
		if u1 == "target" and u2 == "player" then
			return targetIsSelf
		end
		return false
	end
	_G.UnitName = function(unit)
		if unit == "target" then
			return targetNameMock
		end
		return nil
	end
	_G.UnitIsFriend = function(u1, u2)
		if u1 == "player" and u2 == "target" then
			return targetIsFriendMock
		end
		return false
	end

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end
		testNs.Config.ShowCopyPopup = function(_, title, txt)
			shownCopyTitle = title
			shownCopyText = txt
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		local uf = testNs.UI.UtilityFrame
		assertEqual(uf.lootTabBtn.label:GetText(), "Loot & System", "tab spells out full Loot & System label")
		assertEqual(uf:GetActiveTab(), "UTILITY", "starts on UTILITY tab")
		assertTrue(utilScroll:IsShown(), "Loot & System scroll visible initially")
		assertFalse(combatScroll:IsShown(), "Combat scroll hidden initially")
		assertFalse(uf.combatFilterBar:IsShown(), "Combat filter bar hidden initially")

		-- Tab switching shows Combat tab + filter bar
		uf.combatTabBtn:GetScript("OnClick")(uf.combatTabBtn)
		assertEqual(uf:GetActiveTab(), "COMBAT", "clicking Combat switches to COMBAT tab")
		assertFalse(utilScroll:IsShown(), "Loot & System scroll hidden on Combat tab")
		assertTrue(combatScroll:IsShown(), "Combat scroll visible on Combat tab")
		assertTrue(uf.combatFilterBar:IsShown(), "Combat filter bar visible on Combat tab")

		-- ChatFrame2:AddMessage mirrors normal + secret combat lines into Combat tab without touching OysterChatDB
		chatFrame2:AddMessage("You cast Frostbolt on Onyxia.", 1, 1, 0)
		chatFrame2:AddMessage("Ragnaros hits you for 2450 Fire.", 1, 0.2, 0.2)
		chatFrame2:AddMessage(secretCombat, 1, 0.5, 0.5)
		testNs:RecordCombatDeathMarker()

		assertEqual(#combatScroll.messages, 4, "Combat tab shows all 4 lines in ALL mode")
		assertTrue(string.find(combatScroll.messages[2].msg, "Ragnaros hits you", 1, true) ~= nil)
		assertEqual(combatScroll.messages[3].msg, secretCombat, "secret combat line forwarded cleanly")
		assertTrue(string.find(combatScroll.messages[4].msg, "--- You died (12:34:56) ---", 1, true) ~= nil, "death separator formatted")
		assertNil(_G.OysterChatDB.combatLog, "combat log never persisted to OysterChatDB")

		-- Copy button on Combat tab copies non-secret lines and skips secret lines
		uf.copyBtn:GetScript("OnClick")(uf.copyBtn)
		assertEqual(shownCopyTitle, "Combat Log")
		assertTrue(string.find(shownCopyText, "Ragnaros hits you", 1, true) ~= nil, "Copy includes normal combat line")
		assertTrue(string.find(shownCopyText, "--- You died", 1, true) ~= nil, "Copy includes death marker")
		assertNil(string.find(shownCopyText, secretCombat, 1, true), "Copy excludes secret combat line")

		-- Local filter buttons NEVER invoke Blizzard_CombatLog_QuickButton_OnClick (zero taint)
		uf.combatFilterButtons["DEATHS"]:GetScript("OnClick")()
		assertEqual(#quickClicks, 0, "Blizzard_CombatLog_QuickButton_OnClick never called")
		assertEqual(#combatScroll.messages, 4, "DEATHS shows death marker and preceding secret/normal context lines")

		uf.combatFilterButtons["TO_ME"]:GetScript("OnClick")()
		assertEqual(#quickClicks, 0, "TO_ME does not call Blizzard quick button")
		assertEqual(#combatScroll.messages, 2, "TO_ME shows incoming hit + death marker and safely skips secret line")
		assertTrue(string.find(combatScroll.messages[1].msg, "Ragnaros hits you", 1, true) ~= nil)

		uf.combatFilterButtons["MY_ACTIONS"]:GetScript("OnClick")()
		assertEqual(#quickClicks, 0, "MY_ACTIONS does not call Blizzard quick button")
		assertEqual(#combatScroll.messages, 2, "MY_ACTIONS shows 'You cast Frostbolt' + death marker")
		assertTrue(string.find(combatScroll.messages[1].msg, "You cast Frostbolt", 1, true) ~= nil)

		uf.combatFilterButtons["ALL"]:GetScript("OnClick")()
		assertEqual(#combatScroll.messages, 4, "ALL restores all 4 entries")

		-- Clear on Combat tab clears Combat without clearing Loot & System
		uf:AddMessage("Looted [Item]", 0, 1, 0)
		uf.clearBtn:GetScript("OnClick")(uf.clearBtn)
		assertEqual(#combatScroll.messages, 0, "Combat clear empties combat scroll")
		assertEqual(#utilScroll.messages, 1, "Combat clear leaves Loot & System untouched")

		-- Clicking the oyster icon in the MainFrame header opens OysterChat options
		local openConfigCalls = 0
		testNs.OpenConfig = function() openConfigCalls = openConfigCalls + 1 end
		assertNotNil(testNs.mainFrame.iconBtn, "MainFrame exposes clickable oyster iconBtn")
		testNs.mainFrame.iconBtn:GetScript("OnClick")(testNs.mainFrame.iconBtn, "LeftButton")
		assertEqual(openConfigCalls, 1, "clicking oyster header icon calls OpenConfig")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.time = savedTime
	_G.date = savedDate
	_G.OysterChatDB = savedDB
	_G.hooksecurefunc = savedHookSecure
	_G.ChatFrame2 = savedChatFrame2
	_G.Blizzard_CombatLog_QuickButton_OnClick = savedQuickBtn
	_G.Blizzard_CombatLog_Filters = savedFilters
	_G.SlashCmdList = savedSlashList

	if not ok then
		error(err, 2)
	end
end)

runTest("Init + InputBar: native ChatFrame1EditBox slash commands sync OysterChat active channel and pill", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedCtrlDown = _G.IsControlKeyDown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedNativeBox = _G.ChatFrame1EditBox
	local savedCTimer = _G.C_Timer
	local savedChatInfo = _G.C_ChatInfo
	local savedIsInGroup = _G.IsInGroup
	local savedLeInst = _G.LE_PARTY_CATEGORY_INSTANCE
	local savedChatUtil = _G.ChatFrameUtil
	local savedHookSecure = _G.hooksecurefunc
	local savedUpdateHeader = _G.ChatEdit_UpdateHeader
	local savedParseText = _G.ChatEdit_ParseText
	local savedDB = _G.OysterChatDB

	local inLockdown = true
	local inInstanceGroup = true
	local ctrlDown = false
	local openChatCalls = {}

	local function makeSyncWidget(wType, name)
		local scripts = {}
		local attrs = {}
		local w = { wType = wType, name = name, text = "", focused = false, shown = true, alpha = 1, attrs = attrs }
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint() end
		function w:ClearAllPoints() end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetToplevel() end
		function w:SetResizeBounds() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetJustifyH() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:EnableMouseWheel() end
		function w:EnableMouse() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks() end
		function w:RegisterEvent() end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:IsMouseOver() return false end
		function w:Clear() end
		function w:AddMessage() end
		function w:AddHistoryLine() end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:HookScript(ev, fn)
			local prev = scripts[ev]
			scripts[ev] = function(...)
				if prev then prev(...) end
				fn(...)
			end
		end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:SetFocus()
			if not self.focused then
				self.focused = true
				if scripts["OnEditFocusGained"] then
					scripts["OnEditFocusGained"](self)
				end
			end
		end
		function w:ClearFocus()
			if self.focused then
				self.focused = false
				if scripts["OnEditFocusLost"] then
					scripts["OnEditFocusLost"](self)
				end
			end
		end
		function w:HasFocus() return self.focused end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor() end
		function w:SetAlpha(a) self.alpha = a end
		function w:SetIgnoreParentAlpha() end
		function w:SetCursorPosition() end
		function w:GetAttribute(k) return self.attrs[k] end
		function w:SetAttribute(k, v) self.attrs[k] = v end
		function w:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
		function w:GetWidth() return 500 end
		function w:GetHeight() return 300 end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true }
			function fs:SetPoint() end
			function fs:ClearAllPoints() end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			function fs:IsShown() return self.shown end
			return fs
		end
		return w
	end

	local nativeBox = makeSyncWidget("EditBox", "ChatFrame1EditBox")
	nativeBox:SetAttribute("chatType", "SAY")
	_G.ChatFrame1EditBox = nativeBox
	_G.CreateFrame = function(wType, name) return makeSyncWidget(wType, name) end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsControlKeyDown = function() return ctrlDown end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.C_Timer = { After = function(_, fn) fn() end }
	_G.C_ChatInfo = { InChatMessagingLockdown = function() return inLockdown end }
	_G.LE_PARTY_CATEGORY_INSTANCE = 2
	_G.IsInGroup = function(cat) return cat == 2 and inInstanceGroup end
	_G.hooksecurefunc = function(tblOrName, fnNameOrHook, maybeHook)
		if type(tblOrName) == "string" then
			local orig = _G[tblOrName]
			if type(orig) == "function" then
				_G[tblOrName] = function(...)
					orig(...)
					fnNameOrHook(...)
				end
			end
		elseif type(tblOrName) == "table" and type(tblOrName[fnNameOrHook]) == "function" then
			local orig = tblOrName[fnNameOrHook]
			tblOrName[fnNameOrHook] = function(...)
				orig(...)
				maybeHook(...)
			end
		end
	end
	_G.ChatEdit_UpdateHeader = function() end
	_G.ChatEdit_ParseText = function(eb)
		local txt = eb:GetText()
		if txt == "/i " or txt == "/bg " then
			eb:SetAttribute("chatType", "INSTANCE_CHAT")
			_G.ChatEdit_UpdateHeader(eb)
		elseif txt == "/g " then
			eb:SetAttribute("chatType", "GUILD")
			_G.ChatEdit_UpdateHeader(eb)
		elseif txt == "/p " then
			eb:SetAttribute("chatType", "PARTY")
			_G.ChatEdit_UpdateHeader(eb)
		end
	end
	_G.ChatFrameUtil = {
		OpenChat = function(prefill)
			table.insert(openChatCalls, prefill)
			-- Simulate Blizzard initially updating header with stale prior chatType before parsing prefix
			_G.ChatEdit_UpdateHeader(nativeBox)
			nativeBox:SetText(prefill)
			nativeBox:SetFocus()
			_G.ChatEdit_ParseText(nativeBox)
		end,
	}

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
			Config = Config,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		-- 1. With Home collapsed on Guild, opening native chat in BG preserves Guild (ignores stale SAY during OpenChat)
		testNs:SetGroupCollapsed("HOME", true)
		testNs:SelectChannel("HOME")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Native -> Home -> Guild] >")

		testNs.inputBar:OpenNativeChatForTarget(testNs.inputBar.target, "")
		assertEqual(testNs.inputBar.target.chatType, "GUILD", "opening native chat ignores stale SAY header")

		-- Typing /i in native chat syncs OysterChat to [Native -> Home -> Instance / BG] > without stealing focus
		nativeBox:SetText("/i ")
		_G.ChatEdit_ParseText(nativeBox)
		assertTrue(nativeBox:HasFocus(), "nativeBox retains focus during sync")
		assertEqual(testNs.selectedView, "HOME", "collapsed HOME remains selected")
		assertEqual(testNs.inputBar.target.chatType, "INSTANCE_CHAT", "target synced to INSTANCE_CHAT")
		nativeBox:ClearFocus()
		assertEqual(testNs.inputBar.pillText:GetText(), "[Native -> Home -> Instance / BG] >", "restored pill reflects Instance / BG")

		-- 2. With Home expanded, typing /bg in native chat switches OysterChat view to PARTY_RAID and [Native -> Instance / BG] >
		testNs:SetGroupCollapsed("HOME", false)
		testNs:SelectChannel("GUILD")
		nativeBox:SetText("/g ")
		nativeBox:SetFocus()
		_G.ChatEdit_ParseText(nativeBox)
		assertEqual(testNs.inputBar.target.chatType, "GUILD")

		nativeBox:SetText("/bg ")
		_G.ChatEdit_ParseText(nativeBox)
		assertTrue(nativeBox:HasFocus(), "nativeBox retains focus on view switch")
		assertEqual(testNs.selectedView, "PARTY_RAID", "expanded Home switches view to PARTY_RAID on /bg")
		assertEqual(testNs.inputBar.target.chatType, "INSTANCE_CHAT")
		nativeBox:ClearFocus()
		assertEqual(testNs.inputBar.pillText:GetText(), "[Native -> Instance / BG] >", "pill updates to [Native -> Instance / BG] >")

		-- 3. Outside BG: pressing Enter with stale Blizzard SAY keeps OysterChat on [Home -> Guild] >
		inLockdown = false
		testNs:RefreshChatLockdownState()
		testNs:SetGroupCollapsed("HOME", true)
		testNs:SelectChannel("HOME")
		testNs.inputBar:SetTarget("GUILD", nil, nil, "Guild")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Home -> Guild] >")

		nativeBox:SetAttribute("chatType", "SAY")
		nativeBox:SetText("")
		_G.ChatEdit_UpdateHeader(nativeBox)
		nativeBox:SetFocus()
		assertEqual(testNs.inputBar.target.chatType, "GUILD", "non-BG Enter preserves GUILD target")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Home -> Guild] >", "non-BG Enter does not snap pill to Say")
		assertTrue(testNs.inputBar.editBox:HasFocus(), "focus redirected to OysterChat editBox")
		testNs.inputBar:ClearFocus()

		-- 4. Outside BG with Ctrl+Enter: opening native chat and typing /p syncs OysterChat to PARTY
		ctrlDown = true
		nativeBox:SetText("")
		nativeBox:SetFocus()
		nativeBox:SetText("/p ")
		_G.ChatEdit_ParseText(nativeBox)
		assertEqual(testNs.inputBar.target.chatType, "PARTY", "Ctrl+Enter native /p syncs OysterChat to PARTY")
		nativeBox:ClearFocus()
		ctrlDown = false

		-- 5. Entering BG: OnEditFocusGained does NOT call tainted OpenChat on native box, and preserves OysterChat GUILD
		inLockdown = true
		testNs:RefreshChatLockdownState()
		testNs.inputBar:SetTarget("GUILD", nil, nil, "Guild", false)
		nativeBox:ClearFocus()
		openChatCalls = {}
		nativeBox:SetAttribute("chatType", "SAY")
		nativeBox:SetText("")
		_G.ChatEdit_UpdateHeader(nativeBox)
		nativeBox:SetFocus()
		assertEqual(#openChatCalls, 0, "BG OnEditFocusGained never calls tainted OpenChat")
		assertEqual(testNs.inputBar.target.chatType, "GUILD", "OysterChat stays on GUILD")
		nativeBox:ClearFocus()

		-- Pressing / in BG preserves / without calling OpenChat("/g ")
		openChatCalls = {}
		nativeBox:SetAttribute("chatType", "SAY")
		nativeBox:SetText("/")
		nativeBox:SetFocus()
		assertEqual(#openChatCalls, 0, "BG slash press does not clobber / prefix")
		nativeBox:ClearFocus()

		-- Pressing R (WHISPER) in BG preserves WHISPER without calling OpenChat("/g ")
		openChatCalls = {}
		nativeBox:SetAttribute("chatType", "WHISPER")
		nativeBox:SetAttribute("tellTarget", "EnemyHealer")
		nativeBox:SetText("")
		nativeBox:SetFocus()
		assertEqual(#openChatCalls, 0, "BG reply keybind WHISPER not overwritten by OpenChat")
		assertEqual(nativeBox:GetAttribute("chatType"), "WHISPER")
		nativeBox:ClearFocus()

		-- 6. Leaving BG: typing /g in BG syncs OysterChat to GUILD, and leaving BG preserves GUILD on Enter
		nativeBox:SetText("/g ")
		nativeBox:SetFocus()
		_G.ChatEdit_ParseText(nativeBox)
		nativeBox:ClearFocus()
		inLockdown = false
		testNs:RefreshChatLockdownState()
		nativeBox:SetAttribute("chatType", "SAY")
		nativeBox:SetText("")
		_G.ChatEdit_UpdateHeader(nativeBox)
		nativeBox:SetFocus()
		assertEqual(testNs.inputBar.target.chatType, "GUILD", "leaving BG preserves GUILD target on Enter")
		assertEqual(testNs.inputBar.pillText:GetText(), "[Home -> Guild] >")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsControlKeyDown = savedCtrlDown
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.ChatFrame1EditBox = savedNativeBox
	_G.C_Timer = savedCTimer
	_G.C_ChatInfo = savedChatInfo
	_G.IsInGroup = savedIsInGroup
	_G.LE_PARTY_CATEGORY_INSTANCE = savedLeInst
	_G.ChatFrameUtil = savedChatUtil
	_G.hooksecurefunc = savedHookSecure
	_G.ChatEdit_UpdateHeader = savedUpdateHeader
	_G.ChatEdit_ParseText = savedParseText
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)

runTest("Init + UI/UtilityFrame: COMBAT_LOG_MESSAGE, ChatFrame2 dedupe, and UNIT_COMBAT fallback", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedTime = _G.time
	local savedDate = _G.date
	local savedGetTime = _G.GetTime
	local savedDB = _G.OysterChatDB
	local savedHookSecure = _G.hooksecurefunc
	local savedChatFrame2 = _G.ChatFrame2
	local savedSlashList = _G.SlashCmdList
	local savedUnitIsUnit = _G.UnitIsUnit
	local savedUnitName = _G.UnitName
	local savedUnitIsFriend = _G.UnitIsFriend

	local combatScroll
	local eventFrames = {}
	local curTime = 10.0
	local secretText = { __secret = "combat_msg" }
	local secretAmt = { __secret = "combat_amt" }
	local secretPrimAmt = 412
	local secretPrimName = "Lava Elemental"
	local secretFormattedTarget = "You hit Lava Elemental for 412 damage (Critical)."
	local secretFormattedPlayer = "You take 412 damage."
	local targetIsSelf = false
	local targetNameMock = nil
	local targetIsFriendMock = false

	local function makeCombatWidget(wType, name)
		local scripts = {}
		local obj = {
			_name = name,
			_type = wType,
			shown = true,
			focused = false,
			text = "",
			messages = {},
		}
		local function noop() return obj end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetMinResize", "SetResizeBounds",
			"SetPoint", "ClearAllPoints", "SetAllPoints", "SetBackdrop", "SetBackdropColor",
			"SetBackdropBorderColor", "SetMovable", "SetResizable", "SetClampedToScreen",
			"EnableMouse", "EnableMouseWheel", "RegisterForDrag", "SetFrameStrata",
			"SetFrameLevel", "SetAlpha", "SetIgnoreParentAlpha", "SetTextColor", "SetFontObject",
			"SetJustifyH", "SetWordWrap", "SetNonSpaceWrap", "SetJustifyV", "SetMaxLines",
			"SetFading", "SetInsertMode", "SetIndentedWordWrap", "SetHyperlinksEnabled",
			"SetColorTexture", "SetTexture", "SetTexCoord", "SetBlendMode", "SetVertexColor",
			"SetDesaturated", "SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
			"SetScrollChild", "SetVerticalScroll", "SetAutoFocus", "SetHistoryLines",
			"SetMaxLetters", "SetCountInvisibleLetters", "SetAltArrowKeyMode", "SetCursorPosition",
			"AddHistoryLine", "ScrollUp", "ScrollDown", "ScrollToBottom", "StartMoving",
			"StopMovingOrSizing", "StartSizing", "SetToplevel", "RegisterForClicks", "UnregisterEvent",
		}) do
			obj[m] = noop
		end
		obj.IsMouseOver = function() return false end
		obj.GetVerticalScrollRange = function() return 0 end
		obj.SetShown = function(_, v) obj.shown = v and true or false end
		obj.Show = function() obj.shown = true end
		obj.Hide = function() obj.shown = false end
		obj.IsShown = function() return obj.shown end
		obj.SetFocus = function() obj.focused = true end
		obj.ClearFocus = function() obj.focused = false end
		obj.HasFocus = function() return obj.focused end
		obj.SetScript = function(_, k, fn) scripts[k] = fn end
		obj.GetScript = function(_, k) return scripts[k] end
		obj.HookScript = function() end
		obj.RegisterEvent = function(self, ev)
			self._events = self._events or {}
			self._events[ev] = true
		end
		obj.GetText = function() return obj.text end
		obj.SetText = function(_, t) obj.text = t end
		obj.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
		obj.GetWidth = function() return 500 end
		obj.GetHeight = function() return 300 end
		obj.GetLeft = function() return 100 end
		obj.GetTop = function() return 300 end
		obj.GetBottom = function() return 80 end
		obj.GetRight = function() return 460 end
		obj.GetScale = function() return 1 end
		obj.GetEffectiveScale = function() return 1 end
		obj.AddMessage = function(_, msg, r, g, b)
			table.insert(obj.messages, { msg = msg, r = r, g = g, b = b })
		end
		obj.Clear = function()
			for i = #obj.messages, 1, -1 do
				obj.messages[i] = nil
			end
		end
		obj.CreateAnimationGroup = function()
			return {
				SetLooping = function() end,
				IsPlaying = function() return false end,
				Play = function() end,
				Stop = function() end,
				Finish = function() end,
				SetScript = function() end,
				CreateAnimation = function()
					return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
				end,
			}
		end
		obj.CreateTexture = function() return makeCombatWidget("Texture") end
		obj.CreateFontString = function()
			local fs = makeCombatWidget("FontString")
			fs.GetStringWidth = function() return 60 end
			return fs
		end
		return obj
	end

	local cfHooks = {}
	_G.hooksecurefunc = function(tbl, method, fn)
		if type(tbl) == "table" and type(method) == "string" then
			cfHooks[tbl] = cfHooks[tbl] or {}
			cfHooks[tbl][method] = cfHooks[tbl][method] or {}
			table.insert(cfHooks[tbl][method], fn)
			local orig = tbl[method]
			if type(orig) == "function" then
				tbl[method] = function(...)
					local res = orig(...)
					for _, cb in ipairs(cfHooks[tbl][method]) do
						cb(...)
					end
					return res
				end
			end
		end
	end

	local chatFrame2 = {
		AddMessage = function() end,
	}
	_G.ChatFrame2 = chatFrame2
	_G.CreateFrame = function(wType, name)
		local f = makeCombatWidget(wType, name)
		if wType == "Frame" and not name then
			table.insert(eventFrames, f)
		end
		if name == "OysterChatCombatMessageFrame" then
			combatScroll = f
		end
		return f
	end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function(v)
		return v == secretText
			or v == secretAmt
			or v == secretPrimAmt
			or v == secretPrimName
			or v == secretFormattedTarget
			or v == secretFormattedPlayer
	end
	_G.ChatFontNormal = {}
	_G.time = function() return 1500 end
	_G.date = function() return "13:07:07" end
	_G.GetTime = function() return curTime end
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.UnitIsUnit = function(u1, u2)
		if u1 == "target" and u2 == "player" then
			return targetIsSelf
		end
		return false
	end
	_G.UnitName = function(unit)
		if unit == "target" then
			return targetNameMock
		end
		return nil
	end
	_G.UnitIsFriend = function(u1, u2)
		if u1 == "player" and u2 == "target" then
			return targetIsFriendMock
		end
		return false
	end

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		local initEventFrame
		for _, f in ipairs(eventFrames) do
			if f._events and f._events["COMBAT_LOG_MESSAGE"] then
				initEventFrame = f
				break
			end
		end
		assertNotNil(initEventFrame, "eventFrame registers COMBAT_LOG_MESSAGE when supported")
		assertTrue(initEventFrame._events["UNIT_COMBAT"], "eventFrame always registers UNIT_COMBAT alongside COMBAT_LOG_MESSAGE")

		-- 1. UNIT_COMBAT fallback works for player & target when combatLogEventActive is false
		testNs:HandleUnitCombatEvent("player", "WOUND", "CRITICAL", 842, 1)
		testNs:HandleUnitCombatEvent("target", "WOUND", "HIT", 100, 1)
		testNs:HandleUnitCombatEvent("party1", "WOUND", "HIT", 100, 1)
		targetIsSelf = true
		testNs:HandleUnitCombatEvent("target", "WOUND", "HIT", 50, 1)
		targetIsSelf = false
		testNs:HandleUnitCombatEvent("player", "WOUND", nil, secretAmt, 1)
		testNs:HandleUnitCombatEvent("player", "HEAL", nil, 500, 2)
		testNs:HandleUnitCombatEvent("player", "DODGE")
		assertEqual(#testNs.combatLogEntries, 5, "UNIT_COMBAT records player & target events and skips party1 and self-target")
		assertEqual(testNs.combatLogEntries[1].text, "You take 842 damage (Critical).")
		assertEqual(testNs.combatLogEntries[1].color.r, 1.0)
		assertEqual(testNs.combatLogEntries[1].color.g, 0.35)
		assertEqual(testNs.combatLogEntries[2].text, "You hit Target for 100 damage.")
		assertEqual(testNs.combatLogEntries[3].text, "You take damage.")
		assertEqual(testNs.combatLogEntries[4].text, "You are healed for 500.")
		assertEqual(testNs.combatLogEntries[5].text, "You dodge an attack.")

		-- 2. COMBAT_LOG_MESSAGE adds (text, r, g, b), table color, and secret text without ChatFrame2
		local onEvent = initEventFrame:GetScript("OnEvent")
		curTime = 20.0
		onEvent(initEventFrame, "COMBAT_LOG_MESSAGE", "Warrior hits you for 1200 Physical.", 1, 0.25, 0.25)
		onEvent(initEventFrame, "COMBAT_LOG_MESSAGE", "Mage casts Pyroblast.", { r = 0.8, g = 0.4, b = 1.0 })
		onEvent(initEventFrame, "COMBAT_LOG_MESSAGE", secretText, 1, 0.5, 0.5)
		assertTrue(testNs.combatLogEventActive, "COMBAT_LOG_MESSAGE sets combatLogEventActive")
		assertEqual(#testNs.combatLogEntries, 8, "all 3 COMBAT_LOG_MESSAGE lines recorded")
		assertEqual(testNs.combatLogEntries[6].text, "Warrior hits you for 1200 Physical.")
		assertEqual(testNs.combatLogEntries[7].color.r, 0.8)
		assertEqual(testNs.combatLogEntries[7].color.g, 0.4)
		assertEqual(testNs.combatLogEntries[8].text, secretText)
		assertEqual(#combatScroll.messages, 8, "OysterChatCombatMessageFrame receives all lines")

		-- UNIT_COMBAT is suppressed within 2s of COMBAT_LOG_MESSAGE
		curTime = 21.0
		onEvent(initEventFrame, "UNIT_COMBAT", "player", "WOUND", "CRITICAL", 999, 1)
		assertEqual(#testNs.combatLogEntries, 8, "UNIT_COMBAT ignored within 2s of COMBAT_LOG_MESSAGE")

		-- 3. Deduplication: same-tick normal & secret lines from ChatFrame2 are skipped; distinct Honor line passes
		curTime = 42.5
		onEvent(initEventFrame, "COMBAT_LOG_MESSAGE", "Rogue crits you for 900.", 1, 0.2, 0.2)
		chatFrame2:AddMessage("Rogue crits you for 900.", 1, 0.2, 0.2)
		assertEqual(#testNs.combatLogEntries, 9, "duplicate normal line from ChatFrame2 skipped on same tick")

		curTime = 43.0
		onEvent(initEventFrame, "COMBAT_LOG_MESSAGE", secretText, 1, 0.5, 0.5)
		chatFrame2:AddMessage(secretText, 1, 0.5, 0.5)
		assertEqual(#testNs.combatLogEntries, 10, "duplicate secret line from ChatFrame2 skipped on same tick")

		chatFrame2:AddMessage("You have been awarded 2 Honor.", 1, 1, 0)
		assertEqual(#testNs.combatLogEntries, 11, "distinct Honor line from ChatFrame2 still recorded")
		assertEqual(testNs.combatLogEntries[11].text, "You have been awarded 2 Honor.")

		-- 4. UNIT_COMBAT resumes after >2s without COMBAT_LOG_MESSAGE and after ZONE_CHANGED_NEW_AREA
		curTime = 50.0
		targetNameMock = "Kobold Miner"
		onEvent(initEventFrame, "UNIT_COMBAT", "target", "WOUND", "CRITICAL", 320, 1)
		assertEqual(#testNs.combatLogEntries, 12, "UNIT_COMBAT resumes after 2s recency window expires")
		assertEqual(testNs.combatLogEntries[12].text, "You hit Kobold Miner for 320 damage (Critical).")

		onEvent(initEventFrame, "ZONE_CHANGED_NEW_AREA")
		assertFalse(testNs.combatLogEventActive, "ZONE_CHANGED_NEW_AREA resets combatLogEventActive")
		curTime = 50.5
		onEvent(initEventFrame, "UNIT_COMBAT", "player", "WOUND", nil, 75, 1)
		assertEqual(#testNs.combatLogEntries, 13, "UNIT_COMBAT works immediately after zone change")
		assertEqual(testNs.combatLogEntries[13].text, "You take 75 damage.")

		-- 5. TO_ME and MY_ACTIONS filter UNIT_COMBAT player and target entries accurately
		testNs:SelectCombatLogFilter("TO_ME")
		local sawTargetInToMe = false
		local sawPlayerInToMe = false
		for _, m in ipairs(combatScroll.messages) do
			if string.find(m.msg, "Kobold Miner", 1, true) then
				sawTargetInToMe = true
			end
			if m.msg == "You take 75 damage." then
				sawPlayerInToMe = true
			end
		end
		assertFalse(sawTargetInToMe, "TO_ME excludes outgoing UNIT_COMBAT target hits")
		assertTrue(sawPlayerInToMe, "TO_ME includes incoming UNIT_COMBAT player damage")

		testNs:SelectCombatLogFilter("MY_ACTIONS")
		local sawTargetInMyActions = false
		local sawPlayerWoundInMyActions = false
		for _, m in ipairs(combatScroll.messages) do
			if m.msg == "You hit Kobold Miner for 320 damage (Critical)." then
				sawTargetInMyActions = true
			end
			if m.msg == "You take 75 damage." then
				sawPlayerWoundInMyActions = true
			end
		end
		assertTrue(sawTargetInMyActions, "MY_ACTIONS includes outgoing UNIT_COMBAT target hits")
		assertFalse(sawPlayerWoundInMyActions, "MY_ACTIONS excludes incoming UNIT_COMBAT player damage")

		-- 6. Secret primitive UnitName/amount (WoW 12.x) formats real name & number and filters via filterTag
		testNs:ClearCombatLog()
		targetNameMock = secretPrimName
		testNs:HandleUnitCombatEvent("target", "WOUND", "CRITICAL", secretPrimAmt, 1)
		testNs:HandleUnitCombatEvent("player", "WOUND", nil, secretPrimAmt, 1)
		assertEqual(#testNs.combatLogEntries, 2, "secret primitive target and player UNIT_COMBAT lines recorded")
		assertEqual(testNs.combatLogEntries[1].text, secretFormattedTarget)
		assertEqual(testNs.combatLogEntries[1].filterTag, "MY_ACTIONS")
		assertEqual(testNs.combatLogEntries[2].text, secretFormattedPlayer)
		assertEqual(testNs.combatLogEntries[2].filterTag, "TO_ME")

		testNs:SelectCombatLogFilter("MY_ACTIONS")
		assertEqual(#combatScroll.messages, 1, "MY_ACTIONS shows secret-formatted target hit via filterTag")
		assertEqual(combatScroll.messages[1].msg, secretFormattedTarget)

		testNs:SelectCombatLogFilter("TO_ME")
		assertEqual(#combatScroll.messages, 1, "TO_ME shows secret-formatted player wound via filterTag")
		assertEqual(combatScroll.messages[1].msg, secretFormattedPlayer)
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.time = savedTime
	_G.date = savedDate
	_G.GetTime = savedGetTime
	_G.OysterChatDB = savedDB
	_G.hooksecurefunc = savedHookSecure
	_G.ChatFrame2 = savedChatFrame2
	_G.SlashCmdList = savedSlashList
	_G.UnitIsUnit = savedUnitIsUnit
	_G.UnitName = savedUnitName
	_G.UnitIsFriend = savedUnitIsFriend

	if not ok then
		error(err, 2)
	end
end)

runTest("Init + UI/UtilityFrame: Combat tab TO_ME and MY_ACTIONS handle escapes, timestamps, and player names", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedTime = _G.time
	local savedDate = _G.date
	local savedGetTime = _G.GetTime
	local savedDB = _G.OysterChatDB
	local savedHookSecure = _G.hooksecurefunc
	local savedChatFrame2 = _G.ChatFrame2
	local savedSlashList = _G.SlashCmdList
	local savedUnitName = _G.UnitName

	local combatScroll
	local secretText = { __secret = "combat_secret" }
	local mockPlayerName = "Hero-Forever"

	local function makeFilterWidget(wType, name)
		local scripts = {}
		local obj = {
			_name = name,
			_type = wType,
			shown = true,
			focused = false,
			text = "",
			messages = {},
		}
		local function noop() return obj end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetMinResize", "SetResizeBounds",
			"SetPoint", "ClearAllPoints", "SetAllPoints", "SetBackdrop", "SetBackdropColor",
			"SetBackdropBorderColor", "SetMovable", "SetResizable", "SetClampedToScreen",
			"EnableMouse", "EnableMouseWheel", "RegisterForDrag", "SetFrameStrata",
			"SetFrameLevel", "SetAlpha", "SetIgnoreParentAlpha", "SetTextColor", "SetFontObject",
			"SetJustifyH", "SetWordWrap", "SetNonSpaceWrap", "SetJustifyV", "SetMaxLines",
			"SetFading", "SetInsertMode", "SetIndentedWordWrap", "SetHyperlinksEnabled",
			"SetColorTexture", "SetTexture", "SetTexCoord", "SetBlendMode", "SetVertexColor",
			"SetDesaturated", "SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
			"SetScrollChild", "SetVerticalScroll", "SetAutoFocus", "SetHistoryLines",
			"SetMaxLetters", "SetCountInvisibleLetters", "SetAltArrowKeyMode", "SetCursorPosition",
			"AddHistoryLine", "ScrollUp", "ScrollDown", "ScrollToBottom", "StartMoving",
			"StopMovingOrSizing", "StartSizing", "SetToplevel", "RegisterForClicks", "UnregisterEvent",
		}) do
			obj[m] = noop
		end
		obj.IsMouseOver = function() return false end
		obj.GetVerticalScrollRange = function() return 0 end
		obj.SetShown = function(_, v) obj.shown = v and true or false end
		obj.Show = function() obj.shown = true end
		obj.Hide = function() obj.shown = false end
		obj.IsShown = function() return obj.shown end
		obj.SetFocus = function() obj.focused = true end
		obj.ClearFocus = function() obj.focused = false end
		obj.HasFocus = function() return obj.focused end
		obj.SetScript = function(_, k, fn) scripts[k] = fn end
		obj.GetScript = function(_, k) return scripts[k] end
		obj.HookScript = function() end
		obj.RegisterEvent = function() end
		obj.GetText = function() return obj.text end
		obj.SetText = function(_, t) obj.text = t end
		obj.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
		obj.GetWidth = function() return 500 end
		obj.GetHeight = function() return 300 end
		obj.GetLeft = function() return 100 end
		obj.GetTop = function() return 300 end
		obj.GetBottom = function() return 80 end
		obj.GetRight = function() return 460 end
		obj.GetScale = function() return 1 end
		obj.GetEffectiveScale = function() return 1 end
		obj.AddMessage = function(_, msg, r, g, b)
			table.insert(obj.messages, { msg = msg, r = r, g = g, b = b })
		end
		obj.Clear = function()
			for i = #obj.messages, 1, -1 do
				obj.messages[i] = nil
			end
		end
		obj.CreateAnimationGroup = function()
			return {
				SetLooping = function() end,
				IsPlaying = function() return false end,
				Play = function() end,
				Stop = function() end,
				Finish = function() end,
				SetScript = function() end,
				CreateAnimation = function()
					return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
				end,
			}
		end
		obj.CreateTexture = function() return makeFilterWidget("Texture") end
		obj.CreateFontString = function()
			local fs = makeFilterWidget("FontString")
			fs.GetStringWidth = function() return 60 end
			return fs
		end
		return obj
	end

	_G.hooksecurefunc = function() end
	_G.ChatFrame2 = { AddMessage = function() end }
	_G.CreateFrame = function(wType, name)
		local f = makeFilterWidget(wType, name)
		if name == "OysterChatCombatMessageFrame" then
			combatScroll = f
		end
		return f
	end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function(v) return v == secretText end
	_G.ChatFontNormal = {}
	_G.time = function() return 1500 end
	_G.date = function() return "13:07:07" end
	_G.GetTime = function() return 100.0 end
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.UnitIsUnit = function(u1, u2)
		if u1 == "target" and u2 == "player" then
			return targetIsSelf
		end
		return false
	end
	_G.UnitName = function(unit)
		if unit == "target" then
			return targetNameMock
		end
		return nil
	end
	_G.UnitIsFriend = function(u1, u2)
		if u1 == "player" and u2 == "target" then
			return targetIsFriendMock
		end
		return false
	end
	_G.UnitName = function(unit)
		if unit == "player" then
			return mockPlayerName
		end
		return nil
	end

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		local outFireball = "|cff00ff0012:34:56.789|r  |Hunit:Player-1:Your|h|cffffffffYour|r|h |Hspell:133:0|h|cff71d5ff[Fireball]|r|h hit |Hunit:Creature-1:Wolf|h|cffff0000Wolf|r|h for 1245 Fire."
		local outMelee = "|Hunit:Player-1:You|hYou|h critically hit |Hunit:Creature-1:Wolf|hWolf|h for 620 Physical."
		local outNamedColor = "|cnNORMAL_FONT_COLOR:Your Frostbolt hit Wolf for 500.|r"
		local inBite = "12:34:56.789  |Hunit:Creature-1:Wolf|hWolf|h's |Hspell:123|hBite|h hit |Hunit:Player-1:You|hYou|h for 210 Physical."
		local inMiss = "|Hunit:Creature-1:Wolf|hWolf|h missed |Hunit:Player-1:You|hYou|h."
		local outName = "|Hunit:Player-1:Talia Storm|hTalia Storm|h's |Hspell:133|hFireball|h hit Wolf for 900 Fire."
		local inName = "|Hunit:Creature-1:Wolf|hWolf|h hit |Hunit:Player-1:Talia Storm|hTalia Storm|h for 150 Physical."

		testNs:HandleCombatLogMessageEvent(outFireball, 1, 1, 0)
		testNs:HandleCombatLogMessageEvent(outMelee, 1, 1, 0)
		testNs:HandleCombatLogMessageEvent(outNamedColor, 1, 1, 0)
		testNs:HandleCombatLogMessageEvent(inBite, 1, 0.2, 0.2)
		testNs:HandleCombatLogMessageEvent(inMiss, 1, 0.2, 0.2)
		testNs:HandleCombatLogMessageEvent(secretText, 1, 0.5, 0.5)

		testNs:SelectCombatLogFilter("MY_ACTIONS")
		assertEqual(#combatScroll.messages, 3, "MY_ACTIONS matches escaped/timestamped/named-color outgoing lines and skips incoming + secret")
		assertEqual(combatScroll.messages[1].msg, outFireball)
		assertEqual(combatScroll.messages[2].msg, outMelee)
		assertEqual(combatScroll.messages[3].msg, outNamedColor)

		testNs:SelectCombatLogFilter("TO_ME")
		assertEqual(#combatScroll.messages, 2, "TO_ME matches escaped/timestamped incoming lines and skips outgoing + secret")
		assertEqual(combatScroll.messages[1].msg, inBite)
		assertEqual(combatScroll.messages[2].msg, inMiss)

		-- WoW: Forever First Last character name matching
		mockPlayerName = "Talia Storm-Forever"
		testNs:ClearCombatLog()
		testNs:HandleCombatLogMessageEvent(outName, 1, 1, 0)
		testNs:HandleCombatLogMessageEvent(inName, 1, 0.2, 0.2)
		testNs:HandleCombatLogMessageEvent(secretText, 1, 0.5, 0.5)

		testNs:SelectCombatLogFilter("MY_ACTIONS")
		assertEqual(#combatScroll.messages, 1, "MY_ACTIONS matches Forever First Last player name")
		assertEqual(combatScroll.messages[1].msg, outName)

		testNs:SelectCombatLogFilter("TO_ME")
		assertEqual(#combatScroll.messages, 1, "TO_ME matches Forever First Last player name")
		assertEqual(combatScroll.messages[1].msg, inName)
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.time = savedTime
	_G.date = savedDate
	_G.GetTime = savedGetTime
	_G.OysterChatDB = savedDB
	_G.hooksecurefunc = savedHookSecure
	_G.ChatFrame2 = savedChatFrame2
	_G.SlashCmdList = savedSlashList
	_G.UnitName = savedUnitName

	if not ok then
		error(err, 2)
	end
end)

runTest("Init + Router + InputBar + Toast + Config: BG Whispers (BG) consolidation, taint-free /r & /h, secret HasFocus, and toast click", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedCtrlDown = _G.IsControlKeyDown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedNativeBox = _G.ChatFrame1EditBox
	local savedCTimer = _G.C_Timer
	local savedChatInfo = _G.C_ChatInfo
	local savedIsInGroup = _G.IsInGroup
	local savedLeInst = _G.LE_PARTY_CATEGORY_INSTANCE
	local savedChatUtil = _G.ChatFrameUtil
	local savedHookSecure = _G.hooksecurefunc
	local savedUpdateHeader = _G.ChatEdit_UpdateHeader
	local savedParseText = _G.ChatEdit_ParseText
	local savedDB = _G.OysterChatDB
	local savedSlashList = _G.SlashCmdList
	local savedBattleNet = _G.C_BattleNet

	local inLockdown = true
	local secretFocusBool = false
	local useSecretFocus = false
	local secretTellTarget = "__SECRET_TELL_TARGET__"
	local replyTellCalls = 0
	local sendTellCalls = 0
	local openChatCalls = {}
	local toastCards = {}

	local function makeBgWidget(wType, name)
		local scripts = {}
		local w = {
			_name = name,
			_type = wType,
			shown = true,
			focused = false,
			text = "",
			alpha = 1,
			attrs = {},
		}
		local function noop() end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetMinResize", "SetResizeBounds",
			"SetPoint", "ClearAllPoints", "SetAllPoints", "SetBackdrop", "SetBackdropColor",
			"SetBackdropBorderColor", "SetMovable", "SetResizable", "SetClampedToScreen",
			"EnableMouse", "EnableMouseWheel", "RegisterForDrag", "SetFrameStrata",
			"SetFrameLevel", "SetFontObject", "SetJustifyH", "SetWordWrap", "SetNonSpaceWrap",
			"SetJustifyV", "SetMaxLines", "SetFading", "SetInsertMode", "SetIndentedWordWrap",
			"SetHyperlinksEnabled", "SetScrollChild", "SetVerticalScroll", "SetAutoFocus",
			"SetHistoryLines", "SetMaxLetters", "SetCountInvisibleLetters", "SetAltArrowKeyMode",
			"SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
			"AddHistoryLine", "ScrollUp", "ScrollDown", "ScrollToBottom", "StartMoving",
			"StopMovingOrSizing", "StartSizing", "SetToplevel", "RegisterForClicks", "AddMessage",
			"Clear", "RegisterEvent", "UnregisterEvent",
		}) do
			w[m] = noop
		end
		w.IsMouseOver = function() return false end
		w.GetVerticalScrollRange = function() return 0 end
		w.RegisterForClicks = function(self, ...)
			self.registeredClicks = { ... }
		end
		w.SetScript = function(_, ev, fn) scripts[ev] = fn end
		w.GetScript = function(_, ev) return scripts[ev] end
		w.HookScript = function(_, ev, fn)
			local prev = scripts[ev]
			scripts[ev] = function(...)
				if prev then prev(...) end
				fn(...)
			end
		end
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetFocus = function(self)
			if not self.focused then
				self.focused = true
				if scripts["OnEditFocusGained"] then
					scripts["OnEditFocusGained"](self)
				end
			end
		end
		w.ClearFocus = function(self)
			if self.focused then
				self.focused = false
				if scripts["OnEditFocusLost"] then
					scripts["OnEditFocusLost"](self)
				end
			end
		end
		w.HasFocus = function(self)
			if self._isNative and useSecretFocus then
				return secretFocusBool
			end
			return self.focused
		end
		w.SetText = function(self, t) self.text = t end
		w.GetText = function(self) return self.text end
		w.SetTextColor = noop
		w.SetAlpha = function(self, a) self.alpha = a end
		w.SetIgnoreParentAlpha = noop
		w.SetCursorPosition = noop
		w.GetAttribute = function(self, k) return self.attrs[k] end
		w.SetAttribute = function(self, k, v) self.attrs[k] = v end
		w.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
		w.GetWidth = function() return 500 end
		w.GetHeight = function() return 300 end
		w.GetScale = function() return 1 end
		w.GetEffectiveScale = function() return 1 end
		w.CreateTexture = function()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop,
				SetSize = noop, SetWidth = noop, SetHeight = noop,
				SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop,
				SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
				CreateAnimationGroup = function()
					return {
						SetLooping = noop, IsPlaying = function() return false end,
						Play = noop, Stop = noop, Finish = noop, SetScript = noop,
						CreateAnimation = function()
							return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop }
						end,
					}
				end,
			}
		end
		w.CreateFontString = function()
			local fs = { text = "", shown = true }
			fs.SetPoint = noop
			fs.ClearAllPoints = noop
			fs.SetJustifyH = noop
			fs.SetWordWrap = noop
			fs.SetTextColor = noop
			fs.SetText = function(self, t) self.text = t end
			fs.GetText = function(self) return self.text end
			fs.GetStringWidth = function() return 80 end
			fs.Show = function(self) self.shown = true end
			fs.Hide = function(self) self.shown = false end
			fs.IsShown = function(self) return self.shown end
			return fs
		end
		return w
	end

	local nativeBox = makeBgWidget("EditBox", "ChatFrame1EditBox")
	nativeBox._isNative = true
	nativeBox:SetAttribute("chatType", "SAY")
	function nativeBox:ParseText()
		if string.sub(self.text or "", 1, 3) == "/r " then
			self:SetAttribute("chatType", "WHISPER")
			self:SetAttribute("tellTarget", secretTellTarget)
		end
	end

	local hooks = {}
	_G.hooksecurefunc = function(tblOrName, methodOrFn, maybeFn)
		if type(tblOrName) == "string" and type(methodOrFn) == "function" then
			hooks[tblOrName] = hooks[tblOrName] or {}
			table.insert(hooks[tblOrName], methodOrFn)
			local orig = _G[tblOrName]
			if type(orig) == "function" then
				_G[tblOrName] = function(...)
					local res = orig(...)
					for _, cb in ipairs(hooks[tblOrName]) do
						cb(...)
					end
					return res
				end
			end
		elseif type(tblOrName) == "table" and type(methodOrFn) == "string" and type(maybeFn) == "function" then
			local orig = tblOrName[methodOrFn]
			if type(orig) == "function" then
				tblOrName[methodOrFn] = function(...)
					local res = orig(...)
					maybeFn(...)
					return res
				end
			end
		end
	end

	_G.ChatFrame1EditBox = nativeBox
	_G.CreateFrame = function(wType, name)
		local w = makeBgWidget(wType, name)
		if wType == "Button" and type(name) == "string" and string.sub(name, 1, 15) == "OysterChatToast" then
			table.insert(toastCards, w)
		end
		return w
	end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsControlKeyDown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function(v)
		return v == secretTellTarget or (useSecretFocus and v == secretFocusBool)
	end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.C_Timer = { After = function(_, fn) fn() end }
	_G.C_ChatInfo = { InChatMessagingLockdown = function() return inLockdown end }
	_G.IsInGroup = function() return true end
	_G.LE_PARTY_CATEGORY_INSTANCE = 2
	_G.C_BattleNet = {
		GetAccountInfoByID = function(id)
			if id == 77 then
				return { accountName = "BNetPal" }
			end
			return nil
		end,
	}
	_G.ChatEdit_UpdateHeader = function() end
	_G.ChatEdit_ParseText = function() end
	_G.ChatFrameUtil = {
		OpenChat = function(txt)
			table.insert(openChatCalls, txt or "")
		end,
		ReplyTell = function()
			replyTellCalls = replyTellCalls + 1
		end,
		SendTell = function()
			sendTellCalls = sendTellCalls + 1
		end,
	}

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		-- 1. Non-secret BG character whispers consolidate into WHISPER:SECRET ("Whispers (BG)"), while BNet stays separate
		testNs:HandleChatEvent("CHAT_MSG_WHISPER", "hey bg?", "Ferris Zeusler")
		testNs:HandleChatEvent("CHAT_MSG_WHISPER_INFORM", "yup!", "Ferris Zeusler")
		assertNotNil(testNs.sidebar:GetDMInfo("WHISPER:SECRET"), "BG whisper creates WHISPER:SECRET")
		assertEqual(testNs.sidebar:GetDMInfo("WHISPER:SECRET").displayName, "Whispers (BG)", "label stays Whispers (BG)")
		assertNil(testNs.sidebar:GetDMInfo("WHISPER:Ferris Zeusler"), "no separate per-player whisper tab in BG lockdown")
		local bgMsgs = testNs.history:Get("WHISPER:SECRET")
		assertEqual(#bgMsgs, 2, "both incoming and outgoing BG whispers stored in WHISPER:SECRET")
		assertEqual(bgMsgs[1].author, "Ferris Zeusler", "sender name preserved inside Whispers (BG)")

		testNs:HandleChatEvent("CHAT_MSG_BN_WHISPER", "yo bnet", "BNetPal", "", "", "", "", 0, 0, "", 0, 1, false, 77)
		assertNotNil(testNs.sidebar:GetDMInfo("BN:77"), "BNet whisper keeps its own BN:77 DM tab during BG")

		-- 2. SyncNativeEditBoxDock never docks or throws when HasFocus returns secret boolean
		useSecretFocus = true
		testNs.inputBar.nativeDockedFocused = true
		testNs.inputBar:SyncNativeEditBoxDock()
		assertFalse(testNs.inputBar.nativeDocked, "SyncNativeEditBoxDock keeps zero layout taint when HasFocus returns secret boolean")
		testNs.inputBar.nativeDockedFocused = false
		useSecretFocus = false

		-- 3. In BG lockdown, typing /r (via ChatFrame1EditBox:ParseText) and pressing R switches to WHISPER:SECRET,
		-- and OnEditFocusLost with Blizzard's sticky SAY does NOT snap back to SAY_YELL
		testNs:SelectChannel("HOME")
		nativeBox:SetAttribute("chatType", "SAY")
		nativeBox:SetText("")
		nativeBox:SetFocus()
		nativeBox:SetText("/r ")
		nativeBox:ParseText()
		assertEqual(testNs.selectedView, "WHISPER:SECRET", "native /r via ParseText switches to WHISPER:SECRET")
		nativeBox:SetAttribute("chatType", "SAY")
		nativeBox:ClearFocus()
		assertEqual(testNs.selectedView, "WHISPER:SECRET", "OnEditFocusLost sticky SAY does NOT snap view to SAY_YELL")
		assertEqual(testNs.inputBar.target.chatType, "REPLY", "target remains REPLY after OnEditFocusLost")

		-- Pressing R directly in BG (OnEditFocusGained with chatType=WHISPER and secret tellTarget) also syncs to WHISPER:SECRET without ReplyTell taint
		testNs:SelectChannel("HOME")
		local preReply = replyTellCalls
		local preTell = sendTellCalls
		nativeBox:SetAttribute("chatType", "WHISPER")
		nativeBox:SetAttribute("tellTarget", secretTellTarget)
		nativeBox:SetText("")
		nativeBox:SetFocus()
		assertEqual(testNs.selectedView, "WHISPER:SECRET", "pressing R in BG switches to WHISPER:SECRET")
		assertEqual(replyTellCalls, preReply, "pressing R in BG does not call ReplyTell from tainted code")
		assertEqual(sendTellCalls, preTell, "pressing R in BG does not call SendTell from tainted code")
		nativeBox:ClearFocus()

		-- 4. Clicking a WHISPER:SECRET toast in BG switches to WHISPER:SECRET without focusing/tainting ReplyTell
		testNs:SelectChannel("HOME")
		testNs.toast:ShowToast({ channelId = "WHISPER:SECRET", title = "Whisper from Player", body = "hi" })
		local shownCard
		for _, c in ipairs(toastCards) do
			if c.targetChannelId == "WHISPER:SECRET" and c:IsShown() then
				shownCard = c
				break
			end
		end
		assertNotNil(shownCard, "WHISPER:SECRET toast card shown")
		preReply = replyTellCalls
		shownCard:GetScript("OnClick")(shownCard, "LeftButton")
		assertEqual(testNs.selectedView, "WHISPER:SECRET", "clicking BG whisper toast jumps to WHISPER:SECRET")
		assertEqual(replyTellCalls, preReply, "clicking BG whisper toast does not call tainted ReplyTell")

		-- Outside BG, clicking a whisper toast still focuses inputBar
		inLockdown = false
		testNs:RefreshChatLockdownState()
		testNs:SelectChannel("HOME")
		testNs.toast:ShowToast({ channelId = "WHISPER:Friend", title = "Whisper from Friend", body = "hi" })
		local outsideCard
		for _, c in ipairs(toastCards) do
			if c.targetChannelId == "WHISPER:Friend" and c:IsShown() then
				outsideCard = c
				break
			end
		end
		assertNotNil(outsideCard, "outside-BG whisper toast shown")
		outsideCard:GetScript("OnClick")(outsideCard, "LeftButton")
		assertEqual(testNs.selectedView, "WHISPER:Friend", "outside toast jumps to WHISPER:Friend")
		assertTrue(testNs.inputBar.editBox:HasFocus(), "outside toast focuses inputBar")
		testNs.inputBar.editBox:ClearFocus()

		-- 5. /h slash command switches back to HOME even inside BG native chat
		inLockdown = true
		testNs:RefreshChatLockdownState()
		testNs:SelectChannel("WHISPER:SECRET")
		assertNotNil(_G.SlashCmdList["OYSTERCHATHOME"], "/h slash command registered")
		_G.SlashCmdList["OYSTERCHATHOME"]("")
		assertEqual(testNs.selectedView, "HOME", "/h switches view back to HOME")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsControlKeyDown = savedCtrlDown
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.ChatFrame1EditBox = savedNativeBox
	_G.C_Timer = savedCTimer
	_G.C_ChatInfo = savedChatInfo
	_G.IsInGroup = savedIsInGroup
	_G.LE_PARTY_CATEGORY_INSTANCE = savedLeInst
	_G.ChatFrameUtil = savedChatUtil
	_G.hooksecurefunc = savedHookSecure
	_G.ChatEdit_UpdateHeader = savedUpdateHeader
	_G.ChatEdit_ParseText = savedParseText
	_G.OysterChatDB = savedDB
	_G.SlashCmdList = savedSlashList
	_G.C_BattleNet = savedBattleNet

	if not ok then
		error(err, 2)
	end
end)

runTest("KeywordMatcher: extraNames and HighlightMentions preserve links and guard secrets", function()
	local secretText = { __secret = "mention_secret" }
	local km = KeywordMatcher.New({
		mentions = { "Pulleda Hammy", "Ham", "Hammy" },
		isSecretFn = function(v) return v == secretText end,
	})

	assertTrue(km:MatchMention("Hey Jake Pancake, ready?", { "Jake Pancake" }), "MatchMention matches extraNames")
	assertFalse(km:MatchMention("Selling shaman gear", { "Jake Pancake" }), "Ham does not match shaman")

	local highlighted, hit = km:HighlightMentions("Hey Pulleda Hammy, check |Hitem:1234|h[Ham Sandwich]|h and hammy!", { "Jake Pancake" })
	assertTrue(hit, "HighlightMentions reports match")
	assertEqual(
		highlighted,
		"Hey |cffff5533Pulleda Hammy|r, check |Hitem:1234|h[Ham Sandwich]|h and |cffff5533hammy|r!",
		"longest multi-word nickname highlighted without corrupting hyperlinks"
	)

	local h2, hit2 = km:HighlightMentions("Yo Jake Pancake!", { "Jake Pancake" })
	assertTrue(hit2)
	assertEqual(h2, "Yo |cffff5533Jake Pancake|r!")

	local sOut, sHit = km:HighlightMentions(secretText, { "Jake Pancake" })
	assertFalse(sHit, "secret text returns false")
	assertEqual(sOut, secretText, "secret text returned untouched")
end)

runTest("Init + Sidebar + Toast + Config: mention alerts, inline highlights, red badges, sounds, and /oyster mentions", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedUnitName = _G.UnitName
	local savedPlaySound = _G.PlaySound
	local savedSoundKit = _G.SOUNDKIT
	local savedDB = _G.OysterChatDB
	local savedSlashList = _G.SlashCmdList
	local savedChatInfo = _G.C_ChatInfo
	local savedGetChanList = _G.GetChannelList

	local playedSounds = {}
	local toastCards = {}

	local function makeMentionWidget(wType, name)
		local scripts = {}
		local w = {
			_name = name,
			_type = wType,
			shown = true,
			focused = false,
			text = "",
			messages = {},
			textColor = nil,
		}
		local function noop() end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetMinResize", "SetResizeBounds",
			"SetPoint", "ClearAllPoints", "SetAllPoints", "SetBackdrop", "SetBackdropColor",
			"SetBackdropBorderColor", "SetMovable", "SetResizable", "SetClampedToScreen",
			"EnableMouse", "EnableMouseWheel", "RegisterForDrag", "SetFrameStrata",
			"SetFrameLevel", "SetFontObject", "SetJustifyH", "SetWordWrap", "SetNonSpaceWrap",
			"SetJustifyV", "SetMaxLines", "SetFading", "SetInsertMode", "SetIndentedWordWrap",
			"SetHyperlinksEnabled", "SetScrollChild", "SetVerticalScroll", "SetAutoFocus",
			"SetHistoryLines", "SetMaxLetters", "SetCountInvisibleLetters", "SetAltArrowKeyMode",
			"SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
			"AddHistoryLine", "ScrollUp", "ScrollDown", "ScrollToBottom", "StartMoving",
			"StopMovingOrSizing", "StartSizing", "SetToplevel", "RegisterForClicks",
			"RegisterEvent", "UnregisterEvent", "SetAlpha", "SetIgnoreParentAlpha", "SetCursorPosition",
		}) do
			w[m] = noop
		end
		w.IsMouseOver = function() return false end
		w.GetVerticalScrollRange = function() return 0 end
		w.RegisterForClicks = function(self, ...)
			self.registeredClicks = { ... }
		end
		w.SetScript = function(_, ev, fn) scripts[ev] = fn end
		w.GetScript = function(_, ev) return scripts[ev] end
		w.HookScript = function(_, ev, fn)
			local prev = scripts[ev]
			scripts[ev] = function(...)
				if prev then prev(...) end
				fn(...)
			end
		end
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetFocus = function(self) self.focused = true end
		w.ClearFocus = function(self) self.focused = false end
		w.HasFocus = function(self) return self.focused end
		w.SetText = function(self, t) self.text = t end
		w.GetText = function(self) return self.text end
		w.SetTextColor = function(self, r, g, b) self.textColor = { r = r, g = g, b = b } end
		w.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
		w.GetWidth = function() return 500 end
		w.GetHeight = function() return 300 end
		w.GetScale = function() return 1 end
		w.GetEffectiveScale = function() return 1 end
		w.AddMessage = function(self, msg, r, g, b)
			table.insert(self.messages, { msg = msg, r = r, g = g, b = b })
		end
		w.Clear = function(self)
			for i = #self.messages, 1, -1 do
				self.messages[i] = nil
			end
		end
		w.CreateTexture = function()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop,
				SetSize = noop, SetWidth = noop, SetHeight = noop,
				SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop,
				SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
				CreateAnimationGroup = function()
					return {
						SetLooping = noop, IsPlaying = function() return false end,
						Play = noop, Stop = noop, Finish = noop, SetScript = noop,
						CreateAnimation = function()
							return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop }
						end,
					}
				end,
			}
		end
		w.CreateFontString = function()
			local fs = { text = "", shown = true, textColor = nil }
			fs.SetPoint = noop
			fs.ClearAllPoints = noop
			fs.SetJustifyH = noop
			fs.SetWordWrap = noop
			fs.SetTextColor = function(self, r, g, b) self.textColor = { r = r, g = g, b = b } end
			fs.SetText = function(self, t) self.text = t end
			fs.GetText = function(self) return self.text end
			fs.GetStringWidth = function() return 80 end
			fs.Show = function(self) self.shown = true end
			fs.Hide = function(self) self.shown = false end
			fs.IsShown = function(self) return self.shown end
			return fs
		end
		return w
	end

	_G.CreateFrame = function(wType, name)
		local w = makeMentionWidget(wType, name)
		if wType == "Button" and type(name) == "string" and string.sub(name, 1, 15) == "OysterChatToast" then
			table.insert(toastCards, w)
		end
		return w
	end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.UnitName = function(unit)
		if unit == "player" then
			return "Jake Pancake-Forever"
		end
		return nil
	end
	_G.PlaySound = function(kitId, channel)
		table.insert(playedSounds, { kitId = kitId, channel = channel })
	end
	_G.SOUNDKIT = { TELL_MESSAGE = 3081 }
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.C_ChatInfo = { InChatMessagingLockdown = function() return false end }
	_G.GetChannelList = function()
		return 1, "General - Stormwind", false, 5, "HealerChat", false
	end

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		-- Defaults: mention sound OFF + SUBTLE
		assertFalse(testNs:IsMentionSoundEnabled(), "mentionSoundEnabled defaults to false")
		assertEqual(testNs:GetMentionSound(), "SUBTLE", "mentionSound defaults to SUBTLE")

		-- Set shared nicknames via /oyster mentions
		_G.SlashCmdList["OYSTERCHAT"]("mentions Pulleda Hammy, Ham, Hammy")
		assertEqual(#testNs:GetMentions(), 3, "/oyster mentions updates nickname list")

		-- Collapse HOME and switch to a whisper conversation so Guild/Say/Yell/Raid/Custom are off-channel
		testNs:SetGroupCollapsed("HOME", true)
		testNs:SelectChannel("WHISPER:Friend")
		for _, c in ipairs(toastCards) do
			if c:IsShown() then c:Hide() end
		end

		-- Guild mention using nickname "Hammy" while on Whisper
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "Hey Hammy, can you heal?", "OfficerPal")
		local guildHist = testNs.history:Get("GUILD")
		assertEqual(#guildHist, 1)
		assertTrue(string.find(guildHist[1].text, "|cffff5533Hammy|r", 1, true) ~= nil, "Guild mention highlighted inline")
		assertTrue(testNs.sidebar:HasMentionUnread("GUILD"), "Guild row marked red mention unread")
		assertTrue(testNs.sidebar:HasMentionUnread("HOME"), "Collapsed HOME bubbles red mention unread")
		assertEqual(#playedSounds, 0, "no sound played while mentionSoundEnabled is false")

		local guildToast
		for _, c in ipairs(toastCards) do
			if c:IsShown() and c.targetChannelId == "HOME" then
				guildToast = c
				break
			end
		end
		assertNotNil(guildToast, "off-channel Guild mention shows toast pointing to collapsed HOME")

		-- Say & Custom channel mentions + current alt name ("Jake Pancake")
		testNs:SetGroupCollapsed("HOME", false)
		testNs:HandleChatEvent("CHAT_MSG_SAY", "Yo Jake Pancake over here!", "Passerby")
		assertTrue(testNs.sidebar:HasMentionUnread("SAY_YELL"), "Say/Yell row marked red when alt name matched")
		testNs:HandleChatEvent("CHAT_MSG_CHANNEL", "Hey Ham, spot open", "HealerPal", "", "", "", "", 0, 5, "HealerChat")
		assertTrue(testNs.sidebar:HasMentionUnread("CUSTOM:healerchat"), "Custom channel row marked red on nickname")

		-- World/Trade channel does NOT trigger mention toast or red highlight
		local shownBeforeWorld = 0
		for _, c in ipairs(toastCards) do
			if c:IsShown() then shownBeforeWorld = shownBeforeWorld + 1 end
		end
		testNs:HandleChatEvent("CHAT_MSG_CHANNEL", "WTB Hammy carry", "Spammer", "", "", "", "", 0, 1, "Trade - City")
		local shownAfterWorld = 0
		for _, c in ipairs(toastCards) do
			if c:IsShown() then shownAfterWorld = shownAfterWorld + 1 end
		end
		assertEqual(shownAfterWorld, shownBeforeWorld, "World/Trade does not trigger mention toast")

		-- Sound test: enable SUBTLE -> 3081, switch to MURLOC -> 416; NO toast when already viewing channel
		testNs:SetMentionSoundEnabled(true)
		testNs:HandleChatEvent("CHAT_MSG_YELL", "HAM come buff!", "Buffer")
		assertEqual(#playedSounds, 1, "SUBTLE mention sound plays when enabled")
		assertEqual(playedSounds[1].kitId, 3081)

		testNs:SetMentionSound("MURLOC")
		testNs:SelectChannel("GUILD")
		assertFalse(testNs.sidebar:HasMentionUnread("GUILD"), "selecting GUILD clears red mention unread")
		local preMurlocSounds = #playedSounds
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "Hey Hammy again", "OfficerPal")
		assertEqual(#playedSounds, preMurlocSounds, "no mention sound/toast when already viewing GUILD")

		testNs:SelectChannel("WHISPER:Friend")
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "Hammy look!", "OfficerPal")
		assertEqual(#playedSounds, preMurlocSounds + 1, "MURLOC sound plays off-channel")
		assertEqual(playedSounds[#playedSounds].kitId, 416)
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.UnitName = savedUnitName
	_G.PlaySound = savedPlaySound
	_G.SOUNDKIT = savedSoundKit
	_G.OysterChatDB = savedDB
	_G.SlashCmdList = savedSlashList
	_G.C_ChatInfo = savedChatInfo
	_G.GetChannelList = savedGetChanList

	if not ok then
		error(err, 2)
	end
end)

runTest("Init + Router: post-BG whisper breakout and BNet secret-ID fallback", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedDB = _G.OysterChatDB
	local savedSlashList = _G.SlashCmdList
	local savedChatInfo = _G.C_ChatInfo
	local savedBattleNet = _G.C_BattleNet

	local inLockdown = true
	local secretAuthor = "__SECRET_BG_WHISPER__"
	local secretBnId = "__SECRET_BN_ID__"

	local function makeBreakoutWidget(wType, name)
		local scripts = {}
		local w = { _name = name, _type = wType, shown = true, focused = false, text = "", messages = {} }
		local function noop() end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetMinResize", "SetResizeBounds",
			"SetPoint", "ClearAllPoints", "SetAllPoints", "SetBackdrop", "SetBackdropColor",
			"SetBackdropBorderColor", "SetMovable", "SetResizable", "SetClampedToScreen",
			"EnableMouse", "EnableMouseWheel", "RegisterForDrag", "SetFrameStrata",
			"SetFrameLevel", "SetFontObject", "SetJustifyH", "SetWordWrap", "SetNonSpaceWrap",
			"SetJustifyV", "SetMaxLines", "SetFading", "SetInsertMode", "SetIndentedWordWrap",
			"SetHyperlinksEnabled", "SetScrollChild", "SetVerticalScroll", "SetAutoFocus",
			"SetHistoryLines", "SetMaxLetters", "SetCountInvisibleLetters", "SetAltArrowKeyMode",
			"SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
			"AddHistoryLine", "ScrollUp", "ScrollDown", "ScrollToBottom", "StartMoving",
			"StopMovingOrSizing", "StartSizing", "SetToplevel", "RegisterForClicks",
			"RegisterEvent", "UnregisterEvent", "SetAlpha", "SetIgnoreParentAlpha", "SetCursorPosition",
		}) do
			w[m] = noop
		end
		w.IsMouseOver = function() return false end
		w.GetVerticalScrollRange = function() return 0 end
		w.RegisterForClicks = function(self, ...)
			self.registeredClicks = { ... }
		end
		w.SetScript = function(_, ev, fn) scripts[ev] = fn end
		w.GetScript = function(_, ev) return scripts[ev] end
		w.HookScript = noop
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetFocus = function(self) self.focused = true end
		w.ClearFocus = function(self) self.focused = false end
		w.HasFocus = function(self) return self.focused end
		w.SetText = function(self, t) self.text = t end
		w.GetText = function(self) return self.text end
		w.SetTextColor = noop
		w.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
		w.GetWidth = function() return 500 end
		w.GetHeight = function() return 300 end
		w.GetScale = function() return 1 end
		w.GetEffectiveScale = function() return 1 end
		w.AddMessage = function(self, msg, r, g, b) table.insert(self.messages, { msg = msg, r = r, g = g, b = b }) end
		w.Clear = function(self)
			for i = #self.messages, 1, -1 do self.messages[i] = nil end
		end
		w.CreateTexture = function()
			return {
				shown = true, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end, IsShown = function(s) return s.shown end,
				ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop, SetSize = noop, SetWidth = noop, SetHeight = noop,
				SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop, SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
				CreateAnimationGroup = function()
					return {
						SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
						CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
					}
				end,
			}
		end
		w.CreateFontString = function()
			local fs = { text = "", shown = true }
			fs.SetPoint = noop; fs.ClearAllPoints = noop; fs.SetJustifyH = noop; fs.SetWordWrap = noop; fs.SetTextColor = noop
			fs.SetText = function(self, t) self.text = t end; fs.GetText = function(self) return self.text end; fs.GetStringWidth = function() return 80 end
			fs.Show = function(self) self.shown = true end; fs.Hide = function(self) self.shown = false end; fs.IsShown = function(self) return self.shown end
			return fs
		end
		return w
	end

	_G.CreateFrame = function(wType, name) return makeBreakoutWidget(wType, name) end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function(v) return v == secretAuthor or v == secretBnId end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.C_ChatInfo = { InChatMessagingLockdown = function() return inLockdown end }
	_G.C_BattleNet = {
		GetAccountInfoByID = function(id)
			if id == 42 then
				return { accountName = "|Ks12|k", battleTag = "Zeuseidon#1234" }
			end
			return nil
		end,
	}

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)
		testNs:RefreshChatLockdownState()

		-- 1. BNet whisper in BG with secret bnSenderID + readable |Ks12|k resolves back to BN:42
		testNs.ResolveBNetTarget = function(_, token)
			if token == "|Ks12|k" then
				return { bnetID = 42, displayName = "Zeuseidon" }
			end
			return nil
		end
		testNs:HandleChatEvent("CHAT_MSG_BN_WHISPER", "hey from bnet", "|Ks12|k", "", "", "", "", 0, 0, "", 0, 1, false, secretBnId)
		assertNotNil(testNs.sidebar:GetDMInfo("BN:42"), "BNet secret-ID fallback keeps Zeuseidon in BN:42")
		assertNil(testNs.sidebar:GetDMInfo("BN:SECRET"), "does not split into BN:SECRET when author resolves")

		-- 1b. Fully secret incoming BNet (secret ID + secret |K name) lands in BN:SECRET but the
		-- rendered line carries the secret name token instead of the generic "Battle.net Friend".
		testNs:HandleChatEvent("CHAT_MSG_BN_WHISPER", "fully hidden", secretAuthor, "", "", "", "", 0, 0, "", 0, 1, false, secretBnId)
		assertNotNil(testNs.sidebar:GetDMInfo("BN:SECRET"), "fully secret BNet whisper uses BN:SECRET")
		local bnSecretVol = testNs.volatileSecretHistory and testNs.volatileSecretHistory["BN:SECRET"] or {}
		assertEqual(#bnSecretVol, 1, "fully secret BNet whisper stored as volatile line")
		assertTrue(string.find(bnSecretVol[1].text, secretAuthor, 1, true) ~= nil, "secret line renders the secret sender name token")
		assertTrue(string.find(bnSecretVol[1].text, "Battle.net Friend", 1, true) == nil, "secret line no longer shows generic Battle.net Friend")

		-- 1b-2. /r after a hidden BNet sender targets BNet (BG), not a stale pre-BG Zeuseidon reply
		testNs.lastReply = { chatType = "BN_WHISPER", target = "Zeuseidon", bnetID = 42 }
		testNs:HandleChatEvent("CHAT_MSG_BN_WHISPER", "hidden again", secretAuthor, "", "", "", "", 0, 0, "", 0, 1, false, secretBnId)
		assertEqual(testNs.lastReply.chatType, "REPLY", "hidden BNet sender replaces stale lastReply")
		assertEqual(testNs.lastReply.channelId, "BN:SECRET", "lastReply points at BN:SECRET")
		local parsedR = testNs.slashParser:Parse("/r ", { lastReply = testNs:GetLastReply() })
		assertEqual(parsedR.chatType, "REPLY", "/r parses as native REPLY in BG")
		assertEqual(parsedR.channelId, "BN:SECRET", "/r parses to BN:SECRET")
		testNs.inputBar:ApplyParsedTarget(parsedR)
		assertEqual(testNs.selectedView, "BN:SECRET", "/r flips view to BNet (BG)")
		assertEqual(testNs.inputBar.target.chatType, "REPLY", "/r keeps native REPLY target")
		assertNil(testNs:ResolveBNetTarget(nil), "stale Zeuseidon no longer used as implicit BNet reply target")
		-- A hidden character whisper afterwards makes /r point at Whispers (BG)
		testNs:HandleChatEvent("CHAT_MSG_WHISPER", "hidden char", secretAuthor)
		assertEqual(testNs:GetSecretReplyChannelId(), "WHISPER:SECRET", "hidden whisper retargets /r to Whispers (BG)")
		testNs:HandleChatEvent("CHAT_MSG_BN_WHISPER", "hidden bn last", secretAuthor, "", "", "", "", 0, 0, "", 0, 1, false, secretBnId)
		assertEqual(testNs:GetSecretReplyChannelId(), "BN:SECRET", "latest hidden BNet sender retargets /r to BNet (BG)")
		testNs.volatileSecretHistory["BN:SECRET"] = { bnSecretVol[1] }
		testNs.volatileSecretHistory["WHISPER:SECRET"] = nil

		-- 1c. Our own BNet send from Zeuseidon's DM echoes back fully secret; it stays in BN:42, not BN:SECRET.
		testNs:RecordWhisperAttempt("BN_WHISPER", "Zeuseidon", 42)
		testNs:HandleChatEvent("CHAT_MSG_BN_WHISPER_INFORM", "my reply", secretAuthor, "", "", "", "", 0, 0, "", 0, 1, false, secretBnId)
		local bn42Hist = testNs.history:Get("BN:42") or {}
		local lastOut = bn42Hist[#bn42Hist]
		assertNotNil(lastOut, "secret outbound BNet echo attributed to BN:42")
		assertEqual(lastOut.text, "my reply", "outbound echo text stored in BN:42")
		assertEqual(lastOut.author, "Zeuseidon", "outbound echo shows Zeuseidon as recipient")
		assertEqual(#(testNs.volatileSecretHistory["BN:SECRET"] or {}), 1, "outbound echo not added to BN:SECRET")
		-- A secret INFORM with no pending addon send (native /r) still falls back to BN:SECRET.
		testNs:HandleChatEvent("CHAT_MSG_BN_WHISPER_INFORM", "native reply", secretAuthor, "", "", "", "", 0, 0, "", 0, 1, false, secretBnId)
		assertEqual(#(testNs.volatileSecretHistory["BN:SECRET"] or {}), 2, "unattributed outbound echo falls back to BN:SECRET")

		-- 2. In BG, non-secret whispers consolidate into WHISPER:SECRET; secret-author stays too
		testNs:HandleChatEvent("CHAT_MSG_WHISPER", "hey ferris", "Ferris Zeusler")
		testNs:HandleChatEvent("CHAT_MSG_WHISPER_INFORM", "reply ferris", "Ferris Zeusler")
		testNs:HandleChatEvent("CHAT_MSG_WHISPER", "hey other", "Other Pal")
		testNs:HandleChatEvent("CHAT_MSG_WHISPER", "secret hi", secretAuthor)
		assertEqual(#testNs.history:Get("WHISPER:SECRET"), 3, "3 non-secret BG whispers stored in WHISPER:SECRET")

		-- 3. Leaving BG breaks readable whispers out into individual DMs while keeping secret entry in WHISPER:SECRET
		inLockdown = false
		testNs:RefreshChatLockdownState()
		assertEqual(#testNs.history:Get("WHISPER:Ferris Zeusler"), 2, "Ferris Zeusler messages moved to WHISPER:Ferris Zeusler")
		assertEqual(#testNs.history:Get("WHISPER:Other Pal"), 1, "Other Pal message moved to WHISPER:Other Pal")
		assertEqual(#testNs.history:Get("WHISPER:SECRET"), 0, "readable entries cleared from WHISPER:SECRET")
		assertNotNil(testNs.sidebar:GetDMInfo("WHISPER:SECRET"), "WHISPER:SECRET kept while volatile secret entry remains")

		-- 4. When all entries in WHISPER:SECRET have readable authors, WHISPER:SECRET is removed on BG exit
		inLockdown = true
		testNs:RefreshChatLockdownState()
		testNs.volatileSecretHistory["WHISPER:SECRET"] = nil
		testNs:HandleChatEvent("CHAT_MSG_WHISPER", "clean breakout", "Clean Friend")
		testNs:SelectChannel("WHISPER:SECRET")
		inLockdown = false
		testNs:RefreshChatLockdownState()
		assertNil(testNs.sidebar:GetDMInfo("WHISPER:SECRET"), "WHISPER:SECRET removed when all entries broke out")
		assertEqual(testNs.selectedView, "WHISPER:Clean Friend", "viewing WHISPER:SECRET switches to split DM")

		-- 5. Enter/"/" keybinds go straight to OysterChat's box outside BG (no native box, no /reload),
		-- are released to native chat during BG lockdown, and come back after leaving.
		local overrides = {}
		local savedSOBC, savedCOB, savedGBK = _G.SetOverrideBindingClick, _G.ClearOverrideBindings, _G.GetBindingKey
		local savedCtrl, savedOpenChat, savedCFUtil = _G.IsControlKeyDown, _G.ChatFrame_OpenChat, _G.ChatFrameUtil
		local ctrlDown = false
		local nativeOpenedWith = nil
		_G.SetOverrideBindingClick = function(_, _, key, buttonName) overrides[key] = buttonName end
		_G.ClearOverrideBindings = function() for k in pairs(overrides) do overrides[k] = nil end end
		_G.GetBindingKey = function(binding)
			if binding == "OPENCHAT" then return "ENTER" end
			if binding == "OPENCHATSLASH" then return "/" end
		end
		_G.IsControlKeyDown = function() return ctrlDown end
		_G.ChatFrame_OpenChat = function(txt) nativeOpenedWith = txt end
		_G.ChatFrameUtil = nil
		local okKeys, errKeys = pcall(function()
			testNs.inputBar.openChatKeysOverridden = nil
			testNs:ShowWindows()
			assertEqual(overrides["ENTER"], "OysterChatOpenChatButton", "ENTER overridden to OysterChat outside BG")
			assertEqual(overrides["/"], "OysterChatOpenSlashButton", "/ overridden to OysterChat outside BG")
			inLockdown = true
			testNs:RefreshChatLockdownState()
			assertNil(overrides["ENTER"], "ENTER released to native chat during BG lockdown")
			inLockdown = false
			testNs:RefreshChatLockdownState()
			assertEqual(overrides["ENTER"], "OysterChatOpenChatButton", "ENTER override restored after BG without /reload")
			testNs.inputBar.editBox:ClearFocus()
			testNs.inputBar.openSlashButton:GetScript("OnClick")()
			assertTrue(testNs.inputBar.editBox:HasFocus(), "keybind focuses OysterChat input")
			assertEqual(testNs.inputBar.editBox:GetText(), "/", "slash keybind prefills /")
			testNs.inputBar.editBox:ClearFocus()
			testNs.inputBar.allowNativeChatOnce = false
			ctrlDown = true
			testNs.inputBar.openChatButton:GetScript("OnClick")()
			assertEqual(nativeOpenedWith, "", "Ctrl+Enter opens native chat even with override active")
			assertTrue(testNs.inputBar.allowNativeChatOnce, "Ctrl+Enter sets allowNativeChatOnce")
			assertFalse(testNs.inputBar.editBox:HasFocus(), "Ctrl+Enter does not focus OysterChat input")
			ctrlDown = false
			testNs:HideWindows()
			assertNil(overrides["ENTER"], "ENTER released when OysterChat is hidden")
		end)
		_G.SetOverrideBindingClick, _G.ClearOverrideBindings, _G.GetBindingKey = savedSOBC, savedCOB, savedGBK
		_G.IsControlKeyDown, _G.ChatFrame_OpenChat, _G.ChatFrameUtil = savedCtrl, savedOpenChat, savedCFUtil
		if not okKeys then error(errKeys, 0) end
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.OysterChatDB = savedDB
	_G.SlashCmdList = savedSlashList
	_G.C_ChatInfo = savedChatInfo
	_G.C_BattleNet = savedBattleNet

	if not ok then
		error(err, 2)
	end
end)

runTest("UI/InputBar + Init: bypasses redirect and never mutates ChatFrame1EditBox when secret state remains post-BG", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedDB = _G.OysterChatDB
	local savedSlashList = _G.SlashCmdList
	local savedChatInfo = _G.C_ChatInfo
	local savedNativeBox = _G.ChatFrame1EditBox
	local savedNativeHeader = _G.ChatFrame1EditBoxHeader
	local savedDefaultChatFrame = _G.DEFAULT_CHAT_FRAME

	local inLockdown = false
	local secretTell = "__SECRET_TELL_TARGET__"
	local secretWidth = "__SECRET_HEADER_WIDTH__"
	local setAttrCalls = 0
	local clearFocusCalls = 0
	local notices = {}

	local header = {
		text = "",
		width = 0,
		right = 0,
		SetText = function(self, t)
			self.text = t
			if t == "" then
				self.width = 0
			end
		end,
		GetText = function(self) return self.text end,
		GetWidth = function(self) return self.width end,
		GetRight = function(self) return self.right end,
		GetStringWidth = function(self) return self.width end,
	}

	local extraRegion = {
		GetObjectType = function() return "FontString" end,
		GetText = function(self) return self.text or "" end,
		GetWidth = function(self) return self.width or 0 end,
		text = "",
		width = 0,
	}

	local nativeHooks = {}
	local nativeBox = {
		shown = false,
		focused = false,
		alpha = 1,
		text = "",
		header = header,
		attrs = { chatType = "SAY", stickyType = "SAY", tellTarget = nil },
		HookScript = function(_, ev, fn)
			nativeHooks[ev] = nativeHooks[ev] or {}
			table.insert(nativeHooks[ev], fn)
		end,
		Show = function(self) self.shown = true end,
		Hide = function(self)
			self.shown = false
			for _, fn in ipairs(nativeHooks.OnHide or {}) do
				fn(self)
			end
		end,
		IsShown = function(self) return self.shown end,
		SetAlpha = function(self, a) self.alpha = a end,
		GetAlpha = function(self) return self.alpha end,
		SetIgnoreParentAlpha = function() end,
		EnableMouse = function() end,
		SetText = function(self, t) self.text = t end,
		GetText = function(self) return self.text end,
		GetAttribute = function(self, k) return self.attrs[k] end,
		SetAttribute = function(self, k, v)
			setAttrCalls = setAttrCalls + 1
			self.attrs[k] = v
		end,
		ClearFocus = function(self)
			clearFocusCalls = clearFocusCalls + 1
			self.focused = false
			for _, fn in ipairs(nativeHooks.OnEditFocusLost or {}) do
				fn(self)
			end
			-- Simulate Blizzard UpdateHeader arithmetic on header:GetWidth() inside ResetChatType/DeactivateChat
			local _ = 15 + header:GetWidth()
		end,
		SetFocus = function(self)
			self.focused = true
			for _, fn in ipairs(nativeHooks.OnEditFocusGained or {}) do
				fn(self)
			end
		end,
		HasFocus = function(self) return self.focused end,
		ClearAllPoints = function() end,
		SetPoint = function() end,
		SetFrameLevel = function() end,
		GetFrameLevel = function() return 1 end,
		GetRegions = function() return extraRegion end,
	}

	local function makeTestWidget(wType, name)
		local scripts = {}
		local w = { _name = name, _type = wType, shown = true, focused = false, text = "", messages = {} }
		local function noop() end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetMinResize", "SetResizeBounds",
			"SetPoint", "ClearAllPoints", "SetAllPoints", "SetBackdrop", "SetBackdropColor",
			"SetBackdropBorderColor", "SetMovable", "SetResizable", "SetClampedToScreen",
			"EnableMouse", "EnableMouseWheel", "RegisterForDrag", "SetFrameStrata",
			"SetFrameLevel", "SetFontObject", "SetJustifyH", "SetWordWrap", "SetNonSpaceWrap",
			"SetJustifyV", "SetMaxLines", "SetFading", "SetInsertMode", "SetIndentedWordWrap",
			"SetHyperlinksEnabled", "SetScrollChild", "SetVerticalScroll", "SetAutoFocus",
			"SetHistoryLines", "SetMaxLetters", "SetCountInvisibleLetters", "SetAltArrowKeyMode",
			"SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
			"AddHistoryLine", "ScrollUp", "ScrollDown", "ScrollToBottom", "StartMoving",
			"StopMovingOrSizing", "StartSizing", "SetToplevel", "RegisterForClicks",
			"RegisterEvent", "UnregisterEvent", "SetAlpha", "SetIgnoreParentAlpha", "SetCursorPosition",
		}) do
			w[m] = noop
		end
		w.IsMouseOver = function() return false end
		w.GetVerticalScrollRange = function() return 0 end
		w.RegisterForClicks = function(self, ...)
			self.registeredClicks = { ... }
		end
		w.SetScript = function(_, ev, fn) scripts[ev] = fn end
		w.GetScript = function(_, ev) return scripts[ev] end
		w.HookScript = noop
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetFocus = function(self)
			self.focused = true
			if scripts.OnEditFocusGained then scripts.OnEditFocusGained(self) end
		end
		w.ClearFocus = function(self)
			self.focused = false
			if scripts.OnEditFocusLost then scripts.OnEditFocusLost(self) end
		end
		w.HasFocus = function(self) return self.focused end
		w.SetText = function(self, t) self.text = t end
		w.GetText = function(self) return self.text end
		w.SetTextColor = noop
		w.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
		w.GetWidth = function() return 500 end
		w.GetHeight = function() return 300 end
		w.GetScale = function() return 1 end
		w.GetEffectiveScale = function() return 1 end
		w.AddMessage = function(self, msg, r, g, b) table.insert(self.messages, { msg = msg, r = r, g = g, b = b }) end
		w.Clear = function(self)
			for i = #self.messages, 1, -1 do self.messages[i] = nil end
		end
		w.CreateTexture = function()
			return {
				shown = true, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end, IsShown = function(s) return s.shown end,
				ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop, SetSize = noop, SetWidth = noop, SetHeight = noop,
				SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop, SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
				CreateAnimationGroup = function()
					return {
						SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
						CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
					}
				end,
			}
		end
		w.CreateFontString = function()
			local fs = { text = "", shown = true }
			fs.SetPoint = noop; fs.ClearAllPoints = noop; fs.SetJustifyH = noop; fs.SetWordWrap = noop; fs.SetTextColor = noop
			fs.SetText = function(self, t) self.text = t end; fs.GetText = function(self) return self.text end; fs.GetStringWidth = function() return 80 end
			fs.Show = function(self) self.shown = true end; fs.Hide = function(self) self.shown = false end; fs.IsShown = function(self) return self.shown end
			return fs
		end
		return w
	end

	_G.CreateFrame = function(wType, name) return makeTestWidget(wType, name) end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function(v) return v == secretTell or v == secretWidth end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.C_ChatInfo = { InChatMessagingLockdown = function() return inLockdown end }
	_G.ChatFrame1EditBox = nativeBox
	_G.ChatFrame1EditBoxHeader = header
	_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) table.insert(notices, msg) end }

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)
		testNs:RefreshChatLockdownState()

		-- 1. Sticky secret header:GetWidth() / tellTarget post-BG bypasses ClearFocus() cleanly, prints 1 notice, and never calls SetAttribute
		nativeBox.attrs.tellTarget = secretTell
		nativeBox.attrs.chatType = "WHISPER"
		nativeBox.attrs.stickyType = "WHISPER"
		header.text = secretTell
		header.width = secretWidth
		assertTrue(testNs.inputBar:HasNativeBoxSecrets(nativeBox), "detects secret tellTarget and header width")

		nativeBox:SetFocus()
		assertEqual(clearFocusCalls, 0, "ClearFocus NOT called when ChatFrame1EditBox has secret state")
		assertEqual(setAttrCalls, 0, "SetAttribute never called on ChatFrame1EditBox")
		assertTrue(nativeBox:HasFocus(), "nativeBox keeps focus for Blizzard's untainted edit box")
		assertEqual(nativeBox.alpha, 1, "nativeBox visible at alpha 1")
		assertFalse(testNs.inputBar.editBox:HasFocus(), "OysterChat box does not steal focus when nativeBox has secrets")
		assertEqual(#notices, 1, "one-time chat notice printed on secret bypass")

		-- Second focus while secrets persist does not spam notice
		nativeBox.focused = false
		testNs.inputBar.allowNativeChatOnce = false
		nativeBox:SetFocus()
		assertEqual(#notices, 1, "notice is not repeated on subsequent secret focus")

		-- 2. Secret FontString region (even without tellTarget) triggers read-only bypass too
		nativeBox.focused = false
		testNs.inputBar.allowNativeChatOnce = false
		nativeBox.attrs.tellTarget = nil
		header.text = ""
		header.width = 0
		extraRegion.width = secretWidth
		assertTrue(testNs.inputBar:HasNativeBoxSecrets(nativeBox), "detects secret width on editBox FontString region")
		nativeBox:SetFocus()
		assertEqual(clearFocusCalls, 0, "ClearFocus skipped when FontString region width is secret")

		-- 3. Once secrets clear, normal redirect resumes cleanly without touching SetAttribute
		nativeBox.focused = false
		testNs.inputBar.allowNativeChatOnce = false
		extraRegion.width = 0
		assertFalse(testNs.inputBar:HasNativeBoxSecrets(nativeBox), "HasNativeBoxSecrets false once secrets clear")
		nativeBox:SetFocus()
		assertEqual(clearFocusCalls, 1, "normal redirect calls ClearFocus safely once secrets are gone")
		assertEqual(setAttrCalls, 0, "SetAttribute still never called")
		assertTrue(testNs.inputBar.editBox:HasFocus(), "redirect focuses OysterChat input box once clean")

		-- 4. Leaving BG keeps RefreshChatLockdownState read-only on ChatFrame1EditBox
		testNs.inputBar.editBox:ClearFocus()
		testNs.wasInChatLockdown = false
		inLockdown = true
		testNs:HandleChatEvent("CHAT_MSG_WHISPER", "bg hi", "Ferris Zeusler")
		assertTrue(testNs.wasInChatLockdown, "HandleChatEvent marks wasInChatLockdown during active lockdown")
		nativeBox.attrs.tellTarget = secretTell
		header.width = secretWidth
		inLockdown = false
		testNs:RefreshChatLockdownState()
		assertFalse(testNs.wasInChatLockdown, "wasInChatLockdown cleared after leaving lockdown")
		assertEqual(setAttrCalls, 0, "RefreshChatLockdownState never mutates ChatFrame1EditBox attributes")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.OysterChatDB = savedDB
	_G.SlashCmdList = savedSlashList
	_G.C_ChatInfo = savedChatInfo
	_G.ChatFrame1EditBox = savedNativeBox
	_G.ChatFrame1EditBoxHeader = savedNativeHeader
	_G.DEFAULT_CHAT_FRAME = savedDefaultChatFrame

	if not ok then
		error(err, 2)
	end
end)

runTest("UI/InputBar: BG docked native focus survives OnCombatStart and resets cleanly on OnHide", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedDB = _G.OysterChatDB
	local savedSlashList = _G.SlashCmdList
	local savedChatInfo = _G.C_ChatInfo
	local savedNativeBox = _G.ChatFrame1EditBox

	local inLockdown = true
	local inCombat = false
	local nativeHooks = {}
	local nativeBox = {
		shown = true,
		focused = false,
		alpha = 1,
		text = "",
		HookScript = function(_, ev, fn)
			nativeHooks[ev] = nativeHooks[ev] or {}
			table.insert(nativeHooks[ev], fn)
		end,
		Show = function(self) self.shown = true end,
		Hide = function(self)
			self.shown = false
			for _, fn in ipairs(nativeHooks.OnHide or {}) do
				fn(self)
			end
		end,
		IsShown = function(self) return self.shown end,
		SetAlpha = function(self, a) self.alpha = a end,
		GetAlpha = function(self) return self.alpha end,
		SetIgnoreParentAlpha = function() end,
		EnableMouse = function() end,
		SetText = function(self, t) self.text = t end,
		GetText = function(self) return self.text end,
		ClearFocus = function(self)
			self.focused = false
			for _, fn in ipairs(nativeHooks.OnEditFocusLost or {}) do
				fn(self)
			end
		end,
		SetFocus = function(self)
			self.focused = true
			for _, fn in ipairs(nativeHooks.OnEditFocusGained or {}) do
				fn(self)
			end
		end,
		HasFocus = function(self) return self.focused end,
		ClearAllPoints = function() end,
		SetPoint = function() end,
		SetFrameLevel = function() end,
		GetFrameLevel = function() return 1 end,
		GetNumRegions = function() return 0 end,
	}

	local function makeFocusWidget(wType, name)
		local scripts = {}
		local w = { _name = name, _type = wType, shown = true, focused = false, text = "", messages = {} }
		local function noop() end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetMinResize", "SetResizeBounds",
			"SetPoint", "ClearAllPoints", "SetAllPoints", "SetBackdrop", "SetBackdropColor",
			"SetBackdropBorderColor", "SetMovable", "SetResizable", "SetClampedToScreen",
			"EnableMouse", "EnableMouseWheel", "RegisterForDrag", "SetFrameStrata",
			"SetFrameLevel", "SetFontObject", "SetJustifyH", "SetWordWrap", "SetNonSpaceWrap",
			"SetJustifyV", "SetMaxLines", "SetFading", "SetInsertMode", "SetIndentedWordWrap",
			"SetHyperlinksEnabled", "SetScrollChild", "SetVerticalScroll", "SetAutoFocus",
			"SetHistoryLines", "SetMaxLetters", "SetCountInvisibleLetters", "SetAltArrowKeyMode",
			"SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
			"AddHistoryLine", "ScrollUp", "ScrollDown", "ScrollToBottom", "StartMoving",
			"StopMovingOrSizing", "StartSizing", "SetToplevel", "RegisterForClicks",
			"RegisterEvent", "UnregisterEvent", "SetAlpha", "SetIgnoreParentAlpha", "SetCursorPosition",
		}) do
			w[m] = noop
		end
		w.IsMouseOver = function() return false end
		w.GetVerticalScrollRange = function() return 0 end
		w.RegisterForClicks = function(self, ...)
			self.registeredClicks = { ... }
		end
		w.SetScript = function(_, ev, fn) scripts[ev] = fn end
		w.GetScript = function(_, ev) return scripts[ev] end
		w.HookScript = noop
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetFocus = function(self) self.focused = true end
		w.ClearFocus = function(self) self.focused = false end
		w.HasFocus = function(self) return self.focused end
		w.SetText = function(self, t) self.text = t end
		w.GetText = function(self) return self.text end
		w.SetTextColor = noop
		w.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
		w.GetWidth = function() return 500 end
		w.GetHeight = function() return 300 end
		w.GetScale = function() return 1 end
		w.GetEffectiveScale = function() return 1 end
		w.AddMessage = function(self, msg, r, g, b) table.insert(self.messages, { msg = msg, r = r, g = g, b = b }) end
		w.Clear = noop
		w.CreateTexture = function()
			return {
				shown = true, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end, IsShown = function(s) return s.shown end,
				ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop, SetSize = noop, SetWidth = noop, SetHeight = noop,
				SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop, SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
				CreateAnimationGroup = function()
					return {
						SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
						CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
					}
				end,
			}
		end
		w.CreateFontString = function()
			local fs = { text = "", shown = true }
			fs.SetPoint = noop; fs.ClearAllPoints = noop; fs.SetJustifyH = noop; fs.SetWordWrap = noop; fs.SetTextColor = noop
			fs.SetText = function(self, t) self.text = t end; fs.GetText = function(self) return self.text end; fs.GetStringWidth = function() return 80 end
			fs.Show = function(self) self.shown = true end; fs.Hide = function(self) self.shown = false end; fs.IsShown = function(self) return self.shown end
			return fs
		end
		return w
	end

	_G.CreateFrame = function(wType, name) return makeFocusWidget(wType, name) end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return inCombat end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.C_ChatInfo = { InChatMessagingLockdown = function() return inLockdown end }
	_G.ChatFrame1EditBox = nativeBox

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)
		testNs:RefreshChatLockdownState()
		assertFalse(testNs.inputBar.nativeDocked, "Option 1 keeps nativeDocked false in BG lockdown")

		testNs.inputBar.allowNativeChatOnce = true
		nativeBox:SetFocus()
		assertTrue(testNs.inputBar.nativeBoxActive, "nativeBoxActive set on BG focus gain")
		assertTrue(testNs.inputBar:IsNativeChatAllowed(), "IsNativeChatAllowed true when nativeBoxActive")

		inCombat = true
		testNs.inputBar:OnCombatStart()
		assertTrue(testNs.inputBar.allowNativeChatOnce, "OnCombatStart preserves allowNativeChatOnce while native box is focused")
		assertTrue(testNs.inputBar:IsNativeChatAllowed(), "IsNativeChatAllowed remains true across combat start")

		inCombat = false
		nativeBox:Hide()
		assertFalse(testNs.inputBar.nativeBoxActive, "OnHide clears nativeBoxActive")
		assertFalse(testNs.inputBar.allowNativeChatOnce, "OnHide clears allowNativeChatOnce")
		assertFalse(testNs.inputBar:IsNativeChatAllowed(), "IsNativeChatAllowed returns false after nativeBox OnHide")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.OysterChatDB = savedDB
	_G.SlashCmdList = savedSlashList
	_G.C_ChatInfo = savedChatInfo
	_G.ChatFrame1EditBox = savedNativeBox

	if not ok then
		error(err, 2)
	end
end)

runTest("UI/InputBar + Init: SelectChannel and SetTarget sync ChatFrame1EditBox target in BG lockdown", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsInGroup = _G.IsInGroup
	local savedIsInInstance = _G.IsInInstance
	local savedInstCat = _G.LE_PARTY_CATEGORY_INSTANCE
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedDB = _G.OysterChatDB
	local savedSlashList = _G.SlashCmdList
	local savedChatInfo = _G.C_ChatInfo
	local savedNativeBox = _G.ChatFrame1EditBox
	local savedNativeHeader = _G.ChatFrame1EditBoxHeader

	local inLockdown = true
	local secretTell = "__SECRET_BG_TELL__"
	local secretWidth = "__SECRET_BG_HEADER_WIDTH__"

	local header = {
		text = "",
		width = 0,
		SetText = function(self, t)
			self.text = t
			if t == "" then
				self.width = 0
			end
		end,
		GetText = function(self) return self.text end,
		GetWidth = function(self) return self.width end,
		GetStringWidth = function(self) return self.width end,
	}

	local nativeHooks = {}
	local nativeBox = {
		shown = false,
		focused = false,
		alpha = 1,
		text = "",
		header = header,
		attrs = { chatType = "WHISPER", stickyType = "WHISPER", tellTarget = secretTell, channelTarget = nil },
		HookScript = function(_, ev, fn)
			nativeHooks[ev] = nativeHooks[ev] or {}
			table.insert(nativeHooks[ev], fn)
		end,
		Show = function(self) self.shown = true end,
		Hide = function(self)
			self.shown = false
			for _, fn in ipairs(nativeHooks.OnHide or {}) do fn(self) end
		end,
		IsShown = function(self) return self.shown end,
		SetAlpha = function(self, a) self.alpha = a end,
		GetAlpha = function(self) return self.alpha end,
		SetIgnoreParentAlpha = function() end,
		EnableMouse = function() end,
		SetText = function(self, t) self.text = t end,
		GetText = function(self) return self.text end,
		GetAttribute = function(self, k) return self.attrs[k] end,
		SetAttribute = function(self, k, v) self.attrs[k] = v end,
		ClearFocus = function(self)
			self.focused = false
			for _, fn in ipairs(nativeHooks.OnEditFocusLost or {}) do fn(self) end
		end,
		SetFocus = function(self)
			self.focused = true
			for _, fn in ipairs(nativeHooks.OnEditFocusGained or {}) do fn(self) end
		end,
		HasFocus = function(self) return self.focused end,
		ClearAllPoints = function() end,
		SetPoint = function() end,
		SetFrameLevel = function() end,
		GetFrameLevel = function() return 1 end,
		GetNumRegions = function() return 0 end,
	}

	local function makeSyncWidget(wType, name)
		local scripts = {}
		local w = { _name = name, _type = wType, shown = true, focused = false, text = "", messages = {} }
		local function noop() end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetMinResize", "SetResizeBounds",
			"SetPoint", "ClearAllPoints", "SetAllPoints", "SetBackdrop", "SetBackdropColor",
			"SetBackdropBorderColor", "SetMovable", "SetResizable", "SetClampedToScreen",
			"EnableMouse", "EnableMouseWheel", "RegisterForDrag", "SetFrameStrata",
			"SetFrameLevel", "SetFontObject", "SetJustifyH", "SetWordWrap", "SetNonSpaceWrap",
			"SetJustifyV", "SetMaxLines", "SetFading", "SetInsertMode", "SetIndentedWordWrap",
			"SetHyperlinksEnabled", "SetScrollChild", "SetVerticalScroll", "SetAutoFocus",
			"SetHistoryLines", "SetMaxLetters", "SetCountInvisibleLetters", "SetAltArrowKeyMode",
			"SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
			"AddHistoryLine", "ScrollUp", "ScrollDown", "ScrollToBottom", "StartMoving",
			"StopMovingOrSizing", "StartSizing", "SetToplevel", "RegisterForClicks",
			"RegisterEvent", "UnregisterEvent", "SetAlpha", "SetIgnoreParentAlpha", "SetCursorPosition",
		}) do
			w[m] = noop
		end
		w.IsMouseOver = function() return false end
		w.GetVerticalScrollRange = function() return 0 end
		w.RegisterForClicks = function(self, ...)
			self.registeredClicks = { ... }
		end
		w.SetScript = function(_, ev, fn) scripts[ev] = fn end
		w.GetScript = function(_, ev) return scripts[ev] end
		w.HookScript = noop
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetFocus = function(self) self.focused = true end
		w.ClearFocus = function(self) self.focused = false end
		w.HasFocus = function(self) return self.focused end
		w.SetText = function(self, t) self.text = t end
		w.GetText = function(self) return self.text end
		w.SetTextColor = noop
		w.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
		w.GetWidth = function() return 500 end
		w.GetHeight = function() return 300 end
		w.GetScale = function() return 1 end
		w.GetEffectiveScale = function() return 1 end
		w.AddMessage = function(self, msg, r, g, b) table.insert(self.messages, { msg = msg, r = r, g = g, b = b }) end
		w.Clear = noop
		w.CreateTexture = function()
			return {
				shown = true, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end, IsShown = function(s) return s.shown end,
				ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop, SetSize = noop, SetWidth = noop, SetHeight = noop,
				SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop, SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
				CreateAnimationGroup = function()
					return {
						SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
						CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
					}
				end,
			}
		end
		w.CreateFontString = function()
			local fs = { text = "", shown = true }
			fs.SetPoint = noop; fs.ClearAllPoints = noop; fs.SetJustifyH = noop; fs.SetWordWrap = noop; fs.SetTextColor = noop
			fs.SetText = function(self, t) self.text = t end; fs.GetText = function(self) return self.text end; fs.GetStringWidth = function() return 80 end
			fs.Show = function(self) self.shown = true end; fs.Hide = function(self) self.shown = false end; fs.IsShown = function(self) return self.shown end
			return fs
		end
		return w
	end

	_G.CreateFrame = function(wType, name) return makeSyncWidget(wType, name) end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.LE_PARTY_CATEGORY_INSTANCE = 2
	_G.IsInGroup = function(cat) return inLockdown and cat == 2 end
	_G.IsInInstance = function() return inLockdown, inLockdown and "pvp" or "none" end
	_G.issecretvalue = function(v) return v == secretTell or v == secretWidth end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.C_ChatInfo = { InChatMessagingLockdown = function() return inLockdown end }
	_G.ChatFrame1EditBox = nativeBox
	_G.ChatFrame1EditBoxHeader = header
	_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) table.insert(notices, msg) end }

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)
		testNs:RefreshChatLockdownState()

		-- 1. SelectChannel / SetTarget updates OysterChat pill & target cleanly without mutating ChatFrame1EditBox attributes
		nativeBox.attrs.chatType = "WHISPER"
		nativeBox.attrs.stickyType = "WHISPER"
		nativeBox.attrs.tellTarget = secretTell
		header.text = secretTell
		header.width = secretWidth

		local setAttrCount = 0
		nativeBox.SetAttribute = function(self, k, v)
			setAttrCount = setAttrCount + 1
			self.attrs[k] = v
		end

		testNs:SelectChannel("HOME")
		assertEqual(testNs.inputBar.target.chatType, "GUILD", "HOME updates OysterChat target to GUILD")
		assertEqual(setAttrCount, 0, "HOME click never mutates ChatFrame1EditBox attributes")

		testNs:SelectChannel("PARTY_RAID")
		assertEqual(testNs.inputBar.target.chatType, "INSTANCE_CHAT", "PARTY_RAID updates OysterChat target to INSTANCE_CHAT")
		assertEqual(setAttrCount, 0, "PARTY_RAID click never mutates ChatFrame1EditBox attributes")

		testNs:SelectChannel("WHISPER:Clean Friend")
		assertEqual(testNs.inputBar.target.chatType, "WHISPER", "DM updates OysterChat target to WHISPER")
		assertEqual(setAttrCount, 0, "DM click never mutates ChatFrame1EditBox attributes")

		testNs:SelectChannel("WHISPER:SECRET")
		assertEqual(testNs.inputBar.target.chatType, "REPLY", "WHISPER:SECRET updates OysterChat target to REPLY")
		assertEqual(setAttrCount, 0, "WHISPER:SECRET click never mutates ChatFrame1EditBox attributes")
		assertEqual(nativeBox:GetAttribute("tellTarget"), secretTell, "nativeBox secret tellTarget left untouched")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.IsInGroup = savedIsInGroup
	_G.IsInInstance = savedIsInInstance
	_G.LE_PARTY_CATEGORY_INSTANCE = savedInstCat
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.OysterChatDB = savedDB
	_G.SlashCmdList = savedSlashList
	_G.C_ChatInfo = savedChatInfo
	_G.ChatFrame1EditBox = savedNativeBox
	_G.ChatFrame1EditBoxHeader = savedNativeHeader

	if not ok then
		error(err, 2)
	end
end)

runTest("History + Init + Config: class-colored character names across all chats with secret safety and toggle", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsInRaid = _G.IsInRaid
	local savedIsInGroup = _G.IsInGroup
	local savedGetNumGuild = _G.GetNumGuildMembers
	local savedGetGuildInfo = _G.GetGuildRosterInfo
	local savedGetNumGroup = _G.GetNumGroupMembers
	local savedGetRaidInfo = _G.GetRaidRosterInfo
	local savedUnitName = _G.UnitName
	local savedUnitClass = _G.UnitClass
	local savedGetPlayerInfoByGUID = _G.GetPlayerInfoByGUID
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedDB = _G.OysterChatDB
	local savedSlashList = _G.SlashCmdList
	local savedChatInfo = _G.C_ChatInfo
	local savedBattleNet = _G.C_BattleNet
	local savedLocalizedMale = _G.LOCALIZED_CLASS_NAMES_MALE

	local secretGuid = "__SECRET_PLAYER_GUID__"
	local secretClass = "__SECRET_CLASS__"

	local function makeClassWidget(wType, name)
		local scripts = {}
		local w = { _name = name, _type = wType, shown = true, focused = false, text = "", messages = {} }
		local function noop() end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetMinResize", "SetResizeBounds",
			"SetPoint", "ClearAllPoints", "SetAllPoints", "SetBackdrop", "SetBackdropColor",
			"SetBackdropBorderColor", "SetMovable", "SetResizable", "SetClampedToScreen",
			"EnableMouse", "EnableMouseWheel", "RegisterForDrag", "SetFrameStrata",
			"SetFrameLevel", "SetFontObject", "SetJustifyH", "SetWordWrap", "SetNonSpaceWrap",
			"SetJustifyV", "SetMaxLines", "SetFading", "SetInsertMode", "SetIndentedWordWrap",
			"SetHyperlinksEnabled", "SetScrollChild", "SetVerticalScroll", "SetAutoFocus",
			"SetHistoryLines", "SetMaxLetters", "SetCountInvisibleLetters", "SetAltArrowKeyMode",
			"SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
			"AddHistoryLine", "ScrollUp", "ScrollDown", "ScrollToBottom", "StartMoving",
			"StopMovingOrSizing", "StartSizing", "SetToplevel", "RegisterForClicks",
			"RegisterEvent", "UnregisterEvent", "SetAlpha", "SetIgnoreParentAlpha", "SetCursorPosition",
		}) do
			w[m] = noop
		end
		w.IsMouseOver = function() return false end
		w.GetVerticalScrollRange = function() return 0 end
		w.RegisterForClicks = function(self, ...)
			self.registeredClicks = { ... }
		end
		w.SetScript = function(_, ev, fn) scripts[ev] = fn end
		w.GetScript = function(_, ev) return scripts[ev] end
		w.HookScript = noop
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetFocus = function(self) self.focused = true end
		w.ClearFocus = function(self) self.focused = false end
		w.HasFocus = function(self) return self.focused end
		w.SetText = function(self, t) self.text = t end
		w.GetText = function(self) return self.text end
		w.SetTextColor = noop
		w.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
		w.GetWidth = function() return 500 end
		w.GetHeight = function() return 300 end
		w.GetScale = function() return 1 end
		w.GetEffectiveScale = function() return 1 end
		w.AddMessage = function(self, msg, r, g, b) table.insert(self.messages, { msg = msg, r = r, g = g, b = b }) end
		w.Clear = function(self)
			for i = #self.messages, 1, -1 do self.messages[i] = nil end
		end
		w.CreateTexture = function()
			return {
				shown = true, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end, IsShown = function(s) return s.shown end,
				ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop, SetSize = noop, SetWidth = noop, SetHeight = noop,
				SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop, SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
				CreateAnimationGroup = function()
					return {
						SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
						CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
					}
				end,
			}
		end
		w.CreateFontString = function()
			local fs = { text = "", shown = true }
			fs.SetPoint = noop; fs.ClearAllPoints = noop; fs.SetJustifyH = noop; fs.SetWordWrap = noop; fs.SetTextColor = noop
			fs.SetText = function(self, t) self.text = t end; fs.GetText = function(self) return self.text end; fs.GetStringWidth = function() return 80 end
			fs.Show = function(self) self.shown = true end; fs.Hide = function(self) self.shown = false end; fs.IsShown = function(self) return self.shown end
			return fs
		end
		return w
	end

	_G.CreateFrame = function(wType, name) return makeClassWidget(wType, name) end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	local guildCount = 1
	local inRaid = false
	_G.IsInGuild = function() return true end
	_G.IsInRaid = function() return inRaid end
	_G.IsInGroup = function() return inRaid end
	_G.GetNumGuildMembers = function() return guildCount end
	_G.GetGuildRosterInfo = function(i)
		if i == 1 then
			return "RosterPal-Forever", "Officer", 1, 60, "Paladin", "", "", "", true, nil, "PALADIN"
		elseif i == 2 and guildCount >= 2 then
			return "GuildyTwo-Forever", "Member", 2, 60, "Warlock", "", "", "", true, nil, "WARLOCK"
		end
	end
	_G.GetNumGroupMembers = function() return inRaid and 1 or 0 end
	_G.GetRaidRosterInfo = function(i)
		if inRaid and i == 1 then
			return "BgHealer-SomeRealm", 0, 1, 60, "Priest", "PRIEST"
		end
	end
	_G.UnitName = function(u)
		if u == "player" then return "SelfMage" end
	end
	_G.UnitClass = function(u)
		if u == "player" then return "Mage", "MAGE" end
	end
	_G.GetPlayerInfoByGUID = function(guid)
		if guid == "Player-1-MAGE" then
			return "Mage", "MAGE", "Human", "HUMAN", 1, "Jaina"
		elseif guid == "Player-1-WAR" then
			return "Warrior", "WARRIOR", "Orc", "ORC", 2, "Grom"
		elseif guid == "Player-1-ROG" then
			return "Rogue", "ROGUE", "Undead", "SCOURGE", 2, "Garona"
		elseif guid == "Player-1-DRU" then
			return "Druid", "DRUID", "Tauren", "TAUREN", 2, "Hammy"
		end
	end
	_G.LOCALIZED_CLASS_NAMES_MALE = { SHAMAN = "Shaman" }
	_G.issecretvalue = function(v) return v == secretGuid or v == secretClass end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.C_ChatInfo = { InChatMessagingLockdown = function() return false end }
	_G.C_BattleNet = {
		GetAccountInfoByID = function(id)
			if id == 77 then
				return {
					accountName = "Zeuseidon",
					gameAccountInfo = { className = "Shaman", characterName = "Zeussham" },
				}
			end
			return nil
		end,
	}

	local ok, err = pcall(function()
		local function assertHas(haystack, needle, label)
			assertTrue(type(haystack) == "string" and string.find(haystack, needle, 1, true) ~= nil,
				(label or "assertHas") .. " (expected substring '" .. tostring(needle) .. "' in '" .. tostring(haystack) .. "')")
		end

		-- 1. History preserves classFile and rejects secret classFile
		local h = History.New({ isSecretFn = _G.issecretvalue })
		assertTrue(h:Add("GUILD", { ts = 100, author = "Jaina", text = "hi", event = "CHAT_MSG_GUILD", classFile = "MAGE" }), "History stores valid classFile")
		assertFalse(h:Add("GUILD", { ts = 101, author = "Bad", text = "hi", event = "CHAT_MSG_GUILD", classFile = secretClass }), "History rejects secret classFile")
		local got = h:Get("GUILD")
		assertEqual(#got, 1)
		assertEqual(got[1].classFile, "MAGE", "History:Get preserves classFile")

		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		-- 2. Enabled by default
		assertTrue(testNs:IsClassColorNamesEnabled(), "class color names enabled by default")

		-- 3. Guild, Party, Whisper, World/Trade, Emote, and BNet messages wrap only character name in class color
		testNs.router.playerRealm = "Forever"
		testNs:HandleChatEvent("CHAT_MSG_GUILD", "raid at 8", "Jaina", "", "", "", "", 0, 0, "", 0, 0, "Player-1-MAGE")
		local guildMsg = testNs.messagePane.scrollFrame.messages[#testNs.messagePane.scrollFrame.messages].msg
		assertHas(guildMsg, "|Hoysterchan:GUILD::Guild|h[G]|h |Hplayer:Jaina|h[|cff3fc7ebJaina|r]|h: raid at 8", "Guild keeps [G] and body outside mage-blue name")

		testNs:HandleChatEvent("CHAT_MSG_PARTY", "pulling", "Grom", "", "", "", "", 0, 0, "", 0, 0, "Player-1-WAR")
		local partyMsg = testNs.messagePane.scrollFrame.messages[#testNs.messagePane.scrollFrame.messages].msg
		assertHas(partyMsg, "[|cffc69b6dGrom|r]|h: pulling", "Party uses warrior color for name only")

		testNs:HandleChatEvent("CHAT_MSG_EMOTE", "waves", "Hammy", "", "", "", "", 0, 0, "", 0, 0, "Player-1-DRU")
		local emoteMsg = testNs.messagePane.scrollFrame.messages[#testNs.messagePane.scrollFrame.messages].msg
		assertHas(emoteMsg, "[|cffff7c0aHammy|r]|h waves", "Emote uses druid color for name only")

		testNs:HandleChatEvent("CHAT_MSG_WHISPER", "psst", "Garona", "", "", "", "", 0, 0, "", 0, 0, "Player-1-ROG")
		local whisperEntries = testNs.history:Get("WHISPER:Garona")
		assertEqual(whisperEntries[1].classFile, "ROGUE", "Whisper resolves ROGUE classFile")
		assertHas(testNs.FormatEntry(whisperEntries[1]), "[|cfffff468Garona|r]|h: psst", "Whisper formats rogue-yellow name")

		testNs:HandleChatEvent("CHAT_MSG_CHANNEL", "lfm strat", "Jaina", "", "1. General - Orgrimmar", "", "", 0, 1, "General", 0, 0, "Player-1-MAGE")
		local worldEntries = testNs.history:Get("WORLD")
		assertEqual(worldEntries[1].classFile, "MAGE", "World/Trade resolves classFile")
		assertHas(testNs.FormatEntry(worldEntries[1]), "[|cff3fc7ebJaina|r]|h: lfm strat", "World formats mage-blue name")

		testNs:HandleChatEvent("CHAT_MSG_BN_WHISPER", "yo", "Zeuseidon", "", "", "", "", 0, 0, "", 0, 0, nil, 77)
		local bnEntries = testNs.history:Get("BN:77")
		assertEqual(bnEntries[1].classFile, "SHAMAN", "BNet resolves SHAMAN from gameAccountInfo.className")
		assertHas(testNs.FormatEntry(bnEntries[1]), "[|cff0070ddZeuseidon|r]|h: yo", "BNet formats shaman-blue name")

		-- 4. Guild roster cache colors messages without GUID (e.g. outgoing CHAT_MSG_WHISPER_INFORM)
		testNs:RefreshGuildRosterCache()
		testNs:HandleChatEvent("CHAT_MSG_WHISPER_INFORM", "omw", "RosterPal", "", "", "", "", 0, 0, "", 0, 0, nil)
		local informEntries = testNs.history:Get("WHISPER:RosterPal")
		assertEqual(informEntries[1].classFile, "PALADIN", "Guild roster cache colors outgoing whisper without GUID")
		assertHas(testNs.FormatEntry(informEntries[1]), "[|cfff48cbaRosterPal|r]|h: omw", "Outgoing whisper uses paladin pink")

		-- 5. Secret GUID is safely ignored without error
		testNs:HandleChatEvent("CHAT_MSG_SAY", "secret guid test", "UnknownGuy", "", "", "", "", 0, 0, "", 0, 0, secretGuid)
		local lastSay = testNs.messagePane.scrollFrame.messages[#testNs.messagePane.scrollFrame.messages].msg
		assertHas(lastSay, "|Hplayer:UnknownGuy|h[UnknownGuy]|h: secret guid test", "Secret GUID falls back cleanly to plain name")

		-- 6. Toggling SetClassColorNamesEnabled(false) and back to true re-renders history cleanly
		testNs:SetClassColorNamesEnabled(false)
		assertFalse(testNs:IsClassColorNamesEnabled(), "toggle disables class color names")
		local toggledOffFirst = testNs.messagePane.scrollFrame.messages[1].msg
		assertHas(toggledOffFirst, "|Hplayer:Jaina|h[Jaina]|h: raid at 8", "disabling removes class hex codes on re-render")

		testNs:SetClassColorNamesEnabled(true)
		assertTrue(testNs:IsClassColorNamesEnabled(), "toggle re-enables class color names")
		local toggledOnFirst = testNs.messagePane.scrollFrame.messages[1].msg
		assertHas(toggledOnFirst, "[|cff3fc7ebJaina|r]|h: raid at 8", "re-enabling restores class hex codes from stored classFile")

		-- 7. Pre-reload history entries (classFile = nil) backfill automatically when Guild roster loads & re-renders
		testNs.history:Add("GUILD", { ts = time() + 1, author = "GuildyTwo", text = "old pre-reload msg", event = "CHAT_MSG_GUILD" })
		testNs:RenderActiveView()
		local beforeRosterMsg = testNs.messagePane.scrollFrame.messages[#testNs.messagePane.scrollFrame.messages].msg
		assertHas(beforeRosterMsg, "|Hplayer:GuildyTwo|h[GuildyTwo]|h: old pre-reload msg", "pre-reload entry starts uncolored before roster update")

		guildCount = 2
		testNs:RefreshGuildRosterCache()
		local afterRosterMsg = testNs.messagePane.scrollFrame.messages[#testNs.messagePane.scrollFrame.messages].msg
		assertHas(afterRosterMsg, "|Hplayer:GuildyTwo|h[|cff8788eeGuildyTwo|r]|h: old pre-reload msg", "RefreshGuildRosterCache backfills class color and re-renders active view")

		-- 8. Group roster cache colors BG /i messages even when GUID is secret
		inRaid = true
		testNs:RefreshGroupRosterCache()
		testNs:HandleChatEvent("CHAT_MSG_INSTANCE_CHAT", "inc lm", "BgHealer-SomeRealm", "", "", "", "", 0, 0, "", 0, 0, secretGuid)
		local bgMsg = testNs.messagePane.scrollFrame.messages[#testNs.messagePane.scrollFrame.messages].msg
		assertHas(bgMsg, "|Hplayer:BgHealer-SomeRealm|h[|cffffffffBgHealer-SomeRealm|r]|h: inc lm", "GROUP_ROSTER_UPDATE cache colors BG /i speaker when GUID is secret")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.IsInRaid = savedIsInRaid
	_G.IsInGroup = savedIsInGroup
	_G.GetNumGuildMembers = savedGetNumGuild
	_G.GetGuildRosterInfo = savedGetGuildInfo
	_G.GetNumGroupMembers = savedGetNumGroup
	_G.GetRaidRosterInfo = savedGetRaidInfo
	_G.UnitName = savedUnitName
	_G.UnitClass = savedUnitClass
	_G.GetPlayerInfoByGUID = savedGetPlayerInfoByGUID
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.OysterChatDB = savedDB
	_G.SlashCmdList = savedSlashList
	_G.C_ChatInfo = savedChatInfo
	_G.C_BattleNet = savedBattleNet
	_G.LOCALIZED_CLASS_NAMES_MALE = savedLocalizedMale

	if not ok then
		error(err, 2)
	end
end)

runTest("MainFrame + MessagePane + Init + Config: Combined vs Split Loot & System / Combat window modes", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedDB = _G.OysterChatDB
	local savedSlashList = _G.SlashCmdList
	local savedChatInfo = _G.C_ChatInfo
	local savedUnitName = _G.UnitName

	local function makeModeWidget(wType, name)
		local scripts = {}
		local w = { _name = name, _type = wType, shown = true, focused = false, text = "", messages = {} }
		local function noop() end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetMinResize", "SetResizeBounds",
			"SetPoint", "ClearAllPoints", "SetAllPoints", "SetBackdrop", "SetBackdropColor",
			"SetBackdropBorderColor", "SetMovable", "SetResizable", "SetClampedToScreen",
			"EnableMouse", "EnableMouseWheel", "RegisterForDrag", "SetFrameStrata",
			"SetFrameLevel", "SetFontObject", "SetJustifyH", "SetWordWrap", "SetNonSpaceWrap",
			"SetJustifyV", "SetMaxLines", "SetFading", "SetInsertMode", "SetIndentedWordWrap",
			"SetHyperlinksEnabled", "SetScrollChild", "SetVerticalScroll", "SetAutoFocus",
			"SetHistoryLines", "SetMaxLetters", "SetCountInvisibleLetters", "SetAltArrowKeyMode",
			"SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
			"AddHistoryLine", "ScrollUp", "ScrollDown", "ScrollToBottom", "StartMoving",
			"StopMovingOrSizing", "StartSizing", "SetToplevel", "RegisterForClicks",
			"RegisterEvent", "UnregisterEvent", "SetAlpha", "SetIgnoreParentAlpha", "SetCursorPosition",
		}) do
			w[m] = noop
		end
		w.IsMouseOver = function() return false end
		w.GetVerticalScrollRange = function() return 0 end
		w.RegisterForClicks = function(self, ...)
			self.registeredClicks = { ... }
		end
		w.SetScript = function(_, ev, fn) scripts[ev] = fn end
		w.GetScript = function(_, ev) return scripts[ev] end
		w.HookScript = noop
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetFocus = function(self) self.focused = true end
		w.ClearFocus = function(self) self.focused = false end
		w.HasFocus = function(self) return self.focused end
		w.SetText = function(self, t) self.text = t end
		w.GetText = function(self) return self.text end
		w.SetTextColor = noop
		w.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
		w.GetWidth = function() return 500 end
		w.GetHeight = function() return 300 end
		w.GetScale = function() return 1 end
		w.GetEffectiveScale = function() return 1 end
		w.AddMessage = function(self, msg, r, g, b) table.insert(self.messages, { msg = msg, r = r, g = g, b = b }) end
		w.Clear = function(self)
			for i = #self.messages, 1, -1 do self.messages[i] = nil end
		end
		w.CreateTexture = function()
			return {
				shown = true, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end, IsShown = function(s) return s.shown end,
				ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop, SetSize = noop, SetWidth = noop, SetHeight = noop,
				SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop, SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
				CreateAnimationGroup = function()
					return {
						SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
						CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
					}
				end,
			}
		end
		w.CreateFontString = function()
			local fs = { text = "", shown = true }
			fs.SetPoint = noop; fs.ClearAllPoints = noop; fs.SetJustifyH = noop; fs.SetWordWrap = noop; fs.SetTextColor = noop
			fs.SetText = function(self, t) self.text = t end; fs.GetText = function(self) return self.text end; fs.GetStringWidth = function() return 80 end
			fs.Show = function(self) self.shown = true end; fs.Hide = function(self) self.shown = false end; fs.IsShown = function(self) return self.shown end
			return fs
		end
		return w
	end

	_G.CreateFrame = function(wType, name) return makeModeWidget(wType, name) end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.UnitName = function(u) if u == "player" then return "Pulleda" end end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.C_ChatInfo = { InChatMessagingLockdown = function() return false end }

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()

		-- 1. Combined mode is the default: separate UtilityFrame hidden, MainFrame Combat button visible, UTILITY in sidebar & Home
		assertFalse(testNs:IsSplitUtilityWindow(), "Combined mode is default")
		assertTrue(testNs:IsUtilityIncludedInHome(), "UTILITY included in Home by default")
		assertFalse(testNs.utilityFrame:IsShown(), "separate UtilityFrame hidden in Combined mode")
		assertTrue(testNs.mainFrame.combatButton:IsShown(), "MainFrame Combat tab button visible in Combined mode")

		local function hasSidebarChannel(id)
			for _, def in ipairs(testNs:GetSidebarChannels()) do
				if def.id == id then
					return true
				end
			end
			return false
		end
		assertTrue(hasSidebarChannel("UTILITY"), "sidebar includes # Loot & System in Combined mode")

		-- Collapsing Home hides # Loot & System with the rest of the Home group
		testNs:ToggleGroupCollapsed("HOME")
		assertFalse(hasSidebarChannel("UTILITY"), "collapsing Home hides # Loot & System")
		testNs:ToggleGroupCollapsed("HOME")
		assertTrue(hasSidebarChannel("UTILITY"), "expanding Home restores # Loot & System")

		-- 2. Reputation, loot, and /who system messages display once in HOME and in dedicated UTILITY channel
		testNs:HandleChatEvent("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Frostwolf Clan increased by 150.")
		testNs:HandleChatEvent("CHAT_MSG_LOOT", "You receive loot: [Heavy Runecloth Bandage].")
		testNs:HandleChatEvent("CHAT_MSG_SYSTEM", "1 player total")
		assertEqual(#testNs.messagePane.scrollFrame.messages, 3, "rep, loot, and mirrored /who each show once in HOME without duplicates")

		testNs:SelectChannel("UTILITY")
		assertEqual(testNs.messagePane.title:GetText(), "# Loot & System", "selecting UTILITY sets # Loot & System header")
		assertEqual(#testNs.messagePane.scrollFrame.messages, 3, "UTILITY view shows all 3 utility messages")
		assertEqual(testNs.inputBar.target.chatType, "GUILD", "UTILITY channel preserves active social target for typing")

		-- 3. Main window Combat tab swaps MessagePane cleanly, filters, and clears
		testNs:HandleCombatLogAddMessage("Pulleda hits Training Dummy for 420 Physical.", 1, 1, 0)
		testNs:HandleCombatLogAddMessage("Training Dummy hits Pulleda for 50 Physical.", 1, 0.3, 0.3)
		testNs:RecordCombatDeathMarker()

		testNs:OnWorldToggleClicked()
		assertTrue(testNs.messagePane:IsWorldMode(), "World drawer opens")
		testNs:OnCombatToggleClicked()
		assertFalse(testNs.messagePane:IsWorldMode(), "opening Combat closes World drawer")
		assertTrue(testNs.messagePane:IsCombatMode(), "opening Combat swaps MessagePane to Combat mode")
		assertEqual(#testNs.messagePane:GetCombatScrollFrame().messages, 3, "main Combat view shows all 3 combat lines")

		testNs:SelectCombatLogFilter("TO_ME")
		assertEqual(#testNs.messagePane:GetCombatScrollFrame().messages, 2, "TO_ME filter shows hit on Pulleda + death marker in main Combat view")

		testNs:SelectCombatLogFilter("MY_ACTIONS")
		assertEqual(#testNs.messagePane:GetCombatScrollFrame().messages, 2, "MY_ACTIONS filter shows player hit + death marker in main Combat view")

		testNs:SelectCombatLogFilter("DEATHS")
		local deathsMsgs = testNs.messagePane:GetCombatScrollFrame().messages
		assertEqual(#deathsMsgs, 3, "DEATHS filter shows recent context + death marker in main Combat view")
		assertTrue(string.find(deathsMsgs[#deathsMsgs].msg, "You died", 1, true) ~= nil, "DEATHS ends with death marker")

		testNs:ClearCombatLog()
		assertEqual(#testNs.messagePane:GetCombatScrollFrame().messages, 0, "ClearCombatLog clears main Combat scroll frame")

		-- 4. Switching to Split mode restores separate UtilityFrame, hides Combat button and UTILITY row, and removes UTILITY from HOME
		testNs:SelectChannel("UTILITY")
		testNs:SetCombatDrawerOpen(true)
		testNs:SetSplitUtilityWindow(true)
		assertTrue(testNs:IsSplitUtilityWindow(), "Split mode enabled")
		assertTrue(testNs.utilityFrame:IsShown(), "Split mode shows separate UtilityFrame")
		assertFalse(testNs.mainFrame.combatButton:IsShown(), "Split mode hides main header Combat button")
		assertFalse(testNs.messagePane:IsCombatMode(), "Split mode exits main Combat mode")
		assertEqual(testNs.selectedView, "HOME", "Split mode exits UTILITY view back to HOME")
		assertFalse(hasSidebarChannel("UTILITY"), "Split mode removes # Loot & System from sidebar")

		testNs:HandleChatEvent("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Alterac Valley increased by 50.")
		assertEqual(#testNs.messagePane.scrollFrame.messages, 0, "Split mode keeps general reputation/loot out of HOME")

		-- 5. Switching back to Combined mode hides UtilityFrame and restores Combat button & UTILITY in HOME
		testNs:SetSplitUtilityWindow(false)
		assertFalse(testNs.utilityFrame:IsShown(), "Combined mode hides separate UtilityFrame")
		assertTrue(testNs.mainFrame.combatButton:IsShown(), "Combined mode restores main Combat button")
		assertTrue(hasSidebarChannel("UTILITY"), "Combined mode restores # Loot & System sidebar channel")
		assertEqual(#testNs.messagePane.scrollFrame.messages, 4, "Combined HOME renders all 4 stored utility lines")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.OysterChatDB = savedDB
	_G.SlashCmdList = savedSlashList
	_G.C_ChatInfo = savedChatInfo
	_G.UnitName = savedUnitName

	if not ok then
		error(err, 2)
	end
end)

runTest("Init + MainFrame + Config: BG Native Chat Mode collapses to banner, docks ChatFrame1, and restores smoothly", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedDB = _G.OysterChatDB
	local savedSlashList = _G.SlashCmdList
	local savedChatInfo = _G.C_ChatInfo
	local savedChatFrame1 = _G.ChatFrame1
	local savedChatFrame1EditBox = _G.ChatFrame1EditBox
	local savedSOBC, savedCOB, savedGBK = _G.SetOverrideBindingClick, _G.ClearOverrideBindings, _G.GetBindingKey

	local inLockdown = false
	local overrides = {}
	local function noop() end

	local function makeNativeFrame(initPoints, w, h)
		local f = {
			alpha = 1,
			mouseEnabled = true,
			points = initPoints or {},
			width = w or 400,
			height = h or 200,
		}
		f.SetAlpha = function(self, a) self.alpha = a end
		f.GetAlpha = function(self) return self.alpha end
		f.EnableMouse = function(self, v) self.mouseEnabled = v and true or false end
		f.IsMouseEnabled = function(self) return self.mouseEnabled end
		f.EnableMouseWheel = noop
		f.ClearAllPoints = function(self) self.points = {} end
		f.SetPoint = function(self, pt, relTo, relPt, x, y)
			table.insert(self.points, { pt, relTo, relPt, x or 0, y or 0 })
		end
		f.GetNumPoints = function(self) return #self.points end
		f.GetPoint = function(self, idx)
			local p = self.points[idx]
			if p then return p[1], p[2], p[3], p[4], p[5] end
		end
		f.GetWidth = function(self) return self.width end
		f.GetHeight = function(self) return self.height end
		f.SetSize = function(self, nw, nh) self.width = nw; self.height = nh end
		f.SetIgnoreParentAlpha = noop
		f.HookScript = noop
		return f
	end

	local function makeMockWidget()
		local scripts = {}
		local w = {
			shown = true,
			focused = false,
			text = "",
			strata = "MEDIUM",
			level = 10,
			points = {},
			messages = {},
		}
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor",
			"EnableMouse", "EnableMouseWheel", "RegisterForDrag", "StartMoving", "StopMovingOrSizing",
			"StartSizing", "SetClampedToScreen", "SetResizeBounds", "SetMinResize", "SetMaxResize",
			"SetToplevel", "RegisterForClicks", "RegisterEvent", "UnregisterEvent", "SetAlpha",
			"SetIgnoreParentAlpha", "SetCursorPosition", "SetTextColor", "SetAutoFocus", "SetMultiLine",
			"SetHistoryLines", "SetMaxLetters", "SetFontObject", "AddHistoryLine", "SetMaxLines",
			"SetFading", "SetIndentedWordWrap", "SetJustifyH", "SetInsertMode", "SetScrollChild",
			"SetVerticalScroll", "SetMinMaxValues", "SetValue", "SetScript", "HookScript",
			"SetChecked", "GetChecked", "SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
			"SetMovable", "SetResizable", "SetHitRectInsets", "SetAllPoints",
		}) do
			w[m] = noop
		end
		w.RegisterForClicks = function(self, ...)
			self.registeredClicks = { ... }
		end
		w.SetScript = function(_, ev, fn) scripts[ev] = fn end
		w.GetScript = function(_, ev) return scripts[ev] end
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetFrameStrata = function(self, s) self.strata = s end
		w.GetFrameStrata = function(self) return self.strata end
		w.SetFrameLevel = function(self, l) self.level = l end
		w.GetFrameLevel = function(self) return self.level end
		w.ClearAllPoints = function(self) self.points = {} end
		w.SetPoint = function(self, pt, relTo, relPt, x, y)
			table.insert(self.points, { pt, relTo, relPt, x or 0, y or 0 })
		end
		w.GetNumPoints = function(self) return #self.points end
		w.GetPoint = function(self, idx)
			local p = self.points[idx]
			if p then return p[1], p[2], p[3], p[4], p[5] end
		end
		w.GetWidth = function() return 560 end
		w.GetHeight = function() return 340 end
		w.GetScale = function() return 1 end
		w.GetEffectiveScale = function() return 1 end
		w.SetFocus = function(self) self.focused = true end
		w.ClearFocus = function(self) self.focused = false end
		w.HasFocus = function(self) return self.focused end
		w.SetText = function(self, t) self.text = t end
		w.GetText = function(self) return self.text end
		w.IsMouseOver = function() return false end
		w.GetVerticalScrollRange = function() return 0 end
		w.AddMessage = function(self, msg) table.insert(self.messages, msg) end
		w.Clear = function(self) self.messages = {} end
		w.CreateTexture = function()
			return {
				shown = true, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end, IsShown = function(s) return s.shown end,
				ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop, SetSize = noop, SetWidth = noop, SetHeight = noop,
				SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop, SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
				CreateAnimationGroup = function()
					return {
						SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
						CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
					}
				end,
			}
		end
		w.CreateFontString = function()
			local fs = { text = "", shown = true }
			fs.SetPoint = noop; fs.ClearAllPoints = noop; fs.SetJustifyH = noop; fs.SetWordWrap = noop; fs.SetTextColor = noop
			fs.SetText = function(self, t) self.text = t end; fs.GetText = function(self) return self.text end; fs.GetStringWidth = function() return 80 end
			fs.Show = function(self) self.shown = true end; fs.Hide = function(self) self.shown = false end; fs.IsShown = function(self) return self.shown end
			return fs
		end
		w.CreateAnimationGroup = function()
			return {
				SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
				CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
			}
		end
		setmetatable(w, { __index = function(t, k) if type(k) == "string" and (string.sub(k, 1, 3) == "Set" or string.sub(k, 1, 8) == "Register" or string.sub(k, 1, 6) == "Enable") then return noop end end })
		return w
	end

	_G.CreateFrame = function() return makeMockWidget() end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.C_ChatInfo = { InChatMessagingLockdown = function() return inLockdown end }
	_G.SetOverrideBindingClick = function(_, _, key, buttonName) overrides[key] = buttonName end
	_G.ClearOverrideBindings = function() for k in pairs(overrides) do overrides[k] = nil end end
	_G.GetBindingKey = function(binding)
		if binding == "OPENCHAT" then return "ENTER" end
		if binding == "OPENCHATSLASH" then return "/" end
		if binding == "REPLY" then return "R" end
	end

	local origCF1Anchor = { "BOTTOMLEFT", _G.UIParent, "BOTTOMLEFT", 32, 95 }
	local origEditBoxAnchor = { "TOPLEFT", "ChatFrame1", "BOTTOMLEFT", -5, -2 }
	_G.ChatFrame1 = makeNativeFrame({ origCF1Anchor }, 420, 210)
	_G.ChatFrame1EditBox = makeNativeFrame({ origEditBoxAnchor }, 420, 32)

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:ApplyDefaultChatSuppression()
		testNs:RefreshChatLockdownState()

		-- 1. Outside BG: OysterChat body shown, native ChatFrame1 suppressed, ENTER overridden
		assertTrue(testNs:IsUseNativeChatInBG(), "useNativeChatInBG defaults to true")
		assertFalse(testNs:IsBGNativeChatModeActive(), "BG native chat mode inactive outside BG")
		assertEqual(_G.ChatFrame1:GetAlpha(), 0, "ChatFrame1 suppressed outside BG")
		assertTrue(testNs.mainFrame.body:IsShown(), "OysterChat body shown outside BG")
		assertFalse(testNs.mainFrame.bgModeBadge:IsShown(), "BG badge hidden outside BG")
		assertEqual(testNs.mainFrame:GetFrameStrata(), "MEDIUM", "OysterChat strata MEDIUM outside BG")
		assertEqual(overrides["ENTER"], "OysterChatOpenChatButton", "ENTER overridden outside BG")
		assertEqual(overrides["R"], "OysterChatReplyButton", "REPLY overridden outside BG")

		-- 2. Entering BG: collapses OysterChat to banner, drops strata to BACKGROUND, un-suppresses ChatFrame1 without mutating anchors (zero layout taint)
		inLockdown = true
		testNs:RefreshChatLockdownState()
		assertTrue(testNs:IsBGNativeChatModeActive(), "BG native chat mode active in BG")
		assertFalse(testNs.mainFrame.body:IsShown(), "OysterChat body hidden in BG")
		assertTrue(testNs.mainFrame.bgModeBadge:IsShown(), "BG badge shown in BG")
		assertEqual(testNs.mainFrame:GetFrameStrata(), "BACKGROUND", "OysterChat strata drops to BACKGROUND in BG")
		assertEqual(_G.ChatFrame1:GetAlpha(), 1, "ChatFrame1 un-suppressed in BG")
		assertTrue(_G.ChatFrame1:IsMouseEnabled(), "ChatFrame1 mouse enabled in BG")
		assertEqual(_G.ChatFrame1.points[1][2], _G.UIParent, "ChatFrame1 anchors never mutated (zero layout taint)")
		assertEqual(_G.ChatFrame1EditBox.points[1][2], "ChatFrame1", "ChatFrame1EditBox anchors never mutated")
		assertNil(overrides["ENTER"], "ENTER released to native chat in BG")
		assertNil(overrides["R"], "REPLY released to native chat in BG")

		-- 3. Leaving BG: restores OysterChat body, MEDIUM strata, suppression, and ENTER/REPLY overrides without /reload
		inLockdown = false
		testNs:RefreshChatLockdownState()
		assertFalse(testNs:IsBGNativeChatModeActive(), "BG native chat mode deactivated on BG exit")
		assertTrue(testNs.mainFrame.body:IsShown(), "OysterChat body restored on BG exit")
		assertFalse(testNs.mainFrame.bgModeBadge:IsShown(), "BG badge hidden on BG exit")
		assertEqual(testNs.mainFrame:GetFrameStrata(), "MEDIUM", "OysterChat strata restored to MEDIUM")
		assertEqual(_G.ChatFrame1:GetAlpha(), 0, "ChatFrame1 re-suppressed on BG exit")
		assertEqual(_G.ChatFrame1.points[1][4], 32, "ChatFrame1 original X anchor untouched")
		assertEqual(_G.ChatFrame1.points[1][5], 95, "ChatFrame1 original Y anchor untouched")
		assertEqual(_G.ChatFrame1:GetWidth(), 420, "ChatFrame1 original width untouched")
		assertEqual(_G.ChatFrame1:GetHeight(), 210, "ChatFrame1 original height untouched")
		assertEqual(overrides["ENTER"], "OysterChatOpenChatButton", "ENTER override restored after BG without /reload")
		assertEqual(overrides["R"], "OysterChatReplyButton", "REPLY override restored after BG without /reload")

		-- 3b. OpenReplyFromKeybind routes R directly to OysterChat lastReply without touching ChatFrameUtil.ReplyTell
		testNs.lastReply = { chatType = "WHISPER", target = "Thrall" }
		assertTrue(testNs.inputBar:OpenReplyFromKeybind(), "OpenReplyFromKeybind opens whisper target")
		assertEqual(testNs.inputBar.target.chatType, "WHISPER")
		assertEqual(testNs.inputBar.target.target, "Thrall")

		-- 4. Disabling useNativeChatInBG while in BG keeps OysterChat UI visible & ChatFrame1 suppressed
		inLockdown = true
		testNs:SetUseNativeChatInBG(false)
		assertFalse(testNs:IsBGNativeChatModeActive(), "disabling setting turns off BG native mode")
		assertTrue(testNs.mainFrame.body:IsShown(), "OysterChat body stays shown when setting is off")
		assertEqual(_G.ChatFrame1:GetAlpha(), 0, "ChatFrame1 stays suppressed when setting is off")

		-- 5. Key-down override registration (AnyDown) and typing hot-path candidate caching
		inLockdown = false
		testNs:RefreshChatLockdownState()
		local openBtn = testNs.inputBar.openChatButton
		local slashBtn = testNs.inputBar.openSlashButton
		assertEqual(openBtn.registeredClicks and openBtn.registeredClicks[1], "AnyDown", "openChatButton registers AnyDown")
		assertEqual(slashBtn.registeredClicks and slashBtn.registeredClicks[1], "AnyDown", "openSlashButton registers AnyDown")

		testNs.inputBar:ClearFocus()
		slashBtn:GetScript("OnClick")(slashBtn, "LeftButton", false)
		assertFalse(testNs.inputBar.editBox:HasFocus(), "openSlashButton ignores key-up (down == false)")
		slashBtn:GetScript("OnClick")(slashBtn, "LeftButton", true)
		assertTrue(testNs.inputBar.editBox:HasFocus(), "openSlashButton focuses on key-down (down == true)")
		assertEqual(testNs.inputBar.editBox:GetText(), "/", "openSlashButton prefills / on key-down")
		local box = testNs.inputBar.editBox
		local onTextChanged = box:GetScript("OnTextChanged")
		box:SetText("//")
		onTextChanged(box, true)
		assertEqual(box:GetText(), "/", "immediate WM_CHAR duplicate slash is collapsed to /")
		box:SetText("//")
		onTextChanged(box, true)
		assertEqual(box:GetText(), "//", "deliberate second / is preserved")

		testNs.inputBar:ClearFocus()
		openBtn:GetScript("OnClick")(openBtn, "LeftButton", false)
		assertFalse(testNs.inputBar.editBox:HasFocus(), "openChatButton ignores key-up (down == false)")
		openBtn:GetScript("OnClick")(openBtn, "LeftButton", true)
		assertTrue(testNs.inputBar.editBox:HasFocus(), "openChatButton focuses on key-down (down == true)")

		local candidateCalls = 0
		testNs.GetWhisperCandidates = function()
			candidateCalls = candidateCalls + 1
			return {
				{ name = "Jaina", displayName = "Jaina", chatType = "BN_WHISPER", bnetID = 77, source = "BNET", online = true },
			}
		end
		local box = testNs.inputBar.editBox
		local onTextChanged = box:GetScript("OnTextChanged")
		testNs.inputBar:ClearFocus()
		testNs.inputBar:Focus("")
		box:SetText("hello world")
		onTextChanged(box, true)
		box:SetText("/")
		onTextChanged(box, true)
		box:SetText("/s ")
		onTextChanged(box, true)
		box:SetText("/g ")
		onTextChanged(box, true)
		assertEqual(candidateCalls, 0, "normal text, /, /s, and /g skip GetWhisperCandidates")

		box:SetText("/w Jai")
		onTextChanged(box, true)
		assertEqual(candidateCalls, 1, "/w Jai queries GetWhisperCandidates once")
		box:SetText("/w Jain")
		onTextChanged(box, true)
		assertEqual(candidateCalls, 1, "/w Jain reuses cached whisper candidates in same focus session")

		testNs.inputBar:ClearFocus()
		testNs.inputBar:Focus("")
		box:SetText("/w Jai")
		onTextChanged(box, true)
		assertEqual(candidateCalls, 2, "ClearFocus invalidates candidate cache for next focus session")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.OysterChatDB = savedDB
	_G.SlashCmdList = savedSlashList
	_G.C_ChatInfo = savedChatInfo
	_G.ChatFrame1 = savedChatFrame1
	_G.ChatFrame1EditBox = savedChatFrame1EditBox
	_G.SetOverrideBindingClick, _G.ClearOverrideBindings, _G.GetBindingKey = savedSOBC, savedCOB, savedGBK

	if not ok then
		error(err, 2)
	end
end)

--------------------------------------------------------------------------------
-- 8. Default Channel Auto-Organizer Tests
--------------------------------------------------------------------------------
runTest("ChannelOrganizer: classifies default channels vs custom channels without substring false positives", function()
	assertEqual(ChannelOrganizer.GetChannelPriority("General - Elwynn Forest"), 1)
	assertEqual(ChannelOrganizer.GetChannelPriority("2. Trade - Stormwind City"), 2)
	assertEqual(ChannelOrganizer.GetChannelPriority("LocalDefense - Westfall"), 3)
	assertEqual(ChannelOrganizer.GetChannelPriority("LookingForGroup"), 4)
	assertEqual(ChannelOrganizer.GetChannelPriority("4. Trade (Services) - City"), 5)
	assertEqual(ChannelOrganizer.GetChannelPriority("Services"), 5)
	assertEqual(ChannelOrganizer.GetChannelPriority("WorldDefense"), 6)
	assertEqual(ChannelOrganizer.GetChannelPriority("GuildRecruitment - City"), 7)
	assertEqual(ChannelOrganizer.GetChannelPriority("Newcomer Chat"), 8)

	-- Localized globals fallback
	local deGlobals = { GENERAL = "Allgemein", TRADE = "Handel", LOCAL_DEFENSE = "LokaleVerteidigung" }
	assertEqual(ChannelOrganizer.GetChannelPriority("Allgemein - Sturmwind", nil, deGlobals), 1)
	assertEqual(ChannelOrganizer.GetChannelPriority("Handel - Sturmwind", nil, deGlobals), 2)
	assertEqual(ChannelOrganizer.GetChannelPriority("LokaleVerteidigung - Wald von Elwynn", nil, deGlobals), 3)

	-- Custom / addon channels must NOT match default priorities
	assertNil(ChannelOrganizer.GetChannelPriority("ThiccFishing"), "ThiccFishing is custom")
	assertNil(ChannelOrganizer.GetChannelPriority("TradeGuild"), "TradeGuild is custom")
	assertNil(ChannelOrganizer.GetChannelPriority("GeneralChat"), "GeneralChat is custom")
	assertNil(ChannelOrganizer.GetChannelPriority("MyServices"), "MyServices is custom")
	assertNil(ChannelOrganizer.GetChannelPriority("GeneralDiscussion"), "GeneralDiscussion is custom")
end)

runTest("ChannelOrganizer: PlanSwaps restores hijacked slots, keeps custom order, skips gaps, and handles disabled", function()
	local function applySwaps(slotMap, swaps)
		for _, pair in ipairs(swaps) do
			local a, b = pair[1], pair[2]
			slotMap[a], slotMap[b] = slotMap[b], slotMap[a]
		end
		return slotMap
	end

	-- 1. Hijacked /1 by ThiccFishing
	local hijacked = ChannelOrganizer.ParseChannelList({
		1, "ThiccFishing", false,
		2, "General - Stormwind City", false,
		3, "Trade - City", false,
		4, "LocalDefense - Stormwind City", false,
	})
	local swaps, desired = ChannelOrganizer.PlanSwaps(hijacked)
	assertEqual(#swaps, 3)
	local result = applySwaps({
		[1] = "ThiccFishing",
		[2] = "General - Stormwind City",
		[3] = "Trade - City",
		[4] = "LocalDefense - Stormwind City",
	}, swaps)
	assertEqual(result[1], "General - Stormwind City")
	assertEqual(result[2], "Trade - City")
	assertEqual(result[3], "LocalDefense - Stormwind City")
	assertEqual(result[4], "ThiccFishing")
	assertEqual(desired[1].index, 1)
	assertEqual(desired[4].name, "ThiccFishing")

	-- 2. Multiple custom channels preserve relative order
	local multiCustom = {
		{ index = 1, name = "CustomA", disabled = false },
		{ index = 2, name = "CustomB", disabled = false },
		{ index = 3, name = "Trade - City", disabled = false },
		{ index = 4, name = "General - Orgrimmar", disabled = false },
	}
	local swaps2 = ChannelOrganizer.PlanSwaps(multiCustom)
	local result2 = applySwaps({
		[1] = "CustomA",
		[2] = "CustomB",
		[3] = "Trade - City",
		[4] = "General - Orgrimmar",
	}, swaps2)
	assertEqual(result2[1], "General - Orgrimmar")
	assertEqual(result2[2], "Trade - City")
	assertEqual(result2[3], "CustomA")
	assertEqual(result2[4], "CustomB")

	-- 3. Occupied slot gaps (slot 2 empty): never swap with empty slot 2
	local gapped = {
		{ index = 1, name = "ThiccFishing", disabled = false },
		{ index = 3, name = "General - Elwynn Forest", disabled = false },
		{ index = 4, name = "LocalDefense - Elwynn Forest", disabled = false },
	}
	local swaps3 = ChannelOrganizer.PlanSwaps(gapped)
	for _, pair in ipairs(swaps3) do
		assertTrue(pair[1] ~= 2 and pair[2] ~= 2, "must never swap with unoccupied slot 2")
	end
	local result3 = applySwaps({
		[1] = "ThiccFishing",
		[3] = "General - Elwynn Forest",
		[4] = "LocalDefense - Elwynn Forest",
	}, swaps3)
	assertEqual(result3[1], "General - Elwynn Forest")
	assertEqual(result3[3], "LocalDefense - Elwynn Forest")
	assertEqual(result3[4], "ThiccFishing")

	-- 4. Disabled Trade channel still moves into /2
	local withDisabled = ChannelOrganizer.ParseChannelList({
		1, "ThiccFishing", false,
		2, "LocalDefense - Elwynn Forest", false,
		3, "Trade - City", true,
		4, "General - Elwynn Forest", false,
	})
	assertTrue(withDisabled[3].disabled, "ParseChannelList preserves disabled flag")
	local swaps4 = ChannelOrganizer.PlanSwaps(withDisabled)
	local result4 = applySwaps({
		[1] = "ThiccFishing",
		[2] = "LocalDefense - Elwynn Forest",
		[3] = "Trade - City",
		[4] = "General - Elwynn Forest",
	}, swaps4)
	assertEqual(result4[1], "General - Elwynn Forest")
	assertEqual(result4[2], "Trade - City")
	assertEqual(result4[3], "LocalDefense - Elwynn Forest")
	assertEqual(result4[4], "ThiccFishing")

	-- 5. Already ordered returns 0 swaps
	local orderedSwaps = ChannelOrganizer.PlanSwaps({
		{ index = 1, name = "General - Stormwind City", disabled = false },
		{ index = 2, name = "Trade - City", disabled = false },
		{ index = 3, name = "LocalDefense - Stormwind City", disabled = false },
		{ index = 4, name = "ThiccFishing", disabled = false },
	})
	assertEqual(#orderedSwaps, 0)
end)

runTest("ChannelOrganizer: guards secret values with zero string calls", function()
	local secretProxy = makeSecretProxy("channel")
	local secretStr = "__SECRET_CHAN__"

	local origLower = string.lower
	local origMatch = string.match
	local origGsub = string.gsub
	local stringCalls = 0

	string.lower = function(...) stringCalls = stringCalls + 1; return origLower(...) end
	string.match = function(...) stringCalls = stringCalls + 1; return origMatch(...) end
	string.gsub = function(...) stringCalls = stringCalls + 1; return origGsub(...) end

	local ok, err = pcall(function()
		local spyNs = {}
		local chunk, loadErr = loadfile("Core/ChannelOrganizer.lua")
		assertNotNil(chunk, loadErr)
		chunk("OysterChat", spyNs)
		local SpiedCO = spyNs.ChannelOrganizer
		assertNotNil(SpiedCO)
		local isSecret = function(v) return v == secretProxy or v == secretStr end

		stringCalls = 0
		assertNil(SpiedCO.GetChannelPriority(secretProxy, isSecret))
		assertNil(SpiedCO.GetChannelPriority(secretStr, isSecret))

		local parsed = SpiedCO.ParseChannelList({
			secretProxy, "General", false,
			1, secretStr, false,
			2, "General - Elwynn", secretProxy,
		}, isSecret)
		assertEqual(#parsed, 1, "only non-secret entry parsed")
		assertEqual(parsed[1].index, 2)
		assertFalse(parsed[1].disabled)

		local swaps = SpiedCO.PlanSwaps({
			{ index = 1, name = secretStr },
			{ index = secretProxy, name = "Trade" },
		}, isSecret)
		assertEqual(#swaps, 0)
		assertEqual(SpiedCO.BuildSignature({
			{ index = 1, name = secretStr },
			{ index = secretProxy, name = "Trade" },
		}, isSecret), "")
		assertEqual(stringCalls, 0, "zero string calls on secret inputs")
	end)

	string.lower = origLower
	string.match = origMatch
	string.gsub = origGsub

	if not ok then
		error(err, 2)
	end
end)

runTest("Init + Config: autoOrganizeDefaultChannels default-on, combat deferral, throttle, fallback, and /oyster fixchannels", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedDB = _G.OysterChatDB
	local savedSlashList = _G.SlashCmdList
	local savedChatInfo = _G.C_ChatInfo
	local savedSwapLocal = _G.SwapChatChannelByLocalID
	local savedGetChannelList = _G.GetChannelList
	local savedGetTime = _G.GetTime
	local savedCTimer = _G.C_Timer
	local savedSettings = _G.Settings
	local savedDefaultChat = _G.DEFAULT_CHAT_FRAME
	local savedAddOns = _G.C_AddOns

	local inCombat = false
	local nowTime = 100
	local noopSwaps = false
	local swapCalls = {}
	local legacySwapCalls = {}
	local printedMsgs = {}
	local eventFrame = nil
	local pendingTimers = {}

	local channelsState = {
		{ index = 1, name = "ThiccFishing", disabled = false },
		{ index = 2, name = "General - Stormwind City", disabled = false },
		{ index = 3, name = "Trade - City", disabled = false },
		{ index = 4, name = "LocalDefense - Stormwind City", disabled = false },
	}

	local function resetHijackedState()
		channelsState = {
			{ index = 1, name = "ThiccFishing", disabled = false },
			{ index = 2, name = "General - Stormwind City", disabled = false },
			{ index = 3, name = "Trade - City", disabled = false },
			{ index = 4, name = "LocalDefense - Stormwind City", disabled = false },
		}
	end

	local function swapInState(a, b)
		if noopSwaps then
			return
		end
		local idxA, idxB
		for i, ch in ipairs(channelsState) do
			if ch.index == a then idxA = i end
			if ch.index == b then idxB = i end
		end
		if idxA and idxB then
			channelsState[idxA].index, channelsState[idxB].index = channelsState[idxB].index, channelsState[idxA].index
			table.sort(channelsState, function(x, y) return x.index < y.index end)
		end
	end

	local function noop() end
	local function makeMockWidget()
		local scripts = {}
		local w = { shown = true, text = "", checked = false, points = {} }
		w.SetScript = function(_, ev, fn) scripts[ev] = fn end
		w.GetScript = function(_, ev) return scripts[ev] end
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetChecked = function(self, v) self.checked = v and true or false end
		w.GetChecked = function(self) return self.checked end
		w.SetText = function(self, t) self.text = t end
		w.GetText = function(self) return self.text end
		w.GetWidth = function() return 500 end
		w.GetHeight = function() return 300 end
		w.GetScale = function() return 1 end
		w.GetEffectiveScale = function() return 1 end
		w.HasFocus = function() return false end
		w.IsMouseOver = function() return false end
		w.GetVerticalScrollRange = function() return 0 end
		w.CreateTexture = function()
			return {
				Show = noop, Hide = noop, IsShown = function() return false end,
				ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop, SetSize = noop, SetWidth = noop, SetHeight = noop,
				SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop, SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
				CreateAnimationGroup = function()
					return {
						SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
						CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
					}
				end,
			}
		end
		w.CreateFontString = function()
			return {
				text = "", SetPoint = noop, ClearAllPoints = noop, SetJustifyH = noop, SetWordWrap = noop, SetTextColor = noop,
				SetText = function(s, t) s.text = t end, GetText = function(s) return s.text end, GetStringWidth = function() return 80 end,
				Show = noop, Hide = noop, IsShown = function() return true end,
			}
		end
		w.CreateAnimationGroup = function()
			return {
				SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
				CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
			}
		end
		setmetatable(w, {
			__index = function(_, k)
				if type(k) == "string" then
					return noop
				end
			end,
		})
		return w
	end

	_G.CreateFrame = function()
		local f = makeMockWidget()
		local origSetScript = f.SetScript
		f.SetScript = function(self, ev, fn)
			origSetScript(self, ev, fn)
			if ev == "OnEvent" then
				eventFrame = self
			end
		end
		return f
	end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return inCombat end
	_G.IsInGuild = function() return false end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.GetTime = function() return nowTime end
	_G.C_Timer = {
		After = function(delay, fn)
			table.insert(pendingTimers, { delay = delay, fn = fn })
		end,
	}
	_G.C_AddOns = { GetAddOnMetadata = function() return "0.4.15" end }
	_G.Settings = {
		RegisterCanvasLayoutCategory = function(panel) return { GetID = function() return 99 end, panel = panel } end,
		RegisterAddOnCategory = noop,
		OpenToCategory = noop,
	}
	_G.DEFAULT_CHAT_FRAME = {
		AddMessage = function(_, msg) table.insert(printedMsgs, msg) end,
	}
	_G.GetChannelList = function()
		local flat = {}
		for _, ch in ipairs(channelsState) do
			table.insert(flat, ch.index)
			table.insert(flat, ch.name)
			table.insert(flat, ch.disabled)
		end
		return unpack(flat)
	end
	_G.C_ChatInfo = {
		InChatMessagingLockdown = function() return false end,
		SwapChatChannelsByChannelIndex = function(a, b)
			table.insert(swapCalls, { a, b })
			swapInState(a, b)
		end,
	}
	_G.SwapChatChannelByLocalID = function(a, b)
		table.insert(legacySwapCalls, { a, b })
		swapInState(a, b)
	end

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			ChannelOrganizer = ChannelOrganizer,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()

		-- 1. Default-on option and settings checkbox
		assertTrue(testNs.DEFAULT_DB.profile.autoOrganizeDefaultChannels, "DEFAULT_DB enables autoOrganizeDefaultChannels by default")
		assertTrue(testNs:IsAutoOrganizeDefaultChannels(), "autoOrganizeDefaultChannels defaults to true")
		testNs.Config:RefreshPanel()
		assertTrue(testNs.Config.panelControls.autoOrganizeChannelsCheck:GetChecked(), "Settings checkbox starts checked")

		-- 2. Reorganize hijacked /1 ThiccFishing via C_ChatInfo.SwapChatChannelsByChannelIndex
		local count, status = testNs:OrganizeDefaultChannels(false)
		assertEqual(status, "reorganized")
		assertEqual(count, 3)
		assertEqual(#swapCalls, 3)
		assertEqual(testNs.joinedChannelsByIndex[1].name, "General - Stormwind City")
		assertEqual(testNs.joinedChannelsByIndex[2].name, "Trade - City")
		assertEqual(testNs.joinedChannelsByIndex[3].name, "LocalDefense - Stormwind City")
		assertEqual(testNs.joinedChannelsByIndex[4].name, "ThiccFishing")

		-- 3. Disabled setting skips automatic organize, while force / slash still works
		resetHijackedState()
		swapCalls = {}
		testNs:SetAutoOrganizeDefaultChannels(false)
		local dCount, dStatus = testNs:OrganizeDefaultChannels(false)
		assertEqual(dStatus, "disabled")
		assertEqual(dCount, 0)
		assertEqual(#swapCalls, 0)

		testNs.Config:HandleSlashCommand("fixchannels")
		assertEqual(#swapCalls, 3, "/oyster fixchannels works even when auto-organize is disabled")
		assertEqual(testNs.joinedChannelsByIndex[1].name, "General - Stormwind City")

		-- 4. Fallback to SwapChatChannelByLocalID when C_ChatInfo.SwapChatChannelsByChannelIndex is absent
		resetHijackedState()
		_G.C_ChatInfo.SwapChatChannelsByChannelIndex = nil
		legacySwapCalls = {}
		local fCount, fStatus = testNs:OrganizeDefaultChannels(true)
		assertEqual(fStatus, "reorganized")
		assertEqual(fCount, 3)
		assertEqual(#legacySwapCalls, 3)
		assertEqual(testNs.joinedChannelsByIndex[1].name, "General - Stormwind City")

		-- Restore modern swap API
		_G.C_ChatInfo.SwapChatChannelsByChannelIndex = function(a, b)
			table.insert(swapCalls, { a, b })
			swapInState(a, b)
		end

		-- 5. Combat deferral + PLAYER_REGEN_ENABLED resume
		resetHijackedState()
		swapCalls = {}
		pendingTimers = {}
		testNs:SetAutoOrganizeDefaultChannels(true)
		assertTrue(testNs.joinedChannelsByIndex[1].name == "General - Stormwind City")

		resetHijackedState()
		swapCalls = {}
		inCombat = true
		local cCount, cStatus = testNs:OrganizeDefaultChannels(false)
		assertEqual(cStatus, "combat")
		assertEqual(cCount, 0)
		assertTrue(testNs.pendingChannelOrganize, "pendingChannelOrganize set during combat")

		inCombat = false
		nowTime = 106
		local onEvent = eventFrame:GetScript("OnEvent")
		onEvent(eventFrame, "PLAYER_REGEN_ENABLED")
		assertFalse(testNs.pendingChannelOrganize, "pendingChannelOrganize cleared on combat end")
		assertTrue(#pendingTimers >= 1, "combat end schedules channel organize")
		pendingTimers[#pendingTimers].fn()
		assertEqual(#swapCalls, 3, "deferred channel organize runs after combat")
		assertEqual(testNs.joinedChannelsByIndex[1].name, "General - Stormwind City")

		-- 6. Loop-prevention throttle when swaps do not change channel order
		resetHijackedState()
		noopSwaps = true
		swapCalls = {}
		nowTime = 112
		local t1Count, t1Status = testNs:OrganizeDefaultChannels(false)
		assertEqual(t1Status, "reorganized")
		assertEqual(t1Count, 3)
		assertEqual(#swapCalls, 3)

		nowTime = 113 -- within 5s window
		local t2Count, t2Status = testNs:OrganizeDefaultChannels(false)
		assertEqual(t2Status, "throttled", "identical signature within 5s is throttled")
		assertEqual(t2Count, 0)
		assertEqual(#swapCalls, 3, "no duplicate swaps while throttled")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.OysterChatDB = savedDB
	_G.SlashCmdList = savedSlashList
	_G.C_ChatInfo = savedChatInfo
	_G.SwapChatChannelByLocalID = savedSwapLocal
	_G.GetChannelList = savedGetChannelList
	_G.GetTime = savedGetTime
	_G.C_Timer = savedCTimer
	_G.Settings = savedSettings
	_G.DEFAULT_CHAT_FRAME = savedDefaultChat
	_G.C_AddOns = savedAddOns

	if not ok then
		error(err, 2)
	end
end)

runTest("UI/InputBar: protected slash commands (/tar, /cast) arm SecureActionButtonTemplate without calling SendText or OpenChat", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedChatFrame1EditBox = _G.ChatFrame1EditBox
	local savedOpenChat = _G.ChatFrame_OpenChat
	local savedSendText = _G.ChatEdit_SendText
	local savedHashSecure = _G.hash_SecureCmdList
	local savedSecureList = _G.SecureCmdList
	local savedSlashCustom = _G.SLASH_CUSTOMSEC1
	local savedSetOverride = _G.SetOverrideBindingClick
	local savedClearOverride = _G.ClearOverrideBindings
	local savedGetBindingKey = _G.GetBindingKey

	local inCombat = false
	local openedPrefills = {}
	local sentTexts = {}
	local createdByName = {}
	local overrides = {}
	local clearOverrideCount = 0
	local function noop() end

	local function makeMockWidget(frameType, name, parent, template)
		local scripts = {}
		local attrs = {}
		local w = {
			frameType = frameType,
			name = name,
			template = template,
			shown = true,
			alpha = 1,
			text = "",
			focused = false,
			history = {},
			points = {},
			width = 400,
			height = 24,
		}
		w.SetScript = function(_, ev, fn) scripts[ev] = fn end
		w.GetScript = function(_, ev) return scripts[ev] end
		w.SetAttribute = function(_, k, v) attrs[k] = v end
		w.GetAttribute = function(_, k) return attrs[k] end
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetAlpha = function(self, a) self.alpha = a end
		w.GetAlpha = function(self) return self.alpha end
		w.SetText = function(self, t) self.text = t end
		w.GetText = function(self) return self.text end
		w.SetFocus = function(self) self.focused = true end
		w.ClearFocus = function(self) self.focused = false end
		w.HasFocus = function(self) return self.focused end
		w.AddHistoryLine = function(self, line) table.insert(self.history, line) end
		w.ClearAllPoints = function(self) self.points = {} end
		w.SetPoint = function(self, pt, relTo, relPt, x, y)
			table.insert(self.points, { pt, relTo, relPt, x or 0, y or 0 })
		end
		w.SetSize = function(self, nw, nh) self.width = nw; self.height = nh end
		w.SetWidth = function(self, nw) self.width = nw end
		w.SetHeight = function(self, nh) self.height = nh end
		w.GetWidth = function(self) return self.width end
		w.GetHeight = function(self) return self.height end
		w.GetLeft = function() return 100 end
		w.GetTop = function() return 200 end
		w.GetEffectiveScale = function() return 1 end
		w.CreateTexture = function()
			return {
				Show = noop, Hide = noop, ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop,
				SetSize = noop, SetWidth = noop, SetHeight = noop, SetColorTexture = noop, SetTexture = noop,
				SetTexCoord = noop, SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
				CreateAnimationGroup = function()
					return {
						SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
						CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
					}
				end,
			}
		end
		w.CreateAnimationGroup = function()
			return {
				SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
				CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
			}
		end
		w.CreateFontString = function()
			return {
				text = "", SetPoint = noop, ClearAllPoints = noop, SetJustifyH = noop, SetWordWrap = noop, SetTextColor = noop,
				SetText = function(s, t) s.text = t end, GetText = function(s) return s.text end, GetStringWidth = function() return 60 end,
				Show = noop, Hide = noop,
			}
		end
		setmetatable(w, {
			__index = function(_, k)
				if type(k) == "string" and (
					string.sub(k, 1, 3) == "Set"
					or string.sub(k, 1, 8) == "Register"
					or string.sub(k, 1, 6) == "Enable"
					or string.sub(k, 1, 5) == "Clear"
					or string.sub(k, 1, 4) == "Hook"
				) then
					return noop
				end
			end,
		})
		if name then
			createdByName[name] = w
		end
		return w
	end

	_G.CreateFrame = function(frameType, name, parent, template)
		return makeMockWidget(frameType, name, parent, template)
	end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return inCombat end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.ChatFrame1EditBox = makeMockWidget("EditBox", "ChatFrame1EditBox")
	_G.ChatFrame_OpenChat = function(prefill) table.insert(openedPrefills, prefill) end
	_G.ChatEdit_SendText = function(box) table.insert(sentTexts, box:GetText()) end
	_G.SetOverrideBindingClick = function(owner, isPriority, key, buttonName, mouseBtn)
		overrides[key] = { owner = owner, isPriority = isPriority, buttonName = buttonName, mouseBtn = mouseBtn }
	end
	_G.ClearOverrideBindings = function()
		clearOverrideCount = clearOverrideCount + 1
		overrides = {}
	end
	_G.GetBindingKey = function(binding)
		if binding == "OPENCHAT" then return "ENTER" end
	end
	_G.hash_SecureCmdList = nil
	_G.SecureCmdList = nil

	local ok, err = pcall(function()
		local testNs = {
			SlashParser = SlashParser,
			AutoComplete = AutoComplete,
			IsSecret = function() return false end,
			IsSuppressDefaultChat = function() return true end,
		}
		local chunk, loadErr = loadfile("UI/InputBar.lua")
		assertNotNil(chunk, loadErr)
		chunk("OysterChat", testNs)

		local bar = testNs.UI.InputBar
		bar:Create(makeMockWidget("Frame"), testNs)
		local box = bar.editBox
		local onEnter = box:GetScript("OnEnterPressed")

		-- 1. /tar Jed arms SecureActionButtonTemplate without touching ChatFrame1EditBox
		box:SetText("/tar Jed")
		onEnter(box)
		assertEqual(#openedPrefills, 0, "/tar must NOT call ChatFrame_OpenChat")
		assertEqual(#sentTexts, 0, "/tar must NOT call ChatEdit_SendText")

		local secBtn = createdByName["OysterChatSecureSlashButton"]
		local cancelBtn = createdByName["OysterChatSecureSlashCancelButton"]
		assertNotNil(secBtn, "OysterChatSecureSlashButton created")
		assertTrue(string.find(secBtn.template or "", "SecureActionButtonTemplate", 1, true) ~= nil, "uses SecureActionButtonTemplate")
		assertTrue(secBtn:IsShown(), "secure prompt button shown")
		assertEqual(#secBtn.points, 1, "single UIParent anchor")
		assertEqual(secBtn.points[1][2], _G.UIParent, "protected button anchored only to UIParent, never self.bar")
		assertEqual(secBtn.points[1][1], "BOTTOMLEFT")
		assertEqual(secBtn.points[1][4], 100)
		assertEqual(secBtn.points[1][5], 204)
		assertEqual(secBtn:GetWidth(), 400)
		assertEqual(secBtn:GetAttribute("type"), "macro")
		assertEqual(secBtn:GetAttribute("macrotext"), "/tar Jed")
		assertEqual(secBtn:GetAttribute("useOnKeyDown"), true)
		assertNotNil(overrides["ENTER"], "ENTER override bound")
		assertTrue(overrides["ENTER"].isPriority, "ENTER override is priority")
		assertEqual(overrides["ENTER"].buttonName, "OysterChatSecureSlashButton")
		assertEqual(overrides["ESCAPE"].buttonName, "OysterChatSecureSlashCancelButton")

		-- 2. PostClick dismisses prompt, clears macrotext, hides button, and clears overrides
		secBtn:GetScript("PostClick")(secBtn, "LeftButton", true)
		assertFalse(secBtn:IsShown(), "button hidden after PostClick")
		assertEqual(secBtn:GetAttribute("macrotext"), "", "macrotext cleared after PostClick")
		assertNil(overrides["ENTER"], "ENTER override cleared after PostClick")

		-- 3. Custom secure command via SecureCmdList fallback arms prompt; Escape button cancels it
		_G.SecureCmdList = { CUSTOMSEC = function() end }
		_G.SLASH_CUSTOMSEC1 = "/customsec"
		box:SetText("/customsec foo")
		onEnter(box)
		assertTrue(secBtn:IsShown(), "/customsec arms secure prompt")
		assertEqual(secBtn:GetAttribute("macrotext"), "/customsec foo")
		cancelBtn:GetScript("OnClick")(cancelBtn, "LeftButton", true)
		assertFalse(secBtn:IsShown(), "Escape cancel button hides prompt")
		assertNil(overrides["ENTER"], "Escape cancel clears overrides")
		_G.SLASH_CUSTOMSEC1 = nil

		-- 4. Combat during PostClick defers protected cleanup until OnCombatEnd
		box:SetText("/tar Hogger")
		onEnter(box)
		local clearsBeforeCombat = clearOverrideCount
		inCombat = true
		secBtn:GetScript("PostClick")(secBtn, "LeftButton", true)
		assertTrue(bar.pendingSecureSlashCleanup, "cleanup deferred during combat")
		assertEqual(clearOverrideCount, clearsBeforeCombat, "ClearOverrideBindings not called in combat")
		assertEqual(secBtn:GetAlpha(), 0, "button hidden visually via alpha=0 in combat")

		inCombat = false
		bar:OnCombatEnd()
		assertFalse(bar.pendingSecureSlashCleanup, "pending cleanup completed on OnCombatEnd")
		assertFalse(secBtn:IsShown(), "button hidden after combat ends")
		assertEqual(secBtn:GetAlpha(), 1, "alpha restored after combat cleanup")
		assertNil(overrides["ENTER"], "overrides cleared after combat ends")

		-- 5. Non-protected /who still forwards silently via ChatEdit_SendText
		box:SetText("/who Thrall")
		onEnter(box)
		assertEqual(#openedPrefills, 0, "/who does not open native chat")
		assertEqual(#sentTexts, 1, "/who executes via ChatEdit_SendText")
		assertEqual(sentTexts[1], "/who Thrall")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.ChatFrame1EditBox = savedChatFrame1EditBox
	_G.ChatFrame_OpenChat = savedOpenChat
	_G.ChatEdit_SendText = savedSendText
	_G.hash_SecureCmdList = savedHashSecure
	_G.SecureCmdList = savedSecureList
	_G.SLASH_CUSTOMSEC1 = savedSlashCustom
	_G.SetOverrideBindingClick = savedSetOverride
	_G.ClearOverrideBindings = savedClearOverride
	_G.GetBindingKey = savedGetBindingKey

	if not ok then
		error(err, 2)
	end
end)

runTest("UI/InputBar: InsertLink preserves typed message, cursor position, clears highlight, and recovers from external SetText", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedGetTime = _G.GetTime

	local nowTime = 200.0
	local function noop() end
	local function makeMockWidget()
		local scripts = {}
		local w = {
			shown = true,
			text = "",
			cursor = 0,
			highlightStart = 0,
			highlightEnd = 0,
			focused = false,
		}
		w.SetScript = function(_, ev, fn) scripts[ev] = fn end
		w.GetScript = function(_, ev) return scripts[ev] end
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetText = function(self, t)
			self.text = t
			if scripts["OnTextChanged"] then
				scripts["OnTextChanged"](self, false)
			end
		end
		w.GetText = function(self) return self.text end
		w.SetCursorPosition = function(self, pos) self.cursor = pos end
		w.GetCursorPosition = function(self) return self.cursor end
		w.HighlightText = function(self, s, e)
			self.highlightStart = s or 0
			self.highlightEnd = e or 0
		end
		w.SetFocus = function(self) self.focused = true end
		w.ClearFocus = function(self) self.focused = false end
		w.HasFocus = function(self) return self.focused end
		w.GetWidth = function() return 400 end
		w.GetHeight = function() return 24 end
		w.CreateTexture = function()
			return {
				Show = noop, Hide = noop, ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop,
				SetSize = noop, SetWidth = noop, SetHeight = noop, SetColorTexture = noop, SetTexture = noop,
				SetTexCoord = noop, SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
			}
		end
		w.CreateFontString = function()
			return {
				text = "", SetPoint = noop, ClearAllPoints = noop, SetJustifyH = noop, SetWordWrap = noop, SetTextColor = noop,
				SetText = function(s, t) s.text = t end, GetText = function(s) return s.text end, GetStringWidth = function() return 60 end,
				Show = noop, Hide = noop,
			}
		end
		setmetatable(w, {
			__index = function(_, k)
				if type(k) == "string" and (
					string.sub(k, 1, 3) == "Set"
					or string.sub(k, 1, 8) == "Register"
					or string.sub(k, 1, 6) == "Enable"
					or string.sub(k, 1, 5) == "Clear"
					or string.sub(k, 1, 4) == "Hook"
				) then
					return noop
				end
			end,
		})
		return w
	end

	_G.CreateFrame = function() return makeMockWidget() end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.GetTime = function() return nowTime end

	local ok, err = pcall(function()
		local testNs = {
			SlashParser = SlashParser,
			AutoComplete = AutoComplete,
			IsSecret = function() return false end,
		}
		loadfile("UI/InputBar.lua")("OysterChat", testNs)
		local bar = testNs.UI.InputBar:Create(makeMockWidget(), testNs)
		local box = bar.editBox
		local onTextChanged = box:GetScript("OnTextChanged")

		local itemLink = "|cff1eff00|Hitem:12345::::::::60:::::|h[Quest Item]|h|r"

		-- 1. Appending link at end of typed message preserves full prefix
		bar:Focus()
		local prefix = "Hey for the quest we need to pick up "
		box.text = prefix
		box.cursor = #prefix
		onTextChanged(box, true)
		assertTrue(bar:InsertLink(itemLink))
		assertEqual(box:GetText(), prefix .. itemLink, "link appended after typed message")
		assertEqual(box:GetCursorPosition(), #(prefix .. itemLink), "cursor placed right after inserted link")

		-- 2. Inserting link in middle of sentence respects cursor position
		nowTime = 201.0
		local midMsg = "Need  for quest"
		box.text = midMsg
		box.cursor = 5
		onTextChanged(box, true)
		assertTrue(bar:InsertLink(itemLink))
		assertEqual(box:GetText(), "Need " .. itemLink .. " for quest", "link spliced at cursor position")
		assertEqual(box:GetCursorPosition(), 5 + #itemLink)

		-- 3. Recovers full typed message if external handler clobbers editBox with plain name or empty string
		nowTime = 202.0
		box.text = prefix
		box.cursor = #prefix
		onTextChanged(box, true)
		box:SetText("Quest Item") -- external SetText (userInput = false)
		assertTrue(bar:InsertLink(itemLink))
		assertEqual(box:GetText(), prefix .. itemLink, "recovers typed text after external SetText(plainName)")

		nowTime = 203.0
		box.text = prefix
		box.cursor = #prefix
		onTextChanged(box, true)
		box:SetText("") -- external SetText("")
		assertTrue(bar:InsertLink(itemLink))
		assertEqual(box:GetText(), prefix .. itemLink, "recovers typed text after external SetText('')")

		-- 4. Avoids double-insert when Blizzard already spliced the link cleanly before hook runs
		nowTime = 204.0
		box.text = prefix
		box.cursor = #prefix
		onTextChanged(box, true)
		box:SetText(prefix .. itemLink)
		box:SetCursorPosition(#(prefix .. itemLink))
		assertTrue(bar:InsertLink(itemLink))
		assertEqual(box:GetText(), prefix .. itemLink, "does not duplicate already-inserted link")

		-- 5. Clears active HighlightText selection instead of replacing selected text
		nowTime = 205.0
		box.text = prefix
		box.cursor = #prefix
		onTextChanged(box, true)
		box:HighlightText(0, #prefix)
		assertTrue(bar:InsertLink(itemLink))
		assertEqual(box.highlightStart, 0, "highlight start cleared")
		assertEqual(box.highlightEnd, 0, "highlight end cleared")
		assertEqual(box:GetText(), prefix .. itemLink, "highlighted text not overwritten")

		-- 6. Typing badge shows visible character count (not raw link escape bytes)
		local expectedVisible = #(prefix .. "[Quest Item]")
		assertEqual(bar.typingBadge:GetText(), "[ " .. tostring(expectedVisible) .. " / 255 ]", "typing badge counts visible characters")

		-- 7. Unfocused editBox with existing draft appends link to end and re-focuses instead of overwriting
		nowTime = 206.0
		bar:SetEditBoxText("WTS ", 1)
		bar:ClearFocus()
		assertFalse(box:HasFocus(), "editBox unfocused before Shift+click")
		assertTrue(bar:InsertLink(itemLink), "InsertLink accepts link when unfocused with existing draft")
		assertEqual(box:GetText(), "WTS " .. itemLink, "link appended at end of unfocused draft")
		assertEqual(box:GetCursorPosition(), #("WTS " .. itemLink), "cursor placed at end after unfocused link append")
		assertTrue(box:HasFocus(), "editBox re-focused after unfocused link append")

		-- 8. Unfocused empty editBox still ignores default InsertLink (preserves bag stack split), while allowUnfocused=true inserts
		nowTime = 207.0
		bar:SetEditBoxText("", 0)
		bar:ClearFocus()
		assertFalse(bar:InsertLink(itemLink), "unfocused empty editBox ignores InsertLink")
		assertEqual(box:GetText(), "", "empty editBox stays empty")
		assertTrue(bar:InsertLink(itemLink, true), "allowUnfocused=true inserts link into empty editBox")
		assertEqual(box:GetText(), itemLink, "chat hyperlink Shift+click inserts into empty editBox")
		assertTrue(box:HasFocus(), "editBox focused after allowUnfocused insert")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.GetTime = savedGetTime

	if not ok then
		error(err, 2)
	end
end)

runTest("Init + Config + InputBar: autoCloseInputOnCombat defaults off, persists, and toggles OnCombatStart focus", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedDB = _G.OysterChatDB
	local savedSlashList = _G.SlashCmdList
	local savedChatInfo = _G.C_ChatInfo
	local savedSettings = _G.Settings
	local savedAddOns = _G.C_AddOns
	local savedGetTime = _G.GetTime
	local savedCTimer = _G.C_Timer

	local inCombat = false
	local eventFrame = nil
	local function noop() end

	local function makeMockWidget()
		local scripts = {}
		local hooks = {}
		local w = {
			shown = true,
			checked = false,
			text = "",
			focused = false,
			alpha = 1,
			mouseEnabled = true,
			cursorPos = 0,
			textColor = { 1, 1, 1 },
			verticalScroll = 0,
			verticalScrollRange = 120,
		}
		w.SetScript = function(self, ev, fn) scripts[ev] = fn end
		w.GetScript = function(self, ev) return scripts[ev] end
		w.HookScript = function(self, ev, fn)
			hooks[ev] = hooks[ev] or {}
			table.insert(hooks[ev], fn)
		end
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetChecked = function(self, v) self.checked = v and true or false end
		w.GetChecked = function(self) return self.checked end
		w.SetText = function(self, t) self.text = t or "" end
		w.GetText = function(self) return self.text end
		w.SetCursorPosition = function(self, p) self.cursorPos = p or 0 end
		w.SetTextColor = function(self, r, g, b) self.textColor = { r, g, b } end
		w.SetAlpha = function(self, a) self.alpha = a end
		w.EnableMouse = function(self, flag) self.mouseEnabled = flag and true or false end
		w.SetFocus = function(self)
			self.focused = true
			if scripts.OnEditFocusGained then
				scripts.OnEditFocusGained(self)
			end
		end
		w.ClearFocus = function(self)
			self.focused = false
			if scripts.OnEditFocusLost then
				scripts.OnEditFocusLost(self)
			end
		end
		w.HasFocus = function(self) return self.focused end
		w.GetWidth = function() return 500 end
		w.GetHeight = function() return 300 end
		w.GetScale = function() return 1 end
		w.GetEffectiveScale = function() return 1 end
		w.IsMouseOver = function() return false end
		w.GetVerticalScroll = function(self) return self.verticalScroll end
		w.SetVerticalScroll = function(self, v) self.verticalScroll = v end
		w.GetVerticalScrollRange = function(self) return self.verticalScrollRange end
		w.CreateTexture = function()
			return {
				Show = noop, Hide = noop, IsShown = function() return false end,
				ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop, SetSize = noop, SetWidth = noop, SetHeight = noop,
				SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop, SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
				CreateAnimationGroup = function()
					return {
						SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
						CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
					}
				end,
			}
		end
		w.CreateFontString = function()
			return {
				text = "", SetPoint = noop, ClearAllPoints = noop, SetJustifyH = noop, SetWordWrap = noop, SetTextColor = noop,
				SetText = function(s, t) s.text = t end, GetText = function(s) return s.text end, GetStringWidth = function() return 80 end,
				Show = noop, Hide = noop, IsShown = function() return true end,
			}
		end
		w.CreateAnimationGroup = function()
			return {
				playing = false,
				SetLooping = noop,
				IsPlaying = function(s) return s.playing end,
				Play = function(s) s.playing = true end,
				Stop = function(s) s.playing = false end,
				Finish = noop,
				SetScript = noop,
				CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
			}
		end
		setmetatable(w, {
			__index = function(_, k)
				if type(k) == "string" then
					return noop
				end
			end,
		})
		return w
	end

	_G.CreateFrame = function()
		local f = makeMockWidget()
		local origSetScript = f.SetScript
		f.SetScript = function(self, ev, fn)
			origSetScript(self, ev, fn)
			if ev == "OnEvent" then
				eventFrame = self
			end
		end
		return f
	end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return inCombat end
	_G.IsInGuild = function() return false end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.C_ChatInfo = {
		InChatMessagingLockdown = function() return false end,
	}
	_G.GetTime = function() return 100 end
	_G.C_Timer = { After = function(_, fn) fn() end }
	_G.C_AddOns = { GetAddOnMetadata = function() return "0.4.18" end }
	_G.Settings = {
		RegisterCanvasLayoutCategory = function(panel) return { GetID = function() return 99 end, panel = panel } end,
		RegisterAddOnCategory = noop,
		OpenToCategory = noop,
	}

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			ChannelOrganizer = ChannelOrganizer,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()

		-- 1. Defaults to false in DEFAULT_DB and SavedVariables
		assertFalse(testNs.DEFAULT_DB.profile.autoCloseInputOnCombat, "DEFAULT_DB disables autoCloseInputOnCombat by default")
		assertFalse(testNs.db.profile.autoCloseInputOnCombat, "SavedVariables profile initializes autoCloseInputOnCombat to false")
		assertFalse(testNs:IsAutoCloseInputOnCombat(), "IsAutoCloseInputOnCombat defaults to false")

		-- 2. Settings panel checkbox reflects default OFF and toggles setting
		local cb = testNs.Config.panelControls.autoCloseCombatCheck
		assertNotNil(cb, "Settings panel creates autoCloseCombatCheck")
		testNs.Config:RefreshPanel()
		assertFalse(cb:GetChecked(), "Settings checkbox starts unchecked")

		-- 3. Entering combat via PLAYER_REGEN_DISABLED keeps focus while OFF and highlights bar red
		testNs.inputBar:Focus("mid sentence")
		assertTrue(testNs.inputBar.editBox:HasFocus(), "input focused before combat")
		inCombat = true
		local onEvent = eventFrame:GetScript("OnEvent")
		onEvent(eventFrame, "PLAYER_REGEN_DISABLED")
		assertTrue(testNs.inputBar.editBox:HasFocus(), "PLAYER_REGEN_DISABLED keeps input focused when option is OFF")
		assertEqual(testNs.inputBar.editBox:GetText(), "mid sentence", "typed draft preserved")
		assertTrue(testNs.inputBar.focusOutline:IsShown(), "red focus outline shown on combat start")
		assertTrue(testNs.inputBar.focusOutline.pulseAnim:IsPlaying(), "combat focus outline pulses")
		assertEqual(testNs.inputBar.editBox.textColor[1], 1.0, "editBox text turns bright red")

		inCombat = false
		onEvent(eventFrame, "PLAYER_REGEN_ENABLED")

		-- 4. Checking the Settings checkbox enables opt-in auto-close and persists in SavedVariables
		cb:SetChecked(true)
		cb:GetScript("OnClick")(cb)
		assertTrue(testNs:IsAutoCloseInputOnCombat(), "clicking checkbox enables autoCloseInputOnCombat")
		assertTrue(_G.OysterChatDB.profile.autoCloseInputOnCombat, "autoCloseInputOnCombat persisted to SavedVariables")

		testNs.Config:RefreshPanel()
		assertTrue(cb:GetChecked(), "RefreshPanel keeps checkbox checked")

		inCombat = true
		onEvent(eventFrame, "PLAYER_REGEN_DISABLED")
		assertFalse(testNs.inputBar.editBox:HasFocus(), "PLAYER_REGEN_DISABLED blurs input when opt-in option is ON")
		assertEqual(testNs.inputBar.editBox:GetText(), "mid sentence", "draft still retained after opt-in blur")

		cb:SetChecked(false)
		cb:GetScript("OnClick")(cb)
		assertFalse(testNs:IsAutoCloseInputOnCombat(), "unchecking checkbox disables autoCloseInputOnCombat")
		assertFalse(_G.OysterChatDB.profile.autoCloseInputOnCombat, "disabled state persisted to SavedVariables")

		-- 5. Settings panel wraps options in a scrollable ScrollFrame and clamps mouse-wheel scroll
		local sf = testNs.Config.panelControls.scrollFrame
		local sc = testNs.Config.panelControls.scrollContent
		assertNotNil(sf, "Settings panel creates scrollFrame")
		assertNotNil(sc, "Settings panel creates scrollContent")
		local wheelFn = sf:GetScript("OnMouseWheel")
		assertNotNil(wheelFn, "Settings scrollFrame wires OnMouseWheel")
		wheelFn(sf, -1)
		assertEqual(sf:GetVerticalScroll(), 28, "scrolling down advances vertical scroll")
		wheelFn(sf, -10)
		assertEqual(sf:GetVerticalScroll(), 120, "scrolling down clamps to GetVerticalScrollRange")
		wheelFn(sf, 10)
		assertEqual(sf:GetVerticalScroll(), 0, "scrolling up clamps to 0")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.OysterChatDB = savedDB
	_G.SlashCmdList = savedSlashList
	_G.C_ChatInfo = savedChatInfo
	_G.Settings = savedSettings
	_G.C_AddOns = savedAddOns
	_G.GetTime = savedGetTime
	_G.C_Timer = savedCTimer

	if not ok then
		error(err, 2)
	end
end)

runTest("Sidebar + Init: middle-click toggles grouping collapse, dismisses DMs, and separates Ignore in DM menu", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedDB = _G.OysterChatDB
	local savedSlashList = _G.SlashCmdList
	local savedChatInfo = _G.C_ChatInfo
	local savedSettings = _G.Settings
	local savedAddOns = _G.C_AddOns
	local savedGetTime = _G.GetTime
	local savedCTimer = _G.C_Timer

	local function noop() end

	local function makeMockWidget()
		local scripts = {}
		local w = {
			shown = true,
			checked = false,
			text = "",
			focused = false,
			registeredClicks = {},
		}
		w.SetScript = function(self, ev, fn) scripts[ev] = fn end
		w.GetScript = function(self, ev) return scripts[ev] end
		w.RegisterForClicks = function(self, ...) self.registeredClicks = { ... } end
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetText = function(self, t) self.text = t or "" end
		w.GetText = function(self) return self.text end
		w.SetFocus = function(self) self.focused = true end
		w.ClearFocus = function(self) self.focused = false end
		w.HasFocus = function(self) return self.focused end
		w.GetWidth = function() return 500 end
		w.GetHeight = function() return 300 end
		w.GetScale = function() return 1 end
		w.GetEffectiveScale = function() return 1 end
		w.IsMouseOver = function() return false end
		w.GetVerticalScrollRange = function() return 0 end
		w.CreateTexture = function()
			return {
				Show = noop, Hide = noop, IsShown = function() return false end,
				ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop, SetSize = noop, SetWidth = noop, SetHeight = noop,
				SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop, SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
				CreateAnimationGroup = function()
					return {
						SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
						CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
					}
				end,
			}
		end
		w.CreateFontString = function()
			return {
				text = "", SetPoint = noop, ClearAllPoints = noop, SetJustifyH = noop, SetWordWrap = noop, SetTextColor = noop,
				SetText = function(s, t) s.text = t end, GetText = function(s) return s.text end, GetStringWidth = function() return 80 end,
				Show = noop, Hide = noop, IsShown = function() return true end,
			}
		end
		w.CreateAnimationGroup = function()
			return {
				SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
				CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
			}
		end
		setmetatable(w, {
			__index = function(_, k)
				if type(k) == "string" then
					return noop
				end
			end,
		})
		return w
	end

	_G.CreateFrame = function() return makeMockWidget() end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.C_ChatInfo = { InChatMessagingLockdown = function() return false end }
	_G.GetTime = function() return 100 end
	_G.C_Timer = { After = function(_, fn) fn() end }
	_G.C_AddOns = { GetAddOnMetadata = function() return "0.4.19" end }
	_G.Settings = {
		RegisterCanvasLayoutCategory = function(panel) return { GetID = function() return 99 end, panel = panel } end,
		RegisterAddOnCategory = noop,
		OpenToCategory = noop,
	}

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			ChannelOrganizer = ChannelOrganizer,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()

		local grp = testNs:SaveCustomGroup(nil, "Raids", { GUILD = true, PARTY_RAID = true })

		local function hasClick(clicks, target)
			for _, c in ipairs(clicks or {}) do
				if c == target then
					return true
				end
			end
			return false
		end

		local function findChannelRow(channelId)
			for _, row in ipairs(testNs.sidebar.channelRows or {}) do
				if row:IsShown() and row.channelId == channelId then
					return row
				end
			end
			return nil
		end

		-- 1. Grouping rows register MiddleButtonUp and toggle collapse/expand on MiddleButton
		local homeRow = findChannelRow("HOME")
		local groupRow = findChannelRow(grp.id)
		local guildRow = findChannelRow("GUILD")
		assertNotNil(homeRow, "HOME row exists")
		assertNotNil(groupRow, "custom GROUP row exists")
		assertNotNil(guildRow, "GUILD static row exists")
		assertTrue(hasClick(homeRow.registeredClicks, "MiddleButtonUp"), "channel rows register MiddleButtonUp")

		assertFalse(testNs:IsGroupCollapsed("HOME"), "HOME starts expanded")
		homeRow:GetScript("OnClick")(homeRow, "MiddleButton")
		assertTrue(testNs:IsGroupCollapsed("HOME"), "middle-clicking HOME collapses it")
		homeRow:GetScript("OnClick")(homeRow, "MiddleButton")
		assertFalse(testNs:IsGroupCollapsed("HOME"), "middle-clicking HOME again expands it")

		assertFalse(testNs:IsGroupCollapsed(grp.id), "custom group starts expanded")
		groupRow:GetScript("OnClick")(groupRow, "MiddleButton")
		assertTrue(testNs:IsGroupCollapsed(grp.id), "middle-clicking custom group collapses it")
		groupRow:GetScript("OnClick")(groupRow, "MiddleButton")
		assertFalse(testNs:IsGroupCollapsed(grp.id), "middle-clicking custom group again expands it")

		-- Middle-clicking a non-grouping channel row is a no-op (does not switch selectedView)
		testNs:SelectChannel("HOME")
		guildRow:GetScript("OnClick")(guildRow, "MiddleButton")
		assertEqual(testNs.selectedView, "HOME", "middle-clicking static channel does not switch view")

		-- 2. DM rows register MiddleButtonUp and dismiss conversations on MiddleButton
		testNs.sidebar:EnsureDM("WHISPER:Alice", "Alice", false, nil, 100)
		testNs.sidebar:EnsureDM("BN:42", "Bob", true, 42, 101)

		-- 3. Whisper DM context menu places a separator between Dismiss Conversation and Ignore
		local whisperMenu = testNs:BuildDMContextMenuItems("WHISPER:Alice")
		local dismissIdx, ignoreIdx
		for i, item in ipairs(whisperMenu) do
			if item.text == "Dismiss Conversation" then dismissIdx = i end
			if item.text == "Ignore Alice" then ignoreIdx = i end
		end
		assertNotNil(dismissIdx, "whisper menu includes Dismiss Conversation")
		assertNotNil(ignoreIdx, "whisper menu includes Ignore Alice")
		assertEqual(ignoreIdx, dismissIdx + 2, "one separator sits between Dismiss Conversation and Ignore")
		assertTrue(whisperMenu[dismissIdx + 1].isSeparator == true, "item between Dismiss and Ignore is a separator")

		local bnetMenu = testNs:BuildDMContextMenuItems("BN:42")
		assertFalse(bnetMenu[#bnetMenu].isSeparator == true, "BNet DM menu does not end with a trailing separator")

		local function findDMRow(channelId)
			for _, row in ipairs(testNs.sidebar.dmRows or {}) do
				if row:IsShown() and row.channelId == channelId then
					return row
				end
			end
			return nil
		end

		local aliceRow = findDMRow("WHISPER:Alice")
		assertNotNil(aliceRow, "whisper DM row exists")
		assertTrue(hasClick(aliceRow.registeredClicks, "MiddleButtonUp"), "DM rows register MiddleButtonUp")
		aliceRow:GetScript("OnClick")(aliceRow, "MiddleButton")
		assertNil(testNs.sidebar:GetDMInfo("WHISPER:Alice"), "middle-clicking whisper DM dismisses it")

		local bobRow = findDMRow("BN:42")
		assertNotNil(bobRow, "BNet DM row exists")
		bobRow:GetScript("OnClick")(bobRow, "MiddleButton")
		assertNil(testNs.sidebar:GetDMInfo("BN:42"), "middle-clicking BNet DM dismisses it")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.OysterChatDB = savedDB
	_G.SlashCmdList = savedSlashList
	_G.C_ChatInfo = savedChatInfo
	_G.Settings = savedSettings
	_G.C_AddOns = savedAddOns
	_G.GetTime = savedGetTime
	_G.C_Timer = savedCTimer

	if not ok then
		error(err, 2)
	end
end)

runTest("Init + Config: raid target icons ({skull}, {moon}, {rt1}-{rt8}) and toggleable WoW icon easter eggs", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedDB = _G.OysterChatDB
	local savedSlashList = _G.SlashCmdList
	local savedChatInfo = _G.C_ChatInfo
	local savedSettings = _G.Settings
	local savedAddOns = _G.C_AddOns
	local savedGetTime = _G.GetTime
	local savedCTimer = _G.C_Timer

	local secretObj = {}
	local function noop() end

	local function makeMockWidget()
		local scripts = {}
		local w = {
			shown = true,
			checked = false,
			text = "",
			focused = false,
		}
		w.SetScript = function(self, ev, fn) scripts[ev] = fn end
		w.GetScript = function(self, ev) return scripts[ev] end
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetChecked = function(self, v) self.checked = v and true or false end
		w.GetChecked = function(self) return self.checked end
		w.SetText = function(self, t) self.text = t or "" end
		w.GetText = function(self) return self.text end
		w.SetFocus = function(self) self.focused = true end
		w.ClearFocus = function(self) self.focused = false end
		w.HasFocus = function(self) return self.focused end
		w.GetWidth = function() return 500 end
		w.GetHeight = function() return 300 end
		w.GetScale = function() return 1 end
		w.GetEffectiveScale = function() return 1 end
		w.IsMouseOver = function() return false end
		w.GetVerticalScrollRange = function() return 0 end
		w.CreateTexture = function()
			return {
				Show = noop, Hide = noop, IsShown = function() return false end,
				ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop, SetSize = noop, SetWidth = noop, SetHeight = noop,
				SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop, SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
				CreateAnimationGroup = function()
					return {
						SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
						CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
					}
				end,
			}
		end
		w.CreateFontString = function()
			return {
				text = "", SetPoint = noop, ClearAllPoints = noop, SetJustifyH = noop, SetWordWrap = noop, SetTextColor = noop,
				SetText = function(s, t) s.text = t end, GetText = function(s) return s.text end, GetStringWidth = function() return 80 end,
				Show = noop, Hide = noop, IsShown = function() return true end,
			}
		end
		w.CreateAnimationGroup = function()
			return {
				SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
				CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
			}
		end
		setmetatable(w, {
			__index = function(_, k)
				if type(k) == "string" then
					return noop
				end
			end,
		})
		return w
	end

	_G.CreateFrame = function() return makeMockWidget() end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return false end
	_G.issecretvalue = function(v) return v == secretObj end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.C_ChatInfo = { InChatMessagingLockdown = function() return false end }
	_G.GetTime = function() return 100 end
	_G.C_Timer = { After = function(_, fn) fn() end }
	_G.C_AddOns = { GetAddOnMetadata = function() return "0.4.20" end }
	_G.Settings = {
		RegisterCanvasLayoutCategory = function(panel) return { GetID = function() return 99 end, panel = panel } end,
		RegisterAddOnCategory = noop,
		OpenToCategory = noop,
	}

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			ChannelOrganizer = ChannelOrganizer,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()

		-- 1. Default ON in DEFAULT_DB, SavedVariables, and Settings checkbox
		assertTrue(testNs.DEFAULT_DB.profile.chatIconEasterEggs, "DEFAULT_DB enables chatIconEasterEggs by default")
		assertTrue(testNs:IsChatIconEasterEggsEnabled(), "IsChatIconEasterEggsEnabled defaults to true")
		local cb = testNs.Config.panelControls.chatEasterEggsCheck
		assertNotNil(cb, "Settings panel creates chatEasterEggsCheck")
		testNs.Config:RefreshPanel()
		assertTrue(cb:GetChecked(), "Settings checkbox starts checked")

		-- 2. Raid target icons convert cleanly
		local raidOut = testNs.ReplaceChatIcons("Kill {SKULL} then {moon}, cc {rt1} {coin} {x}", true)
		assertTrue(string.find(raidOut, "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:0|t", 1, true) ~= nil, "{SKULL} converts to raid icon 8")
		assertTrue(string.find(raidOut, "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_5:0|t", 1, true) ~= nil, "{moon} converts to raid icon 5")
		assertTrue(string.find(raidOut, "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t", 1, true) ~= nil, "{rt1} converts to raid icon 1")
		assertTrue(string.find(raidOut, "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_2:0|t", 1, true) ~= nil, "{coin} converts to raid icon 2")
		assertTrue(string.find(raidOut, "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_7:0|t", 1, true) ~= nil, "{x} converts to raid icon 7")

		-- 3. Easter egg {brace} tags and bare-word triggers work when enabled
		local braceOut = testNs.ReplaceChatIcons("LF {tank} {healer} {dps} {oyster} {murloc} {thunderfury} {blizzard} {blizz} {wow} {unknown}", true)
		assertTrue(string.find(braceOut, "INV_Shield_06:0:0:0:0:64:64:4:60:4:60|t", 1, true) ~= nil, "{tank} renders shield icon")
		assertTrue(string.find(braceOut, "Spell_Holy_FlashHeal:0:0:0:0:64:64:4:60:4:60|t", 1, true) ~= nil, "{healer} renders heal icon")
		assertTrue(string.find(braceOut, "Ability_DualWield:0:0:0:0:64:64:4:60:4:60|t", 1, true) ~= nil, "{dps} renders dps icon")
		assertTrue(string.find(braceOut, "INV_Misc_Shell_03:0:0:0:0:64:64:4:60:4:60|t", 1, true) ~= nil, "{oyster} renders shell icon")
		assertTrue(string.find(braceOut, "INV_Misc_MonsterHead_02:0:0:0:0:64:64:4:60:4:60|t", 1, true) ~= nil, "{murloc} renders murloc icon")
		assertTrue(string.find(braceOut, "INV_Sword_39:0:0:0:0:64:64:4:60:4:60|t", 1, true) ~= nil, "{thunderfury} renders sword icon")
		assertTrue(string.find(braceOut, "|TInterface\\ChatFrame\\UI-ChatIcon-Blizz:12:22|t |TInterface\\ChatFrame\\UI-ChatIcon-Blizz:12:22|t", 1, true) ~= nil, "{blizzard} and {blizz} render wide Blizzard chat badge")
		assertTrue(string.find(braceOut, "Interface\\Icons\\Temp:0:0:0:0:64:64:4:60:4:60|t", 1, true) ~= nil, "{wow} renders WoW W icon")
		assertTrue(string.find(braceOut, "INV_Misc_QuestionMark:0:0:0:0:64:64:4:60:4:60|t", 1, true) ~= nil, "{unknown} renders question mark icon")

		local wordOut = testNs.ReplaceChatIcons("mrglglgl! Love OysterChat and Leeroy + Thunderfury", true)
		assertFalse(string.find(wordOut, "mrglglgl", 1, true) ~= nil, "mrglglgl replaced by murloc icon")
		assertTrue(string.find(wordOut, "INV_Misc_MonsterHead_02", 1, true) ~= nil, "mrglglgl produces murloc icon")
		assertTrue(string.find(wordOut, "OysterChat |TInterface\\Icons\\INV_Misc_Shell_03", 1, true) ~= nil, "OysterChat appends shell icon")
		assertTrue(string.find(wordOut, "Leeroy |TInterface\\Icons\\INV_Misc_Food_04", 1, true) ~= nil, "Leeroy appends chicken icon")
		assertTrue(string.find(wordOut, "Thunderfury |TInterface\\Icons\\INV_Sword_39", 1, true) ~= nil, "Thunderfury appends sword icon")

		-- 4. Word boundaries, unknown tags, hyperlinks, and secrets are untouched
		local safeOut = testNs.ReplaceChatIcons("notmrglglglx thunderfuryish {oysterchat} |Hitem:19019|h[Thunderfury, Blessed Blade of the Windseeker]|h |Hitem:1|h[{skull}]|h", true)
		assertTrue(string.find(safeOut, "notmrglglglx", 1, true) ~= nil, "partial word mrglglgl not matched")
		assertTrue(string.find(safeOut, "thunderfuryish", 1, true) ~= nil, "partial word thunderfury not matched")
		assertTrue(string.find(safeOut, "{oysterchat}", 1, true) ~= nil, "unknown brace tag preserved")
		assertTrue(string.find(safeOut, "|Hitem:19019|h[Thunderfury, Blessed Blade of the Windseeker]|h", 1, true) ~= nil, "item hyperlink with Thunderfury left intact")
		assertTrue(string.find(safeOut, "|Hitem:1|h[{skull}]|h", 1, true) ~= nil, "hyperlink containing {skull} left intact")
		assertEqual(testNs.ReplaceChatIcons(secretObj, true), secretObj, "secret value returned untouched")

		-- 5. Unchecking Settings checkbox disables easter eggs while keeping raid icons working in FormatEntry
		local formattedOn = testNs.FormatEntry({
			event = "CHAT_MSG_YELL",
			author = "Mage Dabs",
			text = "WTS {moon} water {oyster} mrglglgl",
			ts = 100,
		})
		assertTrue(string.find(formattedOn, "UI-RaidTargetingIcon_5:0|t", 1, true) ~= nil, "FormatEntry renders {moon} when easter eggs ON")
		assertTrue(string.find(formattedOn, "INV_Misc_Shell_03", 1, true) ~= nil, "FormatEntry renders {oyster} when easter eggs ON")
		assertTrue(string.find(formattedOn, "INV_Misc_MonsterHead_02", 1, true) ~= nil, "FormatEntry renders mrglglgl when easter eggs ON")

		cb:SetChecked(false)
		cb:GetScript("OnClick")(cb)
		assertFalse(testNs:IsChatIconEasterEggsEnabled(), "unchecking disables chatIconEasterEggs")
		assertFalse(_G.OysterChatDB.profile.chatIconEasterEggs, "disabled state persisted in SavedVariables")

		local formattedOff = testNs.FormatEntry({
			event = "CHAT_MSG_YELL",
			author = "Mage Dabs",
			text = "WTS {moon} water {oyster} mrglglgl",
			ts = 100,
		})
		assertTrue(string.find(formattedOff, "UI-RaidTargetingIcon_5:0|t", 1, true) ~= nil, "FormatEntry still renders {moon} when easter eggs OFF")
		assertTrue(string.find(formattedOff, "{oyster}", 1, true) ~= nil, "FormatEntry leaves {oyster} as plain text when OFF")
		assertTrue(string.find(formattedOff, "mrglglgl", 1, true) ~= nil, "FormatEntry leaves mrglglgl as plain text when OFF")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.OysterChatDB = savedDB
	_G.SlashCmdList = savedSlashList
	_G.C_ChatInfo = savedChatInfo
	_G.Settings = savedSettings
	_G.C_AddOns = savedAddOns
	_G.GetTime = savedGetTime
	_G.C_Timer = savedCTimer

	if not ok then
		error(err, 2)
	end
end)

runTest("Router + Init: CHAT_MSG_COMMUNITIES_CHANNEL routes to community channel & Home with friendly club name", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedDB = _G.OysterChatDB
	local savedSlashList = _G.SlashCmdList
	local savedChatInfo = _G.C_ChatInfo
	local savedSettings = _G.Settings
	local savedAddOns = _G.C_AddOns
	local savedGetTime = _G.GetTime
	local savedCTimer = _G.C_Timer
	local savedGetChannelList = _G.GetChannelList
	local savedClub = _G.C_Club

	local function noop() end

	local function makeMockWidget()
		local scripts = {}
		local w = { shown = true, checked = false, text = "", focused = false, messages = {} }
		w.SetScript = function(self, ev, fn) scripts[ev] = fn end
		w.GetScript = function(self, ev) return scripts[ev] end
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetText = function(self, t) self.text = t or "" end
		w.GetText = function(self) return self.text end
		w.AddMessage = function(self, msg) table.insert(self.messages, msg) end
		w.Clear = function(self) self.messages = {} end
		w.HasFocus = function(self) return self.focused end
		w.GetWidth = function() return 500 end
		w.GetHeight = function() return 300 end
		w.GetScale = function() return 1 end
		w.GetEffectiveScale = function() return 1 end
		w.IsMouseOver = function() return false end
		w.GetVerticalScrollRange = function() return 0 end
		w.CreateTexture = function()
			return {
				Show = noop, Hide = noop, IsShown = function() return false end,
				ClearAllPoints = noop, SetAllPoints = noop, SetPoint = noop, SetSize = noop, SetWidth = noop, SetHeight = noop,
				SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop, SetBlendMode = noop, SetVertexColor = noop, SetDesaturated = noop,
				CreateAnimationGroup = function()
					return {
						SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
						CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
					}
				end,
			}
		end
		w.CreateFontString = function()
			return {
				text = "", SetPoint = noop, ClearAllPoints = noop, SetJustifyH = noop, SetWordWrap = noop, SetTextColor = noop,
				SetText = function(s, t) s.text = t end, GetText = function(s) return s.text end, GetStringWidth = function() return 80 end,
				Show = noop, Hide = noop, IsShown = function() return true end,
			}
		end
		w.CreateAnimationGroup = function()
			return {
				SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
				CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
			}
		end
		setmetatable(w, {
			__index = function(_, k)
				if type(k) == "string" then
					return noop
				end
			end,
		})
		return w
	end

	_G.CreateFrame = function() return makeMockWidget() end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return false end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.C_ChatInfo = { InChatMessagingLockdown = function() return false end }
	_G.GetTime = function() return 100 end
	_G.C_Timer = { After = function(_, fn) fn() end }
	_G.C_AddOns = { GetAddOnMetadata = function() return "0.4.22" end }
	_G.Settings = {
		RegisterCanvasLayoutCategory = function(panel) return { GetID = function() return 99 end, panel = panel } end,
		RegisterAddOnCategory = noop,
		OpenToCategory = noop,
	}
	_G.GetChannelList = function()
		return 7, "Community:505952661:1", false
	end
	_G.C_Club = {
		GetClubInfo = function(clubId)
			if clubId == 505952661 then
				return { name = "Wzrd Rock", shortName = "Wzrd Rock" }
			end
		end,
		GetStreamInfo = function(clubId, streamId)
			if clubId == 505952661 and streamId == 1 then
				return { name = "General" }
			end
		end,
	}

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			ChannelOrganizer = ChannelOrganizer,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:RefreshJoinedChannels()

		-- 1. Friendly name resolved for Community:505952661:1
		assertEqual(testNs.ResolveCommunityChannelName("Community:505952661:1"), "Wzrd Rock - General")
		assertEqual(testNs.joinedChannelsByIndex[7].name, "Wzrd Rock - General", "joined channel uses friendly community name")
		local commId = testNs.joinedChannelsByIndex[7].channelId
		assertEqual(commId, "CUSTOM:community:505952661:1")

		-- 2. CHAT_MSG_COMMUNITIES_CHANNEL routes to both community channel and Home (active view)
		testNs:HandleChatEvent("CHAT_MSG_COMMUNITIES_CHANNEL", "Test community message", "Pulleda Hammy", "", "7. Community:505952661:1", "", "", 0, 7, "Community:505952661:1", 0, 1)
		local commHist = testNs.history:Get(commId)
		assertEqual(#commHist, 1, "community channel recorded message")
		assertEqual(commHist[1].text, "Test community message")

		-- 3. Active Home view renders the community message with friendly tag [Wzrd Rock - General]
		local homeMsgs = testNs.messagePane.scrollFrame.messages
		assertEqual(#homeMsgs, 1, "Home view rendered community message")
		assertTrue(string.find(homeMsgs[1], "Test community message", 1, true) ~= nil, "Home view shows message text")
		assertTrue(string.find(homeMsgs[1], "[Wzrd Rock - General]", 1, true) ~= nil, "formatted tag shows friendly community name")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.OysterChatDB = savedDB
	_G.SlashCmdList = savedSlashList
	_G.C_ChatInfo = savedChatInfo
	_G.Settings = savedSettings
	_G.C_AddOns = savedAddOns
	_G.GetTime = savedGetTime
	_G.C_Timer = savedCTimer
	_G.GetChannelList = savedGetChannelList
	_G.C_Club = savedClub

	if not ok then
		error(err, 2)
	end
end)
runTest("Init + C_CombatLog: enables filtered combat log events, bidirectionally dedupes ChatFrame2->EVENT, and guards non-RGB args", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedTime = _G.time
	local savedDate = _G.date
	local savedGetTime = _G.GetTime
	local savedDB = _G.OysterChatDB
	local savedHookSecure = _G.hooksecurefunc
	local savedChatFrame2 = _G.ChatFrame2
	local savedSlashList = _G.SlashCmdList
	local savedCCombatLog = _G.C_CombatLog
	local savedBCLFilters = _G.Blizzard_CombatLog_Filters

	local combatScroll
	local eventFrames = {}
	local curTime = 100.0
	local secretText = { __secret = "clm_secret_line" }
	local filteredEventsEnabled = false
	local setFilteredCalls = 0
	local appliedFilters = {}

	local function makeWidget(wType, name)
		local scripts = {}
		local obj = {
			_name = name,
			_type = wType,
			shown = true,
			focused = false,
			text = "",
			messages = {},
		}
		local function noop() return obj end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetMinResize", "SetResizeBounds",
			"SetPoint", "ClearAllPoints", "SetAllPoints", "SetBackdrop", "SetBackdropColor",
			"SetBackdropBorderColor", "SetMovable", "SetResizable", "SetClampedToScreen",
			"EnableMouse", "EnableMouseWheel", "RegisterForDrag", "SetFrameStrata",
			"SetFrameLevel", "SetAlpha", "SetIgnoreParentAlpha", "SetTextColor", "SetFontObject",
			"SetJustifyH", "SetWordWrap", "SetNonSpaceWrap", "SetJustifyV", "SetMaxLines",
			"SetFading", "SetInsertMode", "SetIndentedWordWrap", "SetHyperlinksEnabled",
			"SetColorTexture", "SetTexture", "SetTexCoord", "SetBlendMode", "SetVertexColor",
			"SetDesaturated", "SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
			"SetScrollChild", "SetVerticalScroll", "SetAutoFocus", "SetHistoryLines",
			"SetMaxLetters", "SetCountInvisibleLetters", "SetAltArrowKeyMode", "SetCursorPosition",
			"AddHistoryLine", "ScrollUp", "ScrollDown", "ScrollToBottom", "StartMoving",
			"StopMovingOrSizing", "StartSizing", "SetToplevel", "RegisterForClicks", "UnregisterEvent",
		}) do
			obj[m] = noop
		end
		obj.IsMouseOver = function() return false end
		obj.GetVerticalScrollRange = function() return 0 end
		obj.SetShown = function(_, v) obj.shown = v and true or false end
		obj.Show = function() obj.shown = true end
		obj.Hide = function() obj.shown = false end
		obj.IsShown = function() return obj.shown end
		obj.SetFocus = function() obj.focused = true end
		obj.ClearFocus = function() obj.focused = false end
		obj.HasFocus = function() return obj.focused end
		obj.SetScript = function(_, k, fn) scripts[k] = fn end
		obj.GetScript = function(_, k) return scripts[k] end
		obj.HookScript = function() end
		obj.RegisterEvent = function(self, ev)
			self._events = self._events or {}
			self._events[ev] = true
		end
		obj.GetText = function() return obj.text end
		obj.SetText = function(_, t) obj.text = t end
		obj.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
		obj.GetWidth = function() return 500 end
		obj.GetHeight = function() return 300 end
		obj.GetLeft = function() return 100 end
		obj.GetTop = function() return 300 end
		obj.GetBottom = function() return 80 end
		obj.GetRight = function() return 460 end
		obj.GetScale = function() return 1 end
		obj.GetEffectiveScale = function() return 1 end
		obj.AddMessage = function(_, msg, r, g, b)
			table.insert(obj.messages, { msg = msg, r = r, g = g, b = b })
		end
		obj.Clear = function()
			for i = #obj.messages, 1, -1 do
				obj.messages[i] = nil
			end
		end
		obj.CreateAnimationGroup = function()
			return {
				SetLooping = function() end,
				IsPlaying = function() return false end,
				Play = function() end,
				Stop = function() end,
				Finish = function() end,
				SetScript = function() end,
				CreateAnimation = function()
					return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
				end,
			}
		end
		obj.CreateTexture = function() return makeWidget("Texture") end
		obj.CreateFontString = function()
			local fs = makeWidget("FontString")
			fs.GetStringWidth = function() return 60 end
			return fs
		end
		return obj
	end

	_G.UIParent = makeWidget("Frame", "UIParent")
	_G.ChatFontNormal = {}
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return false end
	_G.issecretvalue = function(v) return v == secretText end
	_G.time = function() return 1700000000 end
	_G.date = function() return "22:48:17" end
	_G.GetTime = function() return curTime end
	_G.OysterChatDB = {
		history = {
			GUILD = {
				{ ts = 1700000001, author = "LiveGuy", text = "kept", event = "CHAT_MSG_GUILD" },
				{ ts = 1700000002, author = "OldClub", text = "Unknown", event = "CHAT_MSG_GUILD", clubMsgKey = "503:1:1:1" },
			},
		},
	}
	_G.SlashCmdList = {}
	_G.Blizzard_CombatLog_Filters = {
		currentFilter = 2,
		filters = {
			{
				name = "My actions",
				colors = { defaults = { spell = { r = 1, g = 1, b = 1 } } },
				settings = { fullText = true },
				filters = {
					{ sourceFlags = { [1] = true }, eventList = { SWING_DAMAGE = true } },
					{ destFlags = { [1] = true }, eventList = { SPELL_DAMAGE = true } },
				},
			},
			{
				name = "What happened to me?",
				colors = { defaults = { spell = { r = 1, g = 0.8, b = 0.2 } } },
				settings = { fullText = true },
				filters = {
					{ sourceFlags = { [2] = true }, eventList = { SWING_DAMAGE = true } },
					{ destFlags = { [2] = true }, eventList = { SPELL_HEAL = true } },
				},
			},
		},
	}
	_G.C_CombatLog = {
		AreFilteredEventsEnabled = function()
			return filteredEventsEnabled
		end,
		SetFilteredEventsEnabled = function(flag)
			setFilteredCalls = setFilteredCalls + 1
			filteredEventsEnabled = flag and true or false
		end,
		ApplyFilterSettings = function(filterTbl)
			table.insert(appliedFilters, filterTbl)
		end,
	}
	_G.hooksecurefunc = function(tbl, method, fn)
		if type(tbl) == "table" and type(tbl[method]) == "function" then
			local orig = tbl[method]
			tbl[method] = function(...)
				local res = orig(...)
				fn(...)
				return res
			end
		end
	end
	local chatFrame2 = {
		AddMessage = function() end,
	}
	_G.ChatFrame2 = chatFrame2
	_G.CreateFrame = function(frameType, name)
		local w = makeWidget(frameType, name)
		if name == "OysterChatCombatMessageFrame" then
			combatScroll = w
		end
		if frameType == "Frame" and not name then
			table.insert(eventFrames, w)
		end
		return w
	end

	local ok, err = pcall(function()
		local testNs = { UI = {} }
		for _, path in ipairs({
			"Core/History.lua",
			"Core/Router.lua",
			"Core/SlashParser.lua",
			"Core/KeywordMatcher.lua",
			"Core/AutoComplete.lua",
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		local initEventFrame
		for _, f in ipairs(eventFrames) do
			if f._events and f._events["COMBAT_LOG_MESSAGE"] then
				initEventFrame = f
				break
			end
		end
		assertNotNil(initEventFrame, "eventFrame registers COMBAT_LOG_MESSAGE")
		local onEvent = initEventFrame:GetScript("OnEvent")

		-- 1. InitializeUI enables C_CombatLog filtered events, and NEVER calls C_CombatLog.ApplyFilterSettings (zero taint in Blizzard_CombatLogProcessor)
		assertTrue(filteredEventsEnabled, "InitializeUI enables C_CombatLog filtered events")
		assertEqual(setFilteredCalls, 1, "SetFilteredEventsEnabled called once while disabled")
		assertEqual(#appliedFilters, 0, "never calls C_CombatLog.ApplyFilterSettings directly (would taint Blizzard_CombatLogProcessor)")

		onEvent(initEventFrame, "PLAYER_ENTERING_WORLD")
		assertEqual(setFilteredCalls, 1, "no redundant SetFilteredEventsEnabled call when already enabled")
		assertEqual(#appliedFilters, 0, "PLAYER_ENTERING_WORLD never calls ApplyFilterSettings")

		-- Re-enables automatically if Blizzard turns it off on zone change, combat drawer open, or combat end
		filteredEventsEnabled = false
		onEvent(initEventFrame, "ZONE_CHANGED_NEW_AREA")
		assertTrue(filteredEventsEnabled, "ZONE_CHANGED_NEW_AREA re-enables filtered combat log events")
		assertEqual(setFilteredCalls, 2)
		assertEqual(#appliedFilters, 0, "ZONE_CHANGED_NEW_AREA never calls ApplyFilterSettings")

		filteredEventsEnabled = false
		testNs:SetCombatDrawerOpen(true)
		assertTrue(filteredEventsEnabled, "SetCombatDrawerOpen(true) re-enables filtered combat log events")
		assertEqual(setFilteredCalls, 3)

		filteredEventsEnabled = false
		onEvent(initEventFrame, "PLAYER_REGEN_ENABLED")
		assertTrue(filteredEventsEnabled, "PLAYER_REGEN_ENABLED re-enables filtered combat log events")
		assertEqual(setFilteredCalls, 4)

		-- 2. Live WoW 12.x ordering: ChatFrame2:AddMessage fires BEFORE COMBAT_LOG_MESSAGE
		--    Must keep ChatFrame2's exact color, suppress duplicate EVENT line, AND activate combatLogEventActive to suppress UNIT_COMBAT
		curTime = 110.0
		chatFrame2:AddMessage("Greater Plainstrider Melee hit You 11 Physical.", 1.0, 0.2, 0.2)
		onEvent(initEventFrame, "COMBAT_LOG_MESSAGE", "Greater Plainstrider Melee hit You 11 Physical.", 2)
		onEvent(initEventFrame, "UNIT_COMBAT", "player", "WOUND", nil, 11, 1)

		assertEqual(#testNs.combatLogEntries, 1, "ChatFrame2 -> COMBAT_LOG_MESSAGE -> UNIT_COMBAT produces single full line")
		assertEqual(testNs.combatLogEntries[1].text, "Greater Plainstrider Melee hit You 11 Physical.")
		assertEqual(testNs.combatLogEntries[1].color.r, 1.0)
		assertEqual(testNs.combatLogEntries[1].color.g, 0.2, "preserves Blizzard ChatFrame2 color")
		assertEqual(testNs.combatLogEntries[1].color.b, 0.2)
		assertTrue(testNs.combatLogEventActive, "COMBAT_LOG_MESSAGE marks stream active even when deduped against ChatFrame2")

		-- 3. Identical back-to-back hits in the same tick (e.g., dual-wield) are BOTH recorded once each
		curTime = 111.0
		chatFrame2:AddMessage("Greater Plainstrider Melee hit You 11 Physical.", 1.0, 0.2, 0.2)
		chatFrame2:AddMessage("Greater Plainstrider Melee hit You 11 Physical.", 1.0, 0.2, 0.2)
		onEvent(initEventFrame, "COMBAT_LOG_MESSAGE", "Greater Plainstrider Melee hit You 11 Physical.", 2)
		onEvent(initEventFrame, "COMBAT_LOG_MESSAGE", "Greater Plainstrider Melee hit You 11 Physical.", 2)
		assertEqual(#testNs.combatLogEntries, 3, "both distinct same-tick identical hits kept without dropping second hit")

		-- 4. Reverse secret dedupe (ChatFrame2 secret before EVENT secret on same tick)
		curTime = 112.0
		chatFrame2:AddMessage(secretText, 1.0, 0.4, 0.4)
		onEvent(initEventFrame, "COMBAT_LOG_MESSAGE", secretText, 2)
		assertEqual(#testNs.combatLogEntries, 4, "reverse ChatFrame2 -> EVENT secret line deduplicated")
		assertEqual(testNs.combatLogEntries[4].color.g, 0.4)

		-- 5. Standalone COMBAT_LOG_MESSAGE with non-RGB numeric arg2 (e.g. messageType/order) defaults cleanly to white
		curTime = 113.0
		onEvent(initEventFrame, "COMBAT_LOG_MESSAGE", "Your devouring Plague healed You 16 shadow.", 3)
		assertEqual(#testNs.combatLogEntries, 5, "standalone COMBAT_LOG_MESSAGE recorded")
		assertEqual(testNs.combatLogEntries[5].color.r, 1, "non-RGB arg2 does not corrupt red channel")
		assertEqual(testNs.combatLogEntries[5].color.g, 1)
		assertEqual(testNs.combatLogEntries[5].color.b, 1)

		-- 6. Real WoW Forever phrasing filters properly under TO_ME and MY_ACTIONS (including "You parried")
		curTime = 114.0
		chatFrame2:AddMessage("You parried Greater Plainstrider.", 0.8, 0.8, 0.6)
		chatFrame2:AddMessage("Your Mind Blast hit Greater Plainstrider 145 Shadow.", 1.0, 0.9, 0.3)

		testNs:SelectCombatLogFilter("TO_ME")
		local sawHitToMe, sawSelfHealToMe, sawParryToMe, sawMindBlastToMe = false, false, false, false
		for _, m in ipairs(combatScroll.messages) do
			if m.msg == "Greater Plainstrider Melee hit You 11 Physical." then sawHitToMe = true end
			if m.msg == "Your devouring Plague healed You 16 shadow." then sawSelfHealToMe = true end
			if m.msg == "You parried Greater Plainstrider." then sawParryToMe = true end
			if m.msg == "Your Mind Blast hit Greater Plainstrider 145 Shadow." then sawMindBlastToMe = true end
		end
		assertTrue(sawHitToMe, "TO_ME includes incoming enemy ability hit")
		assertTrue(sawSelfHealToMe, "TO_ME includes self heal")
		assertTrue(sawParryToMe, "TO_ME includes 'You parried ...'")
		assertFalse(sawMindBlastToMe, "TO_ME excludes outgoing spell on enemy")

		testNs:SelectCombatLogFilter("MY_ACTIONS")
		local sawHitMine, sawSelfHealMine, sawMindBlastMine = false, false, false
		for _, m in ipairs(combatScroll.messages) do
			if m.msg == "Greater Plainstrider Melee hit You 11 Physical." then sawHitMine = true end
			if m.msg == "Your devouring Plague healed You 16 shadow." then sawSelfHealMine = true end
			if m.msg == "Your Mind Blast hit Greater Plainstrider 145 Shadow." then sawMindBlastMine = true end
		end
		assertFalse(sawHitMine, "MY_ACTIONS excludes incoming enemy hit")
		assertTrue(sawSelfHealMine, "MY_ACTIONS includes player's Devouring Plague heal")
		assertTrue(sawMindBlastMine, "MY_ACTIONS includes player's Mind Blast")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.time = savedTime
	_G.date = savedDate
	_G.GetTime = savedGetTime
	_G.OysterChatDB = savedDB
	_G.hooksecurefunc = savedHookSecure
	_G.ChatFrame2 = savedChatFrame2
	_G.SlashCmdList = savedSlashList
	_G.C_CombatLog = savedCCombatLog
	_G.Blizzard_CombatLog_Filters = savedBCLFilters

	if not ok then
		error(err, 2)
	end
end)
runTest("Init + C_CombatLog: auto-provisions combined Blizzard filter on PLAYER_LOGOUT, shows one-time hint, and suppresses UNIT_COMBAT", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedTime = _G.time
	local savedDate = _G.date
	local savedGetTime = _G.GetTime
	local savedDB = _G.OysterChatDB
	local savedHookSecure = _G.hooksecurefunc
	local savedChatFrame2 = _G.ChatFrame2
	local savedSlashList = _G.SlashCmdList
	local savedCCombatLog = _G.C_CombatLog
	local savedBCLFilters = _G.Blizzard_CombatLog_Filters
	local savedUnitName = _G.UnitName
	local savedGetRealmName = _G.GetRealmName

	local eventFrames = {}
	local curTime = 200.0
	local filteredEventsEnabled = true
	local playerCharName = "Pulleda"

	local function makeWidget(wType, name)
		local scripts = {}
		local obj = { _name = name, _type = wType, shown = true, focused = false, text = "", messages = {} }
		local function noop() return obj end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetMinResize", "SetResizeBounds",
			"SetPoint", "ClearAllPoints", "SetAllPoints", "SetBackdrop", "SetBackdropColor",
			"SetBackdropBorderColor", "SetMovable", "SetResizable", "SetClampedToScreen",
			"EnableMouse", "EnableMouseWheel", "RegisterForDrag", "SetFrameStrata",
			"SetFrameLevel", "SetAlpha", "SetIgnoreParentAlpha", "SetTextColor", "SetFontObject",
			"SetJustifyH", "SetWordWrap", "SetNonSpaceWrap", "SetJustifyV", "SetMaxLines",
			"SetFading", "SetInsertMode", "SetIndentedWordWrap", "SetHyperlinksEnabled",
			"SetColorTexture", "SetTexture", "SetTexCoord", "SetBlendMode", "SetVertexColor",
			"SetDesaturated", "SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
			"SetScrollChild", "SetVerticalScroll", "SetAutoFocus", "SetHistoryLines",
			"SetMaxLetters", "SetCountInvisibleLetters", "SetAltArrowKeyMode", "SetCursorPosition",
			"AddHistoryLine", "ScrollUp", "ScrollDown", "ScrollToBottom", "StartMoving",
			"StopMovingOrSizing", "StartSizing", "SetToplevel", "RegisterForClicks", "UnregisterEvent",
		}) do
			obj[m] = noop
		end
		obj.IsMouseOver = function() return false end
		obj.GetVerticalScrollRange = function() return 0 end
		obj.SetShown = function(_, v) obj.shown = v and true or false end
		obj.Show = function() obj.shown = true end
		obj.Hide = function() obj.shown = false end
		obj.IsShown = function() return obj.shown end
		obj.SetFocus = function() obj.focused = true end
		obj.ClearFocus = function() obj.focused = false end
		obj.HasFocus = function() return obj.focused end
		obj.SetScript = function(_, k, fn) scripts[k] = fn end
		obj.GetScript = function(_, k) return scripts[k] end
		obj.HookScript = function() end
		obj.RegisterEvent = function(self, ev)
			self._events = self._events or {}
			self._events[ev] = true
		end
		obj.GetText = function() return obj.text end
		obj.SetText = function(_, t) obj.text = t end
		obj.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
		obj.GetWidth = function() return 500 end
		obj.GetHeight = function() return 300 end
		obj.GetLeft = function() return 100 end
		obj.GetTop = function() return 300 end
		obj.GetBottom = function() return 80 end
		obj.GetRight = function() return 460 end
		obj.GetScale = function() return 1 end
		obj.GetEffectiveScale = function() return 1 end
		obj.AddMessage = function(_, msg, r, g, b)
			table.insert(obj.messages, { msg = msg, r = r, g = g, b = b })
		end
		obj.Clear = function()
			for i = #obj.messages, 1, -1 do obj.messages[i] = nil end
		end
		obj.CreateAnimationGroup = function()
			return {
				SetLooping = function() end,
				IsPlaying = function() return false end,
				Play = function() end,
				Stop = function() end,
				Finish = function() end,
				SetScript = function() end,
				CreateAnimation = function()
					return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
				end,
			}
		end
		obj.CreateTexture = function() return makeWidget("Texture") end
		obj.CreateFontString = function()
			local fs = makeWidget("FontString")
			fs.GetStringWidth = function() return 60 end
			return fs
		end
		return obj
	end

	_G.UIParent = makeWidget("Frame", "UIParent")
	_G.ChatFontNormal = {}
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return false end
	_G.issecretvalue = function() return false end
	_G.time = function() return 1700000000 end
	_G.date = function() return "00:30:00" end
	_G.GetTime = function() return curTime end
	_G.UnitName = function(u) return u == "player" and playerCharName or "Deviate Viper" end
	_G.GetRealmName = function() return "Forever" end
	_G.OysterChatDB = {
		history = {
			GUILD = {
				{ ts = 1700000001, author = "LiveGuy", text = "kept", event = "CHAT_MSG_GUILD" },
				{ ts = 1700000002, author = "OldClub", text = "Unknown", event = "CHAT_MSG_GUILD", clubMsgKey = "503:1:1:1" },
			},
		},
	}
	_G.SlashCmdList = {}
	_G.hooksecurefunc = function() end
	_G.ChatFrame2 = { AddMessage = function() end }
	_G.C_CombatLog = {
		AreFilteredEventsEnabled = function() return filteredEventsEnabled end,
		SetFilteredEventsEnabled = function(flag) filteredEventsEnabled = flag and true or false end,
	}
	-- Stock 2-preset Blizzard config (Preset 1 = outgoing only, Preset 2 = incoming only)
	_G.Blizzard_CombatLog_Filters = {
		currentFilter = 2,
		filters = {
			{
				name = "My actions",
				quickButtonName = "My actions",
				colors = { defaults = { spell = { r = 1, g = 1, b = 1 } } },
				settings = { fullText = true },
				filters = {
					{
						sourceFlags = { [17681] = true, [12561] = true, [32558] = false },
						eventList = { SWING_DAMAGE = true, SPELL_DAMAGE = true },
					},
					{
						destFlags = { [17681] = false, [12561] = false, [32558] = false },
						eventList = { ENCHANT_APPLIED = true },
					},
				},
			},
			{
				name = "What happened to me?",
				quickButtonName = "What happened to me?",
				colors = { defaults = { spell = { r = 1, g = 0.8, b = 0.2 } } },
				settings = { fullText = true },
				filters = {
					{
						sourceFlags = { [17681] = false, [12561] = false, [32558] = false },
						eventList = { PARTY_KILL = true },
					},
					{
						destFlags = { [17681] = true, [12561] = true, [32558] = false },
						eventList = { SWING_DAMAGE = true, SPELL_DAMAGE = true, SPELL_HEAL = true },
					},
				},
			},
		},
	}
	_G.CreateFrame = function(frameType, name)
		local w = makeWidget(frameType, name)
		if frameType == "Frame" and not name then
			table.insert(eventFrames, w)
		end
		return w
	end

	local ok, err = pcall(function()
		local testNs = { UI = {} }
		for _, path in ipairs({
			"Core/History.lua",
			"Core/Router.lua",
			"Core/SlashParser.lua",
			"Core/KeywordMatcher.lua",
			"Core/AutoComplete.lua",
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()

		local initEventFrame
		for _, f in ipairs(eventFrames) do
			if f._events and f._events["PLAYER_LOGOUT"] then
				initEventFrame = f
				break
			end
		end
		assertNotNil(initEventFrame, "eventFrame registers PLAYER_LOGOUT")
		local onEvent = initEventFrame:GetScript("OnEvent")

		-- 1. Stock 2-preset setup needs reload provisioning, shows one-time hint on Combat open, never mutates during gameplay
		assertTrue(testNs:NeedsCombatLogFilterReload(), "stock 2-preset character needs filter reload")
		testNs:SetCombatDrawerOpen(true)
		assertEqual(#testNs.combatLogEntries, 1, "one-time reload hint shown on first Combat drawer open")
		assertTrue(string.find(testNs.combatLogEntries[1].text, "/reload", 1, true) ~= nil, "hint mentions /reload")
		assertEqual(#_G.Blizzard_CombatLog_Filters.filters, 2, "Blizzard_CombatLog_Filters untouched during gameplay")

		-- Opening Combat again does not repeat the hint
		testNs:SetCombatDrawerOpen(false)
		testNs:SetCombatDrawerOpen(true)
		assertEqual(#testNs.combatLogEntries, 1, "reload hint only shown once per session")

		-- While still on single-direction Filter 2, UNIT_COMBAT fallback still works
		onEvent(initEventFrame, "UNIT_COMBAT", "target", "WOUND", nil, 53, 1)
		assertEqual(#testNs.combatLogEntries, 2, "UNIT_COMBAT still provides outgoing fallback before combined filter is active")

		-- 2. PLAYER_LOGOUT provisions preset #3 "OysterChat" with exact 2-rule union schema
		onEvent(initEventFrame, "PLAYER_LOGOUT")
		assertEqual(#_G.Blizzard_CombatLog_Filters.filters, 3, "PLAYER_LOGOUT appends combined preset #3")
		assertEqual(_G.Blizzard_CombatLog_Filters.currentFilter, 3, "currentFilter points to new OysterChat preset")
		assertEqual(_G.Blizzard_CombatLog_Filters.previousFilter, 2, "previousFilter preserved")
		local p3 = _G.Blizzard_CombatLog_Filters.filters[3]
		assertEqual(p3.name, "OysterChat")
		assertEqual(#p3.filters, 2, "combined preset preserves exact 2-rule Blizzard schema")
		assertTrue(p3.filters[1].sourceFlags[17681], "R1 includes COMBATLOG_FILTER_MINE source")
		assertTrue(p3.filters[1].sourceFlags[12561], "R1 includes COMBATLOG_FILTER_MY_PET source")
		assertFalse(p3.filters[1].sourceFlags[32558], "R1 preserves false hostile source flag")
		assertNil(p3.filters[1].destFlags, "R1 has no destFlags")
		assertTrue(p3.filters[1].eventList.SPELL_DAMAGE, "R1 keeps preset 1 events")
		assertTrue(p3.filters[1].eventList.PARTY_KILL, "R1 unions preset 2 R1 events")
		assertNil(p3.filters[2].sourceFlags, "R2 has no sourceFlags")
		assertTrue(p3.filters[2].destFlags[17681], "R2 includes COMBATLOG_FILTER_MINE dest")
		assertTrue(p3.filters[2].destFlags[12561], "R2 includes COMBATLOG_FILTER_MY_PET dest")
		assertTrue(p3.filters[2].eventList.SPELL_HEAL, "R2 keeps preset 2 events")
		assertTrue(p3.filters[2].eventList.ENCHANT_APPLIED, "R2 unions preset 1 R2 events")
		assertTrue(testNs.db.profile.combatLogProvisionedChars["Pulleda-Forever"], "character marked provisioned in SavedVariables")

		-- 3. Now that combined filter #3 is active + C_CombatLog enabled, NeedsCombatLogFilterReload is false and UNIT_COMBAT is suppressed
		assertFalse(testNs:NeedsCombatLogFilterReload(), "no reload needed once combined filter is active")
		onEvent(initEventFrame, "UNIT_COMBAT", "player", "WOUND", nil, 0, 1)
		onEvent(initEventFrame, "UNIT_COMBAT", "target", "WOUND", nil, 53, 1)
		assertEqual(#testNs.combatLogEntries, 2, "UNIT_COMBAT suppressed when combined filter and C_CombatLog stream are both active")

		-- 4. If user later deletes preset #3 on this character, PLAYER_LOGOUT respects their choice and never re-adds it
		table.remove(_G.Blizzard_CombatLog_Filters.filters, 3)
		_G.Blizzard_CombatLog_Filters.currentFilter = 1
		assertFalse(testNs:NeedsCombatLogFilterReload(), "previously provisioned character never re-prompts")
		onEvent(initEventFrame, "PLAYER_LOGOUT")
		assertEqual(#_G.Blizzard_CombatLog_Filters.filters, 2, "PLAYER_LOGOUT does not re-provision after user removed preset")

		-- 5. On another character who already created a custom 3rd filter ("All"), leave it completely untouched
		playerCharName = "OtherAlt"
		table.insert(_G.Blizzard_CombatLog_Filters.filters, {
			name = "All",
			filters = {
				{ sourceFlags = { [17681] = true }, eventList = { SWING_DAMAGE = true } },
				{ destFlags = { [17681] = true }, eventList = { SWING_DAMAGE = true } },
			},
		})
		_G.Blizzard_CombatLog_Filters.currentFilter = 3
		assertFalse(testNs:NeedsCombatLogFilterReload(), "custom 3rd filter needs no provisioning")
		onEvent(initEventFrame, "PLAYER_LOGOUT")
		assertEqual(#_G.Blizzard_CombatLog_Filters.filters, 3, "custom 3rd filter untouched on logout")
		assertEqual(_G.Blizzard_CombatLog_Filters.filters[3].name, "All")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.time = savedTime
	_G.date = savedDate
	_G.GetTime = savedGetTime
	_G.OysterChatDB = savedDB
	_G.hooksecurefunc = savedHookSecure
	_G.ChatFrame2 = savedChatFrame2
	_G.SlashCmdList = savedSlashList
	_G.C_CombatLog = savedCCombatLog
	_G.Blizzard_CombatLog_Filters = savedBCLFilters
	_G.UnitName = savedUnitName
	_G.GetRealmName = savedGetRealmName

	if not ok then
		error(err, 2)
	end
end)
runTest("UI/InputBar: OpenReplyFromKeybind strips bled 'r' keystroke within 50ms without eating normal typing", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedGetTime = _G.GetTime
	local savedGetBindingKey = _G.GetBindingKey

	local curTime = 50.0
	local function makeWidget(wType, name)
		local scripts = {}
		local obj = { _type = wType, _name = name, shown = true, focused = false, text = "", cursor = 0 }
		local function noop() return obj end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetPoint", "ClearAllPoints", "SetAllPoints",
			"SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor", "EnableMouse",
			"SetFrameStrata", "SetFrameLevel", "SetAlpha", "SetTextColor", "SetFontObject",
			"SetJustifyH", "SetAutoFocus", "SetHistoryLines", "SetMaxLetters",
			"SetCountInvisibleLetters", "SetAltArrowKeyMode", "AddHistoryLine",
			"RegisterForClicks", "HighlightText", "SetColorTexture", "SetTexture",
		}) do
			obj[m] = noop
		end
		obj.Show = function() obj.shown = true end
		obj.Hide = function() obj.shown = false end
		obj.IsShown = function() return obj.shown end
		obj.SetFocus = function() obj.focused = true end
		obj.ClearFocus = function() obj.focused = false end
		obj.HasFocus = function() return obj.focused end
		obj.SetScript = function(_, k, fn) scripts[k] = fn end
		obj.GetScript = function(_, k) return scripts[k] end
		obj.GetText = function() return obj.text end
		obj.SetText = function(_, t)
			obj.text = t or ""
			if scripts.OnTextChanged then
				scripts.OnTextChanged(obj, false)
			end
		end
		obj.SimulateUserType = function(_, t)
			obj.text = t
			obj.cursor = #t
			if scripts.OnTextChanged then
				scripts.OnTextChanged(obj, true)
			end
		end
		obj.SetCursorPosition = function(_, pos) obj.cursor = pos end
		obj.GetCursorPosition = function() return obj.cursor end
		obj.CreateTexture = function() return makeWidget("Texture") end
		obj.CreateFontString = function()
			local fs = makeWidget("FontString")
			fs.GetStringWidth = function() return 40 end
			return fs
		end
		return obj
	end

	_G.UIParent = makeWidget("Frame", "UIParent")
	_G.ChatFontNormal = {}
	_G.InCombatLockdown = function() return false end
	_G.issecretvalue = function() return false end
	_G.GetTime = function() return curTime end
	_G.GetBindingKey = function(binding)
		if binding == "REPLY" then return "R", "T" end
		return nil
	end
	_G.CreateFrame = function(wType, name) return makeWidget(wType, name) end

	local ok, err = pcall(function()
		local testNs = { UI = {} }
		for _, path in ipairs({ "Core/SlashParser.lua", "UI/InputBar.lua" }) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end
		testNs.IsSecret = function() return false end
		testNs.GetLastReply = function()
			return { chatType = "WHISPER", target = "Thrall" }
		end

		local parent = makeWidget("Frame", "Parent")
		local bar = testNs.UI.InputBar:Create(parent, testNs)

		-- 1. Pressing 'r' triggers OpenReplyFromKeybind and OS WM_CHAR bleeds 'r' 10ms later -> stripped cleanly
		assertTrue(bar:OpenReplyFromKeybind(), "OpenReplyFromKeybind succeeds")
		curTime = 50.01
		bar.editBox:SimulateUserType("r")
		assertEqual(bar.editBox:GetText(), "", "bled 'r' keystroke stripped immediately")

		-- 2. Subsequent normal 'r' typed by user is preserved
		curTime = 50.20
		bar.editBox:SimulateUserType("r")
		assertEqual(bar.editBox:GetText(), "r", "normal 'r' typed after bleed window preserved")

		-- 3. Non-reply character ('h') typed within 50ms is NOT stripped
		bar.editBox:SetText("")
		curTime = 60.0
		assertTrue(bar:OpenReplyFromKeybind())
		curTime = 60.01
		bar.editBox:SimulateUserType("h")
		assertEqual(bar.editBox:GetText(), "h", "non-reply character 'h' preserved even within 50ms")

		-- 4. Custom secondary REPLY keybind ('t') bled within 50ms is also stripped
		bar.editBox:SetText("")
		curTime = 70.0
		assertTrue(bar:OpenReplyFromKeybind())
		curTime = 70.02
		bar.editBox:SimulateUserType("t")
		assertEqual(bar.editBox:GetText(), "", "custom REPLY keybind 't' bleed stripped")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.GetTime = savedGetTime
	_G.GetBindingKey = savedGetBindingKey

	if not ok then
		error(err, 2)
	end
end)

runTest("History: MergeBackfill interleaves chronologically, trims, deduplicates exact/fuzzy 1-to-1, and guards secrets", function()
	local ns = loadCoreModules()
	local SECRET_TEXT = {}
	local SECRET_AUTHOR = {}
	local SECRET_TS = {}
	local SECRET_KEY = {}
	local isSecret = function(v)
		return v == SECRET_TEXT or v == SECRET_AUTHOR or v == SECRET_TS or v == SECRET_KEY
	end

	local store = {}
	local hist = ns.History.New({
		storage = store,
		maxPerChannel = 5,
		isSecretFn = isSecret,
	})

	-- Existing live guild entries
	assertTrue(hist:Add("GUILD", {
		ts = 1000,
		author = "Brokeback",
		text = "Hey Pulleda!",
		event = "CHAT_MSG_GUILD",
	}))
	assertTrue(hist:Add("GUILD", {
		ts = 1010,
		author = "Hammy",
		text = "LOL",
		event = "CHAT_MSG_GUILD",
	}))

	-- 1. Fuzzy 1-to-1 dedupe (realm suffix, mention highlight, clock skew <= 30s) + genuine second "LOL" + Officer message
	local added, newestTs = hist:MergeBackfill("GUILD", {
		{
			ts = 990,
			author = "Ferris-Forever",
			text = "morning",
			event = "CHAT_MSG_GUILD",
			clubMsgKey = "503:1:990:1",
		},
		{
			ts = 1005, -- 5s skew vs ts=1000
			author = "Brokeback-Forever",
			text = "Hey |cffffff00Pulleda|r!",
			event = "CHAT_MSG_GUILD",
			clubMsgKey = "503:1:1005:2",
		},
		{
			ts = 1011, -- matches the one live "LOL"
			author = "Hammy-Forever",
			text = "LOL",
			event = "CHAT_MSG_GUILD",
			clubMsgKey = "503:1:1011:3",
		},
		{
			ts = 1012, -- second genuine "LOL" 2s later MUST be kept
			author = "Hammy-Forever",
			text = "LOL",
			event = "CHAT_MSG_GUILD",
			clubMsgKey = "503:1:1012:4",
		},
		{
			ts = 1020,
			author = "OfficerBob-Forever",
			text = "raid at 8",
			event = "CHAT_MSG_OFFICER",
			clubMsgKey = "503:2:1020:1",
		},
		-- Secret payloads should be skipped cleanly
		{ ts = 1025, author = "Bad", text = SECRET_TEXT, event = "CHAT_MSG_GUILD", clubMsgKey = "503:1:1025:5" },
		{ ts = 1026, author = SECRET_AUTHOR, text = "hi", event = "CHAT_MSG_GUILD", clubMsgKey = "503:1:1026:6" },
		{ ts = SECRET_TS, author = "Bad", text = "hi", event = "CHAT_MSG_GUILD", clubMsgKey = "503:1:1027:7" },
		{ ts = 1028, author = "Bad", text = "hi", event = "CHAT_MSG_GUILD", clubMsgKey = SECRET_KEY },
	})

	assertEqual(added, 3, "only 3 genuinely new messages added (1 pre-existing, 1 second LOL, 1 officer)")
	assertEqual(newestTs, 1020, "newestAddedTs matches latest surviving new message")

	local items = hist:Get("GUILD")
	assertEqual(#items, 5, "total entries trimmed/kept to 5")
	assertEqual(items[1].text, "morning")
	assertEqual(items[2].text, "Hey Pulleda!")
	assertEqual(items[3].text, "LOL")
	assertEqual(items[4].text, "LOL")
	assertEqual(items[4].clubMsgKey, "503:1:1012:4")
	assertEqual(items[5].text, "raid at 8")
	assertEqual(items[5].event, "CHAT_MSG_OFFICER")

	-- 2. Re-running with same clubMsgKey is deduplicated completely (and a distinct key "503:1:1015:9" with same text is NOT falsely eaten by already-keyed entry)
	local addedDup, newestDup = hist:MergeBackfill("GUILD", {
		{
			ts = 1012,
			author = "Hammy-Forever",
			text = "LOL",
			event = "CHAT_MSG_GUILD",
			clubMsgKey = "503:1:1012:4",
		},
	})
	assertEqual(addedDup, 0, "exact clubMsgKey duplicate skipped")
	assertNil(newestDup, "newestAddedTs is nil when 0 added")

	-- 3. Messages older than the full trimmed window return 0 addedCount
	local addedOld, newestOld = hist:MergeBackfill("GUILD", {
		{
			ts = 500,
			author = "Ancient",
			text = "too old",
			event = "CHAT_MSG_GUILD",
			clubMsgKey = "503:1:500:1",
		},
	})
	assertEqual(addedOld, 0, "messages pushed out by maxPerChannel trim report 0 added")
	assertNil(newestOld, "newestAddedTs is nil when old message trimmed out")
	assertEqual(hist:Get("GUILD")[1].text, "morning", "newest 5 entries preserved")
end)

runTest("Init + C_Club: offline guild/officer backfill and post-lockdown catch-up with secret guards", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedTime = _G.time
	local savedDate = _G.date
	local savedGetTime = _G.GetTime
	local savedDB = _G.OysterChatDB
	local savedHookSecure = _G.hooksecurefunc
	local savedSlashList = _G.SlashCmdList
	local savedUnitName = _G.UnitName
	local savedGetRealmName = _G.GetRealmName
	local savedGetNormalizedRealmName = _G.GetNormalizedRealmName
	local savedCClub = _G.C_Club
	local savedEnum = _G.Enum
	local savedCCreatureInfo = _G.C_CreatureInfo
	local savedCChatInfo = _G.C_ChatInfo
	local savedCTimer = _G.C_Timer
	local savedGetServerTime = _G.GetServerTime

	local eventFrames = {}
	local curTime = 100.0
	local curLocalTime = 1700000100
	local curServerTime = 1700000100
	local inLockdown = false
	local requestCalls = {}
	local pendingTimers = {}
	local SECRET_VAL = { __secret = true }

	local guildRanges = {}
	local officerRanges = {}
	local guildMessages = {}
	local officerMessages = {}

	local function makeWidget(wType, name)
		local scripts = {}
		local obj = { _name = name, _type = wType, shown = true, focused = false, text = "", messages = {} }
		local function noop() return obj end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetMinResize", "SetResizeBounds",
			"SetPoint", "ClearAllPoints", "SetAllPoints", "SetBackdrop", "SetBackdropColor",
			"SetBackdropBorderColor", "SetMovable", "SetResizable", "SetClampedToScreen",
			"EnableMouse", "EnableMouseWheel", "RegisterForDrag", "SetFrameStrata",
			"SetFrameLevel", "SetAlpha", "SetIgnoreParentAlpha", "SetTextColor", "SetFontObject",
			"SetJustifyH", "SetWordWrap", "SetNonSpaceWrap", "SetJustifyV", "SetMaxLines",
			"SetFading", "SetInsertMode", "SetIndentedWordWrap", "SetHyperlinksEnabled",
			"SetColorTexture", "SetTexture", "SetTexCoord", "SetBlendMode", "SetVertexColor",
			"SetDesaturated", "SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
			"SetScrollChild", "SetVerticalScroll", "SetAutoFocus", "SetHistoryLines",
			"SetMaxLetters", "SetCountInvisibleLetters", "SetAltArrowKeyMode", "SetCursorPosition",
			"AddHistoryLine", "ScrollUp", "ScrollDown", "ScrollToBottom", "StartMoving",
			"StopMovingOrSizing", "StartSizing", "SetToplevel", "RegisterForClicks", "UnregisterEvent",
		}) do
			obj[m] = noop
		end
		obj.IsMouseOver = function() return false end
		obj.GetVerticalScrollRange = function() return 0 end
		obj.SetShown = function(_, v) obj.shown = v and true or false end
		obj.Show = function() obj.shown = true end
		obj.Hide = function() obj.shown = false end
		obj.IsShown = function() return obj.shown end
		obj.SetFocus = function() obj.focused = true end
		obj.ClearFocus = function() obj.focused = false end
		obj.HasFocus = function() return obj.focused end
		obj.SetScript = function(_, k, fn) scripts[k] = fn end
		obj.GetScript = function(_, k) return scripts[k] end
		obj.HookScript = function() end
		obj.RegisterEvent = function(self, ev)
			self._events = self._events or {}
			self._events[ev] = true
		end
		obj.GetText = function() return obj.text end
		obj.SetText = function(_, t) obj.text = t end
		obj.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
		obj.GetWidth = function() return 500 end
		obj.GetHeight = function() return 300 end
		obj.GetLeft = function() return 100 end
		obj.GetTop = function() return 300 end
		obj.GetBottom = function() return 80 end
		obj.GetRight = function() return 460 end
		obj.GetScale = function() return 1 end
		obj.GetEffectiveScale = function() return 1 end
		obj.AddMessage = function(_, msg, r, g, b)
			table.insert(obj.messages, { msg = msg, r = r, g = g, b = b })
		end
		obj.Clear = function()
			for i = #obj.messages, 1, -1 do obj.messages[i] = nil end
		end
		obj.CreateAnimationGroup = function()
			return {
				SetLooping = function() end,
				IsPlaying = function() return false end,
				Play = function() end,
				Stop = function() end,
				Finish = function() end,
				SetScript = function() end,
				CreateAnimation = function()
					return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
				end,
			}
		end
		obj.CreateTexture = function() return makeWidget("Texture") end
		obj.CreateFontString = function()
			local fs = makeWidget("FontString")
			fs.GetStringWidth = function() return 60 end
			return fs
		end
		return obj
	end

	_G.UIParent = makeWidget("Frame", "UIParent")
	_G.ChatFontNormal = {}
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function(v) return v == SECRET_VAL end
	_G.time = function() return curLocalTime end
	_G.GetServerTime = function() return curServerTime end
	_G.date = function(_, ts) return tostring(ts or 0) end
	_G.GetTime = function() return curTime end
	_G.UnitName = function(u) return u == "player" and "Pulleda" or "Other" end
	_G.GetRealmName = function() return "Forever" end
	_G.GetNormalizedRealmName = function() return "Forever" end
	_G.OysterChatDB = {
		history = {
			GUILD = {
				{ ts = 1700000001, author = "LiveGuy", text = "kept", event = "CHAT_MSG_GUILD" },
				{ ts = 1700000002, author = "OldClub", text = "Unknown", event = "CHAT_MSG_GUILD", clubMsgKey = "503:1:1:1" },
			},
		},
	}
	_G.SlashCmdList = {}
	_G.hooksecurefunc = function() end
	_G.Enum = {
		ClubStreamType = {
			Guild = 1,
			Officer = 2,
		},
	}
	_G.C_CreatureInfo = {
		GetClassInfo = function(classID)
			if classID == 2 then return { classFile = "PALADIN" } end
			if classID == 1 then return { classFile = "WARRIOR" } end
			return nil
		end,
	}
	_G.C_ChatInfo = {
		InChatMessagingLockdown = function() return inLockdown end,
	}
	_G.C_Timer = {
		After = function(delay, fn)
			table.insert(pendingTimers, { delay = delay, fn = fn })
		end,
	}
	_G.C_Club = {
		GetGuildClubId = function() return "503824091" end,
		GetStreams = function(clubId)
			if clubId == "503824091" then
				return {
					{ streamId = "1", streamType = 1, name = "Guild" },
					{ streamId = "2", streamType = 2, name = "Officer" },
				}
			end
			return {}
		end,
		GetMessageRanges = function(clubId, streamId)
			if streamId == "1" then return guildRanges end
			if streamId == "2" then return officerRanges end
			return {}
		end,
		GetMessagesInRange = function(clubId, streamId)
			if streamId == "1" then return guildMessages end
			if streamId == "2" then return officerMessages end
			return {}
		end,
		RequestMoreMessagesBefore = function(clubId, streamId)
			table.insert(requestCalls, { clubId = clubId, streamId = streamId })
			return false
		end,
	}
	_G.CreateFrame = function(frameType, name)
		local w = makeWidget(frameType, name)
		if frameType == "Frame" and not name then
			table.insert(eventFrames, w)
		end
		return w
	end

	local ok, err = pcall(function()
		local testNs = { UI = {} }
		for _, path in ipairs({
			"Core/History.lua",
			"Core/Router.lua",
			"Core/SlashParser.lua",
			"Core/KeywordMatcher.lua",
			"Core/AutoComplete.lua",
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		assertEqual(testNs.history:Count("GUILD"), 1, "InitializeDB purges legacy clubMsgKey entries while keeping live entries")
		assertEqual(testNs.history:Get("GUILD")[1].text, "kept")
		testNs:InitializeUI()

		local initEventFrame
		for _, f in ipairs(eventFrames) do
			if f._events and f._events["CLUB_MESSAGE_HISTORY_RECEIVED"] then
				initEventFrame = f
				break
			end
		end
		assertNotNil(initEventFrame, "eventFrame registered for CLUB_MESSAGE_HISTORY_RECEIVED")
		local onEvent = initEventFrame:GetScript("OnEvent")

		local renderCalls = 0
		local origRender = testNs.RenderActiveView
		testNs.RenderActiveView = function(self)
			renderCalls = renderCalls + 1
			return origRender(self)
		end

		-- 1. INITIAL_CLUBS_LOADED requests history for both Guild (1) and Officer (2) when no ranges exist yet
		onEvent(initEventFrame, "INITIAL_CLUBS_LOADED")
		assertEqual(#requestCalls, 2, "requested history for both Guild and Officer streams")

		-- 2. Server responds with CLUB_MESSAGE_HISTORY_RECEIVED containing valid + destroyed + secret messages
		guildRanges = { { oldestMessageId = { epoch = 1700000010000000, position = 1 }, newestMessageId = { epoch = 1700000030000000, position = 1 } } }
		guildMessages = {
			{
				messageId = { epoch = 1700000010000000, position = 1 },
				author = { name = "Ferris-Forever", classID = 2 },
				content = "{skull} offline guild msg",
				destroyed = false,
			},
			{
				messageId = { epoch = 1700000015000000, position = 1 },
				author = { name = "DeletedUser-Forever", classID = 1 },
				content = "deleted msg",
				destroyed = true,
			},
			{
				messageId = { epoch = 1700000020000000, position = 1 },
				author = { name = "SecretContentUser", classID = 1 },
				content = SECRET_VAL,
			},
			{
				messageId = { epoch = 1700000025000000, position = 1 },
				author = { name = SECRET_VAL, classID = 1 },
				content = "secret author msg",
			},
		}
		officerRanges = { { oldestMessageId = { epoch = 1700000030000000, position = 1 }, newestMessageId = { epoch = 1700000030000000, position = 1 } } }
		officerMessages = {
			{
				messageId = { epoch = 1700000030000000, position = 2 },
				author = { name = "Brokeback-Forever", classID = 1 },
				content = "offline officer msg",
			},
		}

		onEvent(initEventFrame, "CLUB_MESSAGE_HISTORY_RECEIVED", "503824091", "1")
		onEvent(initEventFrame, "CLUB_MESSAGE_HISTORY_RECEIVED", "503824091", "2")

		assertEqual(testNs.history:Count("GUILD"), 1, "C_Club backfill stays volatile and is never written to SavedVariables history")
		assertNil(testNs.volatileClubHistoryByStream, "msg.content handles are never cached in memory")
		local freshGuild = testNs:ReadFreshGuildClubEntries(50, "1")
		assertEqual(#freshGuild, 1, "only valid non-destroyed non-secret Guild message read")
		local gClub = freshGuild[1]
		assertEqual(gClub.ts, 1700000010, "microsecond epoch converted to seconds")
		assertEqual(gClub.author, "Ferris", "player realm stripped")
		assertEqual(gClub.classFile, "PALADIN", "classFile resolved from classID")
		assertEqual(gClub.event, "CHAT_MSG_GUILD")
		assertTrue(gClub.isClubKString, "flagged as isClubKString")

		local freshOfficer = testNs:ReadFreshGuildClubEntries(50, "2")
		assertEqual(#freshOfficer, 1)
		local oClub = freshOfficer[1]
		assertEqual(oClub.ts, 1700000030)
		assertEqual(oClub.author, "Brokeback")
		assertEqual(oClub.classFile, "WARRIOR")
		assertEqual(oClub.event, "CHAT_MSG_OFFICER")
		assertTrue(renderCalls >= 2, "RenderActiveView triggered after ingestion")

		local rendered = testNs.messagePane.scrollFrame.messages
		assertEqual(#rendered, 3, "rendered live entry + 2 volatile club entries")
		assertTrue(string.find(rendered[2].msg, "{skull} offline guild msg", 1, true) ~= nil, "FormatEntry skips ReplaceChatIcons on isClubKString")

		-- Copy Chat (GetCurrentViewEntries) excludes volatile kstringClubMessage entries so EditBox:SetText stays clean
		local copyEntries = testNs:GetCurrentViewEntries()
		assertEqual(#copyEntries, 1, "GetCurrentViewEntries excludes volatile club kstrings")
		assertEqual(copyEntries[1].text, "kept")

		-- 3. Post-lockdown catch-up: enter BG lockdown, get volatile secret guild msg, exit lockdown
		inLockdown = true
		testNs:RefreshChatLockdownState()
		testNs:AddVolatileSecretMessage("GUILD", 1700000050, "secret bg line", { r = 0.25, g = 1, b = 0.25 }, "Guildie")
		assertNotNil(testNs.volatileSecretHistory["GUILD"], "volatile secret guild history recorded during BG")

		-- Missed message appears in C_Club ranges as lockdown ends (with opaque KString content)
		table.insert(guildMessages, {
			messageId = { epoch = 1700000099000000, position = 3 },
			author = { name = "Hammy-Forever", classID = 2 },
			content = "|K999|k",
		})
		inLockdown = false
		curTime = 110.0
		testNs:RefreshChatLockdownState()

		assertNil(testNs.volatileSecretHistory["GUILD"], "volatile secret guild history cleared after clean backfill")
		assertEqual(#testNs.messagePane.scrollFrame.messages, 4, "post-lockdown catch-up rendered missed BG guild message")

		-- 4. Overlapping C_Club ranges + live CHAT_MSG_GUILD arriving at ts=1700000100 (within 5s of 1700000099)
		-- Live plain-text message is saved to history and replaces the volatile KString line with zero duplicates
		table.insert(guildRanges, { oldestMessageId = { epoch = 1700000010000000, position = 1 }, newestMessageId = { epoch = 1700000099000000, position = 3 } })
		local freshOverlap = testNs:ReadFreshGuildClubEntries(50, "1")
		assertEqual(#freshOverlap, 2, "overlapping C_Club ranges deduplicated per stream")

		onEvent(initEventFrame, "CHAT_MSG_GUILD", "missed during BG", "Hammy-Forever", "", "", "", "", 0, 0, "", 0, 999, "Player-1-0001")
		assertEqual(testNs.history:Count("GUILD"), 2, "live CHAT_MSG_GUILD saved to persistent history")
		assertEqual(testNs.history:Get("GUILD")[2].text, "missed during BG")
		local copyAfterLive = testNs:GetCurrentViewEntries()
		assertEqual(#copyAfterLive, 2, "Copy Chat includes persistent plain-text live message")
		assertEqual(#testNs.messagePane.scrollFrame.messages, 4, "live plain-text replaces volatile KString 1-to-1 with zero duplicates")
		assertTrue(string.find(testNs.messagePane.scrollFrame.messages[4].msg, "missed during BG", 1, true) ~= nil, "rendered line now uses permanent plain text")

		-- 5. When C_Club rotates kstring handles (e.g. opening Guild & Communities), RenderActiveView reads fresh handles immediately
		guildMessages[1].content = "fresh handle msg"
		testNs:RenderActiveView()
		assertTrue(string.find(testNs.messagePane.scrollFrame.messages[2].msg, "fresh handle msg", 1, true) ~= nil)

		-- 6. Online live session gating: new C_Club messages outside login/lockdown windows are ignored
		local countBeforeOnline = #testNs.messagePane.scrollFrame.messages
		curLocalTime = 1700000200
		curServerTime = 1700000200
		table.insert(guildMessages, {
			messageId = { epoch = 1700000200000000, position = 5 },
			author = { name = "Cabel Senior-Forever", classID = 1 },
			content = "online live club copy",
		})
		testNs:RenderActiveView()
		assertEqual(#testNs.messagePane.scrollFrame.messages, countBeforeOnline, "online live C_Club message outside backfill window does not double-render")

		-- 7. PC clock skew (+45s ahead of server): C_Club server epoch is aligned to local clock and dedupes 1-to-1
		curLocalTime = 1700000145
		curServerTime = 1700000100
		testNs.guildClubSessionStartTs = 1700000145
		guildMessages = {
			{
				messageId = { epoch = 1700000090000000, position = 6 },
				author = { name = "SkewAuthor-Forever", classID = 2 },
				content = "skewed message",
			},
		}
		officerMessages = {}
		local skewedFresh = testNs:ReadFreshGuildClubEntries(50, "1")
		assertEqual(#skewedFresh, 1)
		assertEqual(skewedFresh[1].ts, 1700000135, "server epoch 1700000090 aligned +45s to local time 1700000135")

		-- Live entry exists at local ts=1700000136 (within 1s of aligned C_Club ts, vs 46s unaligned)
		assertTrue(testNs.history:Add("GUILD", {
			ts = 1700000136,
			author = "SkewAuthor",
			text = "skewed message",
			event = "CHAT_MSG_GUILD",
		}))
		testNs:RenderActiveView()
		local skewMatches = 0
		for _, m in ipairs(testNs.messagePane.scrollFrame.messages) do
			if string.find(m.msg, "SkewAuthor", 1, true) then
				skewMatches = skewMatches + 1
			end
		end
		assertEqual(skewMatches, 1, "clock-skewed C_Club entry deduplicated 1-to-1 against live message")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.time = savedTime
	_G.date = savedDate
	_G.GetTime = savedGetTime
	_G.OysterChatDB = savedDB
	_G.hooksecurefunc = savedHookSecure
	_G.SlashCmdList = savedSlashList
	_G.UnitName = savedUnitName
	_G.GetRealmName = savedGetRealmName
	_G.GetNormalizedRealmName = savedGetNormalizedRealmName
	_G.C_Club = savedCClub
	_G.Enum = savedEnum
	_G.C_CreatureInfo = savedCCreatureInfo
	_G.C_ChatInfo = savedCChatInfo
	_G.C_Timer = savedCTimer
	_G.GetServerTime = savedGetServerTime

	if not ok then
		error(err, 2)
	end
end)

runTest("History: MergeBackfill deduplicates repeated clubMsgKeys and self-heals pre-existing duplicate pairs", function()
	local ns = loadCoreModules()
	local store = {}
	local hist = ns.History.New({
		storage = store,
		maxPerChannel = 50,
	})

	-- 1. Overlapping/repeated clubMsgKey in candidates matching one live entry (clubMsgKey == nil)
	assertTrue(hist:Add("GUILD", {
		ts = 1000,
		author = "The Mandis",
		text = "lol.",
		event = "CHAT_MSG_GUILD",
	}))
	local added, _, healed = hist:MergeBackfill("GUILD", {
		{ ts = 1000, author = "The Mandis", text = "lol.", event = "CHAT_MSG_GUILD", clubMsgKey = "503:1:1000:1" },
		{ ts = 1000, author = "The Mandis", text = "lol.", event = "CHAT_MSG_GUILD", clubMsgKey = "503:1:1000:1" },
	})
	assertEqual(added, 0, "repeated clubMsgKey candidate does not create duplicate")
	assertEqual(healed or 0, 0)
	assertEqual(hist:Count("GUILD"), 1, "live entry kept once")
	assertEqual(hist:Get("GUILD")[1].clubMsgKey, "503:1:1000:1", "live entry stamped with clubMsgKey")

	-- 2. Self-heal pre-existing (nil, clubMsgKey) duplicate pairs while keeping genuine back-to-back live messages
	local dirtyStore = {
		GUILD = {
			{ ts = 1796951461, event = "CHAT_MSG_GUILD", author = "Pwincess Jameka", text = "well and chill" },
			{ ts = 1796951461, event = "CHAT_MSG_GUILD", author = "Pwincess Jameka", text = "well and chill", clubMsgKey = "503:1:1461:1" },
			{ ts = 1796951470, event = "CHAT_MSG_GUILD", author = "Pwincess Jameka", text = "LOL" },
			{ ts = 1796951471, event = "CHAT_MSG_GUILD", author = "Pwincess Jameka", text = "LOL" },
			{ ts = 1796951481, event = "CHAT_MSG_GUILD", author = "Pwincess Jameka", text = "same side", clubMsgKey = "503:1:1481:2" },
			{ ts = 1796951482, event = "CHAT_MSG_GUILD", author = "Pwincess Jameka", text = "same side" },
		},
	}
	local healHist = ns.History.New({ storage = dirtyStore, maxPerChannel = 50 })
	local addedHeal, _, healedCount = healHist:MergeBackfill("GUILD", {
		{ ts = 1796951481, event = "CHAT_MSG_GUILD", author = "Pwincess Jameka", text = "same side", clubMsgKey = "503:1:1481:2" },
	})
	assertEqual(addedHeal, 0)
	assertEqual(healedCount, 2, "two pre-existing duplicate pairs self-healed")
	local healedItems = healHist:Get("GUILD")
	assertEqual(#healedItems, 4, "4 distinct messages remain (1 well and chill, 2 live LOLs, 1 same side)")
	assertEqual(healedItems[2].text, "LOL")
	assertEqual(healedItems[3].text, "LOL")
	assertTrue(healHist:HasRecentClubDuplicate("GUILD", { ts = 1796951485, event = "CHAT_MSG_GUILD", author = "Pwincess Jameka-Forever", text = "same side" }, 30))
	assertFalse(healHist:HasRecentClubDuplicate("GUILD", { ts = 1796951475, event = "CHAT_MSG_GUILD", author = "Pwincess Jameka", text = "LOL" }, 30), "live entries without clubMsgKey do not trigger HasRecentClubDuplicate")
end)

runTest("AutoComplete + InputBar: /ginv and /ginvite support player autocomplete and open pre-highlighted copy prompt", function()
	local coreNs = loadCoreModules()

	local q1 = coreNs.AutoComplete.ExtractSlashNameQuery("/ginv Fer")
	assertNotNil(q1, "/ginv extracts invite autocomplete query")
	assertEqual(q1.kind, "INVITE")
	assertEqual(q1.command, "/ginv")
	assertEqual(q1.query, "Fer")

	local q2 = coreNs.AutoComplete.ExtractSlashNameQuery("/ginvite Brok")
	assertNotNil(q2, "/ginvite extracts invite autocomplete query")
	assertEqual(q2.kind, "INVITE")
	assertEqual(q2.command, "/ginvite")
	assertEqual(q2.query, "Brok")

	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedChatFrame1EditBox = _G.ChatFrame1EditBox
	local savedChatEditSendText = _G.ChatEdit_SendText
	local savedChatFrameOpenChat = _G.ChatFrame_OpenChat

	local sendTextCalls = 0
	local openChatCalls = 0
	local function makeWidget(wType, name)
		local scripts = {}
		local obj = { _type = wType, _name = name, shown = true, focused = false, text = "", cursor = 0, highlighted = false }
		local function noop() return obj end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetPoint", "ClearAllPoints", "SetAllPoints",
			"SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor", "EnableMouse",
			"SetFrameStrata", "SetFrameLevel", "SetAlpha", "SetIgnoreParentAlpha", "SetTextColor", "SetFontObject",
			"SetJustifyH", "SetWordWrap", "SetAutoFocus", "SetHistoryLines", "SetMaxLetters",
			"SetCountInvisibleLetters", "SetAltArrowKeyMode", "AddHistoryLine",
			"RegisterForClicks", "SetColorTexture", "SetTexture",
		}) do
			obj[m] = noop
		end
		obj.Show = function() obj.shown = true end
		obj.Hide = function() obj.shown = false end
		obj.IsShown = function() return obj.shown end
		obj.SetFocus = function() obj.focused = true end
		obj.ClearFocus = function() obj.focused = false end
		obj.HasFocus = function() return obj.focused end
		obj.HighlightText = function() obj.highlighted = true end
		obj.SetScript = function(_, k, fn) scripts[k] = fn end
		obj.GetScript = function(_, k) return scripts[k] end
		obj.GetText = function() return obj.text end
		obj.SetText = function(_, t) obj.text = t or "" end
		obj.SetCursorPosition = function(_, pos) obj.cursor = pos end
		obj.GetCursorPosition = function() return obj.cursor end
		obj.CreateTexture = function() return makeWidget("Texture") end
		obj.CreateFontString = function()
			local fs = makeWidget("FontString")
			fs.GetStringWidth = function() return 40 end
			return fs
		end
		return obj
	end

	_G.UIParent = makeWidget("Frame", "UIParent")
	_G.ChatFontNormal = {}
	_G.InCombatLockdown = function() return false end
	_G.issecretvalue = function() return false end
	_G.ChatFrame1EditBox = makeWidget("EditBox", "ChatFrame1EditBox")
	_G.ChatEdit_SendText = function() sendTextCalls = sendTextCalls + 1 end
	_G.ChatFrame_OpenChat = function() openChatCalls = openChatCalls + 1 end
	_G.CreateFrame = function(wType, name) return makeWidget(wType, name) end

	local ok, err = pcall(function()
		local testNs = { UI = {} }
		for _, path in ipairs({ "Core/SlashParser.lua", "Core/AutoComplete.lua", "UI/InputBar.lua" }) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end
		testNs.IsSecret = function() return false end
		local parent = makeWidget("Frame", "Parent")
		local bar = testNs.UI.InputBar:Create(parent, testNs)

		local onEnter = bar.editBox:GetScript("OnEnterPressed")
		bar.editBox:SetText("/ginv Ferris Zeusler")
		onEnter(bar.editBox)
		assertEqual(sendTextCalls, 0, "/ginv does not call tainted ChatEdit_SendText")
		assertEqual(openChatCalls, 0, "/ginv does not call tainted ChatFrame_OpenChat")
		assertNotNil(bar.guildInviteCopyFrame, "copy prompt frame created")
		assertTrue(bar.guildInviteCopyFrame:IsShown(), "copy prompt shown")
		assertEqual(bar.guildInviteCopyFrame.editBox:GetText(), "/ginvite Ferris Zeusler", "/ginv normalized to /ginvite")
		assertTrue(bar.guildInviteCopyFrame.editBox.highlighted, "copy text pre-highlighted")

		bar.editBox:SetText("/ginvite Brokeback Critz")
		onEnter(bar.editBox)
		assertEqual(bar.guildInviteCopyFrame.editBox:GetText(), "/ginvite Brokeback Critz")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.ChatFrame1EditBox = savedChatFrame1EditBox
	_G.ChatEdit_SendText = savedChatEditSendText
	_G.ChatFrame_OpenChat = savedChatFrameOpenChat

	if not ok then
		error(err, 2)
	end
end)

runTest("Init: TIME_PLAYED_MSG formats and mirrors /played output into Utility and main chat pane", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedTime = _G.time
	local savedDate = _G.date
	local savedGetTime = _G.GetTime
	local savedDB = _G.OysterChatDB
	local savedHookSecure = _G.hooksecurefunc
	local savedSlashList = _G.SlashCmdList
	local savedUnitName = _G.UnitName
	local savedGetRealmName = _G.GetRealmName

	local eventFrames = {}
	local function makeWidget(wType, name)
		local scripts = {}
		local obj = { _name = name, _type = wType, shown = true, focused = false, text = "", messages = {} }
		local function noop() return obj end
		for _, m in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetMinResize", "SetResizeBounds",
			"SetPoint", "ClearAllPoints", "SetAllPoints", "SetBackdrop", "SetBackdropColor",
			"SetBackdropBorderColor", "SetMovable", "SetResizable", "SetClampedToScreen",
			"EnableMouse", "EnableMouseWheel", "RegisterForDrag", "SetFrameStrata",
			"SetFrameLevel", "SetAlpha", "SetIgnoreParentAlpha", "SetTextColor", "SetFontObject",
			"SetJustifyH", "SetWordWrap", "SetNonSpaceWrap", "SetJustifyV", "SetMaxLines",
			"SetFading", "SetInsertMode", "SetIndentedWordWrap", "SetHyperlinksEnabled",
			"SetColorTexture", "SetTexture", "SetTexCoord", "SetBlendMode", "SetVertexColor",
			"SetDesaturated", "SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
			"SetScrollChild", "SetVerticalScroll", "SetAutoFocus", "SetHistoryLines",
			"SetMaxLetters", "SetCountInvisibleLetters", "SetAltArrowKeyMode", "SetCursorPosition",
			"AddHistoryLine", "ScrollUp", "ScrollDown", "ScrollToBottom", "StartMoving",
			"StopMovingOrSizing", "StartSizing", "SetToplevel", "RegisterForClicks", "UnregisterEvent",
		}) do
			obj[m] = noop
		end
		obj.IsMouseOver = function() return false end
		obj.GetVerticalScrollRange = function() return 0 end
		obj.SetShown = function(_, v) obj.shown = v and true or false end
		obj.Show = function() obj.shown = true end
		obj.Hide = function() obj.shown = false end
		obj.IsShown = function() return obj.shown end
		obj.SetFocus = function() obj.focused = true end
		obj.ClearFocus = function() obj.focused = false end
		obj.HasFocus = function() return obj.focused end
		obj.SetScript = function(_, k, fn) scripts[k] = fn end
		obj.GetScript = function(_, k) return scripts[k] end
		obj.HookScript = function() end
		obj.RegisterEvent = function(self, ev)
			self._events = self._events or {}
			self._events[ev] = true
		end
		obj.GetText = function() return obj.text end
		obj.SetText = function(_, t) obj.text = t end
		obj.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
		obj.GetWidth = function() return 500 end
		obj.GetHeight = function() return 300 end
		obj.GetLeft = function() return 100 end
		obj.GetTop = function() return 300 end
		obj.GetBottom = function() return 80 end
		obj.GetRight = function() return 460 end
		obj.GetScale = function() return 1 end
		obj.GetEffectiveScale = function() return 1 end
		obj.AddMessage = function(_, msg, r, g, b)
			table.insert(obj.messages, { msg = msg, r = r, g = g, b = b })
		end
		obj.Clear = function()
			for i = #obj.messages, 1, -1 do obj.messages[i] = nil end
		end
		obj.CreateAnimationGroup = function()
			return {
				SetLooping = function() end, IsPlaying = function() return false end,
				Play = function() end, Stop = function() end, Finish = function() end,
				SetScript = function() end,
				CreateAnimation = function()
					return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
				end,
			}
		end
		obj.CreateTexture = function() return makeWidget("Texture") end
		obj.CreateFontString = function()
			local fs = makeWidget("FontString")
			fs.GetStringWidth = function() return 60 end
			return fs
		end
		return obj
	end

	_G.UIParent = makeWidget("Frame", "UIParent")
	_G.ChatFontNormal = {}
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return false end
	_G.issecretvalue = function() return false end
	_G.time = function() return 1700000100 end
	_G.date = function() return "15:30" end
	_G.GetTime = function() return 100.0 end
	_G.UnitName = function() return "Pulleda" end
	_G.GetRealmName = function() return "Forever" end
	_G.OysterChatDB = {}
	_G.SlashCmdList = {}
	_G.hooksecurefunc = function() end
	_G.CreateFrame = function(frameType, name)
		local w = makeWidget(frameType, name)
		if frameType == "Frame" and not name then
			table.insert(eventFrames, w)
		end
		return w
	end

	local ok, err = pcall(function()
		local testNs = { UI = {} }
		for _, path in ipairs({
			"Core/History.lua",
			"Core/Router.lua",
			"Core/SlashParser.lua",
			"Core/KeywordMatcher.lua",
			"Core/AutoComplete.lua",
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()

		local initEventFrame
		for _, f in ipairs(eventFrames) do
			if f._events and f._events["TIME_PLAYED_MSG"] then
				initEventFrame = f
				break
			end
		end
		assertNotNil(initEventFrame, "eventFrame registered for TIME_PLAYED_MSG")
		local onEvent = initEventFrame:GetScript("OnEvent")

		local beforeCount = #testNs.messagePane.scrollFrame.messages
		-- 1 day, 2 hours, 3 minutes, 4 seconds total; 0 days, 1 hour, 5 minutes, 6 seconds this level
		onEvent(initEventFrame, "TIME_PLAYED_MSG", 93784, 3906)

		local utilEntries = testNs.history:Get("UTILITY")
		assertEqual(#utilEntries, 2, "both /played lines stored in UTILITY history")
		assertTrue(string.find(utilEntries[1].text, "Total time played: 1 days, 2 hours, 3 minutes, 4 seconds", 1, true) ~= nil)
		assertTrue(string.find(utilEntries[2].text, "Time played this level: 0 days, 1 hours, 5 minutes, 6 seconds", 1, true) ~= nil)
		assertEqual(#testNs.messagePane.scrollFrame.messages, beforeCount + 2, "both /played lines mirrored into main chat pane")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.time = savedTime
	_G.date = savedDate
	_G.GetTime = savedGetTime
	_G.OysterChatDB = savedDB
	_G.hooksecurefunc = savedHookSecure
	_G.SlashCmdList = savedSlashList
	_G.UnitName = savedUnitName
	_G.GetRealmName = savedGetRealmName

	if not ok then
		error(err, 2)
	end
end)

runTest("Init: Shift+Left-Click on player hyperlink runs /who instead of InsertLink and arms system mirror", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsSecret = _G.issecretvalue
	local savedTime = _G.time
	local savedIsShiftKeyDown = _G.IsShiftKeyDown
	local savedIsControlKeyDown = _G.IsControlKeyDown
	local savedIsAltKeyDown = _G.IsAltKeyDown
	local savedCFriendList = _G.C_FriendList
	local savedSetItemRef = _G.SetItemRef

	local sentWhoQueries = {}
	local whoToUiFlags = {}
	local insertLinkCalls = 0
	local setItemRefCalls = 0

	_G.UIParent = {}
	_G.InCombatLockdown = function() return false end
	_G.issecretvalue = function() return false end
	_G.time = function() return 1700000100 end
	_G.IsShiftKeyDown = function() return true end
	_G.IsControlKeyDown = function() return false end
	_G.IsAltKeyDown = function() return false end
	_G.C_FriendList = {
		SetWhoToUi = function(flag) table.insert(whoToUiFlags, flag) end,
		SendWho = function(query) table.insert(sentWhoQueries, query) end,
	}
	_G.SetItemRef = function() setItemRefCalls = setItemRefCalls + 1 end
	_G.CreateFrame = function()
		return {
			RegisterEvent = function() end,
			SetScript = function() end,
		}
	end

	local ok, err = pcall(function()
		local testNs = { UI = {} }
		local chunk, loadErr = loadfile("Init.lua")
		assertNotNil(chunk, loadErr)
		chunk("OysterChat", testNs)

		testNs.router = { playerRealm = "Forever" }
		testNs.inputBar = {
			InsertLink = function()
				insertLinkCalls = insertLinkCalls + 1
				return true
			end,
		}

		local handled = testNs:HandleHyperlinkClick("player:Ferris Zeusler-Forever", "|Hplayer:Ferris Zeusler-Forever|h[Ferris Zeusler]|h", "LeftButton")
		assertTrue(handled, "Shift+Left-Click on player link handled")
		assertEqual(insertLinkCalls, 0, "player link is not hijacked by InsertLink")
		assertEqual(setItemRefCalls, 0, "handled directly without falling through to SetItemRef")
		assertEqual(#whoToUiFlags, 1)
		assertFalse(whoToUiFlags[1], "SetWhoToUi(false) called so /who prints to chat")
		assertEqual(#sentWhoQueries, 1)
		assertEqual(sentWhoQueries[1], 'n-"Ferris Zeusler"')
		assertTrue(testNs:IsSystemMirrorArmed(1700000101), "system mirror window armed for /who result")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.issecretvalue = savedIsSecret
	_G.time = savedTime
	_G.IsShiftKeyDown = savedIsShiftKeyDown
	_G.IsControlKeyDown = savedIsControlKeyDown
	_G.IsAltKeyDown = savedIsAltKeyDown
	_G.C_FriendList = savedCFriendList
	_G.SetItemRef = savedSetItemRef

	if not ok then
		error(err, 2)
	end
end)
runTest("Router + Config + Init + Sidebar + InputBar: individual World channel groupings and sectioned alphabetized sidebar", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedGetChanList = _G.GetChannelList
	local savedGetChanName = _G.GetChannelName
	local savedSlashCmdList = _G.SlashCmdList
	local savedSlashOyster = _G.SLASH_OYSTERCHAT1
	local savedDefaultChat = _G.DEFAULT_CHAT_FRAME
	local savedTime = _G.time
	local savedDB = _G.OysterChatDB

	-- 1. Router.ClassifyChannel & Router:Route assign worldChannelId while preserving channelId == "WORLD"
	local r = Router.New()
	local clsGen = Router.ClassifyChannel("1. General - Stormwind City")
	assertTrue(clsGen.isWorld)
	assertEqual(clsGen.channelId, "WORLD")
	assertEqual(clsGen.worldChannelId, "WORLD:GENERAL")

	local clsTrade = Router.ClassifyChannel("2. Trade - City")
	assertEqual(clsTrade.channelId, "WORLD")
	assertEqual(clsTrade.worldChannelId, "WORLD:TRADE")

	local clsServices = Router.ClassifyChannel("4. Trade (Services) - City")
	assertEqual(clsServices.channelId, "WORLD")
	assertEqual(clsServices.worldChannelId, "WORLD:SERVICES")

	local clsLfg = Router.ClassifyChannel("5. LookingForGroup")
	assertEqual(clsLfg.channelId, "WORLD")
	assertEqual(clsLfg.worldChannelId, "WORLD:LFG")

	local clsLocalDef = Router.ClassifyChannel("3. LocalDefense - Elwynn Forest")
	assertEqual(clsLocalDef.channelId, "WORLD")
	assertEqual(clsLocalDef.worldChannelId, "WORLD:LOCALDEFENSE")

	local routeTrade = r:Route("CHAT_MSG_CHANNEL", { channelName = "2. Trade - City" })
	assertEqual(routeTrade.kind, "WORLD")
	assertEqual(routeTrade.channelId, "WORLD")
	assertEqual(routeTrade.worldChannelId, "WORLD:TRADE")

	local function makeSectionWidget(wType, name)
		local scripts = {}
		local w = {
			wType = wType,
			name = name,
			shown = true,
			checked = false,
			text = "",
			focused = false,
			points = {},
			registeredClicks = {},
		}
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint(...) table.insert(self.points, { ... }) end
		function w:ClearAllPoints() self.points = {} end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetToplevel() end
		function w:SetResizeBounds() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks(...) self.registeredClicks = { ... } end
		function w:RegisterEvent() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetTextInsets() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetJustifyH() end
		function w:SetSpacing() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:SetInsertMode() end
		function w:Clear() end
		function w:AddMessage() end
		function w:AddHistoryLine() end
		function w:ScrollToBottom() end
		function w:AtBottom() return true end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetChecked(v) self.checked = v and true or false end
		function w:GetChecked() return self.checked end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor() end
		function w:GetCursorPosition() return #self.text end
		function w:SetCursorPosition() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:IsMouseOver() return false end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(self) self.shown = true end,
				Hide = function(self) self.shown = false end,
				IsShown = function(self) return self.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return {
								SetFromAlpha = function() end,
								SetToAlpha = function() end,
								SetDuration = function() end,
								SetSmoothing = function() end,
							}
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true, points = {} }
			function fs:SetPoint(...) table.insert(self.points, { ... }) end
			function fs:ClearAllPoints() self.points = {} end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			return fs
		end
		return w
	end

	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.ChatFontNormal = {}
	_G.DEFAULT_CHAT_FRAME = { AddMessage = function() end }
	_G.SlashCmdList = {}
	_G.SLASH_OYSTERCHAT1 = nil
	_G.time = function() return 8000 end
	_G.OysterChatDB = nil
	_G.GetChannelList = function()
		return
			1, "General - Stormwind City", false,
			2, "Trade - City", false,
			4, "Trade (Services) - City", false,
			5, "ThiccFishing", false,
			7, "OysterClub", false
	end
	_G.GetChannelName = function(n)
		if n == 1 then return 1, "General - Stormwind City" end
		if n == 2 then return 2, "Trade - City" end
		if n == 4 then return 4, "Trade (Services) - City" end
		if n == 5 then return 5, "ThiccFishing" end
		if n == 7 then return 7, "OysterClub" end
		return 0, nil
	end
	_G.CreateFrame = function(wType, name)
		return makeSectionWidget(wType, name)
	end

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
			IsSecret = function() return false end,
			UI = {},
		}
		for _, path in ipairs({ "UI/MainFrame.lua", "UI/Sidebar.lua", "UI/MessagePane.lua", "UI/InputBar.lua", "UI/UtilityFrame.lua", "Config.lua", "Init.lua" }) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs.Config:RegisterSlashCommands(testNs)
		testNs:RefreshJoinedChannels()

		-- 2. GroupPopup lists individual World channels (#1 General, #2 Trade, #4 Services) and no bundled WORLD checkbox
		testNs:OpenGroupPopup(nil)
		local gp = testNs.Config.groupPopup
		assertNotNil(gp)
		local popupKeys = {}
		local popupLabels = {}
		for _, cb in ipairs(gp.channelCheckPool) do
			if cb:IsShown() and cb.channelKey then
				popupKeys[cb.channelKey] = true
				popupLabels[cb.channelKey] = cb.labelText:GetText()
			end
		end
		assertNil(popupKeys["WORLD"], "bundled WORLD checkbox removed from GroupPopup")
		assertEqual(popupLabels["WORLD:GENERAL"], "#1 General")
		assertEqual(popupLabels["WORLD:TRADE"], "#2 Trade")
		assertEqual(popupLabels["WORLD:SERVICES"], "#4 Services")
		assertEqual(popupLabels["CUSTOM:thiccfishing"], "#5 ThiccFishing")
		assertEqual(popupLabels["CUSTOM:oysterclub"], "#7 OysterClub")
		gp:Hide()

		-- Legacy { WORLD = true } group migrates to checked individual joined World channels on edit
		local legacyGroup = testNs:SaveCustomGroup(nil, "LegacyWorld", { WORLD = true })
		testNs:OpenGroupPopup(legacyGroup.id)
		local legacyChecked = {}
		for _, cb in ipairs(gp.channelCheckPool) do
			if cb:IsShown() and cb.channelKey and cb:GetChecked() then
				legacyChecked[cb.channelKey] = true
			end
		end
		assertNil(legacyChecked["WORLD"], "legacy WORLD key migrated when editing")
		assertTrue(legacyChecked["WORLD:GENERAL"] == true)
		assertTrue(legacyChecked["WORLD:TRADE"] == true)
		assertTrue(legacyChecked["WORLD:SERVICES"] == true)
		gp.saveBtn:GetScript("OnClick")(gp.saveBtn)
		assertNil(legacyGroup.channels["WORLD"], "saving edited legacy group replaces WORLD with individual world channels")
		assertTrue(legacyGroup.channels["WORLD:TRADE"] == true)
		testNs:DeleteCustomGroup(legacyGroup.id)

		-- 3. Individual World channel grouping filters messages, supports direct WORLD:TRADE view, and targets Channel 2
		local tradeGrp = testNs:SaveCustomGroup(nil, "Market", {
			["WORLD:TRADE"] = true,
		})
		testNs:HandleChatEvent("CHAT_MSG_CHANNEL", "WTS [Flask]", "Merchant", nil, "2. Trade - City", nil, nil, nil, 2)
		testNs:HandleChatEvent("CHAT_MSG_CHANNEL", "LFG Deadmines", "Noob", nil, "1. General - Stormwind City", nil, nil, nil, 1)
		testNs:HandleChatEvent("CHAT_MSG_CHANNEL", "WTS Boost", "Booster", nil, "4. Trade (Services) - City", nil, nil, nil, 4)

		testNs:SelectChannel(tradeGrp.id)
		local grpEntries = testNs:GetCurrentViewEntries()
		assertEqual(#grpEntries, 1, "Market group only includes Trade, excluding General and Services")
		assertEqual(grpEntries[1].text, "WTS [Flask]")
		assertEqual(testNs.inputBar.target.chatType, "CHANNEL")
		assertEqual(testNs.inputBar.target.target, 2, "Market group defaults send target to Trade channel 2")

		testNs:ToggleChannelInGroup(tradeGrp.id, "CUSTOM:thiccfishing")
		local sendTargets = testNs:GetSendTargetsForView(tradeGrp.id)
		local hasTradeTarget, hasFishTarget = false, false
		for _, opt in ipairs(sendTargets) do
			if opt.chatType == "CHANNEL" and opt.target == 2 and opt.label == "Channel 2 (Trade)" then
				hasTradeTarget = true
			elseif opt.chatType == "CHANNEL" and opt.target == 5 then
				hasFishTarget = true
			end
		end
		assertTrue(hasTradeTarget, "group send dropdown includes Channel 2 (Trade)")
		assertTrue(hasFishTarget, "group send dropdown includes Channel 5 (ThiccFishing)")

		testNs:SelectChannel("WORLD:TRADE")
		local directTradeEntries, directTradeTitle = testNs:GetCurrentViewEntries()
		assertEqual(#directTradeEntries, 1, "WORLD:TRADE has its own isolated history")
		assertEqual(directTradeEntries[1].text, "WTS [Flask]")
		assertEqual(directTradeTitle, "#2 Trade")
		assertEqual(testNs.inputBar.target.chatType, "CHANNEL")
		assertEqual(testNs.inputBar.target.target, 2)

		-- 4. Second Channel Grouping: each grouping forms its own section with alphabetized child channels underneath
		local socialGrp = testNs:SaveCustomGroup(nil, "GuildHangout", {
			["CUSTOM:oysterclub"] = true,
			GUILD = true,
			["WORLD:GENERAL"] = true,
		})

		local defs = testNs:GetSidebarChannels()
		local actualIds = {}
		local defByIndex = {}
		for i, d in ipairs(defs) do
			actualIds[i] = d.id
			defByIndex[i] = d
		end
		-- Expected order:
		-- HOME -> (alphabetical remaining Home channels: Loot & System, Party / Raid, Say / Yell)
		-- GROUP:Market -> (alphabetical: ThiccFishing, Trade)
		-- GROUP:GuildHangout -> (alphabetical: General, Guild, OysterClub)
		local expectedOrder = {
			"HOME",
			"UTILITY",
			"PARTY_RAID",
			"SAY_YELL",
			tradeGrp.id,
			"CUSTOM:thiccfishing",
			"WORLD:TRADE",
			socialGrp.id,
			"WORLD:GENERAL",
			"GUILD",
			"CUSTOM:oysterclub",
		}
		assertEqual(#actualIds, #expectedOrder, "sidebar contains Home + 2 custom group sections without duplicating claimed channels")
		for i, expId in ipairs(expectedOrder) do
			assertEqual(actualIds[i], expId, "sidebar order mismatch at index " .. tostring(i))
		end
		assertEqual(defByIndex[6].parentGroupId, tradeGrp.id)
		assertEqual(defByIndex[7].parentGroupId, tradeGrp.id)
		assertEqual(defByIndex[9].parentGroupId, socialGrp.id)
		assertEqual(defByIndex[10].parentGroupId, socialGrp.id)
		assertEqual(defByIndex[11].parentGroupId, socialGrp.id)

		-- Verify Sidebar:Refresh() indents child rows (LEFT offset 14) vs section headers (LEFT offset 6)
		local headerRow = testNs.sidebar.channelRows[1]
		local childRow = testNs.sidebar.channelRows[2]
		assertEqual(headerRow.label.points[1][4], 6, "section header uses base left offset 6")
		assertEqual(childRow.label.points[1][4], 14, "child channel row indented to left offset 14")

		-- Collapsing Market hides only Market's children; deleting GuildHangout returns Guild and Oyster - General back under Home alphabetically
		testNs:SetGroupCollapsed(tradeGrp.id, true)
		local collapsedIds = {}
		for _, d in ipairs(testNs:GetSidebarChannels()) do
			table.insert(collapsedIds, d.id)
		end
		assertEqual(collapsedIds[5], tradeGrp.id)
		assertEqual(collapsedIds[6], socialGrp.id, "collapsing Market hides only Market's children")

		testNs:DeleteCustomGroup(socialGrp.id)
		local afterDeleteIds = {}
		for _, d in ipairs(testNs:GetSidebarChannels()) do
			table.insert(afterDeleteIds, d.id)
		end
		-- Expected after deleting GuildHangout:
		-- HOME -> Guild, Loot & System, OysterClub, Party / Raid, Say / Yell -> Market (collapsed)
		local expectedAfterDelete = {
			"HOME",
			"GUILD",
			"UTILITY",
			"CUSTOM:oysterclub",
			"PARTY_RAID",
			"SAY_YELL",
			tradeGrp.id,
		}
		assertEqual(#afterDeleteIds, #expectedAfterDelete, "deleting group restores Home channels alphabetically under Home")
		for i, expId in ipairs(expectedAfterDelete) do
			assertEqual(afterDeleteIds[i], expId, "post-delete sidebar order mismatch at index " .. tostring(i))
		end
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.GetChannelList = savedGetChanList
	_G.GetChannelName = savedGetChanName
	_G.SlashCmdList = savedSlashCmdList
	_G.SLASH_OYSTERCHAT1 = savedSlashOyster
	_G.DEFAULT_CHAT_FRAME = savedDefaultChat
	_G.time = savedTime
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)
runTest("UI/InputBar + Init: Tab/Shift+Tab cycles open DMs and grouping channels without clearing typed text", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedInCombat = _G.InCombatLockdown
	local savedIsInGuild = _G.IsInGuild
	local savedIsSecret = _G.issecretvalue
	local savedIsShift = _G.IsShiftKeyDown
	local savedChatFont = _G.ChatFontNormal
	local savedGetChanList = _G.GetChannelList
	local savedGetChanName = _G.GetChannelName
	local savedTime = _G.time
	local savedDB = _G.OysterChatDB

	local shiftDown = false
	local function makeTabWidget(wType, name)
		local scripts = {}
		local w = {
			wType = wType,
			name = name,
			shown = true,
			checked = false,
			text = "",
			focused = false,
			points = {},
			registeredClicks = {},
		}
		function w:SetAllPoints() end
		function w:SetSize() end
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetPoint(...) table.insert(self.points, { ... }) end
		function w:ClearAllPoints() self.points = {} end
		function w:SetMovable() end
		function w:SetResizable() end
		function w:SetClampedToScreen() end
		function w:SetFrameStrata() end
		function w:SetFrameLevel() end
		function w:SetToplevel() end
		function w:SetResizeBounds() end
		function w:SetNormalTexture() end
		function w:SetHighlightTexture() end
		function w:SetPushedTexture() end
		function w:SetBackdrop() end
		function w:SetBackdropColor() end
		function w:SetBackdropBorderColor() end
		function w:EnableMouse() end
		function w:EnableMouseWheel() end
		function w:RegisterForDrag() end
		function w:RegisterForClicks(...) self.registeredClicks = { ... } end
		function w:RegisterEvent() end
		function w:SetAutoFocus() end
		function w:SetFontObject() end
		function w:SetHistoryLines() end
		function w:SetTextInsets() end
		function w:SetMaxLetters() end
		function w:SetCountInvisibleLetters() end
		function w:SetAltArrowKeyMode() end
		function w:SetJustifyH() end
		function w:SetSpacing() end
		function w:SetFading() end
		function w:SetMaxLines() end
		function w:SetIndentedWordWrap() end
		function w:SetHyperlinksEnabled() end
		function w:SetInsertMode() end
		function w:Clear() end
		function w:AddMessage() end
		function w:AddHistoryLine() end
		function w:ScrollToBottom() end
		function w:AtBottom() return true end
		function w:SetFocus() self.focused = true end
		function w:ClearFocus() self.focused = false end
		function w:HasFocus() return self.focused end
		function w:SetScrollChild() end
		function w:GetVerticalScrollRange() return 0 end
		function w:SetVerticalScroll() end
		function w:SetChecked(v) self.checked = v and true or false end
		function w:GetChecked() return self.checked end
		function w:SetText(t) self.text = t end
		function w:GetText() return self.text end
		function w:SetTextColor() end
		function w:GetCursorPosition() return #self.text end
		function w:SetCursorPosition() end
		function w:Show() self.shown = true end
		function w:Hide() self.shown = false end
		function w:IsShown() return self.shown end
		function w:IsMouseOver() return false end
		function w:SetScript(ev, fn) scripts[ev] = fn end
		function w:GetScript(ev) return scripts[ev] end
		function w:CreateTexture()
			return {
				shown = true,
				Show = function(s) s.shown = true end,
				Hide = function(s) s.shown = false end,
				IsShown = function(s) return s.shown end,
				ClearAllPoints = function() end,
				SetAllPoints = function() end,
				SetPoint = function() end,
				SetSize = function() end,
				SetWidth = function() end,
				SetHeight = function() end,
				SetColorTexture = function() end,
				SetTexture = function() end,
				SetTexCoord = function() end,
				SetBlendMode = function() end,
				SetVertexColor = function() end,
				SetDesaturated = function() end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						IsPlaying = function() return false end,
						Play = function() end,
						Stop = function() end,
						CreateAnimation = function()
							return { SetFromAlpha = function() end, SetToAlpha = function() end, SetDuration = function() end, SetSmoothing = function() end }
						end,
					}
				end,
			}
		end
		function w:CreateFontString()
			local fs = { text = "", shown = true, points = {} }
			function fs:SetPoint(...) table.insert(self.points, { ... }) end
			function fs:ClearAllPoints() self.points = {} end
			function fs:SetJustifyH() end
			function fs:SetWordWrap() end
			function fs:SetTextColor() end
			function fs:SetText(t) self.text = t end
			function fs:GetText() return self.text end
			function fs:GetStringWidth() return 80 end
			function fs:Show() self.shown = true end
			function fs:Hide() self.shown = false end
			return fs
		end
		return w
	end

	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.IsInGuild = function() return true end
	_G.issecretvalue = function() return false end
	_G.IsShiftKeyDown = function() return shiftDown end
	_G.ChatFontNormal = {}
	_G.time = function() return 9000 end
	_G.OysterChatDB = nil
	_G.GetChannelList = function()
		return 1, "General - Stormwind City", false, 2, "Trade - City", false
	end
	_G.GetChannelName = function(n)
		if n == 1 then return 1, "General - Stormwind City" end
		if n == 2 then return 2, "Trade - City" end
		return 0, nil
	end
	_G.CreateFrame = function(wType, name)
		return makeTabWidget(wType, name)
	end

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
			IsSecret = function() return false end,
			UI = {},
		}
		for _, path in ipairs({ "UI/MainFrame.lua", "UI/Sidebar.lua", "UI/MessagePane.lua", "UI/InputBar.lua", "UI/UtilityFrame.lua", "Init.lua" }) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:RefreshJoinedChannels()

		local box = testNs.inputBar.editBox
		local onTab = box:GetScript("OnTabPressed")

		-- 1. Whisper / DM Tab-cycling (2 WoW whispers + 1 Battle.net whisper) preserves typed text
		testNs.sidebar:EnsureDM("WHISPER:Alice", "Alice", false, nil, 100)
		testNs.sidebar:EnsureDM("BN:42", "BobBN", true, 42, 200)
		testNs.sidebar:EnsureDM("WHISPER:Cara", "Cara", false, nil, 300)
		-- dmOrder is most-recent first: Cara, BobBN (BN), Alice
		testNs:SelectChannel("WHISPER:Cara")
		box:SetText("still typing this")
		shiftDown = false

		onTab()
		assertEqual(testNs.inputBar.target.chatType, "BN_WHISPER")
		assertEqual(testNs.inputBar.target.bnetID, 42)
		assertEqual(testNs.selectedView, "BN:42")
		assertEqual(box:GetText(), "still typing this", "Tab keeps typed DM text")

		onTab()
		assertEqual(testNs.inputBar.target.chatType, "WHISPER")
		assertEqual(testNs.inputBar.target.target, "Alice")
		assertEqual(testNs.selectedView, "WHISPER:Alice")
		assertEqual(box:GetText(), "still typing this")

		onTab()
		assertEqual(testNs.inputBar.target.chatType, "WHISPER")
		assertEqual(testNs.inputBar.target.target, "Cara", "Tab wraps back to most recent DM")
		assertEqual(box:GetText(), "still typing this")

		shiftDown = true
		onTab()
		assertEqual(testNs.inputBar.target.chatType, "WHISPER")
		assertEqual(testNs.inputBar.target.target, "Alice", "Shift+Tab reverses DM cycle")
		assertEqual(box:GetText(), "still typing this")
		shiftDown = false

		-- 2. Channel Tab-cycling in HOME child channel (PARTY_RAID) preserves typed text
		testNs:SelectChannel("PARTY_RAID")
		testNs.inputBar:SetTarget("PARTY", nil, nil, "Party", false)
		box:SetText("lol that's great")

		onTab()
		assertEqual(testNs.inputBar.target.chatType, "RAID")
		assertEqual(box:GetText(), "lol that's great", "Tab keeps typed channel text")

		onTab()
		assertEqual(testNs.inputBar.target.chatType, "SAY")
		onTab()
		assertEqual(testNs.inputBar.target.chatType, "YELL")
		onTab()
		assertEqual(testNs.inputBar.target.chatType, "GUILD")
		onTab()
		assertEqual(testNs.inputBar.target.chatType, "PARTY", "Tab wraps through Home channels back to Party")
		assertEqual(box:GetText(), "lol that's great")

		shiftDown = true
		onTab()
		assertEqual(testNs.inputBar.target.chatType, "GUILD", "Shift+Tab reverses Home channel cycle")
		shiftDown = false

		-- 3. Custom Channel Grouping cycling (/1 General, /raid, /yell) from group view & child view
		local opsGrp = testNs:SaveCustomGroup(nil, "Ops", {
			["WORLD:GENERAL"] = true,
			RAID = true,
			YELL = true,
		})
		testNs:SelectChannel(opsGrp.id)
		testNs.inputBar:SetTarget("RAID", nil, nil, "Raid", false)
		box:SetText("pulling in 3")
		onTab()
		assertEqual(testNs.inputBar.target.chatType, "YELL")
		assertEqual(box:GetText(), "pulling in 3")
		onTab()
		assertEqual(testNs.inputBar.target.chatType, "CHANNEL")
		assertEqual(testNs.inputBar.target.target, 1)
		assertEqual(box:GetText(), "pulling in 3")
		onTab()
		assertEqual(testNs.inputBar.target.chatType, "RAID")

		testNs:SelectChannel("WORLD:GENERAL")
		box:SetText("from child view")
		onTab()
		assertEqual(testNs.inputBar.target.chatType, "RAID", "cycling from WORLD:GENERAL uses parent Ops grouping")
		assertEqual(box:GetText(), "from child view")

		-- 4. World / Trade drawer cycles joined World channels (#1 General, #2 Trade)
		testNs:SetWorldDrawerOpen(true)
		testNs.inputBar:SetTarget("CHANNEL", 1, nil, "Channel 1 (General)", false)
		box:SetText("wtb portal")
		onTab()
		assertEqual(testNs.inputBar.target.chatType, "CHANNEL")
		assertEqual(testNs.inputBar.target.target, 2)
		assertEqual(box:GetText(), "wtb portal")
		onTab()
		assertEqual(testNs.inputBar.target.target, 1)
		testNs:SetWorldDrawerOpen(false)

		-- 5. Whisper autocomplete still takes precedence when visible
		testNs:SelectChannel("HOME")
		testNs.inputBar:SetTarget("GUILD", nil, nil, "Guild", false)
		testNs.inputBar.autoCompleteVisible = true
		testNs.inputBar.autoCompleteMatches = {
			{ name = "Alice", label = "Alice" },
			{ name = "Alvin", label = "Alvin" },
		}
		testNs.inputBar.autoCompleteIndex = 1
		testNs.inputBar.RefreshAutoCompleteHighlight = function() end
		onTab()
		assertEqual(testNs.inputBar.autoCompleteIndex, 2, "autocomplete advances index instead of cycling target")
		assertEqual(testNs.inputBar.target.chatType, "GUILD", "target unchanged while autocomplete is open")
		testNs.inputBar.autoCompleteVisible = false

		-- 6. World / Trade drawer pill dropdown lists joined World channels and selects Trade/General
		testNs:SelectChannel(opsGrp.id)
		testNs.inputBar:SetTarget("RAID", nil, nil, "Raid", false)
		testNs:SetWorldDrawerOpen(true)
		assertEqual(testNs.inputBar.pillText:GetText(), "[Raid] >", "pill updates immediately when opening World / Trade drawer")

		testNs.inputBar.pill:GetScript("OnClick")(testNs.inputBar.pill, "LeftButton")
		assertTrue(testNs.inputBar.targetDropdownVisible, "clicking pill in World / Trade opens channel dropdown")
		local worldOpts = {}
		local tradeRow = nil
		for _, r in ipairs(testNs.inputBar.targetDropdownRows) do
			if r:IsShown() and r.targetOpt then
				table.insert(worldOpts, r.targetOpt.label)
				if r.targetOpt.chatType == "CHANNEL" and r.targetOpt.target == 2 then
					tradeRow = r
				end
			end
		end
		assertEqual(#worldOpts, 2, "World / Trade dropdown lists General and Trade")
		assertNotNil(tradeRow, "Trade option present in World / Trade dropdown")

		tradeRow:GetScript("OnClick")(tradeRow, "LeftButton")
		assertFalse(testNs.inputBar.targetDropdownVisible, "selecting Trade closes dropdown")
		assertEqual(testNs.inputBar.target.chatType, "CHANNEL")
		assertEqual(testNs.inputBar.target.target, 2)
		assertEqual(testNs.inputBar.pillText:GetText(), "[Channel 2 (Trade)] >")
		assertTrue(box:HasFocus(), "editBox focused after selecting Trade")

		-- Selecting a World channel does not overwrite underlying custom group's remembered target
		testNs:SetWorldDrawerOpen(false)
		testNs:SelectChannel(opsGrp.id)
		assertEqual(testNs.inputBar.target.chatType, "RAID", "custom group kept its Raid target")

		-- Single joined World channel (e.g. only General outside a city):
		-- clicking [Guild] still opens dropdown so user can switch to General;
		-- clicking [Channel 1 (General)] focuses editBox directly.
		_G.GetChannelList = function()
			return 1, "General - Elwynn Forest", false
		end
		_G.GetChannelName = function(n)
			if n == 1 then return 1, "General - Elwynn Forest" end
			return 0, nil
		end
		testNs:RefreshJoinedChannels()
		testNs:SelectChannel("HOME")
		testNs.inputBar:SetTarget("GUILD", nil, nil, "Guild", false)
		testNs:SetWorldDrawerOpen(true)
		box:ClearFocus()
		testNs.inputBar.pill:GetScript("OnClick")(testNs.inputBar.pill, "LeftButton")
		assertTrue(testNs.inputBar.targetDropdownVisible, "single World channel still opens dropdown when current target differs")
		local genRow = testNs.inputBar.targetDropdownRows[1]
		assertNotNil(genRow and genRow.targetOpt)
		assertEqual(genRow.targetOpt.target, 1)
		genRow:GetScript("OnClick")(genRow, "LeftButton")
		assertEqual(testNs.inputBar.target.chatType, "CHANNEL")
		assertEqual(testNs.inputBar.target.target, 1)

		box:ClearFocus()
		testNs.inputBar.pill:GetScript("OnClick")(testNs.inputBar.pill, "LeftButton")
		assertFalse(testNs.inputBar.targetDropdownVisible, "single World channel skips dropdown when already active")
		assertTrue(box:HasFocus(), "clicking already-active single World channel focuses editBox")

		-- Closing World / Trade drawer hides any open dropdown
		testNs:SetWorldDrawerOpen(false)
		assertFalse(testNs.inputBar.targetDropdownVisible)
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.InCombatLockdown = savedInCombat
	_G.IsInGuild = savedIsInGuild
	_G.issecretvalue = savedIsSecret
	_G.IsShiftKeyDown = savedIsShift
	_G.ChatFontNormal = savedChatFont
	_G.GetChannelList = savedGetChanList
	_G.GetChannelName = savedGetChanName
	_G.time = savedTime
	_G.OysterChatDB = savedDB

	if not ok then
		error(err, 2)
	end
end)
runTest("Reactions: icons, labels, ComputeMsgKey, WrapPlainSegments, Encode/Decode, and secret guards", function()
	local ns, leaked = loadCoreModules()
	assertEqual(#leaked, 0, "global leak check")
	local R = ns.Reactions
	assertNotNil(R, "ns.Reactions loaded")
	assertEqual(R.PREFIX, "OYSTER_RX")
	assertEqual(#R.LIST, 6)

	local expected = {
		{ id = "up", icon = 456032, label = "Thumbs Up" },
		{ id = "down", icon = 456031, label = "Thumbs Down" },
		{ id = "stronk", icon = 236314, label = "Stronk" },
		{ id = "confused", icon = 575588, label = "Confused" },
		{ id = "bomb", icon = 133715, label = "Bomb" },
		{ id = "rip", icon = 237272, label = "RIP" },
	}
	for i, exp in ipairs(expected) do
		assertEqual(R.LIST[i].id, exp.id)
		assertEqual(R.LIST[i].icon, exp.icon)
		assertEqual(R.LIST[i].label, exp.label)
		assertEqual(R.FormatIcon(exp.id, 14), string.format("|T%d:14:14:0:0:64:64:5:59:5:59|t", exp.icon))
	end

	local secretFn = function(v)
		return v == "__SECRET__"
	end

	-- Mention-highlighted text hashes identically to plain text
	local kPlain = R.ComputeMsgKey("CHAT_MSG_GUILD", "Thrall-RealmA", "hey Hammy nice pull!", secretFn)
	local kHighlight = R.ComputeMsgKey("CHAT_MSG_GUILD", "Thrall", "  hey |cffffd200Hammy|r nice pull!  ", secretFn)
	assertNotNil(kPlain)
	assertEqual(kPlain, kHighlight, "mention highlight & realm suffix normalize identically")
	assertEqual(string.sub(kPlain, 1, 2), "G:")

	-- 1-on-1 Whisper & BNet symmetry
	local kWIn = R.ComputeMsgKey("CHAT_MSG_WHISPER", "Jaina", "need port?", secretFn)
	local kWOut = R.ComputeMsgKey("CHAT_MSG_WHISPER_INFORM", "Thrall", "need port?", secretFn)
	assertEqual(kWIn, kWOut, "whisper in/out rxKey symmetry")
	assertEqual(string.sub(kWIn, 1, 2), "W:")

	local kBIn = R.ComputeMsgKey("CHAT_MSG_BN_WHISPER", "FriendA", "ready?", secretFn)
	local kBOut = R.ComputeMsgKey("CHAT_MSG_BN_WHISPER_INFORM", "FriendB", "ready?", secretFn)
	assertEqual(kBIn, kBOut, "bnet whisper in/out rxKey symmetry")
	assertEqual(string.sub(kBIn, 1, 2), "B:")

	-- Secret values rejected
	assertNil(R.ComputeMsgKey("__SECRET__", "Thrall", "hi", secretFn))
	assertNil(R.ComputeMsgKey("CHAT_MSG_GUILD", "__SECRET__", "hi", secretFn))
	assertNil(R.ComputeMsgKey("CHAT_MSG_GUILD", "Thrall", "__SECRET__", secretFn))

	-- Encode / Decode (3-part legacy + 4-part with senderName)
	local encodedAdd = R.EncodePayload(kPlain, "stronk", secretFn)
	assertEqual(encodedAdd, "R1|" .. kPlain .. "|stronk")
	local dKey, dId, dSender = R.DecodePayload(encodedAdd, secretFn)
	assertEqual(dKey, kPlain)
	assertEqual(dId, "stronk")
	assertNil(dSender)

	local encodedFull = R.EncodePayload(kPlain, "stronk", secretFn, "Pulleda Hammy")
	assertEqual(encodedFull, "R1|" .. kPlain .. "|stronk|Pulleda Hammy")
	local fKey, fId, fSender = R.DecodePayload(encodedFull, secretFn)
	assertEqual(fKey, kPlain)
	assertEqual(fId, "stronk")
	assertEqual(fSender, "Pulleda Hammy")

	local encodedRem = R.EncodePayload(kPlain, nil, secretFn, "Pulleda Hammy")
	assertEqual(encodedRem, "R1|" .. kPlain .. "|0|Pulleda Hammy")
	local rKey, rId, rSender = R.DecodePayload(encodedRem, secretFn)
	assertEqual(rKey, kPlain)
	assertNil(rId)
	assertEqual(rSender, "Pulleda Hammy")

	local encodedSanitized = R.EncodePayload(kPlain, "up", secretFn, "  Evil|~Name\n  ")
	assertEqual(encodedSanitized, "R1|" .. kPlain .. "|up|EvilName")

	assertNil(R.DecodePayload("BAD|PAYLOAD", secretFn))
	assertNil(R.DecodePayload("R1|" .. kPlain .. "|invalid", secretFn))
	assertNil(R.DecodePayload("__SECRET__", secretFn))

	-- WrapPlainSegments must never nest existing |H...|h...|h hyperlinks
	local mixed = "check |Hitem:19019:0:0|h[Thunderfury]|h and |Hplayer:Thrall|h[Thrall]|h now!"
	local wrapped = R.WrapPlainSegments(mixed, "oystermsg:" .. kPlain .. "~100~GUILD", secretFn)
	assertTrue(wrapped:find("|Hoystermsg:" .. kPlain .. "~100~GUILD|hcheck |h", 1, true) ~= nil, "wraps leading plain segment")
	assertTrue(wrapped:find("|Hitem:19019:0:0|h[Thunderfury]|h", 1, true) ~= nil, "preserves item link verbatim")
	assertTrue(wrapped:find("|Hoystermsg:" .. kPlain .. "~100~GUILD|h and |h", 1, true) ~= nil, "wraps middle plain segment")
	assertTrue(wrapped:find("|Hplayer:Thrall|h[Thrall]|h", 1, true) ~= nil, "preserves player link verbatim")
	assertTrue(wrapped:find("|Hoystermsg:" .. kPlain .. "~100~GUILD|h now!|h", 1, true) ~= nil, "wraps trailing plain segment")
	-- Ensure no nested |H inside |H...|h
	local depth = 0
	local pos = 1
	while pos <= #wrapped do
		local hs = wrapped:find("|H", pos, true)
		local hc = wrapped:find("|h", pos, true)
		if hs and (not hc or hs < hc) then
			depth = depth + 1
			assertEqual(depth, 1, "hyperlinks must never nest")
			pos = hs + 2
		elseif hc then
			-- skip middle |h and closing |h by toggling cleanly via pattern
			break
		else
			break
		end
	end

	-- FormatBadges preserves canonical order, highlights self, and uses '~' delimiter
	local badges = R.FormatBadges({ Alice = "rip", Bob = "up", Me = "up" }, "DM:W:thrall", kWIn, 1234, "Me", secretFn)
	local idxUp = badges:find("oysterrx:" .. kWIn .. "~1234~up~DM:W:thrall", 1, true)
	local idxRip = badges:find("oysterrx:" .. kWIn .. "~1234~rip~DM:W:thrall", 1, true)
	assertNotNil(idxUp, "up badge present with colon channelId intact")
	assertNotNil(idxRip, "rip badge present")
	assertTrue(idxUp < idxRip, "canonical LIST order preserved")
	assertTrue(badges:find("|cffffd200[" .. R.FormatIcon("up", 13) .. " 2]|r", 1, true) ~= nil, "self reaction highlighted gold")
	assertTrue(badges:find("|cffb8c0cc[" .. R.FormatIcon("rip", 13) .. " 1]|r", 1, true) ~= nil, "other reaction muted")
end)

runTest("History: SetReaction enforces single reaction per user, switches, removes, copies safely, and guards secrets", function()
	local ns = loadCoreModules()
	local secretFn = function(v)
		return v == "__SECRET__"
	end
	local hist = ns.History.New({ isSecretFn = secretFn })
	local rxKey = ns.Reactions.ComputeMsgKey("CHAT_MSG_GUILD", "Thrall", "For the Horde!", secretFn)
	hist:Add("GUILD", { ts = 100, author = "Thrall", text = "For the Horde!", event = "CHAT_MSG_GUILD", rxKey = rxKey })

	-- Add
	local ch, rec = hist:SetReaction({ "GUILD" }, rxKey, "Sylvanas", "up", 100)
	assertEqual(ch, "GUILD")
	assertEqual(rec.reactions.Sylvanas, "up")

	-- Defensive copy check
	rec.reactions.Sylvanas = "bomb"
	local fetched = hist:FindEntryByRxKey("GUILD", rxKey, 100)
	assertEqual(fetched.reactions.Sylvanas, "up", "FindEntryByRxKey returns defensive copy")

	-- Switch (single reaction per user)
	hist:SetReaction({ "GUILD" }, rxKey, "Sylvanas", "stronk", 100)
	fetched = hist:FindEntryByRxKey("GUILD", rxKey, 100)
	assertEqual(fetched.reactions.Sylvanas, "stronk")

	-- Secret guards
	assertNil(hist:SetReaction({ "GUILD" }, "__SECRET__", "Sylvanas", "up", 100))
	assertNil(hist:SetReaction({ "GUILD" }, rxKey, "__SECRET__", "up", 100))
	assertNil(hist:SetReaction({ "GUILD" }, rxKey, "Sylvanas", "__SECRET__", 100))

	-- Remove clears table when empty
	hist:SetReaction({ "GUILD" }, rxKey, "Sylvanas", nil, 100)
	fetched = hist:FindEntryByRxKey("GUILD", rxKey, 100)
	assertNil(fetched.reactions, "empty reactions table cleared to nil")
end)

runTest("Init + ReactionPicker + MessagePane: double-click, timestamp right-click, toggle wire send, incoming addon msgs, tooltip", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedGetTime = _G.GetTime
	local savedUnitName = _G.UnitName
	local savedGameTooltip = _G.GameTooltip
	local savedChatInfo = _G.C_ChatInfo
	local savedBNet = _G.C_BattleNet
	local savedBNSend = _G.BNSendGameData
	local savedGetCursor = _G.GetCursorPosition
	local savedIsSecret = _G.issecretvalue
	local savedDB = _G.OysterChatDB
	local savedDate = _G.date
	local savedTime = _G.time
	local savedUISpecial = _G.UISpecialFrames
	local savedSetItemRef = _G.SetItemRef

	local ok, err = pcall(function()
		local nowTime = 10.0
		local sentAddon = {}
		local sentBN = {}
		local registeredPrefixes = {}
		local tooltipLines = {}
		local tooltipShown = false
		local scrollScripts = {}
		local createdFrames = {}

		local function makeMockFrame(frameType, name)
			local f = {
				_type = frameType,
				_name = name,
				_scripts = {},
				_shown = false,
				_messages = {},
				_offset = 0,
				SetScript = function(self, s, fn)
					self._scripts[s] = fn
					if name == "OysterChatMessageFrame" then
						scrollScripts[s] = fn
					end
				end,
				GetScript = function(self, s) return self._scripts[s] end,
				Show = function(self) self._shown = true; if self._scripts.OnShow then self._scripts.OnShow(self) end end,
				Hide = function(self) self._shown = false; if self._scripts.OnHide then self._scripts.OnHide(self) end end,
				IsShown = function(self) return self._shown end,
				IsMouseOver = function() return false end,
				GetEffectiveScale = function() return 1 end,
				GetScrollOffset = function(self) return self._offset end,
				SetScrollOffset = function(self, v) self._offset = v end,
				Clear = function(self) self._messages = {} end,
				AddMessage = function(self, msg) table.insert(self._messages, msg) end,
				CreateFontString = function()
					return setmetatable({}, { __index = function() return function() end end })
				end,
				CreateTexture = function()
					return setmetatable({}, { __index = function() return function() end end })
				end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						CreateAnimation = function()
							return setmetatable({}, { __index = function() return function() end end })
						end,
						Play = function() end,
						Stop = function() end,
						IsPlaying = function() return false end,
					}
				end,
			}
			setmetatable(f, { __index = function() return function() end end })
			table.insert(createdFrames, f)
			if name then
				_G[name] = f
			end
			return f
		end

		_G.CreateFrame = makeMockFrame
		_G.UIParent = makeMockFrame("Frame", "UIParent")
		_G.GetTime = function() return nowTime end
		_G.GetCursorPosition = function() return 400, 300 end
		_G.UnitName = function() return "MePlayer" end
		_G.issecretvalue = function(v) return v == "__SECRET__" end
		_G.date = function() return "12:00" end
		_G.time = function() return 1700000000 end
		_G.UISpecialFrames = {}
		_G.SetItemRef = function() error("SetItemRef must not be called for oyster reaction links") end
		_G.GameTooltip = {
			SetOwner = function() tooltipLines = {} end,
			AddLine = function(_, text) table.insert(tooltipLines, text) end,
			Show = function() tooltipShown = true end,
			Hide = function() tooltipShown = false end,
			IsOwned = function() return true end,
		}
		_G.C_ChatInfo = {
			RegisterAddonMessagePrefix = function(p) table.insert(registeredPrefixes, p); return true end,
			SendAddonMessage = function(prefix, payload, dist, target)
				table.insert(sentAddon, { prefix = prefix, payload = payload, dist = dist, target = target })
				return 0
			end,
		}
		_G.C_BattleNet = {
			GetAccountInfoByID = function(id)
				if id == 42 then
					return { bnetAccountID = 42, accountName = "BNetPal", gameAccountInfo = { gameAccountID = 9001 } }
				end
				return nil
			end,
			GetNumFriends = function() return 1 end,
			GetFriendAccountInfo = function()
				return { bnetAccountID = 42, accountName = "BNetPal", gameAccountInfo = { gameAccountID = 9001, characterName = "PalChar" } }
			end,
		}
		_G.BNSendGameData = function(gid, prefix, payload)
			table.insert(sentBN, { gid = gid, prefix = prefix, payload = payload })
		end
		_G.OysterChatDB = nil

		local testNs = { UI = {} }
		for _, path in ipairs({
			"Core/History.lua",
			"Core/Reactions.lua",
			"Core/Router.lua",
			"Core/ChannelOrganizer.lua",
			"Core/SlashParser.lua",
			"Core/KeywordMatcher.lua",
			"Core/AutoComplete.lua",
			"UI/MessagePane.lua",
			"UI/ReactionPicker.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, "failed to load " .. path .. ": " .. tostring(loadErr))
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		assertEqual(registeredPrefixes[1], "OYSTER_RX", "registers OYSTER_RX prefix")

		local pane = testNs.UI.MessagePane:Create(_G.UIParent, testNs)
		testNs.messagePane = pane
		testNs.selectedView = "GUILD"
		assertNotNil(scrollScripts.OnHyperlinkEnter, "MessagePane wires OnHyperlinkEnter")
		assertNotNil(scrollScripts.OnHyperlinkLeave, "MessagePane wires OnHyperlinkLeave")

		-- Seed a guild message with rxKey
		local rxKey = testNs.Reactions.ComputeMsgKey("CHAT_MSG_GUILD", "Thrall", "gratz on loot!", _G.issecretvalue)
		testNs.history:Add("GUILD", {
			ts = 500,
			author = "Thrall",
			text = "gratz on loot!",
			event = "CHAT_MSG_GUILD",
			channelId = "GUILD",
			rxKey = rxKey,
		})
		testNs:RenderActiveView()
		local line = pane:GetScrollFrame()._messages[1]
		assertTrue(line:find("|Hoysterts:" .. rxKey .. "~500~GUILD|h", 1, true) ~= nil, "timestamp link emitted")
		assertTrue(line:find("|Hoystermsg:" .. rxKey .. "~500~GUILD|hgratz on loot!|h", 1, true) ~= nil, "message link emitted")

		-- Double left-click on message opens reaction picker
		testNs:HandleHyperlinkClick("oystermsg:" .. rxKey .. "~500~GUILD", "gratz on loot!", "LeftButton")
		assertFalse(testNs.UI.ReactionPicker:IsShown(), "single click does not open picker")
		nowTime = 10.25
		testNs:HandleHyperlinkClick("oystermsg:" .. rxKey .. "~500~GUILD", "gratz on loot!", "LeftButton")
		assertTrue(testNs.UI.ReactionPicker:IsShown(), "double click opens picker")
		testNs.UI.ReactionPicker:Hide()

		-- Right-click on timestamp opens reaction picker
		testNs:HandleHyperlinkClick("oysterts:" .. rxKey .. "~500~GUILD", "[12:00]", "RightButton")
		assertTrue(testNs.UI.ReactionPicker:IsShown(), "right-click timestamp opens picker")
		testNs.UI.ReactionPicker:Hide()

		-- Incoming CHAT_MSG_ADDON adds reaction and updates line + scroll offset preserved
		pane:GetScrollFrame():SetScrollOffset(3)
		assertTrue(testNs:HandleAddonMessage("OYSTER_RX", "R1|" .. rxKey .. "|up", "GUILD", "Sylvanas-RealmB"))
		assertEqual(pane:GetScrollFrame():GetScrollOffset(), 3, "scroll offset preserved on re-render")
		line = pane:GetScrollFrame()._messages[1]
		assertTrue(line:find("oysterrx:" .. rxKey .. "~500~up~GUILD", 1, true) ~= nil, "badge rendered for incoming guild reaction")

		-- Hover tooltip shows label & reactor
		scrollScripts.OnHyperlinkEnter(pane:GetScrollFrame(), "oysterrx:" .. rxKey .. "~500~up~GUILD", "[icon 1]")
		assertTrue(tooltipShown)
		assertTrue(tooltipLines[1]:find("Thumbs Up", 1, true) ~= nil)
		assertEqual(tooltipLines[2], "Sylvanas")
		scrollScripts.OnHyperlinkLeave(pane:GetScrollFrame(), "oysterrx:" .. rxKey .. "~500~up~GUILD", "[icon 1]")
		assertFalse(tooltipShown)

		-- Clicking badge toggles local user's reaction ON and sends GUILD wire message with full name
		testNs:HandleHyperlinkClick("oysterrx:" .. rxKey .. "~500~up~GUILD", "[icon 1]", "LeftButton")
		assertEqual(#sentAddon, 1)
		assertEqual(sentAddon[1].prefix, "OYSTER_RX")
		assertEqual(sentAddon[1].dist, "GUILD")
		assertEqual(sentAddon[1].payload, "R1|" .. rxKey .. "|up|MePlayer")
		local rec = testNs.history:FindEntryByRxKey("GUILD", rxKey, 500)
		assertEqual(rec.reactions.MePlayer, "up")
		assertEqual(rec.reactions.Sylvanas, "up")

		-- Clicking same badge again removes local user's reaction and sends "0"
		testNs:HandleHyperlinkClick("oysterrx:" .. rxKey .. "~500~up~GUILD", "[icon 2]", "LeftButton")
		assertEqual(sentAddon[2].payload, "R1|" .. rxKey .. "|0|MePlayer")
		rec = testNs.history:FindEntryByRxKey("GUILD", rxKey, 500)
		assertNil(rec.reactions.MePlayer)
		assertEqual(rec.reactions.Sylvanas, "up")

		-- Battle.net whisper reaction send + receive
		local bnKey = testNs.Reactions.ComputeMsgKey("CHAT_MSG_BN_WHISPER", "BNetPal", "yo", _G.issecretvalue)
		testNs.history:Add("DM:BN:42", {
			ts = 600,
			author = "BNetPal",
			text = "yo",
			event = "CHAT_MSG_BN_WHISPER",
			bnetID = 42,
			channelId = "DM:BN:42",
			rxKey = bnKey,
		})
		assertTrue(testNs:ToggleReaction("DM:BN:42", bnKey, 600, "bomb"))
		assertEqual(#sentBN, 1)
		assertEqual(sentBN[1].gid, 9001)
		assertEqual(sentBN[1].payload, "R1|" .. bnKey .. "|bomb|MePlayer")
		assertTrue(testNs:HandleBNAddonMessage("OYSTER_RX", "R1|" .. bnKey .. "|rip", "WHISPER", 9001))
		local bnRec = testNs.history:FindEntryByRxKey("DM:BN:42", bnKey, 600)
		assertEqual(bnRec.reactions.PalChar, "rip")

		-- WoW Forever regression: UnitName("player") returns only "Pulleda", while full name is "Pulleda Hammy"
		local savedUnitGUID = _G.UnitGUID
		local savedGetPlayerInfoByGUID = _G.GetPlayerInfoByGUID
		local savedGetUnitName = _G.GetUnitName
		local savedUnitFullName = _G.UnitFullName
		_G.UnitName = function() return "Pulleda" end
		_G.UnitGUID = function() return "Player-1234-ABCD" end
		_G.GetPlayerInfoByGUID = function(g)
			if g == "Player-1234-ABCD" then
				return "Warrior", "WARRIOR", "Human", "Human", 2, "Pulleda Hammy", "Forever"
			end
			return nil
		end
		_G.GetUnitName = function() return "Pulleda" end
		_G.UnitFullName = function() return "Pulleda", "Forever" end
		testNs.cachedLocalPlayerFullName = nil

		local fKey = testNs.Reactions.ComputeMsgKey("CHAT_MSG_GUILD", "Pulleda Hammy", "Damn that's a long flight", _G.issecretvalue)
		testNs.history:Add("GUILD", {
			ts = 700,
			author = "Pulleda Hammy",
			text = "Damn that's a long flight",
			event = "CHAT_MSG_GUILD",
			channelId = "GUILD",
			rxKey = fKey,
		})
		local sentBefore = #sentAddon
		assertTrue(testNs:ToggleReaction("GUILD", fKey, 700, "stronk"))
		assertEqual(#sentAddon, sentBefore + 1)
		assertEqual(sentAddon[#sentAddon].payload, "R1|" .. fKey .. "|stronk|Pulleda Hammy")

		-- Echo with full Forever name keeps count 1 under "Pulleda Hammy"
		assertTrue(testNs:HandleAddonMessage("OYSTER_RX", sentAddon[#sentAddon].payload, "GUILD", "Pulleda Hammy-Forever"))
		local fRec = testNs.history:FindEntryByRxKey("GUILD", fKey, 700)
		local reactorCount = 0
		for _ in pairs(fRec.reactions or {}) do
			reactorCount = reactorCount + 1
		end
		assertEqual(reactorCount, 1, "no duplicate entry for Pulleda Hammy")
		assertEqual(fRec.reactions["Pulleda Hammy"], "stronk")
		assertNil(fRec.reactions.Pulleda)

		-- Second player sharing the same first name ("Pulleda Jones") stays distinct
		assertTrue(testNs:HandleAddonMessage("OYSTER_RX", "R1|" .. fKey .. "|stronk|Pulleda Jones", "GUILD", "Pulleda Jones-Forever"))
		fRec = testNs.history:FindEntryByRxKey("GUILD", fKey, 700)
		reactorCount = 0
		for _ in pairs(fRec.reactions or {}) do
			reactorCount = reactorCount + 1
		end
		assertEqual(reactorCount, 2, "two players sharing first name remain distinct")
		assertEqual(fRec.reactions["Pulleda Hammy"], "stronk")
		assertEqual(fRec.reactions["Pulleda Jones"], "stronk")

		scrollScripts.OnHyperlinkEnter(pane:GetScrollFrame(), "oysterrx:" .. fKey .. "~700~stronk~GUILD", "[icon 2]")
		assertEqual(tooltipLines[2], "Pulleda Hammy, Pulleda Jones")

		-- Echo with truncated sender "Pulleda-Forever" still prefers wire full name "Pulleda Hammy"
		assertTrue(testNs:HandleAddonMessage("OYSTER_RX", "R1|" .. fKey .. "|stronk|Pulleda Hammy", "GUILD", "Pulleda-Forever"))
		fRec = testNs.history:FindEntryByRxKey("GUILD", fKey, 700)
		reactorCount = 0
		for _ in pairs(fRec.reactions or {}) do
			reactorCount = reactorCount + 1
		end
		assertEqual(reactorCount, 2, "truncated echo does not introduce duplicate Pulleda")

		-- Toggling off removes only "Pulleda Hammy", leaving "Pulleda Jones" intact
		assertTrue(testNs:ToggleReaction("GUILD", fKey, 700, "stronk"))
		assertEqual(sentAddon[#sentAddon].payload, "R1|" .. fKey .. "|0|Pulleda Hammy")
		testNs:HandleAddonMessage("OYSTER_RX", sentAddon[#sentAddon].payload, "GUILD", "Pulleda Hammy-Forever")
		fRec = testNs.history:FindEntryByRxKey("GUILD", fKey, 700)
		assertNil(fRec.reactions["Pulleda Hammy"])
		assertEqual(fRec.reactions["Pulleda Jones"], "stronk")

		_G.UnitGUID = savedUnitGUID
		_G.GetPlayerInfoByGUID = savedGetPlayerInfoByGUID
		_G.GetUnitName = savedGetUnitName
		_G.UnitFullName = savedUnitFullName
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.GetTime = savedGetTime
	_G.UnitName = savedUnitName
	_G.GameTooltip = savedGameTooltip
	_G.C_ChatInfo = savedChatInfo
	_G.C_BattleNet = savedBNet
	_G.BNSendGameData = savedBNSend
	_G.GetCursorPosition = savedGetCursor
	_G.issecretvalue = savedIsSecret
	_G.OysterChatDB = savedDB
	_G.date = savedDate
	_G.time = savedTime
	_G.UISpecialFrames = savedUISpecial
	_G.SetItemRef = savedSetItemRef

	if not ok then
		error(err, 2)
	end
end)
runTest("Emote Tray + ReplaceChatIcons: reaction tags, {dead}/{wipe}, hidden easter eggs, and cursor insertion", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedUISpecial = _G.UISpecialFrames
	local savedGameTooltip = _G.GameTooltip
	local savedDB = _G.OysterChatDB
	local savedInCombat = _G.InCombatLockdown

	local ok, err = pcall(function()
		local function makeMockWidget(frameType, name)
			local w = {
				_type = frameType,
				_name = name,
				_scripts = {},
				_shown = false,
				_text = "",
				_cursor = 0,
				_focused = false,
				_vscroll = 0,
				SetScript = function(self, s, fn) self._scripts[s] = fn end,
				GetScript = function(self, s) return self._scripts[s] end,
				Show = function(self) self._shown = true; if self._scripts.OnShow then self._scripts.OnShow(self) end end,
				Hide = function(self) self._shown = false; if self._scripts.OnHide then self._scripts.OnHide(self) end end,
				IsShown = function(self) return self._shown end,
				IsMouseOver = function() return false end,
				SetText = function(self, t) self._text = t or "" end,
				GetText = function(self) return self._text end,
				SetCursorPosition = function(self, p) self._cursor = p or 0 end,
				GetCursorPosition = function(self) return self._cursor end,
				SetFocus = function(self) self._focused = true end,
				ClearFocus = function(self) self._focused = false end,
				HasFocus = function(self) return self._focused end,
				SetVerticalScroll = function(self, v) self._vscroll = v end,
				GetVerticalScroll = function(self) return self._vscroll end,
				CreateFontString = function()
					return setmetatable({}, { __index = function() return function() end end })
				end,
				CreateTexture = function()
					return setmetatable({}, { __index = function() return function() end end })
				end,
				CreateAnimationGroup = function()
					return {
						SetLooping = function() end,
						CreateAnimation = function()
							return setmetatable({}, { __index = function() return function() end end })
						end,
						Play = function() end,
						Stop = function() end,
						IsPlaying = function() return false end,
					}
				end,
			}
			setmetatable(w, { __index = function() return function() end end })
			if name then
				_G[name] = w
			end
			return w
		end

		_G.CreateFrame = makeMockWidget
		_G.UIParent = makeMockWidget("Frame", "UIParent")
		_G.issecretvalue = function(v) return v == "__SECRET__" end
		_G.ChatFontNormal = {}
		_G.UISpecialFrames = {}
		_G.InCombatLockdown = function() return false end
		_G.OysterChatDB = nil
		_G.GameTooltip = {
			SetOwner = function() end,
			AddLine = function() end,
			Show = function() end,
			Hide = function() end,
		}

		local testNs = { UI = {} }
		for _, path in ipairs({
			"Core/History.lua",
			"Core/Reactions.lua",
			"Core/Router.lua",
			"Core/ChannelOrganizer.lua",
			"Core/SlashParser.lua",
			"Core/KeywordMatcher.lua",
			"Core/AutoComplete.lua",
			"UI/InputBar.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, "failed to load " .. path .. ": " .. tostring(loadErr))
			chunk("OysterChat", testNs)
		end

		-- 1. Reaction {tag} shortcodes render even when easter eggs are OFF
		local rxRendered = testNs.ReplaceChatIcons("{thumbsup} {thumbsdown} {stronk} {confused} {bomb} {rip}", false)
		for _, id in ipairs({ 456032, 456031, 236314, 575588, 133715, 237272 }) do
			assertTrue(rxRendered:find("|T" .. tostring(id) .. ":0:0:0:0:64:64:4:60:4:60|t", 1, true) ~= nil, "missing reaction icon " .. id)
		end

		-- 2. {dead} and {wipe} map to FeignDeath, while {rip} maps to skull 237272
		local deadRendered = testNs.ReplaceChatIcons("{dead} {wipe} {rip}", true)
		local _, feignCount = string.gsub(deadRendered, "Ability_Rogue_FeignDeath", "")
		assertEqual(feignCount, 2, "{dead} and {wipe} both render FeignDeath")
		assertTrue(deadRendered:find("|T237272:0:0:0:0:64:64:4:60:4:60|t", 1, true) ~= nil, "{rip} renders new skull 237272")

		-- 3. Hidden easter eggs are excluded from OYSTER_EMOTES catalog
		local catalogTags = {}
		for _, item in ipairs(testNs.Reactions.OYSTER_EMOTES) do
			catalogTags[item.tag] = true
		end
		for _, hidden in ipairs({ "tf", "thunderfury", "blizzard", "blizz", "wow" }) do
			assertNil(catalogTags[hidden], "hidden easter egg must not appear in tray: " .. hidden)
		end
		assertEqual(#testNs.Reactions.BLIZZARD_EMOTES, 8)
		assertEqual(#testNs.Reactions.OYSTER_EMOTES, 23)

		-- 4. InputBar emote button & two-section scrollable tray
		local barParent = makeMockWidget("Frame")
		testNs.inputBar = testNs.UI.InputBar:Create(barParent, testNs)
		assertNotNil(testNs.inputBar.emoteBtn, "emoteBtn created on InputBar")

		testNs.inputBar.emoteBtn:GetScript("OnClick")(testNs.inputBar.emoteBtn)
		assertTrue(testNs.inputBar.emoteTrayVisible, "clicking emoteBtn opens tray")
		assertEqual(#testNs.inputBar.blizzardEmoteButtons, 8)
		assertEqual(#testNs.inputBar.oysterEmoteButtons, 23)

		-- Scroll wheel clamps between 0 and maxScroll
		local sf = testNs.inputBar.emoteScrollFrame
		sf:GetScript("OnMouseWheel")(sf, 1)
		assertEqual(sf:GetVerticalScroll(), 0, "scroll clamps at 0")
		sf:GetScript("OnMouseWheel")(sf, -1)
		assertTrue(sf:GetVerticalScroll() > 0 or testNs.inputBar.emoteScrollMax == 0, "scroll moves down when scrollable")

		-- Clicking an emote inserts '{tag} ' at cursor position and keeps focus
		local box = testNs.inputBar.editBox
		box:SetText("hello world")
		box:SetCursorPosition(6)
		local thumbsBtn = testNs.inputBar.oysterEmoteButtons[1]
		assertEqual(thumbsBtn.emoteTag, "thumbsup")
		thumbsBtn:GetScript("OnClick")(thumbsBtn)
		assertFalse(testNs.inputBar.emoteTrayVisible, "tray hides after inserting emote")
		assertEqual(box:GetText(), "hello {thumbsup} world", "inserts {thumbsup} with trailing space at cursor")
		assertEqual(box:GetCursorPosition(), 6 + #"{thumbsup} ", "cursor advances past inserted token")
		assertTrue(box:HasFocus(), "editBox retains focus after emote insertion")

		-- Clicking a Blizzard marker inserts at cursor too
		testNs.inputBar:ToggleEmoteTray()
		local starBtn = testNs.inputBar.blizzardEmoteButtons[1]
		assertEqual(starBtn.emoteTag, "star")
		starBtn:GetScript("OnClick")(starBtn)
		assertEqual(box:GetText(), "hello {thumbsup} {star} world")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.UISpecialFrames = savedUISpecial
	_G.GameTooltip = savedGameTooltip
	_G.OysterChatDB = savedDB
	_G.InCombatLockdown = savedInCombat

	if not ok then
		error(err, 2)
	end
end)

--------------------------------------------------------------------------------
-- Unknown Language Prefix (CHAT_MSG_SAY / YELL / MONSTER_* / WHISPER)
--------------------------------------------------------------------------------
runTest("Init + History: shows [Language] only for languages the character does not understand", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedDB = _G.OysterChatDB
	local savedInCombat = _G.InCombatLockdown
	local savedSlash = _G.SlashCmdList
	local savedChatInfo = _G.C_ChatInfo
	local savedGetNumLanguages = _G.GetNumLanguages
	local savedGetLanguageByIndex = _G.GetLanguageByIndex
	local savedGetDefaultLanguage = _G.GetDefaultLanguage
	local savedGetAlternativeDefaultLanguage = _G.GetAlternativeDefaultLanguage

	local secretLang = makeSecretProxy("languageName")
	local secretLangId = makeSecretProxy("languageID")
	local secretText = makeSecretProxy("text")

	local function makeLangWidget()
		local w = { messages = {}, shown = true, scripts = {}, events = {} }
		local noop = function() end
		local mt = {
			__index = function(self, k)
				local v = rawget(self, k)
				if v ~= nil then return v end
				return noop
			end,
		}
		setmetatable(w, mt)
		w.SetScript = function(self, name, fn) self.scripts[name] = fn end
		w.GetScript = function(self, name) return self.scripts[name] end
		w.RegisterEvent = function(self, ev) self.events[ev] = true end
		w.AddMessage = function(self, msg, r, g, b)
			table.insert(self.messages, { msg = msg, r = r, g = g, b = b })
		end
		w.GetWidth = function() return 400 end
		w.GetHeight = function() return 300 end
		w.GetEffectiveScale = function() return 1 end
		w.GetText = function() return "" end
		w.IsShown = function(self) return self.shown end
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.CreateTexture = function() return makeLangWidget() end
		w.CreateAnimationGroup = function()
			return {
				SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
				CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
			}
		end
		w.CreateFontString = function()
			local fs = { text = "", shown = true }
			fs.SetPoint = noop; fs.ClearAllPoints = noop; fs.SetJustifyH = noop; fs.SetWordWrap = noop; fs.SetTextColor = noop
			fs.SetText = function(self, t) self.text = t end; fs.GetText = function(self) return self.text end; fs.GetStringWidth = function() return 80 end
			fs.Show = function(self) self.shown = true end; fs.Hide = function(self) self.shown = false end; fs.IsShown = function(self) return self.shown end
			return fs
		end
		return w
	end

	_G.CreateFrame = function() return makeLangWidget() end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.C_ChatInfo = { InChatMessagingLockdown = function() return false end }
	_G.issecretvalue = function(v)
		return v == secretLang or v == secretLangId or v == secretText
	end

	-- Horde character knowing Orcish (1) and Gutterspeak (33)
	_G.GetNumLanguages = function() return 2 end
	_G.GetLanguageByIndex = function(i)
		if i == 1 then return "Orcish", 1 end
		if i == 2 then return "Gutterspeak", 33 end
	end
	_G.GetDefaultLanguage = function() return "Orcish", 1 end
	_G.GetAlternativeDefaultLanguage = function() return nil end

	local ok, err = pcall(function()
		local function assertHas(haystack, needle, label)
			assertTrue(type(haystack) == "string" and string.find(haystack, needle, 1, true) ~= nil,
				(label or "assertHas") .. " (expected '" .. tostring(needle) .. "' in '" .. tostring(haystack) .. "')")
		end
		local function assertNotHas(haystack, needle, label)
			assertTrue(type(haystack) ~= "string" or string.find(haystack, needle, 1, true) == nil,
				(label or "assertNotHas") .. " (did not expect '" .. tostring(needle) .. "' in '" .. tostring(haystack) .. "')")
		end

		-- 1. History preserves string languageName and rejects secret languageName
		local h = History.New({ isSecretFn = _G.issecretvalue })
		assertTrue(h:Add("YELL", { ts = 100, author = "Lit Tek", text = "faergas uden ador thor", event = "CHAT_MSG_YELL", languageName = "Common" }), "History stores valid languageName")
		assertFalse(h:Add("YELL", { ts = 101, author = "Bad", text = "msg", event = "CHAT_MSG_YELL", languageName = secretLang }), "History rejects secret languageName")
		local got = h:Get("YELL")
		assertEqual(#got, 1)
		assertEqual(got[1].languageName, "Common", "History:Get preserves languageName")

		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
		}
		for _, path in ipairs({
			"UI/MainFrame.lua",
			"UI/Sidebar.lua",
			"UI/MessagePane.lua",
			"UI/InputBar.lua",
			"UI/UtilityFrame.lua",
			"UI/Toast.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", testNs)
		end

		testNs:InitializeDB()
		testNs:InitializeUI()
		testNs:SetSplitUtilityWindow(true)

		local function lastRendered()
			local msgs = testNs.messagePane.scrollFrame.messages
			return msgs[#msgs] and msgs[#msgs].msg
		end

		-- 2. Unknown Common yell shows [Common] prefix and persists languageName
		testNs:HandleChatEvent("CHAT_MSG_YELL", "faergas uden ador thor", "Lit Tek", "Common", "", "", "", 0, 0, "", 7, 1, "Player-1-ALL")
		local yellEntries = testNs.history:Get("YELL")
		assertEqual(#yellEntries, 1)
		assertEqual(yellEntries[1].languageName, "Common", "HandleChatEvent persists unknown languageName")
		assertHas(lastRendered(), "[Lit Tek]|h: [Common] faergas uden ador thor", "Unknown Common yell shows [Common] prefix")
		assertHas(testNs.FormatEntry(yellEntries[1]), "[Lit Tek]|h: [Common] faergas uden ador thor", "FormatEntry preserves [Common] prefix")

		-- 3. Default known Orcish say has NO prefix
		testNs:HandleChatEvent("CHAT_MSG_SAY", "zug zug", "Thrall", "Orcish", "", "", "", 0, 0, "", 1, 2, "Player-1-ORC")
		assertNil(testNs.history:Get("SAY")[1].languageName, "Known Orcish not saved as unknown")
		assertNotHas(lastRendered(), "[Orcish]", "Known Orcish say omits prefix")

		-- 4. Non-default known Gutterspeak say has NO prefix
		testNs:HandleChatEvent("CHAT_MSG_SAY", "dark lady watch over you", "Sylvanas", "Gutterspeak", "", "", "", 0, 0, "", 33, 3, "Player-1-UND")
		assertNil(testNs.history:Get("SAY")[2].languageName, "Known Gutterspeak not saved as unknown")
		assertNotHas(lastRendered(), "[Gutterspeak]", "Non-default known Gutterspeak say omits prefix")

		-- 5. Unknown Darnassian say shows [Darnassian] prefix
		testNs:HandleChatEvent("CHAT_MSG_SAY", "ishnu alah", "Tyrande", "Darnassian", "", "", "", 0, 0, "", 2, 4, "Player-1-NE")
		assertEqual(testNs.history:Get("SAY")[3].languageName, "Darnassian")
		assertHas(lastRendered(), "[Tyrande]|h: [Darnassian] ishnu alah", "Unknown Darnassian say shows [Darnassian] prefix")

		-- 6. Empty or nil languageName shows no prefix
		testNs:HandleChatEvent("CHAT_MSG_SAY", "plain empty", "Anon", "", "", "", "", 0, 0, "", 0, 5, "Player-1-A")
		assertNil(testNs.history:Get("SAY")[4].languageName)
		assertHas(lastRendered(), "[Anon]|h: plain empty")
		testNs:HandleChatEvent("CHAT_MSG_SAY", "plain nil", "Anon2", nil, "", "", "", 0, 0, "", nil, 6, "Player-1-B")
		assertNil(testNs.history:Get("SAY")[5].languageName)
		assertHas(lastRendered(), "[Anon2]|h: plain nil")

		-- 7. Secret languageName / languageID do not error, do not persist, and emit no prefix
		local sayBefore = #testNs.history:Get("SAY")
		testNs:HandleChatEvent("CHAT_MSG_SAY", "secret lang", "SecGuy", secretLang, "", "", "", 0, 0, "", secretLangId, 7, "Player-1-S")
		assertEqual(#testNs.history:Get("SAY"), sayBefore + 1)
		assertNil(testNs.history:Get("SAY")[sayBefore + 1].languageName)
		assertHas(lastRendered(), "[SecGuy]|h: secret lang")

		-- 8. Secret text with non-secret unknown languageName formats cleanly with [Common] prefix
		local formattedSecret = testNs.FormatEntry({
			ts = 100,
			author = "Lit Tek",
			text = "garbled",
			event = "CHAT_MSG_YELL",
			languageName = "Common",
		})
		assertHas(formattedSecret, "[Lit Tek]|h: [Common] garbled")
		local formattedSecretObj = testNs.FormatEntry({
			ts = 100,
			author = "Lit Tek",
			text = secretText,
			event = "CHAT_MSG_YELL",
			languageName = "Common",
		})
		assertEqual(formattedSecretObj, secretText, "opaque concat failure falls back cleanly to raw text")

		-- Secret-safe concatenation path: simulate a value flagged secret that still supports tostring/concat
		local pseudoSecret = "faergas"
		_G.issecretvalue = function(v)
			return v == secretLang or v == secretLangId or v == secretText or v == pseudoSecret
		end
		local formattedPseudoSecret = testNs.FormatEntry({
			ts = 100,
			author = "Lit Tek",
			text = pseudoSecret,
			event = "CHAT_MSG_YELL",
			languageName = "Common",
		})
		assertHas(formattedPseudoSecret, "[Lit Tek]|h: [Common] faergas", "Secret-flagged concatenable text keeps [Common] prefix")
		_G.issecretvalue = function(v)
			return v == secretLang or v == secretLangId or v == secretText
		end

		-- 9. Unavailable language APIs return nil (no false-positive prefixes)
		_G.GetNumLanguages = nil
		_G.GetLanguageByIndex = nil
		_G.GetDefaultLanguage = nil
		_G.GetAlternativeDefaultLanguage = nil
		assertNil(testNs.ResolveUnknownLanguageName("CHAT_MSG_YELL", "Common", 7), "returns nil when language APIs unavailable")
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.OysterChatDB = savedDB
	_G.InCombatLockdown = savedInCombat
	_G.SlashCmdList = savedSlash
	_G.C_ChatInfo = savedChatInfo
	_G.GetNumLanguages = savedGetNumLanguages
	_G.GetLanguageByIndex = savedGetLanguageByIndex
	_G.GetDefaultLanguage = savedGetDefaultLanguage
	_G.GetAlternativeDefaultLanguage = savedGetAlternativeDefaultLanguage

	if not ok then
		error(err, 2)
	end
end)

--------------------------------------------------------------------------------
-- Spoken Language Selection Dropdown on InputBar Pill
--------------------------------------------------------------------------------
runTest("UI/InputBar: right-clicking pill selects spoken language for SAY/YELL", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedChatFont = _G.ChatFontNormal
	local savedInCombat = _G.InCombatLockdown
	local savedChatInfo = _G.C_ChatInfo
	local savedSendChatMessage = _G.SendChatMessage
	local savedGetNumLanguages = _G.GetNumLanguages
	local savedGetLanguageByIndex = _G.GetLanguageByIndex
	local savedGetDefaultLanguage = _G.GetDefaultLanguage
	local savedUISpecial = _G.UISpecialFrames
	local savedGameTooltip = _G.GameTooltip
	local savedIsSecret = _G.issecretvalue

	local sentCalls = {}
	local knownLangs = {
		{ name = "Orcish", id = 1 },
		{ name = "Gutterspeak", id = 33 },
	}

	local function makePillWidget()
		local w = { shown = false, scripts = {}, text = "", cursor = 0, focused = false }
		local noop = function() end
		setmetatable(w, {
			__index = function(self, k)
				local v = rawget(self, k)
				if v ~= nil then return v end
				return noop
			end,
		})
		w.SetScript = function(self, name, fn) self.scripts[name] = fn end
		w.GetScript = function(self, name) return self.scripts[name] end
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.IsShown = function(self) return self.shown end
		w.SetText = function(self, t) self.text = t end
		w.GetText = function(self) return self.text end
		w.SetCursorPosition = function(self, p) self.cursor = p end
		w.GetCursorPosition = function(self) return self.cursor end
		w.SetFocus = function(self) self.focused = true end
		w.ClearFocus = function(self) self.focused = false end
		w.HasFocus = function(self) return self.focused end
		w.GetWidth = function() return 400 end
		w.GetHeight = function() return 28 end
		w.GetStringWidth = function(self) return #(self.text or "") * 6 end
		w.CreateTexture = function() return makePillWidget() end
		w.CreateAnimationGroup = function()
			return {
				SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
				CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
			}
		end
		w.CreateFontString = function()
			local fs = makePillWidget()
			fs.shown = true
			return fs
		end
		return w
	end

	_G.CreateFrame = function() return makePillWidget() end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.ChatFontNormal = {}
	_G.InCombatLockdown = function() return false end
	_G.UISpecialFrames = {}
	_G.GameTooltip = nil
	_G.issecretvalue = function() return false end
	_G.SendChatMessage = nil
	_G.C_ChatInfo = {
		InChatMessagingLockdown = function() return false end,
		SendChatMessage = function(msg, chatType, languageID, target)
			table.insert(sentCalls, { msg = msg, chatType = chatType, languageID = languageID, target = target })
		end,
	}
	_G.GetNumLanguages = function() return #knownLangs end
	_G.GetLanguageByIndex = function(i)
		local l = knownLangs[i]
		if l then return l.name, l.id end
	end
	_G.GetDefaultLanguage = function() return "Orcish", 1 end

	local ok, err = pcall(function()
		local testNs = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
			IsSecret = function() return false end,
			IsChatMessagingLockdown = function() return false end,
		}
		local chunk, loadErr = loadfile("UI/InputBar.lua")
		assertNotNil(chunk, loadErr)
		chunk("OysterChat", testNs)

		local parent = makePillWidget()
		local bar = testNs.UI.InputBar:Create(parent, testNs)
		bar:SetTargetFromView("HOME")
		bar:SetTarget("SAY", nil, nil, "Say", false)
		assertEqual(bar.pillText:GetText(), "[Home -> Say] >", "default pill omits default language")

		-- 1. Right-click opens language dropdown with 2 rows
		local onClick = bar.pill:GetScript("OnClick")
		onClick(bar.pill, "RightButton")
		assertTrue(bar.targetDropdownVisible, "right-click opens dropdown")
		assertEqual(bar.targetDropdownMode, "LANGUAGE", "dropdown mode is LANGUAGE")
		assertEqual(bar.targetDropdownRows[1].label:GetText(), "> Orcish (Default)")
		assertEqual(bar.targetDropdownRows[2].label:GetText(), "  Gutterspeak")

		-- 2. Select Gutterspeak -> closes dropdown, updates pill, sends languageID 33
		bar.targetDropdownRows[2]:GetScript("OnClick")(bar.targetDropdownRows[2])
		assertFalse(bar.targetDropdownVisible, "selecting language closes dropdown")
		assertEqual(bar.pillText:GetText(), "[Home -> Say (Gutterspeak)] >")

		bar.editBox:SetText("hello")
		bar.editBox:GetScript("OnEnterPressed")(bar.editBox)
		assertEqual(#sentCalls, 1)
		assertEqual(sentCalls[1].chatType, "SAY")
		assertEqual(sentCalls[1].languageID, 33)
		assertEqual(sentCalls[1].msg, "hello")

		-- 3. Switch to YELL -> keeps Gutterspeak and sends languageID 33
		bar:SetTarget("YELL", nil, nil, "Yell", false)
		assertEqual(bar.pillText:GetText(), "[Home -> Yell (Gutterspeak)] >")
		bar.editBox:SetText("for the dark lady")
		bar.editBox:GetScript("OnEnterPressed")(bar.editBox)
		assertEqual(#sentCalls, 2)
		assertEqual(sentCalls[2].chatType, "YELL")
		assertEqual(sentCalls[2].languageID, 33)

		-- 4. Switch to GUILD -> hides language suffix, right-click does not open dropdown, sends nil languageID
		bar:SetTarget("GUILD", nil, nil, "Guild", false)
		assertEqual(bar.pillText:GetText(), "[Home -> Guild] >")
		onClick(bar.pill, "RightButton")
		assertFalse(bar.targetDropdownVisible, "GUILD does not allow language dropdown")
		bar.editBox:SetText("hi guild")
		bar.editBox:GetScript("OnEnterPressed")(bar.editBox)
		assertEqual(#sentCalls, 3)
		assertEqual(sentCalls[3].chatType, "GUILD")
		assertNil(sentCalls[3].languageID, "GUILD sends nil languageID")

		-- 5. Back to SAY -> right-click -> select Orcish (Default) resets pill and sends nil languageID
		bar:SetTarget("SAY", nil, nil, "Say", false)
		onClick(bar.pill, "RightButton")
		assertTrue(bar.targetDropdownVisible)
		assertEqual(bar.targetDropdownRows[1].label:GetText(), "  Orcish (Default)")
		assertEqual(bar.targetDropdownRows[2].label:GetText(), "> Gutterspeak")
		bar.targetDropdownRows[1]:GetScript("OnClick")(bar.targetDropdownRows[1])
		assertEqual(bar.pillText:GetText(), "[Home -> Say] >")
		bar.editBox:SetText("back to orcish")
		bar.editBox:GetScript("OnEnterPressed")(bar.editBox)
		assertEqual(#sentCalls, 4)
		assertEqual(sentCalls[4].chatType, "SAY")
		assertNil(sentCalls[4].languageID, "Default language sends nil languageID")

		-- 6. Selected language disappearing (e.g. buff expires) resets to nil
		bar:SetSelectedLanguage(33, "Gutterspeak", false)
		assertEqual(bar.pillText:GetText(), "[Home -> Say (Gutterspeak)] >")
		knownLangs = { { name = "Orcish", id = 1 } }
		local activeId, activeName = bar:GetActiveSpokenLanguage()
		assertNil(activeId)
		assertNil(activeName)
		bar:UpdatePill()
		assertEqual(bar.pillText:GetText(), "[Home -> Say] >")

		-- 7. Single-language character cannot open language dropdown
		assertFalse(bar:CanSelectLanguage())
		onClick(bar.pill, "RightButton")
		assertFalse(bar.targetDropdownVisible)
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.ChatFontNormal = savedChatFont
	_G.InCombatLockdown = savedInCombat
	_G.C_ChatInfo = savedChatInfo
	_G.SendChatMessage = savedSendChatMessage
	_G.GetNumLanguages = savedGetNumLanguages
	_G.GetLanguageByIndex = savedGetLanguageByIndex
	_G.GetDefaultLanguage = savedGetDefaultLanguage
	_G.UISpecialFrames = savedUISpecial
	_G.GameTooltip = savedGameTooltip
	_G.issecretvalue = savedIsSecret

	if not ok then
		error(err, 2)
	end
end)
--------------------------------------------------------------------------------
runTest("AutoComplete + SlashParser + Init + InputBar: dedupe hyphenated vs spaced Forever whisper names", function()
	local savedCreateFrame = _G.CreateFrame
	local savedUIParent = _G.UIParent
	local savedIsSecret = _G.issecretvalue
	local savedChatFont = _G.ChatFontNormal
	local savedDB = _G.OysterChatDB
	local savedInCombat = _G.InCombatLockdown
	local savedSlash = _G.SlashCmdList
	local savedChatInfo = _G.C_ChatInfo
	local savedTime = _G.time
	local savedGetNormRealm = _G.GetNormalizedRealmName

	local secretName = makeSecretProxy("secretWhisperName")
	_G.issecretvalue = function(v)
		return v == secretName
	end

	-- 1. AutoComplete deduplicates "Franken Costanza" and "Franken-Costanza", prefers spaced, preserves online=true, matches "franken-c"
	local acFiltered = AutoComplete.FilterCandidates({
		{ name = "Franken-Costanza", displayName = "Franken-Costanza", chatType = "WHISPER", source = "RECENT", online = true },
		{ name = "Franken Costanza", displayName = "Franken Costanza", chatType = "WHISPER", source = "CHAT", online = false, classFile = "MAGE" },
		{ name = "Thrall-Stormrage", displayName = "Thrall-Stormrage", chatType = "WHISPER", source = "RECENT", online = true },
		{ name = secretName, displayName = secretName, chatType = "WHISPER", source = "RECENT", online = true },
	}, "franken-c", { maxResults = 8 }, _G.issecretvalue)
	assertEqual(#acFiltered, 1, "expected Franken Costanza & Franken-Costanza to dedupe into 1 entry")
	assertEqual(acFiltered[1].name, "Franken Costanza", "expected spaced Forever name to win")
	assertEqual(acFiltered[1].online, true, "expected online=true to be preserved across dedupe")
	assertEqual(acFiltered[1].classFile, "MAGE", "expected classFile to be preserved across dedupe")

	-- 2. SlashParser resolves /w Franken-Costanza to spaced candidate while keeping Thrall-Stormrage cross-realm intact
	local parser = SlashParser.New({ isSecretFn = _G.issecretvalue })
	local candList = {
		{ name = "Franken Costanza", displayName = "Franken Costanza", chatType = "WHISPER", source = "RECENT", online = true },
	}
	local parsedForever = parser:ParseText("/w Franken-Costanza hey there", { candidates = candList })
	assertTrue(parsedForever ~= nil)
	assertEqual(parsedForever.chatType, "WHISPER")
	assertEqual(parsedForever.target, "Franken Costanza")
	assertEqual(parsedForever.channelId, "WHISPER:Franken Costanza")

	local parsedCrossRealm = parser:ParseText("/w Thrall-Stormrage need a port?", { candidates = candList })
	assertTrue(parsedCrossRealm ~= nil)
	assertEqual(parsedCrossRealm.chatType, "WHISPER")
	assertEqual(parsedCrossRealm.target, "Thrall-Stormrage")
	assertEqual(parsedCrossRealm.channelId, "WHISPER:Thrall-Stormrage")

	-- 3-6. Full Init + Sidebar + History + InputBar integration
	local function makeWidget()
		local w = { messages = {}, shown = true, scripts = {}, events = {}, text = "" }
		local noop = function() end
		setmetatable(w, {
			__index = function(self, k)
				local v = rawget(self, k)
				if v ~= nil then return v end
				return noop
			end,
		})
		w.SetScript = function(self, name, fn) self.scripts[name] = fn end
		w.GetScript = function(self, name) return self.scripts[name] end
		w.RegisterEvent = function(self, ev) self.events[ev] = true end
		w.AddMessage = function(self, msg, r, g, b) table.insert(self.messages, { msg = msg, r = r, g = g, b = b }) end
		w.Clear = function(self) self.messages = {} end
		w.GetWidth = function() return 400 end
		w.GetHeight = function() return 300 end
		w.GetEffectiveScale = function() return 1 end
		w.SetText = function(self, t) self.text = t or "" end
		w.GetText = function(self) return self.text end
		w.IsShown = function(self) return self.shown end
		w.Show = function(self) self.shown = true end
		w.Hide = function(self) self.shown = false end
		w.CreateTexture = function() return makeWidget() end
		w.CreateAnimationGroup = function()
			return {
				SetLooping = noop, IsPlaying = function() return false end, Play = noop, Stop = noop, Finish = noop, SetScript = noop,
				CreateAnimation = function() return { SetFromAlpha = noop, SetToAlpha = noop, SetDuration = noop, SetSmoothing = noop } end,
			}
		end
		w.CreateFontString = function()
			local fs = { text = "", shown = true }
			fs.SetPoint = noop; fs.ClearAllPoints = noop; fs.SetJustifyH = noop; fs.SetWordWrap = noop; fs.SetTextColor = noop
			fs.SetText = function(self, t) self.text = t end; fs.GetText = function(self) return self.text end; fs.GetStringWidth = function() return 80 end
			fs.Show = function(self) self.shown = true end; fs.Hide = function(self) self.shown = false end; fs.IsShown = function(self) return self.shown end
			return fs
		end
		return w
	end

	_G.CreateFrame = function() return makeWidget() end
	_G.UIParent = { GetEffectiveScale = function() return 1 end }
	_G.InCombatLockdown = function() return false end
	_G.ChatFontNormal = {}
	_G.OysterChatDB = nil
	_G.SlashCmdList = {}
	_G.C_ChatInfo = { InChatMessagingLockdown = function() return false end }
	_G.GetNormalizedRealmName = function() return "Forever" end
	local nowTs = 1700000100
	_G.time = function() return nowTs end

	local ok, err = pcall(function()
		local ns = {
			History = History,
			Router = Router,
			SlashParser = SlashParser,
			KeywordMatcher = KeywordMatcher,
			AutoComplete = AutoComplete,
			UI = {},
		}
		for _, path in ipairs({
			"UI/Sidebar.lua",
			"UI/InputBar.lua",
			"Config.lua",
			"Init.lua",
		}) do
			local chunk, loadErr = loadfile(path)
			assertNotNil(chunk, loadErr)
			chunk("OysterChat", ns)
		end

		ns:InitializeDB()
		local msgPane = makeWidget()
		msgPane.SetHeader = function(self, h) self.header = h end
		msgPane.SetMessages = function(self, list) self.messages = list or {} end
		msgPane.Clear = function(self) self.messages = {} end
		ns.messagePane = msgPane
		ns.sidebar = ns.UI.Sidebar:Create(makeWidget(), ns)
		ns.inputBar = ns.UI.InputBar:Create(makeWidget(), ns)
		ns.selectedView = "HOME"

		-- 6. Secret values return nil safely
		assertNil(ns:ResolveCanonicalWhisperName(secretName))
		assertNil(ns:FindExistingDMChannelId(secretName, false))

		-- 3. Existing spaced DM prevents creating a hyphenated duplicate via OnSlashTargetApplied / SetTarget
		ns.sidebar:EnsureDM("WHISPER:Franken Costanza", "Franken Costanza", false, nil, nowTs)
		assertEqual(ns:FindExistingDMChannelId("Franken-Costanza", true), "WHISPER:Franken Costanza")
		assertEqual(ns:ResolveCanonicalWhisperName("Franken-Costanza"), "Franken Costanza")
		ns:OnSlashTargetApplied({
			chatType = "WHISPER",
			channelId = "WHISPER:Franken-Costanza",
			target = "Franken-Costanza",
		})
		assertEqual(ns.selectedView, "WHISPER:Franken Costanza")
		assertEqual(#ns.sidebar.dmOrder, 1)
		assertEqual(ns.sidebar.dmOrder[1], "WHISPER:Franken Costanza")

		ns.inputBar:SetTarget("WHISPER", "Franken-Costanza", nil, "Franken-Costanza", false)
		assertEqual(ns.inputBar.target.target, "Franken Costanza")
		assertEqual(ns.inputBar.target.label, "Franken Costanza")

		-- 4. Opening blank hyphenated DM first, then receiving CHAT_MSG_WHISPER_INFORM for spaced name merges & switches cleanly
		ns.sidebar:RemoveDM("WHISPER:Franken Costanza")
		ns.sidebar:EnsureDM("WHISPER:Franken-Costanza", "Franken-Costanza", false, nil, nowTs)
		ns.selectedView = "WHISPER:Franken-Costanza"
		ns.inputBar.target = { chatType = "WHISPER", target = "Franken-Costanza", label = "Franken-Costanza" }
		msgPane:Clear()

		ns:HandleChatEvent("CHAT_MSG_WHISPER_INFORM", "yo!", "Franken Costanza", "", "", "Franken Costanza", "", 0, 0, "", 0, 1, nil)
		assertEqual(#ns.sidebar.dmOrder, 1, "expected blank hyphenated DM to be merged away")
		assertEqual(ns.sidebar.dmOrder[1], "WHISPER:Franken Costanza")
		assertNil(ns.sidebar.activeDMs["WHISPER:Franken-Costanza"])
		assertEqual(ns.selectedView, "WHISPER:Franken Costanza", "expected selectedView to switch to spaced DM")
		assertEqual(ns.inputBar.target.target, "Franken Costanza")
		assertEqual(ns.inputBar.target.label, "Franken Costanza")
		assertEqual(ns.history:Count("WHISPER:Franken Costanza"), 1)
		assertEqual(ns.history:Count("WHISPER:Franken-Costanza"), 0)

		-- 5. HydrateDMsFromHistory consolidates pre-existing duplicate history entries chronologically
		ns.history:ClearAll()
		ns.sidebar:RemoveDM("WHISPER:Franken Costanza")
		ns.history:Add("WHISPER:Chad-Hogan", { ts = nowTs - 10, author = "Chad-Hogan", text = "first", event = "CHAT_MSG_WHISPER_INFORM" })
		ns.history:Add("WHISPER:Chad Hogan", { ts = nowTs - 5, author = "Chad Hogan", text = "second", event = "CHAT_MSG_WHISPER" })
		ns.history:Add("WHISPER:Chad-Hogan", { ts = nowTs - 1, author = "Chad-Hogan", text = "third", event = "CHAT_MSG_WHISPER_INFORM" })
		ns:SetDMPinned("WHISPER:Chad-Hogan", true)
		ns:SetDMUnreadCount("WHISPER:Chad-Hogan", 2)
		ns:SetDMUnreadCount("WHISPER:Chad Hogan", 1)

		ns:HydrateDMsFromHistory()
		assertEqual(#ns.sidebar.dmOrder, 1, "expected Chad duplicate DMs to consolidate into 1")
		assertEqual(ns.sidebar.dmOrder[1], "WHISPER:Chad Hogan")
		local merged = ns.history:Get("WHISPER:Chad Hogan")
		assertEqual(#merged, 3)
		assertEqual(merged[1].text, "first")
		assertEqual(merged[2].text, "second")
		assertEqual(merged[3].text, "third")
		assertEqual(ns.history:Count("WHISPER:Chad-Hogan"), 0)
		assertTrue(ns:IsDMPinned("WHISPER:Chad Hogan"))
		assertFalse(ns:IsDMPinned("WHISPER:Chad-Hogan"))
		assertEqual(ns:GetDMUnreadCount("WHISPER:Chad Hogan"), 3)
		assertEqual(ns:GetDMUnreadCount("WHISPER:Chad-Hogan"), 0)
	end)

	_G.CreateFrame = savedCreateFrame
	_G.UIParent = savedUIParent
	_G.issecretvalue = savedIsSecret
	_G.ChatFontNormal = savedChatFont
	_G.OysterChatDB = savedDB
	_G.InCombatLockdown = savedInCombat
	_G.SlashCmdList = savedSlash
	_G.C_ChatInfo = savedChatInfo
	_G.time = savedTime
	_G.GetNormalizedRealmName = savedGetNormRealm

	if not ok then
		error(err, 2)
	end
end)
--------------------------------------------------------------------------------
print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then
	for _, line in ipairs(failures) do
		print("  " .. line)
	end
	os.exit(1)
end
os.exit(0)
