local addonName, ns = ...
ns = ns or {}

local CHAT_EVENTS = {
	"CHAT_MSG_GUILD",
	"CHAT_MSG_OFFICER",
	"CHAT_MSG_PARTY",
	"CHAT_MSG_PARTY_LEADER",
	"CHAT_MSG_RAID",
	"CHAT_MSG_RAID_LEADER",
	"CHAT_MSG_RAID_WARNING",
	"CHAT_MSG_INSTANCE_CHAT",
	"CHAT_MSG_INSTANCE_CHAT_LEADER",
	"CHAT_MSG_SAY",
	"CHAT_MSG_YELL",
	"CHAT_MSG_WHISPER",
	"CHAT_MSG_WHISPER_INFORM",
	"CHAT_MSG_BN_WHISPER",
	"CHAT_MSG_BN_WHISPER_INFORM",
	"CHAT_MSG_CHANNEL",
	"CHAT_MSG_LOOT",
	"CHAT_MSG_COMBAT_XP_GAIN",
	"CHAT_MSG_MONEY",
	"CHAT_MSG_SKILL",
	"CHAT_MSG_SYSTEM",
	"CHAT_MSG_COMBAT_FACTION_CHANGE",
}

local FALLBACK_COLORS = {
	CHAT_MSG_GUILD = { r = 0.25, g = 1.00, b = 0.25 },
	CHAT_MSG_OFFICER = { r = 0.25, g = 0.75, b = 0.25 },
	CHAT_MSG_PARTY = { r = 0.67, g = 0.67, b = 1.00 },
	CHAT_MSG_PARTY_LEADER = { r = 0.46, g = 0.78, b = 1.00 },
	CHAT_MSG_RAID = { r = 1.00, g = 0.50, b = 0.00 },
	CHAT_MSG_RAID_LEADER = { r = 1.00, g = 0.28, b = 0.04 },
	CHAT_MSG_RAID_WARNING = { r = 1.00, g = 0.28, b = 0.00 },
	CHAT_MSG_INSTANCE_CHAT = { r = 1.00, g = 0.50, b = 0.00 },
	CHAT_MSG_INSTANCE_CHAT_LEADER = { r = 1.00, g = 0.28, b = 0.04 },
	CHAT_MSG_SAY = { r = 1.00, g = 1.00, b = 1.00 },
	CHAT_MSG_YELL = { r = 1.00, g = 0.25, b = 0.25 },
	CHAT_MSG_WHISPER = { r = 1.00, g = 0.50, b = 1.00 },
	CHAT_MSG_WHISPER_INFORM = { r = 1.00, g = 0.50, b = 1.00 },
	CHAT_MSG_BN_WHISPER = { r = 0.00, g = 0.80, b = 1.00 },
	CHAT_MSG_BN_WHISPER_INFORM = { r = 0.00, g = 0.80, b = 1.00 },
	CHAT_MSG_CHANNEL = { r = 1.00, g = 0.75, b = 0.75 },
	CHAT_MSG_LOOT = { r = 0.00, g = 0.67, b = 0.00 },
	CHAT_MSG_COMBAT_XP_GAIN = { r = 0.44, g = 0.44, b = 1.00 },
	CHAT_MSG_MONEY = { r = 1.00, g = 1.00, b = 0.00 },
	CHAT_MSG_SKILL = { r = 0.33, g = 0.33, b = 1.00 },
	CHAT_MSG_SYSTEM = { r = 1.00, g = 1.00, b = 0.00 },
	CHAT_MSG_COMBAT_FACTION_CHANGE = { r = 0.50, g = 0.50, b = 1.00 },
}

local EVENT_TAGS = {
	CHAT_MSG_GUILD = "[G]",
	CHAT_MSG_OFFICER = "[O]",
	CHAT_MSG_PARTY = "[P]",
	CHAT_MSG_PARTY_LEADER = "[PL]",
	CHAT_MSG_RAID = "[R]",
	CHAT_MSG_RAID_LEADER = "[RL]",
	CHAT_MSG_RAID_WARNING = "[RW]",
	CHAT_MSG_INSTANCE_CHAT = "[I]",
	CHAT_MSG_INSTANCE_CHAT_LEADER = "[IL]",
	CHAT_MSG_SAY = "[S]",
	CHAT_MSG_YELL = "[Y]",
	CHAT_MSG_WHISPER = "[W]",
	CHAT_MSG_WHISPER_INFORM = "[To]",
	CHAT_MSG_BN_WHISPER = "[BN]",
	CHAT_MSG_BN_WHISPER_INFORM = "[To BN]",
}

local EVENT_SEND_TARGET = {
	CHAT_MSG_GUILD = { chatType = "GUILD", label = "Guild" },
	CHAT_MSG_OFFICER = { chatType = "OFFICER", label = "Officer" },
	CHAT_MSG_PARTY = { chatType = "PARTY", label = "Party" },
	CHAT_MSG_PARTY_LEADER = { chatType = "PARTY", label = "Party" },
	CHAT_MSG_RAID = { chatType = "RAID", label = "Raid" },
	CHAT_MSG_RAID_LEADER = { chatType = "RAID", label = "Raid" },
	CHAT_MSG_RAID_WARNING = { chatType = "RAID_WARNING", label = "Raid Warning" },
	CHAT_MSG_INSTANCE_CHAT = { chatType = "INSTANCE_CHAT", label = "Instance" },
	CHAT_MSG_INSTANCE_CHAT_LEADER = { chatType = "INSTANCE_CHAT", label = "Instance" },
	CHAT_MSG_SAY = { chatType = "SAY", label = "Say" },
	CHAT_MSG_YELL = { chatType = "YELL", label = "Yell" },
}

local WORLD_CATEGORY_TAGS = {
	GENERAL = "[General]",
	TRADE = "[Trade]",
	SERVICES = "[Services]",
	LFG = "[LFG]",
}

local WORLD_CATEGORY_COLORS = {
	GENERAL = { r = 1.00, g = 0.78, b = 0.72 },
	TRADE = { r = 1.00, g = 0.82, b = 0.55 },
	SERVICES = { r = 0.86, g = 0.76, b = 1.00 },
	LFG = { r = 0.72, g = 0.90, b = 1.00 },
}

local SUPPRESS_FRAME_NAMES = {
	"GeneralDockManager",
	"GeneralDockManagerOverflowButton",
	"ChatFrameMenuButton",
	"ChatFrame1MenuButton",
	"ChatFrameChannelButton",
	"ChatFrameToggleVoiceDeafenButton",
	"ChatFrameToggleVoiceMuteButton",
	"TextToSpeechButtonFrame",
	"TextToSpeechButton",
	"ChatFrame1TextToSpeechButton",
	"QuickJoinToastButton",
	"FriendsMicroButton",
	"SocialsMicroButton",
	"ChatFrame1ResizeButton",
}

local CHAT_WINDOW_SUFFIXES = {
	"",
	"Tab",
	"Background",
	"ButtonFrame",
	"TopTexture",
	"BottomTexture",
	"LeftTexture",
	"RightTexture",
	"TopLeftTexture",
	"TopRightTexture",
	"BottomLeftTexture",
	"BottomRightTexture",
}

local ALPHA_LOCK_NAMES = {
	"ChatFrame1",
	"ChatFrameMenuButton",
	"ChatFrameChannelButton",
	"QuickJoinToastButton",
	"GeneralDockManager",
	"ChatFrame1ButtonFrame",
	"ChatFrame1Tab",
}

local MENTION_TOAST_CHANNELS = {
	GUILD = "Guild",
	PARTY = "Party",
	RAID = "Raid",
}

local QUICK_STRIP_ORDER = {
	{ key = "G", label = "Guild" },
	{ key = "P", label = "Party" },
	{ key = "R", label = "Raid" },
	{ key = "S", label = "Say" },
}

local function copyDefaults(dst, defaults)
	if type(dst) ~= "table" then
		dst = {}
	end
	for k, v in pairs(defaults) do
		if type(v) == "table" then
			dst[k] = copyDefaults(dst[k], v)
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
	return dst
end

local DEFAULT_DB = {
	profile = {
		homeChannels = { GUILD = true, PARTY = true, RAID = true, SAY = true, YELL = true },
		excludedChannels = {},
		dmAutoDismissSeconds = 300,
		maxHistoryPerChannel = 50,
		keywordWatchEnabled = true,
		keywords = { "strat", "scholo", "enchant" },
		mentions = {},
		toastDuration = 5,
		suppressDefaultChat = true,
		positions = { main = {}, utility = {}, toast = {} },
	},
	history = {},
}

function ns.IsSecret(val)
	if val == nil then
		return false
	end
	local fn = _G and _G.issecretvalue
	if type(fn) == "function" then
		local ok, res = pcall(fn, val)
		if ok and res then
			return true
		end
	end
	return false
end

function ns:GetChatColor(event, channelIndex, worldCategory)
	if event == "CHAT_MSG_CHANNEL" then
		if ChatTypeInfo and not ns.IsSecret(channelIndex) and type(channelIndex) == "number" and channelIndex > 0 then
			local info = ChatTypeInfo["CHANNEL" .. tostring(channelIndex)]
			if info and type(info.r) == "number" and type(info.g) == "number" and type(info.b) == "number" then
				return { r = info.r, g = info.g, b = info.b }
			end
		end
		local wc = worldCategory and WORLD_CATEGORY_COLORS[worldCategory]
		if wc then
			return { r = wc.r, g = wc.g, b = wc.b }
		end
	end
	if ChatTypeInfo and type(event) == "string" then
		local infoKey = string.gsub(event, "^CHAT_MSG_", "")
		local info = ChatTypeInfo[infoKey]
		if info and type(info.r) == "number" and type(info.g) == "number" and type(info.b) == "number" then
			return { r = info.r, g = info.g, b = info.b }
		end
	end
	local fb = FALLBACK_COLORS[event]
	if fb then
		return { r = fb.r, g = fb.g, b = fb.b }
	end
	return { r = 1, g = 1, b = 1 }
end

function ns:ResolveBNetName(bnetID, fallbackAuthor)
	if not ns.IsSecret(bnetID) and bnetID ~= nil and C_BattleNet and C_BattleNet.GetAccountInfoByID then
		local ok, info = pcall(C_BattleNet.GetAccountInfoByID, bnetID)
		if ok and type(info) == "table" and not ns.IsSecret(info) then
			if not ns.IsSecret(info.accountName) and type(info.accountName) == "string" and info.accountName ~= "" then
				return info.accountName
			end
			if not ns.IsSecret(info.battleTag) and type(info.battleTag) == "string" and info.battleTag ~= "" then
				return info.battleTag
			end
		end
	end
	if not ns.IsSecret(fallbackAuthor) and type(fallbackAuthor) == "string" and fallbackAuthor ~= "" then
		return fallbackAuthor
	end
	if not ns.IsSecret(bnetID) and bnetID ~= nil then
		return "BNet #" .. tostring(bnetID)
	end
	return "Battle.net Friend"
end

function ns.FormatEntry(entry)
	if type(entry) ~= "table" or ns.IsSecret(entry.text) or type(entry.text) ~= "string" then
		return nil
	end
	local tsStr = ""
	if type(entry.ts) == "number" and date then
		tsStr = "|cff888888[" .. date("%H:%M", entry.ts) .. "]|r "
	end
	local tag = EVENT_TAGS[entry.event]
	local sendTarget = EVENT_SEND_TARGET[entry.event]
	if sendTarget and tag then
		tag = "|Hoysterchan:" .. sendTarget.chatType .. "::" .. sendTarget.label .. "|h" .. tag .. "|h"
	elseif entry.event == "CHAT_MSG_CHANNEL" then
		tag = WORLD_CATEGORY_TAGS[entry.sourceChannel]
		if not tag then
			if not ns.IsSecret(entry.channelName) and type(entry.channelName) == "string" and entry.channelName ~= "" then
				tag = "[" .. entry.channelName .. "]"
			else
				tag = "[World]"
			end
		end
		if not ns.IsSecret(entry.channelIndex) and type(entry.channelIndex) == "number" and entry.channelIndex > 0 then
			local cleanLabel = string.gsub(tag, "^%[(.+)%]$", "%1")
			tag = "|Hoysterchan:CHANNEL:" .. tostring(entry.channelIndex) .. ":" .. cleanLabel .. "|h" .. tag .. "|h"
		end
	end
	local tagStr = tag and (tag .. " ") or ""
	local author = entry.author
	if not ns.IsSecret(author) and type(author) == "string" and author ~= "" then
		local authorDisplay
		if entry.event == "CHAT_MSG_BN_WHISPER" or entry.event == "CHAT_MSG_BN_WHISPER_INFORM" then
			if not ns.IsSecret(entry.bnetID) and entry.bnetID ~= nil then
				authorDisplay = "|Hoysterbn:" .. tostring(entry.bnetID) .. ":" .. author .. "|h[" .. author .. "]|h"
			else
				authorDisplay = "[" .. author .. "]"
			end
		else
			authorDisplay = "|Hplayer:" .. author .. "|h[" .. author .. "]|h"
		end
		return tsStr .. tagStr .. authorDisplay .. ": " .. entry.text
	end
	return tsStr .. tagStr .. entry.text
end

function ns:GetDMAutoDismissSeconds()
	if self.db and self.db.profile and type(self.db.profile.dmAutoDismissSeconds) == "number" then
		return self.db.profile.dmAutoDismissSeconds
	end
	return 300
end

function ns:GetLastReply()
	return self.lastReply
end

function ns:SaveFramePosition(key, frame)
	if not self.db or not self.db.profile or not self.db.profile.positions or not frame then
		return
	end
	local point, _, relPoint, x, y = frame:GetPoint(1)
	if not point then
		return
	end
	local pos = self.db.profile.positions[key] or {}
	pos.point = point
	pos.relPoint = relPoint or point
	pos.x = x or 0
	pos.y = y or 0
	pos.width = frame:GetWidth()
	pos.height = frame:GetHeight()
	self.db.profile.positions[key] = pos
end

function ns:RestoreFramePosition(key, frame, defaults)
	if not frame then
		return
	end
	local saved = self.db and self.db.profile and self.db.profile.positions and self.db.profile.positions[key]
	local pos = (type(saved) == "table" and saved.point) and saved or defaults
	if not pos then
		return
	end
	if type(pos.width) == "number" and type(pos.height) == "number" then
		frame:SetSize(pos.width, pos.height)
	end
	frame:ClearAllPoints()
	frame:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
end

function ns:GetPaneTitle(channelId)
	if channelId == "HOME" then
		local parts = {}
		for _, item in ipairs(QUICK_STRIP_ORDER) do
			if self.router and not self.router:IsQuickStripExcluded(item.key) then
				table.insert(parts, item.label)
			end
		end
		if #parts == 0 then
			return "# Home (All Muted)"
		end
		return "# Home (" .. table.concat(parts, ", ") .. ")"
	elseif channelId == "GUILD" then
		return "# Guild"
	elseif channelId == "PARTY_RAID" then
		return "# Party / Raid"
	elseif channelId == "SAY_YELL" then
		return "# Say / Yell"
	elseif self.sidebar then
		local dm = self.sidebar:GetDMInfo(channelId)
		if dm then
			return "@ " .. (dm.displayName or channelId) .. (dm.isBNet and " (BN)" or "")
		end
	end
	return tostring(channelId or "# Home")
end

function ns:RenderActiveView()
	if not self.messagePane or not self.history then
		return
	end
	local viewId = self.selectedView or "HOME"
	self.messagePane:SetHeader(self:GetPaneTitle(viewId))

	local entries
	if viewId == "HOME" then
		local activeChannels = self.router and self.router:GetActiveHomeChannels() or { "GUILD", "PARTY", "RAID", "SAY", "YELL" }
		local limit = self.db and self.db.profile and self.db.profile.maxHistoryPerChannel or 50
		entries = self.history:GetMerged(activeChannels, limit)
	elseif viewId == "PARTY_RAID" then
		local limit = self.db and self.db.profile and self.db.profile.maxHistoryPerChannel or 50
		entries = self.history:GetMerged({ "PARTY", "RAID" }, limit)
	elseif viewId == "SAY_YELL" then
		local limit = self.db and self.db.profile and self.db.profile.maxHistoryPerChannel or 50
		entries = self.history:GetMerged({ "SAY", "YELL" }, limit)
	else
		entries = self.history:Get(viewId)
	end

	self.messagePane:RenderHistory(entries, ns.FormatEntry)
end

function ns:SelectChannel(channelId)
	if self.worldDrawerOpen then
		self:SetWorldDrawerOpen(false)
	end
	self.selectedView = channelId or "HOME"
	if self.sidebar then
		self.sidebar:SetSelected(self.selectedView)
	end
	self:RenderActiveView()
	if self.inputBar then
		local dmInfo = self.sidebar and self.sidebar:GetDMInfo(self.selectedView) or nil
		self.inputBar:SetTargetFromView(self.selectedView, dmInfo)
	end
end

function ns:ToggleQuickStrip(pillKey)
	if not self.router then
		return
	end
	self.router:ToggleQuickStrip(pillKey)
	if self.db and self.db.profile then
		self.db.profile.excludedChannels = self.router.excluded
	end
	if ns.UI.MainFrame and ns.UI.MainFrame.UpdateQuickStripPills then
		ns.UI.MainFrame:UpdateQuickStripPills(self.router)
	end
	if self.selectedView == "HOME" then
		self:RenderActiveView()
	end
end

function ns:DismissDM(channelId)
	if not channelId or not self.sidebar then
		return
	end
	self.sidebar:RemoveDM(channelId)
	if self.selectedView == channelId then
		self:SelectChannel("HOME")
	end
end

function ns:IsKeywordWatchEnabled()
	if self.db and self.db.profile and self.db.profile.keywordWatchEnabled ~= nil then
		return self.db.profile.keywordWatchEnabled and true or false
	end
	return true
end

function ns:GetKeywords()
	if self.keywordMatcher then
		return self.keywordMatcher:GetKeywords()
	end
	if self.db and self.db.profile and type(self.db.profile.keywords) == "table" then
		return self.db.profile.keywords
	end
	return {}
end

function ns:SetKeywords(list)
	local clean = {}
	if type(list) == "table" then
		for _, item in ipairs(list) do
			if not ns.IsSecret(item) and type(item) == "string" and item ~= "" then
				table.insert(clean, item)
			end
		end
	end
	if self.db and self.db.profile then
		self.db.profile.keywords = clean
	end
	if self.keywordMatcher then
		self.keywordMatcher:SetKeywords(clean)
	end
end

function ns:GetMentions()
	if self.keywordMatcher then
		return self.keywordMatcher:GetMentions()
	end
	if self.db and self.db.profile and type(self.db.profile.mentions) == "table" then
		return self.db.profile.mentions
	end
	return {}
end

function ns:SetMentions(list)
	local clean = {}
	if type(list) == "table" then
		for _, item in ipairs(list) do
			if not ns.IsSecret(item) and type(item) == "string" and item ~= "" then
				table.insert(clean, item)
			end
		end
	end
	if self.db and self.db.profile then
		self.db.profile.mentions = clean
	end
	if self.keywordMatcher then
		self.keywordMatcher:SetMentions(clean)
	end
end

function ns:GetToastDuration()
	if self.db and self.db.profile and type(self.db.profile.toastDuration) == "number" then
		return self.db.profile.toastDuration
	end
	return 5
end

function ns:SetToastDuration(sec)
	if type(sec) ~= "number" then
		return
	end
	local clamped = math.max(1, math.min(30, math.floor(sec)))
	if self.db and self.db.profile then
		self.db.profile.toastDuration = clamped
	end
end

function ns:SetDMAutoDismissSeconds(sec)
	if type(sec) ~= "number" then
		return
	end
	local clamped = math.max(0, math.floor(sec))
	if self.db and self.db.profile then
		self.db.profile.dmAutoDismissSeconds = clamped
	end
	if self.sidebar and clamped > 0 then
		self.sidebar:PruneExpiredDMs()
	end
end

function ns:SetMaxHistoryPerChannel(limit)
	if type(limit) ~= "number" then
		return
	end
	local clamped = math.max(10, math.min(200, math.floor(limit)))
	if self.db and self.db.profile then
		self.db.profile.maxHistoryPerChannel = clamped
	end
	if self.history then
		self.history:SetMaxPerChannel(clamped)
	end
end

function ns:SetHomeChannelEnabled(channelId, enabled)
	if not self.db or not self.db.profile or type(channelId) ~= "string" then
		return
	end
	self.db.profile.homeChannels[channelId] = enabled and true or false
	if self.router then
		self.router:SetHomeChannels(self.db.profile.homeChannels)
	end
	if (self.selectedView or "HOME") == "HOME" and not self.worldDrawerOpen then
		self:RenderActiveView()
	end
end

function ns:ShowWindows()
	if self.mainFrame and self.mainFrame.Show then
		self.mainFrame:Show()
	end
	if self.utilityFrame and self.utilityFrame.Show then
		self.utilityFrame:Show()
	end
end

function ns:HideWindows()
	if self.mainFrame and self.mainFrame.Hide then
		self.mainFrame:Hide()
	end
	if self.utilityFrame and self.utilityFrame.Hide then
		self.utilityFrame:Hide()
	end
end

function ns:ResetPositions()
	if InCombatLockdown and InCombatLockdown() then
		return false
	end
	if self.db and self.db.profile then
		self.db.profile.positions = { main = {}, utility = {}, toast = {} }
	end
	if self.mainFrame then
		self.mainFrame:SetSize(560, 340)
		self.mainFrame:ClearAllPoints()
		self.mainFrame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 24, 42)
	end
	if self.utilityFrame then
		self.utilityFrame:SetSize(340, 200)
		self.utilityFrame:ClearAllPoints()
		self.utilityFrame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -24, 42)
	end
	if self.toast and self.toast.ResetPosition then
		self.toast:ResetPosition()
	end
	self:ShowWindows()
	return true
end

function ns:IsSuppressDefaultChat()
	if self.db and self.db.profile and self.db.profile.suppressDefaultChat ~= nil then
		return self.db.profile.suppressDefaultChat and true or false
	end
	return true
end

local function isInsideNativeEditBox(obj)
	local editBox = _G and _G.ChatFrame1EditBox
	if not editBox or not obj then
		return false
	end
	local cur = obj
	local depth = 0
	while cur and depth < 8 do
		if cur == editBox then
			return true
		end
		if type(cur.GetParent) ~= "function" then
			break
		end
		cur = cur:GetParent()
		depth = depth + 1
	end
	return false
end

local function addUniqueTarget(targets, seen, obj)
	if obj and not seen[obj] and not isInsideNativeEditBox(obj) then
		seen[obj] = true
		table.insert(targets, obj)
	end
end

local function collectChildrenRecursive(targets, seen, frame, depth)
	if not frame or (depth or 0) > 3 or isInsideNativeEditBox(frame) then
		return
	end
	if type(frame.GetChildren) ~= "function" then
		return
	end
	local children = { frame:GetChildren() }
	for _, child in ipairs(children) do
		if not isInsideNativeEditBox(child) then
			addUniqueTarget(targets, seen, child)
			collectChildrenRecursive(targets, seen, child, (depth or 0) + 1)
		end
	end
end

local function getSuppressionTargets()
	local targets = {}
	local seen = {}
	if not _G then
		return targets
	end

	for _, name in ipairs(SUPPRESS_FRAME_NAMES) do
		local obj = _G[name]
		addUniqueTarget(targets, seen, obj)
		if name == "TextToSpeechButtonFrame" or name == "GeneralDockManager" or name == "QuickJoinToastButton" then
			collectChildrenRecursive(targets, seen, obj, 0)
		end
	end

	local maxWindows = _G.NUM_CHAT_WINDOWS or 10
	for i = 1, maxWindows do
		local prefix = "ChatFrame" .. i
		for _, suffix in ipairs(CHAT_WINDOW_SUFFIXES) do
			addUniqueTarget(targets, seen, _G[prefix .. suffix])
		end
		local cf = _G[prefix]
		if cf then
			addUniqueTarget(targets, seen, cf.buttonFrame)
			addUniqueTarget(targets, seen, cf.ScrollBar)
			addUniqueTarget(targets, seen, cf.ScrollToBottomButton)
			addUniqueTarget(targets, seen, cf.ResizeButton)
			addUniqueTarget(targets, seen, cf.Background)
			addUniqueTarget(targets, seen, cf.FontStringContainer)
			collectChildrenRecursive(targets, seen, cf, 0)
		end
		local bf = _G[prefix .. "ButtonFrame"]
		if bf then
			addUniqueTarget(targets, seen, bf.upButton)
			addUniqueTarget(targets, seen, bf.downButton)
			addUniqueTarget(targets, seen, bf.bottomButton)
			addUniqueTarget(targets, seen, bf.minimizeButton)
			collectChildrenRecursive(targets, seen, bf, 0)
		end
	end

	return targets
end

function ns:LockFrameAlpha(frame)
	if not frame or type(frame.SetAlpha) ~= "function" or not hooksecurefunc then
		return
	end
	self.alphaLockedFrames = self.alphaLockedFrames or {}
	if self.alphaLockedFrames[frame] then
		return
	end
	self.alphaLockedFrames[frame] = true

	hooksecurefunc(frame, "SetAlpha", function(f, alpha)
		if self.applyingSuppression or not self:IsSuppressDefaultChat() then
			return
		end
		if InCombatLockdown and InCombatLockdown() then
			return
		end
		local editing = EditModeManagerFrame
			and EditModeManagerFrame.IsEditModeActive
			and EditModeManagerFrame:IsEditModeActive()
		if not editing and alpha ~= 0 then
			self.applyingSuppression = true
			f:SetAlpha(0)
			self.applyingSuppression = false
		end
	end)
end

function ns:ApplyDefaultChatSuppression()
	if InCombatLockdown and InCombatLockdown() then
		self.pendingSuppressionSync = true
		return
	end
	if self.applyingSuppression then
		return
	end
	self.pendingSuppressionSync = false

	local inEditMode = EditModeManagerFrame
		and EditModeManagerFrame.IsEditModeActive
		and EditModeManagerFrame:IsEditModeActive()

	local suppress = self:IsSuppressDefaultChat() and not inEditMode

	-- Keep Blizzard's native EditBox independent of ChatFrame1 alpha, and hide it while idle
	if ChatFrame1EditBox then
		if ChatFrame1EditBox.SetIgnoreParentAlpha then
			ChatFrame1EditBox:SetIgnoreParentAlpha(true)
		end
		if ChatFrame1EditBox.SetAlpha then
			local allowNative = self.inputBar and self.inputBar.IsNativeChatAllowed and self.inputBar:IsNativeChatAllowed()
			if not suppress then
				self.applyingSuppression = true
				ChatFrame1EditBox:SetAlpha(1)
				self.applyingSuppression = false
			elseif not allowNative then
				self.applyingSuppression = true
				ChatFrame1EditBox:SetAlpha(0)
				self.applyingSuppression = false
			end
		end
		if not self.nativeEditBoxAlphaLocked and hooksecurefunc and type(ChatFrame1EditBox.SetAlpha) == "function" then
			self.nativeEditBoxAlphaLocked = true
			hooksecurefunc(ChatFrame1EditBox, "SetAlpha", function(nativeBox, alpha)
				if self.applyingSuppression or (self.inputBar and self.inputBar.updatingNativeAlpha) then
					return
				end
				if not self:IsSuppressDefaultChat() then
					return
				end
				if self.inputBar and self.inputBar.IsNativeChatAllowed and self.inputBar:IsNativeChatAllowed() then
					return
				end
				local editing = EditModeManagerFrame
					and EditModeManagerFrame.IsEditModeActive
					and EditModeManagerFrame:IsEditModeActive()
				if not editing and alpha ~= 0 then
					self.applyingSuppression = true
					nativeBox:SetAlpha(0)
					self.applyingSuppression = false
				end
			end)
		end
	end

	self.applyingSuppression = true
	local targets = getSuppressionTargets()
	for _, f in ipairs(targets) do
		if f ~= ChatFrame1EditBox then
			if f.SetAlpha then
				f:SetAlpha(suppress and 0 or 1)
			end
			if f.EnableMouse then
				f:EnableMouse(not suppress)
			end
			if f.EnableMouseWheel then
				f:EnableMouseWheel(not suppress)
			end
		end
	end
	self.applyingSuppression = false

	if hooksecurefunc then
		for _, f in ipairs(targets) do
			if f ~= ChatFrame1EditBox then
				self:LockFrameAlpha(f)
			end
		end
	end

	if not self.suppressionHooksInstalled and hooksecurefunc then
		self.suppressionHooksInstalled = true
		if EditModeManagerFrame then
			if type(EditModeManagerFrame.EnterEditMode) == "function" then
				hooksecurefunc(EditModeManagerFrame, "EnterEditMode", function()
					self:ApplyDefaultChatSuppression()
				end)
			end
			if type(EditModeManagerFrame.ExitEditMode) == "function" then
				hooksecurefunc(EditModeManagerFrame, "ExitEditMode", function()
					self:ApplyDefaultChatSuppression()
				end)
			end
		end

		local globalHooks = {
			"FCF_FadeInChatFrame",
			"FCF_DockUpdate",
			"FCF_UpdateButtonSide",
			"FCF_SetWindowAlpha",
			"FloatingChatFrame_Update",
		}
		for _, fnName in ipairs(globalHooks) do
			if type(_G and _G[fnName]) == "function" then
				hooksecurefunc(fnName, function()
					if self:IsSuppressDefaultChat() and not self.applyingSuppression then
						self:ApplyDefaultChatSuppression()
					end
				end)
			end
		end
	end
end

function ns:SetSuppressDefaultChat(enabled)
	if self.db and self.db.profile then
		self.db.profile.suppressDefaultChat = enabled and true or false
	end
	self:ApplyDefaultChatSuppression()
end

function ns:SetKeywordWatchEnabled(enabled)
	local flag = enabled and true or false
	if self.db and self.db.profile then
		self.db.profile.keywordWatchEnabled = flag
	end
	if self.keywordMatcher then
		self.keywordMatcher:SetEnabled(flag)
	end
	if self.messagePane then
		self.messagePane:SetKeywordWatchEnabled(flag)
	end
	if not flag then
		self.worldKeywordHits = 0
		self.lastWorldKeywordHit = nil
		if ns.UI.MainFrame and ns.UI.MainFrame.SetWorldGlow then
			ns.UI.MainFrame:SetWorldGlow(false)
		end
	end
end

function ns:ToggleKeywordWatch()
	self:SetKeywordWatchEnabled(not self:IsKeywordWatchEnabled())
end

function ns:GetCurrentViewEntries()
	if not self.history then
		return {}, "# Home"
	end
	if self.worldDrawerOpen then
		local allWorld = self.history:Get("WORLD")
		local query = self.messagePane and self.messagePane:GetWorldSearchQuery() or ""
		local trimmed = ""
		if not ns.IsSecret(query) and type(query) == "string" then
			trimmed = string.match(query, "^%s*(.-)%s*$") or ""
		end
		if trimmed ~= "" and self.keywordMatcher then
			return self.keywordMatcher:FilterEntries(allWorld, query), "World / Trade (Filtered)"
		end
		return allWorld, "World / Trade"
	end

	local viewId = self.selectedView or "HOME"
	local title = self:GetPaneTitle(viewId)
	local limit = self.db and self.db.profile and self.db.profile.maxHistoryPerChannel or 50
	if viewId == "HOME" then
		local activeChannels = self.router and self.router:GetActiveHomeChannels() or { "GUILD", "PARTY", "RAID", "SAY", "YELL" }
		return self.history:GetMerged(activeChannels, limit), title
	elseif viewId == "PARTY_RAID" then
		return self.history:GetMerged({ "PARTY", "RAID" }, limit), title
	elseif viewId == "SAY_YELL" then
		return self.history:GetMerged({ "SAY", "YELL" }, limit), title
	end
	return self.history:Get(viewId), title
end

function ns:OpenCopyPopup(source)
	if not ns.Config or not ns.Config.ShowCopyPopup then
		return
	end
	local entries, title
	if source == "UTILITY" then
		entries = self.history and self.history:Get("UTILITY") or {}
		title = "Loot & System"
	else
		entries, title = self:GetCurrentViewEntries()
	end
	local plainText = ns.Config.BuildCopyText(entries, ns.IsSecret)
	ns.Config:ShowCopyPopup(title, plainText)
end

function ns:ToggleKeywordPopup(anchorFrame)
	if ns.Config and ns.Config.ToggleKeywordPopup then
		ns.Config:ToggleKeywordPopup(anchorFrame)
	end
end

local function stripPlayerRealm(name, playerRealm)
	if ns.IsSecret(name) or type(name) ~= "string" or name == "" then
		return nil
	end
	if type(playerRealm) == "string" and playerRealm ~= "" then
		local suffix = "-" .. playerRealm
		if #name > #suffix and string.sub(name, -#suffix) == suffix then
			return string.sub(name, 1, #name - #suffix)
		end
	end
	return name
end

function ns:HandleHyperlinkClick(link, text, button)
	if ns.IsSecret(link) or type(link) ~= "string" then
		return false
	end

	local chanType, chanTarget, chanLabel = string.match(link, "^oysterchan:([^:]+):([^:]*):(.+)$")
	if chanType then
		if self.inputBar and not (InCombatLockdown and InCombatLockdown()) then
			if chanType == "CHANNEL" then
				local num = tonumber(chanTarget)
				if num then
					self.inputBar:SetTarget("CHANNEL", num, nil, "Channel " .. num .. " (" .. chanLabel .. ")", true)
				end
			else
				self.inputBar:SetTarget(chanType, nil, nil, chanLabel, true)
			end
		end
		return true
	end

	local bnIdStr, bnName = string.match(link, "^oysterbn:([^:]+):(.+)$")
	if bnIdStr then
		if self.inputBar and not (InCombatLockdown and InCombatLockdown()) then
			self.inputBar:SetTarget("BN_WHISPER", bnName, tonumber(bnIdStr) or bnIdStr, bnName .. " (BN)", true)
		end
		return true
	end

	local rawPlayer = string.match(link, "^player:([^:]+)")
	if rawPlayer then
		local modified = (IsModifiedClick and IsModifiedClick())
			or (IsShiftKeyDown and IsShiftKeyDown())
			or (IsControlKeyDown and IsControlKeyDown())
			or (IsAltKeyDown and IsAltKeyDown())
		if button == "LeftButton" and not modified and self.inputBar and not (InCombatLockdown and InCombatLockdown()) then
			local realm = self.router and self.router.playerRealm or ""
			local cleanName = stripPlayerRealm(rawPlayer, realm) or rawPlayer
			self.inputBar:SetTarget("WHISPER", cleanName, nil, cleanName, true)
			return true
		end
	end

	if SetItemRef then
		local chatFrame = DEFAULT_CHAT_FRAME or ChatFrame1
		if chatFrame then
			SetItemRef(link, text, button, chatFrame)
		end
	end
	return false
end

function ns:RecordRecentSpeaker(name)
	local realm = self.router and self.router.playerRealm or ""
	local normalized = stripPlayerRealm(name, realm)
	if not normalized then
		return
	end
	if UnitName then
		local selfName = UnitName("player")
		if not ns.IsSecret(selfName) and type(selfName) == "string" and selfName ~= "" then
			if string.lower(normalized) == string.lower(selfName) then
				return
			end
		end
	end

	self.recentSpeakersOrder = self.recentSpeakersOrder or {}
	self.recentSpeakersMap = self.recentSpeakersMap or {}
	local key = string.lower(normalized)

	if self.recentSpeakersMap[key] then
		for i = #self.recentSpeakersOrder, 1, -1 do
			if string.lower(self.recentSpeakersOrder[i]) == key then
				table.remove(self.recentSpeakersOrder, i)
				break
			end
		end
	end
	self.recentSpeakersMap[key] = normalized
	table.insert(self.recentSpeakersOrder, 1, normalized)

	while #self.recentSpeakersOrder > 60 do
		local removed = table.remove(self.recentSpeakersOrder)
		if removed then
			self.recentSpeakersMap[string.lower(removed)] = nil
		end
	end
end

function ns:GetWhisperCandidates()
	local candidates = {}
	local realm = self.router and self.router.playerRealm or ""
	local selfLower = nil
	if UnitName then
		local pName = UnitName("player")
		if not ns.IsSecret(pName) and type(pName) == "string" and pName ~= "" then
			selfLower = string.lower(pName)
		end
	end

	local function isSelf(name)
		if not selfLower or not name then
			return false
		end
		return string.lower(name) == selfLower
	end

	-- 1. Active DMs (Recent)
	if self.sidebar and self.sidebar.dmOrder and self.sidebar.activeDMs then
		for _, channelId in ipairs(self.sidebar.dmOrder) do
			local dm = self.sidebar.activeDMs[channelId]
			if dm and not ns.IsSecret(dm.displayName) and type(dm.displayName) == "string" and dm.displayName ~= "" then
				if dm.isBNet and not ns.IsSecret(dm.bnetID) and dm.bnetID ~= nil then
					table.insert(candidates, {
						name = dm.displayName,
						displayName = dm.displayName,
						chatType = "BN_WHISPER",
						bnetID = dm.bnetID,
						source = "RECENT",
						online = true,
						subText = "Recent (BN)",
					})
				elseif not dm.isBNet then
					local clean = stripPlayerRealm(dm.displayName, realm)
					if clean and not isSelf(clean) then
						table.insert(candidates, {
							name = clean,
							displayName = clean,
							chatType = "WHISPER",
							source = "RECENT",
							online = true,
							subText = "Recent",
						})
					end
				end
			end
		end
	end

	-- 2. Party / Raid members
	if GetNumGroupMembers and UnitName then
		local okCount, count = pcall(GetNumGroupMembers)
		if okCount and not ns.IsSecret(count) and type(count) == "number" and count > 0 then
			local inRaid = IsInRaid and IsInRaid()
			local prefix = inRaid and "raid" or "party"
			local maxIdx = inRaid and count or 4
			for i = 1, maxIdx do
				local unit = prefix .. i
				if not (UnitIsUnit and UnitIsUnit(unit, "player")) then
					local okName, uName, uRealm = pcall(UnitName, unit)
					if okName and not ns.IsSecret(uName) and type(uName) == "string" and uName ~= "" then
						local full = uName
						if not ns.IsSecret(uRealm) and type(uRealm) == "string" and uRealm ~= "" and uRealm ~= realm then
							full = uName .. "-" .. uRealm
						end
						if not isSelf(full) then
							local online = true
							if UnitIsConnected then
								local okConn, conn = pcall(UnitIsConnected, unit)
								if okConn and not ns.IsSecret(conn) then
									online = conn and true or false
								end
							end
							local classFile = nil
							if UnitClass then
								local okCls, _, cls = pcall(UnitClass, unit)
								if okCls and not ns.IsSecret(cls) and type(cls) == "string" then
									classFile = cls
								end
							end
							table.insert(candidates, {
								name = full,
								displayName = full,
								chatType = "WHISPER",
								source = "GROUP",
								classFile = classFile,
								online = online,
								subText = inRaid and "Raid" or "Party",
							})
						end
					end
				end
			end
		end
	end

	-- 3. Battle.net Friends (Modern C_BattleNet API)
	if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
		local okNum, numBN = pcall(BNGetNumFriends)
		if okNum and not ns.IsSecret(numBN) and type(numBN) == "number" and numBN > 0 then
			for i = 1, numBN do
				local okInfo, info = pcall(C_BattleNet.GetFriendAccountInfo, i)
				if okInfo and type(info) == "table" and not ns.IsSecret(info) then
					local bnetID = not ns.IsSecret(info.bnetAccountID) and info.bnetAccountID or nil
					local accName = (not ns.IsSecret(info.accountName) and type(info.accountName) == "string" and info.accountName ~= "") and info.accountName or nil
					local bTag = (not ns.IsSecret(info.battleTag) and type(info.battleTag) == "string" and info.battleTag ~= "") and info.battleTag or nil
					local displayName = accName or bTag
					if displayName and bnetID ~= nil then
						local charName = nil
						local isOnline = false
						local gInfo = info.gameAccountInfo
						if type(gInfo) == "table" and not ns.IsSecret(gInfo) then
							if not ns.IsSecret(gInfo.isOnline) then
								isOnline = gInfo.isOnline and true or false
							end
							if not ns.IsSecret(gInfo.characterName) and type(gInfo.characterName) == "string" and gInfo.characterName ~= "" then
								charName = gInfo.characterName
							end
						end
						table.insert(candidates, {
							name = displayName,
							displayName = displayName,
							battleTag = bTag,
							searchAlias = charName,
							chatType = "BN_WHISPER",
							bnetID = bnetID,
							source = "BNET",
							online = isOnline,
							subText = charName and ("BNet - " .. charName) or "BNet",
						})
					end
				end
			end
		end
	end

	-- 4. WoW Friends List (Modern C_FriendList API)
	if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
		local okNum, numFriends = pcall(C_FriendList.GetNumFriends)
		if okNum and not ns.IsSecret(numFriends) and type(numFriends) == "number" and numFriends > 0 then
			for i = 1, numFriends do
				local okInfo, info = pcall(C_FriendList.GetFriendInfoByIndex, i)
				if okInfo and type(info) == "table" and not ns.IsSecret(info) then
					local clean = stripPlayerRealm(info.name, realm)
					if clean and not isSelf(clean) then
						local online = not ns.IsSecret(info.connected) and (info.connected and true or false) or false
						table.insert(candidates, {
							name = clean,
							displayName = clean,
							chatType = "WHISPER",
							source = "FRIEND",
							online = online,
							subText = "Friend",
						})
					end
				end
			end
		end
	end

	-- 5. Guild Roster
	if IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
		local okNum, totalMembers = pcall(GetNumGuildMembers)
		if okNum and not ns.IsSecret(totalMembers) and type(totalMembers) == "number" and totalMembers > 0 then
			local cap = math.min(totalMembers, 500)
			for i = 1, cap do
				local okRow, fullName, _, _, _, _, _, _, isOnline, _, classFile = pcall(GetGuildRosterInfo, i)
				if okRow and not ns.IsSecret(fullName) then
					local clean = stripPlayerRealm(fullName, realm)
					if clean and not isSelf(clean) then
						local online = not ns.IsSecret(isOnline) and (isOnline and true or false) or false
						local safeClass = (not ns.IsSecret(classFile) and type(classFile) == "string") and classFile or nil
						table.insert(candidates, {
							name = clean,
							displayName = clean,
							chatType = "WHISPER",
							source = "GUILD",
							classFile = safeClass,
							online = online,
							subText = "Guild",
						})
					end
				end
			end
		end
	end

	-- 6. Recent chat speakers
	if self.recentSpeakersOrder then
		for _, speaker in ipairs(self.recentSpeakersOrder) do
			if not ns.IsSecret(speaker) and type(speaker) == "string" and speaker ~= "" and not isSelf(speaker) then
				table.insert(candidates, {
					name = speaker,
					displayName = speaker,
					chatType = "WHISPER",
					source = "CHAT",
					online = true,
					subText = "Chat",
				})
			end
		end
	end

	return candidates
end

function ns:RenderWorldView(query)
	if not self.messagePane or not self.history then
		return
	end
	local allEntries = self.history:Get("WORLD")
	local activeQuery = query
	if activeQuery == nil then
		activeQuery = self.messagePane:GetWorldSearchQuery()
	end
	local trimmed = ""
	if not ns.IsSecret(activeQuery) and type(activeQuery) == "string" then
		trimmed = string.match(activeQuery, "^%s*(.-)%s*$") or ""
	end
	if trimmed ~= "" and self.keywordMatcher then
		local filtered = self.keywordMatcher:FilterEntries(allEntries, activeQuery)
		self.messagePane:SetWorldHeader(string.format("# World / Trade - %d / %d matches", #filtered, #allEntries))
		self.messagePane:RenderWorldHistory(filtered, ns.FormatEntry)
	else
		self.messagePane:SetWorldHeader("# World / Trade (General, Trade, Services, LFG)")
		self.messagePane:RenderWorldHistory(allEntries, ns.FormatEntry)
	end
end

function ns:SetWorldDrawerOpen(isOpen)
	self.worldDrawerOpen = isOpen and true or false
	if ns.UI.MainFrame and ns.UI.MainFrame.SetWorldDrawerOpen then
		ns.UI.MainFrame:SetWorldDrawerOpen(self.worldDrawerOpen)
	end
	if self.worldDrawerOpen then
		self.worldKeywordHits = 0
		self.lastWorldKeywordHit = nil
		if ns.UI.MainFrame and ns.UI.MainFrame.SetWorldGlow then
			ns.UI.MainFrame:SetWorldGlow(false)
		end
		if self.messagePane then
			self.messagePane:SetWorldMode(true)
			self.messagePane:SetKeywordWatchEnabled(self:IsKeywordWatchEnabled())
		end
		self:RenderWorldView()
	else
		if self.messagePane then
			self.messagePane:SetWorldMode(false)
		end
	end
end

function ns:OnWorldToggleClicked()
	self:SetWorldDrawerOpen(not self.worldDrawerOpen)
end

local function isViewShowingRoute(selectedView, route)
	if selectedView == "HOME" then
		return route.includeInHome == true
	elseif selectedView == "GUILD" then
		return route.channelId == "GUILD"
	elseif selectedView == "PARTY_RAID" then
		return route.sidebarId == "PARTY_RAID"
	elseif selectedView == "SAY_YELL" then
		return route.sidebarId == "SAY_YELL"
	end
	return selectedView == route.channelId
end

function ns:HydrateDMsFromHistory()
	if not self.history or not self.sidebar then
		return
	end
	local timeout = self:GetDMAutoDismissSeconds()
	local now = time()
	local channels = self.history:GetChannels()
	for _, channelId in ipairs(channels) do
		local isWhisper = string.sub(channelId, 1, 8) == "WHISPER:"
		local isBNet = string.sub(channelId, 1, 3) == "BN:"
		if isWhisper or isBNet then
			local rows = self.history:Get(channelId)
			local last = rows[#rows]
			if last and (timeout <= 0 or (now - (last.ts or 0)) < timeout) then
				local displayName
				if isBNet then
					local bnetID = last.bnetID or tonumber(string.sub(channelId, 4))
					displayName = self:ResolveBNetName(bnetID, last.author)
					self.sidebar:EnsureDM(channelId, displayName, true, bnetID, last.ts)
				else
					displayName = last.author or string.sub(channelId, 9)
					self.sidebar:EnsureDM(channelId, displayName, false, nil, last.ts)
				end
			end
		end
	end
end

function ns:InitializeDB()
	OysterChattingDB = copyDefaults(OysterChattingDB, DEFAULT_DB)
	self.db = OysterChattingDB

	if #self.db.profile.mentions == 0 and UnitName then
		local playerName = UnitName("player")
		if not ns.IsSecret(playerName) and type(playerName) == "string" and playerName ~= "" then
			table.insert(self.db.profile.mentions, playerName)
		end
	end

	local realm = ""
	if GetNormalizedRealmName then
		local r = GetNormalizedRealmName()
		if not ns.IsSecret(r) and type(r) == "string" then
			realm = r
		end
	end

	self.history = ns.History.New({
		storage = self.db.history,
		maxPerChannel = self.db.profile.maxHistoryPerChannel,
		isSecretFn = ns.IsSecret,
	})
	self.router = ns.Router.New({
		homeChannels = self.db.profile.homeChannels,
		excluded = self.db.profile.excludedChannels,
		playerRealm = realm,
		isSecretFn = ns.IsSecret,
	})
	self.slashParser = ns.SlashParser.New({
		isSecretFn = ns.IsSecret,
	})
	self.keywordMatcher = ns.KeywordMatcher.New({
		keywords = self.db.profile.keywords,
		mentions = self.db.profile.mentions,
		enabled = self.db.profile.keywordWatchEnabled,
		isSecretFn = ns.IsSecret,
	})
end

function ns:InitializeUI()
	if self.uiInitialized then
		return
	end
	self.uiInitialized = true

	local mainFrame = ns.UI.MainFrame:Create(self)
	self.mainFrame = mainFrame
	self.sidebar = ns.UI.Sidebar:Create(mainFrame.sidebarContainer, self)
	self.messagePane = ns.UI.MessagePane:Create(mainFrame.paneContainer, self)
	self.inputBar = ns.UI.InputBar:Create(mainFrame.inputContainer, self)
	self.utilityFrame = ns.UI.UtilityFrame:Create(self)
	if ns.UI.Toast and ns.UI.Toast.Create then
		self.toast = ns.UI.Toast:Create(self)
	end

	ns.UI.MainFrame:UpdateQuickStripPills(self.router)
	ns.UI.MainFrame:SetWorldDrawerOpen(false)
	self.messagePane:SetKeywordWatchEnabled(self:IsKeywordWatchEnabled())
	self:HydrateDMsFromHistory()
	self:SelectChannel("HOME")

	if self.history and ns.UI.UtilityFrame then
		ns.UI.UtilityFrame:RenderHistory(self.history:Get("UTILITY"), ns.FormatEntry)
	end

	if ns.Config and ns.Config.Init then
		ns.Config:Init(self)
	end
	self:ApplyDefaultChatSuppression()
end

function ns:HandleChatEvent(event, ...)
	if not self.router then
		return
	end
	local text, playerName, _, channelName, _, _, _, channelIndex, channelBaseName, _, _, _, bnSenderID = ...
	local safeBaseName = (not ns.IsSecret(channelBaseName) and type(channelBaseName) == "string" and channelBaseName ~= "") and channelBaseName or nil
	local route = self.router:Route(event, {
		author = playerName,
		bnetID = bnSenderID,
		channelName = safeBaseName or channelName,
	})
	if not route then
		return
	end

	local color = self:GetChatColor(event, channelIndex, route.worldCategory)
	local now = time()
	local hasSecret = ns.IsSecret(text) or ns.IsSecret(playerName)

	local displayAuthor = route.author
	if route.kind == "DM" then
		if route.isBNet then
			displayAuthor = self:ResolveBNetName(bnSenderID, not ns.IsSecret(playerName) and playerName or nil)
		elseif not displayAuthor and not ns.IsSecret(playerName) and type(playerName) == "string" then
			displayAuthor = playerName
		end

		if self.sidebar then
			self.sidebar:EnsureDM(route.channelId, displayAuthor, route.isBNet, bnSenderID, now)
		end

		if route.direction == "IN" and not route.isSecretAuthor then
			if route.isBNet and not ns.IsSecret(bnSenderID) then
				self.lastReply = {
					chatType = "BN_WHISPER",
					target = displayAuthor,
					bnetID = bnSenderID,
				}
			elseif displayAuthor then
				self.lastReply = {
					chatType = "WHISPER",
					target = displayAuthor,
				}
			end
		end
	elseif not ns.IsSecret(playerName) and type(playerName) == "string" and playerName ~= "" then
		displayAuthor = playerName
	end

	if not hasSecret and route.kind ~= "UTILITY" and not route.isBNet then
		self:RecordRecentSpeaker(displayAuthor)
	end

	if route.kind == "UTILITY" then
		if hasSecret then
			if ns.UI.UtilityFrame then
				ns.UI.UtilityFrame:AddMessage(text, color.r, color.g, color.b)
			end
			return
		end
		local entry = {
			ts = now,
			author = nil,
			text = text,
			event = event,
			color = color,
		}
		if self.history then
			self.history:Add("UTILITY", entry)
		end
		local formatted = ns.FormatEntry(entry)
		if formatted and ns.UI.UtilityFrame then
			ns.UI.UtilityFrame:AddMessage(formatted, color.r, color.g, color.b)
		end
		return
	end

	if route.kind == "WORLD" then
		if hasSecret then
			if self.worldDrawerOpen and self.messagePane and (self.messagePane:GetWorldSearchQuery() == "") then
				self.messagePane:AddWorldMessage(text, color.r, color.g, color.b)
			end
			return
		end

		local entry = {
			ts = now,
			author = displayAuthor,
			text = text,
			event = event,
			color = color,
			channelName = route.channelName,
			channelIndex = (not ns.IsSecret(channelIndex) and type(channelIndex) == "number") and channelIndex or nil,
			sourceChannel = route.worldCategory,
		}
		if self.history then
			self.history:Add("WORLD", entry)
		end

		if self.worldDrawerOpen and self.messagePane then
			local query = self.messagePane:GetWorldSearchQuery()
			local trimmed = string.match(query or "", "^%s*(.-)%s*$") or ""
			if trimmed == "" then
				local formatted = ns.FormatEntry(entry)
				if formatted then
					self.messagePane:AddWorldMessage(formatted, color.r, color.g, color.b)
				end
			else
				local allEntries = self.history and self.history:Get("WORLD") or {}
				local filtered = self.keywordMatcher and self.keywordMatcher:FilterEntries(allEntries, query) or {}
				self.messagePane:SetWorldHeader(string.format("# World / Trade - %d / %d matches", #filtered, #allEntries))
				if self.keywordMatcher and self.keywordMatcher:MatchesEntry(entry, query) then
					local formatted = ns.FormatEntry(entry)
					if formatted then
						self.messagePane:AddWorldMessage(formatted, color.r, color.g, color.b)
					end
				end
			end
		else
			local matched, kw = false, nil
			if self.keywordMatcher then
				matched, kw = self.keywordMatcher:MatchKeyword(text)
			end
			if matched then
				self.worldKeywordHits = (self.worldKeywordHits or 0) + 1
				self.lastWorldKeywordHit = kw
				if ns.UI.MainFrame and ns.UI.MainFrame.SetWorldGlow then
					ns.UI.MainFrame:SetWorldGlow(true, kw, self.worldKeywordHits)
				end
			end
		end
		return
	end

	-- SOCIAL or DM
	local selected = self.selectedView or "HOME"
	local matchesView = isViewShowingRoute(selected, route)
	local isVisibleInMain = (not self.worldDrawerOpen) and matchesView

	if hasSecret then
		if self.messagePane and matchesView then
			self.messagePane:AddMessage(text, color.r, color.g, color.b)
		end
		if not isVisibleInMain and route.direction ~= "OUT" and self.sidebar then
			self.sidebar:IncrementUnread(route.sidebarId)
		end
		if route.kind == "DM" and route.direction == "IN" and self.toast then
			local safeTitle
			if route.isBNet then
				safeTitle = "Battle.net - " .. (not ns.IsSecret(displayAuthor) and displayAuthor or "Friend")
			else
				safeTitle = "Whisper from " .. (not ns.IsSecret(displayAuthor) and displayAuthor or "Player")
			end
			self.toast:ShowToast({
				channelId = route.channelId,
				title = safeTitle,
				isSecretBody = true,
				color = color,
			})
		end
		return
	end

	local entry = {
		ts = now,
		author = displayAuthor,
		text = text,
		event = event,
		color = color,
		bnetID = (not ns.IsSecret(bnSenderID)) and bnSenderID or nil,
	}
	if self.history then
		self.history:Add(route.channelId, entry)
	end

	local formatted = ns.FormatEntry(entry)
	if formatted and self.messagePane and matchesView then
		self.messagePane:AddMessage(formatted, color.r, color.g, color.b)
	end
	if not isVisibleInMain and route.direction ~= "OUT" and self.sidebar then
		self.sidebar:IncrementUnread(route.sidebarId)
	end

	-- Floating Toasts for incoming DMs and Guild/Party/Raid mentions
	if route.kind == "DM" and route.direction == "IN" and self.toast then
		local toastTitle = route.isBNet
			and ("Battle.net - " .. (displayAuthor or "Friend"))
			or ("Whisper from " .. (displayAuthor or "Player"))
		self.toast:ShowToast({
			channelId = route.channelId,
			title = toastTitle,
			body = text,
			color = color,
		})
	elseif route.kind == "SOCIAL" and MENTION_TOAST_CHANNELS[route.channelId] and self.toast and self.keywordMatcher then
		local isSelf = false
		if UnitName and type(displayAuthor) == "string" then
			local playerName = UnitName("player")
			if not ns.IsSecret(playerName) and type(playerName) == "string" and playerName ~= "" then
				local shortAuthor = string.match(displayAuthor, "^([^%-]+)") or displayAuthor
				if string.lower(shortAuthor) == string.lower(playerName) then
					isSelf = true
				end
			end
		end
		if not isSelf and self.keywordMatcher:MatchMention(text) then
			local chanLabel = MENTION_TOAST_CHANNELS[route.channelId]
			self.toast:ShowToast({
				channelId = route.sidebarId,
				title = "Mention in " .. chanLabel .. " - " .. (displayAuthor or "Player"),
				body = text,
				color = color,
			})
		end
	end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("UPDATE_CHAT_WINDOWS")
eventFrame:RegisterEvent("UPDATE_FLOATING_CHAT_WINDOWS")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
for _, chatEvent in ipairs(CHAT_EVENTS) do
	eventFrame:RegisterEvent(chatEvent)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		local loadedName = ...
		if loadedName == addonName then
			ns:InitializeDB()
		end
	elseif event == "PLAYER_LOGIN" then
		ns:InitializeUI()
	elseif event == "PLAYER_ENTERING_WORLD" then
		ns:ApplyDefaultChatSuppression()
		if C_Timer and C_Timer.After then
			C_Timer.After(0.25, function()
				ns:ApplyDefaultChatSuppression()
			end)
		end
	elseif event == "UPDATE_CHAT_WINDOWS" or event == "UPDATE_FLOATING_CHAT_WINDOWS" then
		ns:ApplyDefaultChatSuppression()
	elseif event == "PLAYER_REGEN_DISABLED" then
		if ns.inputBar then
			ns.inputBar:OnCombatStart()
		end
		if ns.toast then
			ns.toast:OnCombatStart()
		end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if ns.inputBar then
			ns.inputBar:OnCombatEnd()
		end
		if ns.toast then
			ns.toast:OnCombatEnd()
		end
		if ns.pendingSuppressionSync then
			ns:ApplyDefaultChatSuppression()
		end
	else
		ns:HandleChatEvent(event, ...)
	end
end)
