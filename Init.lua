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
	"CHAT_MSG_EMOTE",
	"CHAT_MSG_TEXT_EMOTE",
	"CHAT_MSG_MONSTER_EMOTE",
	"CHAT_MSG_RAID_BOSS_EMOTE",
	"CHAT_MSG_WHISPER",
	"CHAT_MSG_WHISPER_INFORM",
	"CHAT_MSG_BN_WHISPER",
	"CHAT_MSG_BN_WHISPER_INFORM",
	"CHAT_MSG_AFK",
	"CHAT_MSG_DND",
	"CHAT_MSG_CHANNEL",
	"CHAT_MSG_COMMUNITIES_CHANNEL",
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
	CHAT_MSG_EMOTE = { r = 1.00, g = 0.50, b = 0.25 },
	CHAT_MSG_TEXT_EMOTE = { r = 1.00, g = 0.50, b = 0.25 },
	CHAT_MSG_MONSTER_EMOTE = { r = 1.00, g = 0.50, b = 0.25 },
	CHAT_MSG_RAID_BOSS_EMOTE = { r = 1.00, g = 0.87, b = 0.00 },
	CHAT_MSG_WHISPER = { r = 1.00, g = 0.50, b = 1.00 },
	CHAT_MSG_WHISPER_INFORM = { r = 1.00, g = 0.50, b = 1.00 },
	CHAT_MSG_BN_WHISPER = { r = 0.00, g = 0.80, b = 1.00 },
	CHAT_MSG_BN_WHISPER_INFORM = { r = 0.00, g = 0.80, b = 1.00 },
	CHAT_MSG_AFK = { r = 0.90, g = 0.72, b = 0.40 },
	CHAT_MSG_DND = { r = 0.90, g = 0.72, b = 0.40 },
	CHAT_MSG_CHANNEL = { r = 1.00, g = 0.75, b = 0.75 },
	CHAT_MSG_COMMUNITIES_CHANNEL = { r = 1.00, g = 0.75, b = 0.75 },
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
	CHAT_MSG_EMOTE = "[E]",
	CHAT_MSG_TEXT_EMOTE = "[E]",
	CHAT_MSG_MONSTER_EMOTE = "[E]",
	CHAT_MSG_RAID_BOSS_EMOTE = "[Boss]",
	CHAT_MSG_WHISPER = "[W]",
	CHAT_MSG_WHISPER_INFORM = "[To]",
	CHAT_MSG_BN_WHISPER = "[BN]",
	CHAT_MSG_BN_WHISPER_INFORM = "[To BN]",
	CHAT_MSG_AFK = "[AFK]",
	CHAT_MSG_DND = "[DND]",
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
	CHAT_MSG_EMOTE = { chatType = "EMOTE", label = "Emote" },
	CHAT_MSG_TEXT_EMOTE = { chatType = "EMOTE", label = "Emote" },
}

local LANGUAGE_TAG_EVENTS = {
	CHAT_MSG_SAY = true,
	CHAT_MSG_YELL = true,
	CHAT_MSG_MONSTER_SAY = true,
	CHAT_MSG_MONSTER_YELL = true,
	CHAT_MSG_WHISPER = true,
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
	SAY = "Say",
	YELL = "Yell",
}

ns.MENTION_SOUNDS = {
	{
		id = "SUBTLE",
		label = "Subtle (Soft Chime)",
		getKit = function()
			return (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081
		end,
	},
	{
		id = "MURLOC",
		label = "Murloc (Mrglglgl!)",
		getKit = function()
			return 416
		end,
	},
}

local function getMentionChannelLabel(event, route)
	if event == "CHAT_MSG_OFFICER" then
		return "Officer"
	elseif event == "CHAT_MSG_INSTANCE_CHAT" or event == "CHAT_MSG_INSTANCE_CHAT_LEADER" then
		return "Instance / BG"
	elseif event == "CHAT_MSG_RAID_WARNING" then
		return "Raid Warning"
	elseif route and route.isCustomChannel then
		return route.channelName or "Channel"
	end
	return (route and MENTION_TOAST_CHANNELS[route.channelId]) or "Chat"
end

local QUICK_STRIP_ORDER = {
	{ key = "G", label = "Guild" },
	{ key = "P", label = "Party" },
	{ key = "R", label = "Raid" },
	{ key = "S", label = "Say" },
}

local ATOMIC_TABLE_KEYS = {
	keywords = true,
	mentions = true,
	customGroups = true,
	customChannelHome = true,
	hiddenChannels = true,
	excludedChannels = true,
	unreadDMs = true,
	pinnedDMs = true,
	channelIcons = true,
	collapsedGroups = true,
}

local function deepCopy(val)
	if type(val) ~= "table" then
		return val
	end
	local copy = {}
	for k, v in pairs(val) do
		copy[k] = deepCopy(v)
	end
	return copy
end

local function copyDefaults(dst, defaults)
	if type(dst) ~= "table" then
		dst = {}
	end
	for k, v in pairs(defaults) do
		if type(v) == "table" then
			if ATOMIC_TABLE_KEYS[k] then
				if type(dst[k]) ~= "table" then
					dst[k] = deepCopy(v)
				end
			else
				dst[k] = copyDefaults(dst[k], v)
			end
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
		autoIncludeCustomChannelsInHome = true,
		customChannelHome = {},
		hiddenChannels = {},
		customGroups = {},
		nextGroupId = 1,
		guildNotificationsInGuildChat = true,
		autoOrganizeDefaultChannels = true,
		utilityAlpha = 0.40,
		sidebarCollapsed = false,
		sidebarMode = nil,
		allowCombatInteractions = false,
		autoCloseInputOnCombat = false,
		dmAutoDismissSeconds = 300,
		unreadDMs = {},
		pinnedDMs = {},
		channelIcons = {},
		collapsedGroups = {},
		minimap = { hide = false, minimapPos = 220 },
		maxHistoryPerChannel = 50,
		keywordWatchEnabled = true,
		keywords = { "strat", "scholo", "enchant" },
		mentions = {},
		mentionsInitialized = false,
		mentionSoundEnabled = false,
		mentionSound = "SUBTLE",
		toastDuration = 5,
		suppressDefaultChat = true,
		useNativeChatInBG = true,
		splitUtilityWindow = false,
		includeUtilityInHome = true,
		classColorNames = true,
		chatIconEasterEggs = true,
		combatLogProvisionedChars = {},
		positions = { main = {}, utility = {}, toast = {} },
	},
	history = {},
}

ns.CHANNEL_ICONS = {
	{ name = "Star", texture = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1" },
	{ name = "Circle", texture = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_2" },
	{ name = "Diamond", texture = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_3" },
	{ name = "Triangle", texture = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_4" },
	{ name = "Moon", texture = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_5" },
	{ name = "Square", texture = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_6" },
	{ name = "Cross", texture = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_7" },
	{ name = "Skull", texture = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8" },
	{ name = "Shell", texture = "Interface\\Icons\\INV_Misc_Shell_03" },
	{ name = "Guild Tabard", texture = "Interface\\Icons\\INV_Shirt_GuildTabard_01" },
	{ name = "Swords", texture = "Interface\\Icons\\Ability_DualWield" },
	{ name = "Note", texture = "Interface\\Icons\\INV_Misc_Note_01" },
	{ name = "Group", texture = "Interface\\Icons\\INV_Misc_GroupLooking" },
	{ name = "Coin", texture = "Interface\\Icons\\INV_Misc_Coin_02" },
	{ name = "Spyglass", texture = "Interface\\Icons\\INV_Misc_Spyglass_03" },
	{ name = "Shield", texture = "Interface\\Icons\\Spell_Holy_PowerWordShield" },
	{ name = "Heal", texture = "Interface\\Icons\\Spell_Holy_FlashHeal" },
	{ name = "Target", texture = "Interface\\Icons\\Ability_Hunter_SniperShot" },
	{ name = "Book", texture = "Interface\\Icons\\INV_Misc_Book_09" },
	{ name = "Bag", texture = "Interface\\Icons\\INV_Misc_Bag_08" },
	{ name = "Engineering", texture = "Interface\\Icons\\Trade_Engineering" },
	{ name = "Gem", texture = "Interface\\Icons\\INV_Misc_Gem_Diamond_02" },
	{ name = "Lightning", texture = "Interface\\Icons\\Spell_Nature_Lightning" },
	{ name = "Map", texture = "Interface\\Icons\\INV_Misc_Map_01" },
}

ns.DEFAULT_CHANNEL_ICONS = {
	HOME = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1",
	GUILD = "Interface\\Icons\\INV_Shirt_GuildTabard_01",
	PARTY_RAID = "Interface\\Icons\\Ability_DualWield",
	SAY_YELL = "Interface\\Icons\\INV_Misc_Note_01",
	GROUP = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_3",
	CUSTOM = "Interface\\Icons\\INV_Misc_GroupLooking",
	WORLD = "Interface\\Icons\\INV_Misc_GroupLooking",
	UTILITY = "Interface\\Icons\\INV_Misc_Coin_02",
}

local WORLD_KEY_LABELS = {
	["WORLD:GENERAL"] = "General",
	["WORLD:TRADE"] = "Trade",
	["WORLD:SERVICES"] = "Services",
	["WORLD:LFG"] = "LFG",
	["WORLD:LOCALDEFENSE"] = "LocalDefense",
	["WORLD:WORLDDEFENSE"] = "WorldDefense",
	["WORLD:GUILDRECRUITMENT"] = "GuildRecruitment",
	["WORLD:NEWCOMER CHAT"] = "Newcomer Chat",
}

function ns.FormatWorldChannelKey(key)
	if ns.IsSecret(key) or type(key) ~= "string" or key == "" then
		return ""
	end
	local known = WORLD_KEY_LABELS[key]
	if known then
		return known
	end
	local suffix = string.match(key, "^WORLD:(.+)$")
	if not suffix then
		return key
	end
	return (string.gsub(string.lower(suffix), "(%a)([%w']*)", function(first, rest)
		return string.upper(first) .. rest
	end))
end

--- Format an icon texture path as a WoW inline |T...|t escape tag.
function ns.FormatIconTag(texture, size)
	if ns.IsSecret(texture) or type(texture) ~= "string" or texture == "" then
		return ""
	end
	local s = (type(size) == "number" and size > 0) and math.floor(size) or 12
	if string.find(texture, "UI-RaidTargetingIcon", 1, true) then
		return "|T" .. texture .. ":" .. s .. ":" .. s .. "|t"
	end
	return "|T" .. texture .. ":" .. s .. ":" .. s .. ":0:0:64:64:4:60:4:60|t"
end

function ns:GetChannelIcon(channelId)
	if ns.IsSecret(channelId) or type(channelId) ~= "string" or channelId == "" then
		return ns.DEFAULT_CHANNEL_ICONS.CUSTOM
	end
	if string.sub(channelId, 1, 6) == "GROUP:" then
		local grp = self:GetCustomGroup(channelId)
		if grp and not ns.IsSecret(grp.icon) and type(grp.icon) == "string" and grp.icon ~= "" then
			return grp.icon
		end
		local saved = self.db and self.db.profile and self.db.profile.channelIcons and self.db.profile.channelIcons[channelId]
		if not ns.IsSecret(saved) and type(saved) == "string" and saved ~= "" then
			return saved
		end
		return ns.DEFAULT_CHANNEL_ICONS.GROUP
	elseif string.sub(channelId, 1, 7) == "CUSTOM:" then
		local saved = self.db and self.db.profile and self.db.profile.channelIcons and self.db.profile.channelIcons[channelId]
		if not ns.IsSecret(saved) and type(saved) == "string" and saved ~= "" then
			return saved
		end
		return ns.DEFAULT_CHANNEL_ICONS.CUSTOM
	elseif string.sub(channelId, 1, 6) == "WORLD:" then
		local saved = self.db and self.db.profile and self.db.profile.channelIcons and self.db.profile.channelIcons[channelId]
		if not ns.IsSecret(saved) and type(saved) == "string" and saved ~= "" then
			return saved
		end
		return ns.DEFAULT_CHANNEL_ICONS.WORLD or ns.DEFAULT_CHANNEL_ICONS.CUSTOM
	end
	local saved = self.db and self.db.profile and self.db.profile.channelIcons and self.db.profile.channelIcons[channelId]
	if not ns.IsSecret(saved) and type(saved) == "string" and saved ~= "" then
		return saved
	end
	return ns.DEFAULT_CHANNEL_ICONS[channelId] or ns.DEFAULT_CHANNEL_ICONS.CUSTOM
end

function ns:HasCustomChannelIcon(channelId)
	if ns.IsSecret(channelId) or type(channelId) ~= "string" or channelId == "" then
		return false
	end
	if string.sub(channelId, 1, 6) == "GROUP:" then
		local grp = self:GetCustomGroup(channelId)
		if grp and not ns.IsSecret(grp.icon) and type(grp.icon) == "string" and grp.icon ~= "" then
			return true
		end
	end
	local saved = self.db and self.db.profile and self.db.profile.channelIcons and self.db.profile.channelIcons[channelId]
	return not ns.IsSecret(saved) and type(saved) == "string" and saved ~= ""
end

function ns:SetChannelIcon(channelId, textureOrNil)
	if not self.db or not self.db.profile or ns.IsSecret(channelId) or type(channelId) ~= "string" or channelId == "" then
		return false
	end
	if ns.IsSecret(textureOrNil) then
		return false
	end
	local cleanTex = (type(textureOrNil) == "string" and textureOrNil ~= "") and textureOrNil or nil
	if string.sub(channelId, 1, 6) == "GROUP:" then
		local grp = self:GetCustomGroup(channelId)
		if grp then
			grp.icon = cleanTex
		end
	else
		self.db.profile.channelIcons = self.db.profile.channelIcons or {}
		self.db.profile.channelIcons[channelId] = cleanTex
	end
	if self.sidebar and self.sidebar.Refresh then
		self.sidebar:Refresh()
	end
	return true
end

function ns:OpenIconPickerPopup(channelId, label)
	if ns.Config and ns.Config.ShowIconPickerPopup then
		ns.Config:ShowIconPickerPopup(channelId, label)
	end
end

function ns:IsAllowCombatInteractions()
	if self.db and self.db.profile and self.db.profile.allowCombatInteractions ~= nil then
		return self.db.profile.allowCombatInteractions == true
	end
	return false
end

function ns:SetAllowCombatInteractions(enabled)
	local flag = enabled and true or false
	if self.db and self.db.profile then
		self.db.profile.allowCombatInteractions = flag
	end
	if self.toast and self.toast.SyncCombatMouse then
		self.toast:SyncCombatMouse()
	end
	return flag
end

function ns:IsAutoCloseInputOnCombat()
	if self.db and self.db.profile and self.db.profile.autoCloseInputOnCombat ~= nil then
		return self.db.profile.autoCloseInputOnCombat == true
	end
	return false
end

function ns:SetAutoCloseInputOnCombat(enabled)
	local flag = enabled and true or false
	if self.db and self.db.profile then
		self.db.profile.autoCloseInputOnCombat = flag
	end
	return flag
end

function ns:IsClassColorNamesEnabled()
	if self.db and self.db.profile and self.db.profile.classColorNames == false then
		return false
	end
	return true
end

function ns:SetClassColorNamesEnabled(enabled)
	local flag = enabled and true or false
	if self.db and self.db.profile then
		self.db.profile.classColorNames = flag
	end
	if self.RenderActiveView then
		self:RenderActiveView()
	end
	if self.worldDrawerOpen and self.RenderWorldView then
		self:RenderWorldView()
	end
	return flag
end

function ns:IsChatIconEasterEggsEnabled()
	if self.db and self.db.profile and self.db.profile.chatIconEasterEggs == false then
		return false
	end
	return true
end

function ns:SetChatIconEasterEggsEnabled(enabled)
	local flag = enabled and true or false
	if self.db and self.db.profile then
		self.db.profile.chatIconEasterEggs = flag
	end
	if self.RenderActiveView then
		self:RenderActiveView()
	end
	if self.worldDrawerOpen and self.RenderWorldView then
		self:RenderWorldView()
	end
	return flag
end

function ns:IsMinimapButtonShown()
	if self.db and self.db.profile and type(self.db.profile.minimap) == "table" then
		return self.db.profile.minimap.hide ~= true
	end
	return true
end

function ns:SetMinimapButtonShown(shown)
	local flag = shown and true or false
	if self.db and self.db.profile then
		self.db.profile.minimap = self.db.profile.minimap or { hide = false, minimapPos = 220 }
		self.db.profile.minimap.hide = not flag
	end
	if self.minimapButton and self.minimapButton.SetShown then
		self.minimapButton:SetShown(flag)
	end
	return flag
end

function ns:OpenConfig()
	if InCombatLockdown and InCombatLockdown() then
		if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
			DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00[OysterChat]|r Cannot open Settings while in combat.")
		end
		return false
	end
	if Settings and Settings.OpenToCategory and ns.Config and ns.Config.categoryID then
		Settings.OpenToCategory(ns.Config.categoryID)
		return true
	end
	return false
end

function ns:ToggleWindows()
	if self.mainFrame and self.mainFrame.IsShown and self.mainFrame:IsShown() then
		self:HideWindows()
		return false
	end
	self:ShowWindows()
	return true
end

ns.CopyDefaults = copyDefaults
ns.DEFAULT_DB = DEFAULT_DB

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

function ns:IsChatMessagingLockdown()
	if C_ChatInfo and type(C_ChatInfo.InChatMessagingLockdown) == "function" then
		local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
		if ok and not ns.IsSecret(locked) and locked == true then
			return true
		end
	end
	if C_RestrictedActions and type(C_RestrictedActions.IsAddOnRestrictionActive) == "function"
		and Enum and Enum.AddOnRestrictionType
	then
		local rChat = Enum.AddOnRestrictionType.Chat
		if rChat ~= nil then
			local okChat, activeChat = pcall(C_RestrictedActions.IsAddOnRestrictionActive, rChat)
			if okChat and not ns.IsSecret(activeChat) and activeChat == true then
				return true
			end
		end
		local rPvP = Enum.AddOnRestrictionType.PvPMatch
		if rPvP ~= nil then
			local okPvP, activePvP = pcall(C_RestrictedActions.IsAddOnRestrictionActive, rPvP)
			if okPvP and not ns.IsSecret(activePvP) and activePvP == true then
				return true
			end
		end
	end
	if type(IsInInstance) == "function" then
		local okInst, inInst, instType = pcall(IsInInstance)
		if okInst and not ns.IsSecret(inInst) and inInst == true
			and not ns.IsSecret(instType) and (instType == "pvp" or instType == "arena")
		then
			return true
		end
	end
	return false
end

function ns:RefreshChatLockdownState()
	local nowLocked = self:IsChatMessagingLockdown()
	local enteringLockdown = (self.wasInChatLockdown ~= true and nowLocked)
	local leavingLockdown = (self.wasInChatLockdown == true and not nowLocked)
	if enteringLockdown then
		local nowTs = (type(time) == "function" and time()) or 0
		self.activeGuildClubGapStartTs = nowTs
	end
	if leavingLockdown then
		local nowTs = (type(time) == "function" and time()) or 0
		if self.RecordGuildClubGapWindow then
			self:RecordGuildClubGapWindow((self.activeGuildClubGapStartTs or (nowTs - 60)) - 15, nowTs + 15)
		end
		self.activeGuildClubGapStartTs = nil
		if self.SplitBGWhispersToIndividualDMs then
			self:SplitBGWhispersToIndividualDMs()
		end
	end
	self.wasInChatLockdown = nowLocked
	self:SyncBGNativeChatLayout()
	self:ApplyDefaultChatSuppression()
	if self.inputBar and self.inputBar.UpdateLockdownState then
		self.inputBar:UpdateLockdownState()
	end
	if self.inputBar and self.inputBar.SyncNativeEditBoxDock then
		self.inputBar:SyncNativeEditBoxDock()
	end
	if leavingLockdown and self.RequestGuildClubBackfill then
		self:RequestGuildClubBackfill("LOCKDOWN_END")
		if C_Timer and C_Timer.After then
			C_Timer.After(1.0, function()
				if not ns:IsChatMessagingLockdown() and ns.RequestGuildClubBackfill then
					ns:RequestGuildClubBackfill("LOCKDOWN_END_DELAYED")
				end
			end)
		end
	end
end

function ns:IsInInstanceGroup()
	if type(IsInGroup) == "function" and LE_PARTY_CATEGORY_INSTANCE ~= nil then
		local ok, inInstGrp = pcall(IsInGroup, LE_PARTY_CATEGORY_INSTANCE)
		if ok and not ns.IsSecret(inInstGrp) and inInstGrp == true then
			return true
		end
	end
	if type(IsInInstance) == "function" then
		local okInst, inInst, instType = pcall(IsInInstance)
		if okInst and not ns.IsSecret(inInst) and inInst == true
			and not ns.IsSecret(instType) and (instType == "pvp" or instType == "arena")
		then
			return true
		end
	end
	return false
end

function ns:GetChatColor(event, channelIndex, worldCategory)
	if event == "CHAT_MSG_CHANNEL" or event == "CHAT_MSG_COMMUNITIES_CHANNEL" then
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

local function isKString(s)
	return type(s) == "string" and string.find(s, "|K", 1, true) ~= nil
end

local function stripBattleTagNumber(btag)
	if type(btag) ~= "string" then
		return nil
	end
	if isKString(btag) then
		return btag
	end
	local clean = string.gsub(btag, "#%d+$", "")
	return clean ~= "" and clean or btag
end

function ns:ResolveBNetName(bnetID, fallbackAuthor)
	if not ns.IsSecret(bnetID) and bnetID ~= nil and C_BattleNet and C_BattleNet.GetAccountInfoByID then
		local ok, info = pcall(C_BattleNet.GetAccountInfoByID, bnetID)
		if ok and type(info) == "table" and not ns.IsSecret(info) then
			local accName = (not ns.IsSecret(info.accountName) and type(info.accountName) == "string" and info.accountName ~= "") and info.accountName or nil
			local bTag = (not ns.IsSecret(info.battleTag) and type(info.battleTag) == "string" and info.battleTag ~= "") and info.battleTag or nil
			if accName and not isKString(accName) then
				return accName
			end
			if bTag and not isKString(bTag) then
				return stripBattleTagNumber(bTag)
			end
			if accName then
				return accName
			end
			if bTag then
				return bTag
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

function ns:ResolveBNetTarget(tellTarget)
	if ns.IsSecret(tellTarget) then
		return nil
	end
	local token = (type(tellTarget) == "string" and tellTarget ~= "") and tellTarget or nil
	if token then
		if BNet_GetBNetIDAccount then
			local okId, bnetID = pcall(BNet_GetBNetIDAccount, token)
			if okId and not ns.IsSecret(bnetID) and (type(bnetID) == "number" or (type(bnetID) == "string" and bnetID ~= "")) then
				return {
					bnetID = bnetID,
					displayName = self:ResolveBNetName(bnetID, token),
				}
			end
		end

		local tokenK = isKString(token)
		local lowerToken = (not tokenK) and string.lower(token) or nil
		local function matchesToken(cand)
			if ns.IsSecret(cand) or type(cand) ~= "string" or cand == "" then
				return false
			end
			if cand == token then
				return true
			end
			if lowerToken and not isKString(cand) and string.lower(cand) == lowerToken then
				return true
			end
			return false
		end

		if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
			local okNum, numBN = pcall(BNGetNumFriends)
			if okNum and not ns.IsSecret(numBN) and type(numBN) == "number" and numBN > 0 then
				for i = 1, numBN do
					local okInfo, info = pcall(C_BattleNet.GetFriendAccountInfo, i)
					if okInfo and type(info) == "table" and not ns.IsSecret(info) then
						local bnetID = not ns.IsSecret(info.bnetAccountID) and info.bnetAccountID or nil
						if type(bnetID) == "number" or (type(bnetID) == "string" and bnetID ~= "") then
							local accName = (not ns.IsSecret(info.accountName) and type(info.accountName) == "string" and info.accountName ~= "") and info.accountName or nil
							local bTag = (not ns.IsSecret(info.battleTag) and type(info.battleTag) == "string" and info.battleTag ~= "") and info.battleTag or nil
							local bTagShort = bTag and stripBattleTagNumber(bTag) or nil
							local charName = nil
							local gInfo = info.gameAccountInfo
							if type(gInfo) == "table" and not ns.IsSecret(gInfo) and not ns.IsSecret(gInfo.characterName) and type(gInfo.characterName) == "string" and gInfo.characterName ~= "" then
								charName = gInfo.characterName
							end
							if matchesToken(accName)
								or matchesToken(bTag)
								or matchesToken(bTagShort)
								or matchesToken(charName)
								or matchesToken(tostring(bnetID))
							then
								return {
									bnetID = bnetID,
									displayName = self:ResolveBNetName(bnetID, token),
								}
							end
						end
					end
				end
			end
		end

		if self.sidebar and self.sidebar.activeDMs then
			for _, dm in pairs(self.sidebar.activeDMs) do
				if dm and dm.isBNet and not ns.IsSecret(dm.bnetID) and dm.bnetID ~= nil then
					if matchesToken(dm.displayName) or matchesToken(tostring(dm.bnetID)) then
						return {
							bnetID = dm.bnetID,
							displayName = dm.displayName or self:ResolveBNetName(dm.bnetID, token),
						}
					end
				end
			end
		end
		return nil
	end

	local lastReply = self.GetLastReply and self:GetLastReply() or nil
	if type(lastReply) == "table" and not ns.IsSecret(lastReply) and lastReply.chatType == "BN_WHISPER"
		and not ns.IsSecret(lastReply.bnetID) and lastReply.bnetID ~= nil
	then
		return {
			bnetID = lastReply.bnetID,
			displayName = (not ns.IsSecret(lastReply.target) and lastReply.target) or self:ResolveBNetName(lastReply.bnetID),
		}
	end
	return nil
end

local function formatMonsterEmoteText(text, author)
	local textSecret = ns.IsSecret(text)
	local authorSecret = ns.IsSecret(author)
	if textOpaque or authorSecret then
		if not textSecret and type(text) ~= "string" then
			return text
		end
		local hasAuthor = (author ~= nil) and (authorSecret or (type(author) == "string" and author ~= ""))
		if hasAuthor then
			local ok, res = pcall(string.format, text, author)
			if ok and res ~= nil then
				return res
			end
		end
		return text
	end
	if type(text) ~= "string" then
		return text
	end
	if type(author) == "string" and author ~= "" then
		local ok, res = pcall(string.format, text, author)
		if ok and type(res) == "string" then
			return res
		end
		return string.gsub(text, "%%s", function()
			return author
		end)
	end
	return text
end

local FALLBACK_CLASS_COLOR_HEX = {
	WARRIOR = "ffc69b6d",
	PALADIN = "fff48cba",
	HUNTER = "ffaad372",
	ROGUE = "fffff468",
	PRIEST = "ffffffff",
	DEATHKNIGHT = "ffc41e3a",
	SHAMAN = "ff0070dd",
	MAGE = "ff3fc7eb",
	WARLOCK = "ff8788ee",
	MONK = "ff00ff98",
	DRUID = "ffff7c0a",
	DEMONHUNTER = "ffa330c9",
	EVOKER = "ff33937f",
}

function ns.GetClassColorHex(classFile)
	if ns.IsSecret(classFile) or type(classFile) ~= "string" or classFile == "" then
		return nil
	end
	if C_ClassColor and type(C_ClassColor.GetClassColor) == "function" then
		local ok, colorObj = pcall(C_ClassColor.GetClassColor, classFile)
		if ok and type(colorObj) == "table" and not ns.IsSecret(colorObj) then
			if type(colorObj.GenerateHexColor) == "function" then
				local okHex, hex = pcall(colorObj.GenerateHexColor, colorObj)
				if okHex and not ns.IsSecret(hex) and type(hex) == "string" and #hex >= 6 then
					return (#hex == 6) and ("ff" .. hex) or hex
				end
			end
			if not ns.IsSecret(colorObj.r) and type(colorObj.r) == "number"
				and not ns.IsSecret(colorObj.g) and type(colorObj.g) == "number"
				and not ns.IsSecret(colorObj.b) and type(colorObj.b) == "number"
			then
				return string.format("ff%02x%02x%02x", math.floor(colorObj.r * 255 + 0.5), math.floor(colorObj.g * 255 + 0.5), math.floor(colorObj.b * 255 + 0.5))
			end
		end
	end
	local customTbl = (CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[classFile]) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile])
	if type(customTbl) == "table" and not ns.IsSecret(customTbl) then
		if not ns.IsSecret(customTbl.colorStr) and type(customTbl.colorStr) == "string" and #customTbl.colorStr >= 6 then
			return (#customTbl.colorStr == 6) and ("ff" .. customTbl.colorStr) or customTbl.colorStr
		end
		if not ns.IsSecret(customTbl.r) and type(customTbl.r) == "number"
			and not ns.IsSecret(customTbl.g) and type(customTbl.g) == "number"
			and not ns.IsSecret(customTbl.b) and type(customTbl.b) == "number"
		then
			return string.format("ff%02x%02x%02x", math.floor(customTbl.r * 255 + 0.5), math.floor(customTbl.g * 255 + 0.5), math.floor(customTbl.b * 255 + 0.5))
		end
	end
	return FALLBACK_CLASS_COLOR_HEX[string.upper(classFile)]
end

local RAID_ICON_TAGS = {
	rt1 = 1, star = 1,
	rt2 = 2, circle = 2, coin = 2,
	rt3 = 3, diamond = 3,
	rt4 = 4, triangle = 4,
	rt5 = 5, moon = 5,
	rt6 = 6, square = 6,
	rt7 = 7, cross = 7, x = 7,
	rt8 = 8, skull = 8,
}

local REACTION_BRACE_ICONS = {
	thumbsup = 456032,
	thumbsdown = 456031,
	stronk = 236314,
	confused = 575588,
	bomb = 133715,
	rip = 237272,
}

local EASTER_EGG_BRACE_ICONS = {
	oyster = "Interface\\Icons\\INV_Misc_Shell_03",
	clam = "Interface\\Icons\\INV_Misc_Shell_03",
	pearl = "Interface\\Icons\\INV_Misc_Gem_Pearl_02",
	murloc = "Interface\\Icons\\INV_Misc_MonsterHead_02",
	tank = "Interface\\Icons\\INV_Shield_06",
	healer = "Interface\\Icons\\Spell_Holy_FlashHeal",
	heal = "Interface\\Icons\\Spell_Holy_FlashHeal",
	dps = "Interface\\Icons\\Ability_DualWield",
	hearth = "Interface\\Icons\\INV_Misc_Rune_01",
	hs = "Interface\\Icons\\INV_Misc_Rune_01",
	loot = "Interface\\Icons\\INV_Misc_Coin_02",
	gold = "Interface\\Icons\\INV_Misc_Coin_02",
	sheep = "Interface\\Icons\\Spell_Nature_Polymorph",
	poly = "Interface\\Icons\\Spell_Nature_Polymorph",
	oom = "Interface\\Icons\\INV_Potion_76",
	mana = "Interface\\Icons\\INV_Potion_76",
	rez = "Interface\\Icons\\Spell_Holy_Resurrection",
	res = "Interface\\Icons\\Spell_Holy_Resurrection",
	wipe = "Interface\\Icons\\Ability_Rogue_FeignDeath",
	dead = "Interface\\Icons\\Ability_Rogue_FeignDeath",
	cheers = "Interface\\Icons\\INV_Drink_05",
	beer = "Interface\\Icons\\INV_Drink_05",
	drink = "Interface\\Icons\\INV_Drink_05",
	fish = "Interface\\Icons\\Trade_Fishing",
	fishing = "Interface\\Icons\\Trade_Fishing",
	water = "Interface\\Icons\\INV_Drink_18",
	food = "Interface\\Icons\\INV_Drink_18",
	thunderfury = "Interface\\Icons\\INV_Sword_39",
	tf = "Interface\\Icons\\INV_Sword_39",
	dragon = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
	onyxia = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
	blizzard = "Interface\\ChatFrame\\UI-ChatIcon-Blizz",
	blizz = "Interface\\ChatFrame\\UI-ChatIcon-Blizz",
	wow = "Interface\\Icons\\Temp",
	unknown = "Interface\\Icons\\INV_Misc_QuestionMark",
	question = "Interface\\Icons\\INV_Misc_QuestionMark",
}

local EASTER_EGG_WORD_ICONS = {
	mrglglgl = { texture = "Interface\\Icons\\INV_Misc_MonsterHead_02", replace = true },
	mrglgl = { texture = "Interface\\Icons\\INV_Misc_MonsterHead_02", replace = true },
	oysterchat = { texture = "Interface\\Icons\\INV_Misc_Shell_03", replace = false },
	thunderfury = { texture = "Interface\\Icons\\INV_Sword_39", replace = false },
	leeroy = { texture = "Interface\\Icons\\INV_Misc_Food_04", replace = false },
}

local function formatInlineChatIcon(texture)
	if type(texture) == "number" then
		return "|T" .. tostring(texture) .. ":0:0:0:0:64:64:4:60:4:60|t"
	end
	if string.find(texture, "UI-RaidTargetingIcon", 1, true) then
		return "|T" .. texture .. ":0|t"
	end
	if string.find(texture, "UI-ChatIcon-Blizz", 1, true) then
		return "|T" .. texture .. ":12:22|t"
	end
	return "|T" .. texture .. ":0:0:0:0:64:64:4:60:4:60|t"
end

local function replaceIconsInPlainSegment(seg, enableEasterEggs)
	if type(seg) ~= "string" or seg == "" then
		return seg
	end
	local out = seg
	if C_ChatInfo and type(C_ChatInfo.ReplaceIconAndGroupExpressions) == "function" then
		local ok, replaced = pcall(C_ChatInfo.ReplaceIconAndGroupExpressions, out, false, true)
		if ok and not ns.IsSecret(replaced) and type(replaced) == "string" then
			out = replaced
		end
	end
	out = string.gsub(out, "{([%a%d]+)}", function(rawTag)
		local key = string.lower(rawTag)
		local rtIdx = RAID_ICON_TAGS[key]
		if rtIdx then
			return formatInlineChatIcon("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. tostring(rtIdx))
		end
		local rxTex = REACTION_BRACE_ICONS[key]
		if rxTex then
			return formatInlineChatIcon(rxTex)
		end
		if enableEasterEggs then
			local eggTex = EASTER_EGG_BRACE_ICONS[key]
			if eggTex then
				return formatInlineChatIcon(eggTex)
			end
		end
		return "{" .. rawTag .. "}"
	end)
	if enableEasterEggs then
		local pieces = {}
		local wpos = 1
		local len = #out
		while wpos <= len do
			local ws, we = string.find(out, "[%a]+", wpos)
			if not ws then
				table.insert(pieces, string.sub(out, wpos))
				break
			end
			if ws > wpos then
				table.insert(pieces, string.sub(out, wpos, ws - 1))
			end
			local word = string.sub(out, ws, we)
			local prevCh = (ws > 1) and string.sub(out, ws - 1, ws - 1) or ""
			local nextCh = (we < len) and string.sub(out, we + 1, we + 1) or ""
			local prevOk = (prevCh == "") or (not string.match(prevCh, "[%w_{%[]"))
			local nextOk = (nextCh == "") or (not string.match(nextCh, "[%w_}%]]"))
			local rule = (prevOk and nextOk) and EASTER_EGG_WORD_ICONS[string.lower(word)] or nil
			if rule then
				local iconTag = formatInlineChatIcon(rule.texture)
				if rule.replace then
					table.insert(pieces, iconTag)
				else
					table.insert(pieces, word .. " " .. iconTag)
				end
			else
				table.insert(pieces, word)
			end
			wpos = we + 1
		end
		out = table.concat(pieces)
	end
	return out
end

--- Replace WoW raid target tags ({skull}, {moon}, {rt1}-{rt8}) and optional fun
--- WoW-native icon easter eggs while leaving hyperlinks, textures, and secrets untouched.
function ns.ReplaceChatIcons(text, enableEasterEggs)
	if ns.IsSecret(text) or type(text) ~= "string" or text == "" then
		return text
	end
	local parts = {}
	local pos = 1
	local len = #text
	while pos <= len do
		local bestS, bestE = nil, nil
		for _, pat in ipairs({ "|H.-|h.-|h", "|T.-|t", "|A.-|a", "|c%x%x%x%x%x%x%x%x", "|r" }) do
			local s, e = string.find(text, pat, pos)
			if s and (not bestS or s < bestS) then
				bestS, bestE = s, e
			end
		end
		if bestS then
			if bestS > pos then
				table.insert(parts, replaceIconsInPlainSegment(string.sub(text, pos, bestS - 1), enableEasterEggs))
			end
			table.insert(parts, string.sub(text, bestS, bestE))
			pos = bestE + 1
		else
			table.insert(parts, replaceIconsInPlainSegment(string.sub(text, pos), enableEasterEggs))
			break
		end
	end
	return table.concat(parts)
end

local function stripLocalRealmSuffix(name, realm)
	if ns.IsSecret(name) or type(name) ~= "string" or name == "" then
		return nil
	end
	if type(realm) == "string" and realm ~= "" then
		local suffix = "-" .. realm
		if #name > #suffix and string.sub(name, -#suffix) == suffix then
			return string.sub(name, 1, #name - #suffix)
		end
	end
	return name
end

local function hasSpace(str)
	return type(str) == "string" and string.find(str, " ", 1, true) ~= nil
end

local function getLocalPlayerShortName(addon)
	local realm = addon and addon.router and addon.router.playerRealm or ""
	if addon and not ns.IsSecret(addon.cachedLocalPlayerFullName) and hasSpace(addon.cachedLocalPlayerFullName) then
		return addon.cachedLocalPlayerFullName
	end

	local fallback = nil
	local function tryCandidate(raw)
		local clean = stripLocalRealmSuffix(raw, realm)
		if not clean or clean == "" then
			return nil
		end
		if hasSpace(clean) then
			if addon then
				addon.cachedLocalPlayerFullName = clean
			end
			return clean
		end
		if not fallback then
			fallback = clean
		end
		return nil
	end

	if type(UnitGUID) == "function" and type(GetPlayerInfoByGUID) == "function" then
		local okGuid, pGuid = pcall(UnitGUID, "player")
		if okGuid and not ns.IsSecret(pGuid) and type(pGuid) == "string" and pGuid ~= "" then
			local okInfo, _, _, _, _, _, infoName = pcall(GetPlayerInfoByGUID, pGuid)
			if okInfo then
				local resolved = tryCandidate(infoName)
				if resolved then
					return resolved
				end
			end
		end
	end

	if type(GetUnitName) == "function" then
		local okGu, guName = pcall(GetUnitName, "player", false)
		if okGu then
			local resolved = tryCandidate(guName)
			if resolved then
				return resolved
			end
		end
	end

	if type(UnitFullName) == "function" then
		local okFn, fnName = pcall(UnitFullName, "player")
		if okFn then
			local resolved = tryCandidate(fnName)
			if resolved then
				return resolved
			end
		end
	end

	if type(UnitName) == "function" then
		local okUn, uName = pcall(UnitName, "player")
		if okUn then
			local resolved = tryCandidate(uName)
			if resolved then
				return resolved
			end
		end
	end

	return fallback
end

local function formatReactionLinkParts(entry, tsStr, displayText)
	if not ns.Reactions
		or ns.IsSecret(entry.rxKey)
		or type(entry.rxKey) ~= "string"
		or entry.rxKey == ""
		or ns.IsSecret(entry.channelId)
		or type(entry.channelId) ~= "string"
		or entry.channelId == ""
	then
		return tsStr, displayText, ""
	end
	local tsVal = (not ns.IsSecret(entry.ts) and type(entry.ts) == "number") and entry.ts or 0
	local tsLinkData = "oysterts:" .. entry.rxKey .. "~" .. tostring(tsVal) .. "~" .. entry.channelId
	local msgLinkData = "oystermsg:" .. entry.rxKey .. "~" .. tostring(tsVal) .. "~" .. entry.channelId
	local wrappedTs = tsStr
	if tsStr ~= "" then
		local trimmedTs, trail = string.match(tsStr, "^(.-)(%s*)$")
		wrappedTs = "|H" .. tsLinkData .. "|h" .. (trimmedTs or tsStr) .. "|h" .. (trail or "")
	end
	local wrappedText = ns.Reactions.WrapPlainSegments(displayText, msgLinkData, ns.IsSecret)
	local badges = ""
	if type(entry.reactions) == "table" then
		badges = ns.Reactions.FormatBadges(entry.reactions, entry.channelId, entry.rxKey, tsVal, getLocalPlayerShortName(ns), ns.IsSecret)
	end
	return wrappedTs, wrappedText, badges
end

function ns.ResolveUnknownLanguageName(event, languageName, languageID)
	if not LANGUAGE_TAG_EVENTS[event] then
		return nil
	end
	if ns.IsSecret(languageName) or type(languageName) ~= "string" or languageName == "" then
		return nil
	end
	local safeLangID = (not ns.IsSecret(languageID) and type(languageID) == "number" and languageID > 0) and languageID or nil
	local lowerLang = string.lower(languageName)
	local knownCount = 0
	local function matchesKnown(knownName, knownID)
		if not ns.IsSecret(knownName) and type(knownName) == "string" and knownName ~= "" then
			knownCount = knownCount + 1
			if string.lower(knownName) == lowerLang then
				return true
			end
		end
		if not ns.IsSecret(knownID) and type(knownID) == "number" and knownID > 0 then
			knownCount = knownCount + 1
			if safeLangID and knownID == safeLangID then
				return true
			end
		end
		return false
	end
	if type(GetNumLanguages) == "function" and type(GetLanguageByIndex) == "function" then
		local okNum, num = pcall(GetNumLanguages)
		if okNum and not ns.IsSecret(num) and type(num) == "number" and num > 0 then
			for i = 1, num do
				local okLang, kName, kId = pcall(GetLanguageByIndex, i)
				if okLang and matchesKnown(kName, kId) then
					return nil
				end
			end
		end
	end
	if type(GetDefaultLanguage) == "function" then
		local okDef, defName, defId = pcall(GetDefaultLanguage, "player")
		if okDef and matchesKnown(defName, defId) then
			return nil
		end
	end
	if type(GetAlternativeDefaultLanguage) == "function" then
		local okAlt, altName, altId = pcall(GetAlternativeDefaultLanguage, "player")
		if okAlt and matchesKnown(altName, altId) then
			return nil
		end
	end
	if knownCount == 0 then
		return nil
	end
	return languageName
end

function ns.FormatEntry(entry)
	if type(entry) ~= "table" then
		return nil
	end
	if entry.isSecretLine == true then
		return entry.text
	end
	local textSecret = ns.IsSecret(entry.text)
	local textOpaque = textSecret or (entry.isClubKString == true)
	local authorSecret = ns.IsSecret(entry.author)
	if not textOpaque and type(entry.text) ~= "string" then
		return nil
	end
	local tsStr = ""
	if not ns.IsSecret(entry.ts) and type(entry.ts) == "number" and date then
		tsStr = "|cff888888[" .. date("%H:%M", entry.ts) .. "]|r "
	end
	local tag = EVENT_TAGS[entry.event]
	local sendTarget = EVENT_SEND_TARGET[entry.event]
	if sendTarget and tag then
		tag = "|Hoysterchan:" .. sendTarget.chatType .. "::" .. sendTarget.label .. "|h" .. tag .. "|h"
	elseif entry.event == "CHAT_MSG_SYSTEM" and entry.sourceChannel == "GUILD_NOTICE" then
		tag = "|Hoysterchan:GUILD::Guild|h[G]|h"
	elseif entry.event == "CHAT_MSG_CHANNEL" or entry.event == "CHAT_MSG_COMMUNITIES_CHANNEL" then
		tag = WORLD_CATEGORY_TAGS[entry.sourceChannel]
		if not tag then
			if not ns.IsSecret(entry.channelName) and type(entry.channelName) == "string" and entry.channelName ~= "" then
				local displayCh = ns.ResolveCommunityChannelName and ns.ResolveCommunityChannelName(entry.channelName) or entry.channelName
				tag = "[" .. displayCh .. "]"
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
	local prefix = tsStr .. tagStr
	local langPrefix = ""
	if not ns.IsSecret(entry.languageName) and type(entry.languageName) == "string" and entry.languageName ~= "" then
		langPrefix = "[" .. entry.languageName .. "] "
	end
	local author = entry.author
	local function colorizeAuthor(authorText)
		if not ns:IsClassColorNamesEnabled() then
			return authorText
		end
		local classFile = entry.classFile
		if not classFile and type(ns.ResolvePlayerClass) == "function" then
			classFile = ns:ResolvePlayerClass(nil, authorText, entry.bnetID)
		end
		if not classFile then
			return authorText
		end
		local hex = ns.GetClassColorHex(classFile)
		if hex then
			return "|c" .. hex .. authorText .. "|r"
		end
		return authorText
	end

	if textOpaque or authorSecret then
		if entry.event == "CHAT_MSG_TEXT_EMOTE" then
			local ok, res = pcall(function()
				return prefix .. entry.text
			end)
			return (ok and res ~= nil) and res or entry.text
		elseif entry.event == "CHAT_MSG_MONSTER_EMOTE" or entry.event == "CHAT_MSG_RAID_BOSS_EMOTE" then
			local body = formatMonsterEmoteText(entry.text, author)
			local ok, res = pcall(function()
				return prefix .. body
			end)
			return (ok and res ~= nil) and res or entry.text
		elseif entry.event == "CHAT_MSG_EMOTE" then
			if not authorSecret and type(author) == "string" and author ~= "" then
				local authorDisplay = "|Hplayer:" .. author .. "|h[" .. colorizeAuthor(author) .. "]|h"
				local ok, res = pcall(function()
					return prefix .. authorDisplay .. " " .. entry.text
				end)
				if ok and res ~= nil then
					return res
				end
			elseif authorSecret and type(author) == "string" then
				local ok, res = pcall(function()
					return prefix .. "[" .. author .. "] " .. entry.text
				end)
				if ok and res ~= nil then
					return res
				end
			end
			local okFb, resFb = pcall(function()
				return prefix .. entry.text
			end)
			return (okFb and resFb ~= nil) and resFb or entry.text
		end

		if not authorSecret and type(author) == "string" and author ~= "" then
			local authorDisplay
			if entry.event == "CHAT_MSG_BN_WHISPER" or entry.event == "CHAT_MSG_BN_WHISPER_INFORM" then
				if not ns.IsSecret(entry.bnetID) and entry.bnetID ~= nil then
					authorDisplay = "|Hoysterbn:" .. tostring(entry.bnetID) .. ":" .. author .. "|h[" .. colorizeAuthor(author) .. "]|h"
				else
					authorDisplay = "[" .. colorizeAuthor(author) .. "]"
				end
			else
				authorDisplay = "|Hplayer:" .. author .. "|h[" .. colorizeAuthor(author) .. "]|h"
			end
			local ok, res = pcall(function()
				return prefix .. authorDisplay .. ": " .. langPrefix .. entry.text
			end)
			if ok and res ~= nil then
				return res
			end
		elseif authorSecret and type(author) == "string" then
			local ok, res = pcall(function()
				return prefix .. "[" .. author .. "]: " .. langPrefix .. entry.text
			end)
			if ok and res ~= nil then
				return res
			end
		end

		local okPlain, resPlain = pcall(function()
			return prefix .. langPrefix .. entry.text
		end)
		return (okPlain and resPlain ~= nil) and resPlain or entry.text
	end

	local displayText = ns.ReplaceChatIcons(entry.text, ns:IsChatIconEasterEggsEnabled())
	local rxBadges = ""
	tsStr, displayText, rxBadges = formatReactionLinkParts(entry, tsStr, displayText)
	prefix = tsStr .. tagStr

	if entry.event == "CHAT_MSG_TEXT_EMOTE" then
		return prefix .. displayText .. rxBadges
	elseif entry.event == "CHAT_MSG_MONSTER_EMOTE" or entry.event == "CHAT_MSG_RAID_BOSS_EMOTE" then
		local body = formatMonsterEmoteText(displayText, author)
		return prefix .. body .. rxBadges
	elseif entry.event == "CHAT_MSG_EMOTE" then
		if type(author) == "string" and author ~= "" then
			local authorDisplay = "|Hplayer:" .. author .. "|h[" .. colorizeAuthor(author) .. "]|h"
			return prefix .. authorDisplay .. " " .. displayText .. rxBadges
		end
		return prefix .. displayText .. rxBadges
	end
	if type(author) == "string" and author ~= "" then
		local authorDisplay
		if entry.event == "CHAT_MSG_BN_WHISPER" or entry.event == "CHAT_MSG_BN_WHISPER_INFORM" then
			if not ns.IsSecret(entry.bnetID) and entry.bnetID ~= nil then
				authorDisplay = "|Hoysterbn:" .. tostring(entry.bnetID) .. ":" .. author .. "|h[" .. colorizeAuthor(author) .. "]|h"
			else
				authorDisplay = "[" .. colorizeAuthor(author) .. "]"
			end
		else
			authorDisplay = "|Hplayer:" .. author .. "|h[" .. colorizeAuthor(author) .. "]|h"
		end
		return prefix .. authorDisplay .. ": " .. langPrefix .. displayText .. rxBadges
	end
	return prefix .. langPrefix .. displayText .. rxBadges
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

local function getGroupChannelIds(group)
	if type(group) ~= "table" or type(group.channels) ~= "table" then
		return {}
	end
	local ids = {}
	local seen = {}
	local order = { "GUILD", "PARTY", "RAID", "SAY", "YELL", "WORLD" }
	for _, k in ipairs(order) do
		if group.channels[k] then
			seen[k] = true
			table.insert(ids, k)
		end
	end
	local hasAllWorld = (group.channels["WORLD"] == true)
	local extras = {}
	for k, v in pairs(group.channels) do
		if v and not seen[k] and type(k) == "string" then
			if not (hasAllWorld and string.sub(k, 1, 6) == "WORLD:") then
				table.insert(extras, k)
			end
		end
	end
	table.sort(extras)
	for _, k in ipairs(extras) do
		table.insert(ids, k)
	end
	return ids
end

local function formatChannelKeyShort(addon, key)
	if key == "GUILD" then
		return "Guild"
	elseif key == "PARTY_RAID" then
		return "Party / Raid"
	elseif key == "SAY_YELL" then
		return "Say / Yell"
	elseif key == "PARTY" then
		return "Party"
	elseif key == "RAID" then
		return "Raid"
	elseif key == "SAY" then
		return "Say"
	elseif key == "YELL" then
		return "Yell"
	elseif key == "WORLD" then
		return "World"
	elseif type(key) == "string" and string.sub(key, 1, 6) == "GROUP:" then
		local grp = addon and addon.GetCustomGroup and addon:GetCustomGroup(key) or nil
		return (grp and grp.name) or "Group"
	elseif type(key) == "string" and string.sub(key, 1, 7) == "CUSTOM:" then
		local info = addon and addon.GetCustomChannelInfo and addon:GetCustomChannelInfo(key) or nil
		return (info and info.name) or string.sub(key, 8)
	elseif type(key) == "string" and string.sub(key, 1, 6) == "WORLD:" then
		local info = addon and addon.GetWorldChannelInfo and addon:GetWorldChannelInfo(key) or nil
		return (info and info.name) or ns.FormatWorldChannelKey(key)
	end
	return tostring(key)
end

function ns:GetPaneTitle(channelId)
	if channelId == "HOME" then
		local parts = {}
		for _, item in ipairs(QUICK_STRIP_ORDER) do
			if self.router and not self.router:IsQuickStripExcluded(item.key) then
				table.insert(parts, item.label)
			end
		end
		if self.router and self.customChannelsOrder then
			local customNames = {}
			for _, customId in ipairs(self.customChannelsOrder) do
				if self.router:IsCustomChannelInHome(customId) and not self.router:IsChannelExcluded(customId) then
					local info = self.customChannelsMap and self.customChannelsMap[customId]
					table.insert(customNames, (info and info.name) or string.sub(customId, 8))
				end
			end
			for i = 1, math.min(2, #customNames) do
				table.insert(parts, customNames[i])
			end
			if #customNames > 2 then
				table.insert(parts, "+" .. tostring(#customNames - 2))
			end
		end
		if self:IsUtilityIncludedInHome() then
			table.insert(parts, "System")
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
	elseif channelId == "UTILITY" then
		return "# Loot & System"
	elseif type(channelId) == "string" and string.sub(channelId, 1, 7) == "CUSTOM:" then
		local info = self:GetCustomChannelInfo(channelId)
		if info and info.index then
			return "#" .. tostring(info.index) .. " " .. (info.name or channelId)
		end
		return "# " .. ((info and info.name) or string.sub(channelId, 8))
	elseif type(channelId) == "string" and string.sub(channelId, 1, 6) == "WORLD:" then
		local info = self:GetWorldChannelInfo(channelId)
		if info and info.index then
			return "#" .. tostring(info.index) .. " " .. (info.name or ns.FormatWorldChannelKey(channelId))
		end
		return "# " .. ((info and info.name) or ns.FormatWorldChannelKey(channelId))
	elseif type(channelId) == "string" and string.sub(channelId, 1, 6) == "GROUP:" then
		local grp = self:GetCustomGroup(channelId)
		if grp then
			local chIds = getGroupChannelIds(grp)
			local labels = {}
			for i = 1, math.min(3, #chIds) do
				table.insert(labels, formatChannelKeyShort(self, chIds[i]))
			end
			if #chIds > 3 then
				table.insert(labels, "+" .. tostring(#chIds - 3))
			end
			local suffix = (#labels > 0) and (" (" .. table.concat(labels, ", ") .. ")") or ""
			return "+ " .. (grp.name or "Group") .. suffix
		end
		return "+ Group"
	elseif self.sidebar then
		local dm = self.sidebar:GetDMInfo(channelId)
		if dm then
			local isOffline = self.IsDMOffline and self:IsDMOffline(channelId) == true
			if dm.isBNet then
				return "@ " .. (dm.displayName or channelId) .. (isOffline and " (BN - Offline)" or " (BN)")
			end
			return "@ " .. (dm.displayName or channelId) .. (isOffline and " (Offline)" or "")
		end
	end
	return tostring(channelId or "# Home")
end

function ns:AddVolatileSecretMessage(channelId, ts, formattedText, color, safeAuthor)
	if ns.IsSecret(channelId) or type(channelId) ~= "string" or channelId == "" or formattedText == nil then
		return
	end
	self.volatileSecretHistory = self.volatileSecretHistory or {}
	local list = self.volatileSecretHistory[channelId]
	if not list then
		list = {}
		self.volatileSecretHistory[channelId] = list
	end
	self.volatileSecretSeq = (self.volatileSecretSeq or 0) + 1
	local safeColor = nil
	if type(color) == "table" and not ns.IsSecret(color) then
		safeColor = {
			r = (not ns.IsSecret(color.r) and type(color.r) == "number") and color.r or 1,
			g = (not ns.IsSecret(color.g) and type(color.g) == "number") and color.g or 1,
			b = (not ns.IsSecret(color.b) and type(color.b) == "number") and color.b or 1,
		}
	end
	local storedAuthor = (not ns.IsSecret(safeAuthor) and type(safeAuthor) == "string" and safeAuthor ~= "") and safeAuthor or nil
	table.insert(list, {
		ts = (not ns.IsSecret(ts) and type(ts) == "number") and ts or 0,
		seq = self.volatileSecretSeq,
		text = formattedText,
		color = safeColor,
		author = storedAuthor,
		isSecretLine = true,
	})
	local maxItems = (self.history and self.history.GetMaxPerChannel and self.history:GetMaxPerChannel()) or 50
	while #list > maxItems do
		table.remove(list, 1)
	end
end

function ns:MergeWithVolatileSecrets(entries, channelIds, limit)
	if type(self.volatileSecretHistory) ~= "table" or type(channelIds) ~= "table" then
		return entries
	end
	local hasAny = false
	for _, channelId in ipairs(channelIds) do
		local vlist = self.volatileSecretHistory[channelId]
		if type(vlist) == "table" and #vlist > 0 then
			hasAny = true
			break
		end
	end
	if not hasAny then
		return entries
	end

	local combined = {}
	local baseSeq = 0
	if type(entries) == "table" then
		for i = 1, #entries do
			local e = entries[i]
			if e then
				baseSeq = baseSeq + 1
				table.insert(combined, {
					ts = (type(e.ts) == "number") and e.ts or 0,
					kindOrder = 0,
					seq = baseSeq,
					record = e,
				})
			end
		end
	end
	for _, channelId in ipairs(channelIds) do
		local vlist = self.volatileSecretHistory[channelId]
		if type(vlist) == "table" then
			for i = 1, #vlist do
				local v = vlist[i]
				if v then
					table.insert(combined, {
						ts = (type(v.ts) == "number") and v.ts or 0,
						kindOrder = 1,
						seq = v.seq or i,
						record = v,
					})
				end
			end
		end
	end
	table.sort(combined, function(a, b)
		if a.ts ~= b.ts then
			return a.ts < b.ts
		end
		if a.kindOrder ~= b.kindOrder then
			return a.kindOrder < b.kindOrder
		end
		return a.seq < b.seq
	end)

	local maxItems = (type(limit) == "number" and limit >= 1) and limit or 50
	local startIdx = 1
	if #combined > maxItems then
		startIdx = #combined - maxItems + 1
	end
	local out = {}
	for i = startIdx, #combined do
		table.insert(out, combined[i].record)
	end
	return out
end

function ns:GetActiveHomeChannelIds()
	local base = self.router and self.router:GetActiveHomeChannels() or { "GUILD", "PARTY", "RAID", "SAY", "YELL" }
	local list = {}
	for _, ch in ipairs(base) do
		table.insert(list, ch)
	end
	if self:IsUtilityIncludedInHome() then
		table.insert(list, "UTILITY")
	end
	return list
end

function ns:RenderActiveView()
	if not self.messagePane or not self.history then
		return
	end
	self.displayedMainAddonOutputs = {}
	local viewId = self.selectedView or "HOME"
	self.messagePane:SetHeader(self:GetPaneTitle(viewId))

	local entries
	local channelIds
	local limit = self.db and self.db.profile and self.db.profile.maxHistoryPerChannel or 50
	if viewId == "HOME" then
		channelIds = self:GetActiveHomeChannelIds()
		entries = self.history:GetMerged(channelIds, limit)
	elseif viewId == "PARTY_RAID" then
		channelIds = { "PARTY", "RAID" }
		entries = self.history:GetMerged(channelIds, limit)
	elseif viewId == "SAY_YELL" then
		channelIds = { "SAY", "YELL" }
		entries = self.history:GetMerged(channelIds, limit)
	elseif type(viewId) == "string" and string.sub(viewId, 1, 6) == "GROUP:" then
		local grp = self:GetCustomGroup(viewId)
		channelIds = grp and getGroupChannelIds(grp) or {}
		entries = grp and self.history:GetMerged(channelIds, limit) or {}
	else
		channelIds = { viewId }
		entries = self.history:Get(viewId)
	end

	entries = self:MergeWithVolatileClubHistory(entries, channelIds, limit)
	entries = self:MergeWithVolatileSecrets(entries, channelIds, limit)
	local sf = self.messagePane.GetScrollFrame and self.messagePane:GetScrollFrame() or nil
	local prevOffset = (sf and sf.GetScrollOffset) and sf:GetScrollOffset() or 0
	self.messagePane:RenderHistory(entries, ns.FormatEntry)
	if prevOffset and prevOffset > 0 and sf and sf.SetScrollOffset then
		sf:SetScrollOffset(prevOffset)
	end
end

function ns:SelectChannel(channelId)
	local collapsedParent = self:ResolveCollapsedGroupForSidebarId(channelId)
	if collapsedParent then
		self:SwitchViewOnly(collapsedParent)
		if self.inputBar and self.inputBar.SetTarget then
			if channelId == "GUILD" then
				self.inputBar:SetTarget("GUILD", nil, nil, "Guild", false)
			elseif channelId == "PARTY_RAID" then
				if self:IsInInstanceGroup() then
					self.inputBar:SetTarget("INSTANCE_CHAT", nil, nil, "Instance / BG", false)
				else
					local inRaid = IsInRaid and IsInRaid()
					self.inputBar:SetTarget(inRaid and "RAID" or "PARTY", nil, nil, inRaid and "Raid" or "Party", false)
				end
			elseif channelId == "SAY_YELL" then
				self.inputBar:SetTarget("SAY", nil, nil, "Say", false)
			elseif channelId == "UTILITY" then
				self.inputBar:SetTargetFromView(collapsedParent)
			elseif type(channelId) == "string" and string.sub(channelId, 1, 7) == "CUSTOM:" then
				local info = self:GetCustomChannelInfo(channelId)
				if info and type(info.index) == "number" and info.index > 0 then
					self.inputBar:SetTarget("CHANNEL", info.index, nil, "Channel " .. info.index .. " (" .. (info.name or info.index) .. ")", false)
				else
					self.inputBar:SetTargetFromView(collapsedParent)
				end
			elseif type(channelId) == "string" and string.sub(channelId, 1, 6) == "WORLD:" then
				local info = self:GetWorldChannelInfo(channelId)
				if info and type(info.index) == "number" and info.index > 0 then
					self.inputBar:SetTarget("CHANNEL", info.index, nil, "Channel " .. info.index .. " (" .. (info.name or info.index) .. ")", false)
				else
					self.inputBar:SetTargetFromView(collapsedParent)
				end
			end
		end
		return
	end
	if self.worldDrawerOpen then
		self:SetWorldDrawerOpen(false, true)
	end
	if self.combatDrawerOpen then
		self:SetCombatDrawerOpen(false, true)
	end
	self.selectedView = channelId or "HOME"
	if self.sidebar then
		self.sidebar:SetSelected(self.selectedView)
		self:ClearUnreadsForView(self.selectedView)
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
	if (self.selectedView or "HOME") == "HOME" and not self.worldDrawerOpen then
		self:ClearUnreadsForView("HOME")
		self:RenderActiveView()
	end
end

function ns:DismissDM(channelId)
	if not channelId or not self.sidebar then
		return
	end
	if self.volatileSecretHistory then
		self.volatileSecretHistory[channelId] = nil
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

function ns:GetCurrentPlayerMentionNames()
	if type(UnitName) ~= "function" then
		return nil
	end
	local ok, raw = pcall(UnitName, "player")
	if not ok or ns.IsSecret(raw) or type(raw) ~= "string" or raw == "" then
		return nil
	end
	local short = string.match(raw, "^([^%-]+)") or raw
	short = string.gsub(short, "^%s*(.-)%s*$", "%1")
	if short == "" then
		return nil
	end
	return { short }
end

function ns:IsMentionSoundEnabled()
	if self.db and self.db.profile and self.db.profile.mentionSoundEnabled ~= nil then
		return self.db.profile.mentionSoundEnabled == true
	end
	return false
end

function ns:SetMentionSoundEnabled(enabled)
	local flag = enabled and true or false
	if self.db and self.db.profile then
		self.db.profile.mentionSoundEnabled = flag
	end
	return flag
end

function ns:GetMentionSound()
	local saved = self.db and self.db.profile and self.db.profile.mentionSound
	for _, opt in ipairs(ns.MENTION_SOUNDS) do
		if opt.id == saved then
			return saved
		end
	end
	return "SUBTLE"
end

function ns:SetMentionSound(soundId)
	local chosen = "SUBTLE"
	for _, opt in ipairs(ns.MENTION_SOUNDS) do
		if opt.id == soundId then
			chosen = opt.id
			break
		end
	end
	if self.db and self.db.profile then
		self.db.profile.mentionSound = chosen
	end
	return chosen
end

function ns:PlayMentionSound(overrideId)
	if overrideId == nil and not self:IsMentionSoundEnabled() then
		return false
	end
	local soundId = overrideId or self:GetMentionSound()
	local kitId = nil
	for _, opt in ipairs(ns.MENTION_SOUNDS) do
		if opt.id == soundId then
			kitId = opt.getKit and opt.getKit() or nil
			break
		end
	end
	if kitId and type(PlaySound) == "function" then
		pcall(PlaySound, kitId, "Master")
		return true
	end
	return false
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
		self:ClearUnreadsForView("HOME")
		self:RenderActiveView()
	end
	if self.sidebar and self.sidebar.Refresh and self:IsGroupCollapsed("HOME") then
		self.sidebar:Refresh()
	end
end

function ns:ShowWindows()
	if self.mainFrame and self.mainFrame.Show then
		self.mainFrame:Show()
	end
	if self.utilityFrame and self.utilityFrame.Show and self:IsSplitUtilityWindow() then
		self.utilityFrame:Show()
	end
	self:SyncBGNativeChatLayout()
	if self.inputBar and self.inputBar.SyncNativeEditBoxDock then
		self.inputBar:SyncNativeEditBoxDock()
	end
end

function ns:HideWindows()
	if self.mainFrame and self.mainFrame.Hide then
		self.mainFrame:Hide()
	end
	if self.utilityFrame and self.utilityFrame.Hide then
		self.utilityFrame:Hide()
	end
	self:SyncBGNativeChatLayout()
	if self.inputBar and self.inputBar.SyncNativeEditBoxDock then
		self.inputBar:SyncNativeEditBoxDock()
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

function ns:IsUseNativeChatInBG()
	if self.db and self.db.profile and self.db.profile.useNativeChatInBG ~= nil then
		return self.db.profile.useNativeChatInBG and true or false
	end
	return true
end

function ns:SetUseNativeChatInBG(enabled)
	if self.db and self.db.profile then
		self.db.profile.useNativeChatInBG = enabled and true or false
	end
	self:RefreshChatLockdownState()
end

function ns:IsBGNativeChatModeActive()
	return self:IsUseNativeChatInBG() and self:IsChatMessagingLockdown()
end

function ns:SyncBGNativeChatLayout()
	if InCombatLockdown and InCombatLockdown() then
		self.pendingBGNativeLayoutSync = true
		return
	end
	self.pendingBGNativeLayoutSync = false

	local bgNative = self:IsBGNativeChatModeActive()
	if ns.UI and ns.UI.MainFrame and ns.UI.MainFrame.SetBGNativeMode then
		ns.UI.MainFrame:SetBGNativeMode(bgNative)
	end
	-- Zero-taint policy: never ClearAllPoints/SetPoint/SetSize on ChatFrame1, because
	-- ChatFrame1EditBox is anchored to ChatFrame1 and layout taint cascades into
	-- Blizzard's ChatFrameEditBox:UpdateHeader() secret-number arithmetic in BGs.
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
		if self.applyingSuppression or not self:IsSuppressDefaultChat() or self:IsBGNativeChatModeActive() then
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

function ns:ApplyDefaultChatSuppression(useCache)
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

	local bgNative = self:IsBGNativeChatModeActive()
	local suppress = self:IsSuppressDefaultChat() and not inEditMode and not bgNative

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
				if not self:IsSuppressDefaultChat() or self:IsBGNativeChatModeActive() then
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
	local targets = (useCache and self.suppressionTargetsCache) or getSuppressionTargets()
	self.suppressionTargetsCache = targets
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
					self:SyncBGNativeChatLayout()
				end)
			end
			if type(EditModeManagerFrame.ExitEditMode) == "function" then
				hooksecurefunc(EditModeManagerFrame, "ExitEditMode", function()
					self:ApplyDefaultChatSuppression()
					self:SyncBGNativeChatLayout()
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
					if self:IsSuppressDefaultChat() and not self.applyingSuppression and not self:IsBGNativeChatModeActive() then
						self:ApplyDefaultChatSuppression(true)
					end
				end)
			end
		end
	end

	if self.inputBar and self.inputBar.SyncNativeEditBoxDock then
		self.inputBar:SyncNativeEditBoxDock()
	end
	if self.EnsureCombatLogEventsEnabled then
		self:EnsureCombatLogEventsEnabled()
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

local function mergeDisplayedEntries(baseEntries, extraEntries)
	if type(extraEntries) ~= "table" or #extraEntries == 0 then
		return baseEntries or {}
	end
	local combined = {}
	local seq = 0
	if type(baseEntries) == "table" then
		for i = 1, #baseEntries do
			seq = seq + 1
			table.insert(combined, {
				ts = type(baseEntries[i].ts) == "number" and baseEntries[i].ts or 0,
				seq = seq,
				record = baseEntries[i],
			})
		end
	end
	for i = 1, #extraEntries do
		seq = seq + 1
		table.insert(combined, {
			ts = type(extraEntries[i].ts) == "number" and extraEntries[i].ts or 0,
			seq = seq,
			record = extraEntries[i],
		})
	end
	table.sort(combined, function(a, b)
		if a.ts == b.ts then
			return a.seq < b.seq
		end
		return a.ts < b.ts
	end)
	local out = {}
	for i = 1, #combined do
		table.insert(out, combined[i].record)
	end
	return out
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
		return mergeDisplayedEntries(allWorld, self.displayedWorldAddonOutputs), "World / Trade"
	end

	local viewId = self.selectedView or "HOME"
	local title = self:GetPaneTitle(viewId)
	local limit = self.db and self.db.profile and self.db.profile.maxHistoryPerChannel or 50
	local entries
	if viewId == "HOME" then
		local activeChannels = self:GetActiveHomeChannelIds()
		entries = self.history:GetMerged(activeChannels, limit)
	elseif viewId == "PARTY_RAID" then
		entries = self.history:GetMerged({ "PARTY", "RAID" }, limit)
	elseif viewId == "SAY_YELL" then
		entries = self.history:GetMerged({ "SAY", "YELL" }, limit)
	elseif type(viewId) == "string" and string.sub(viewId, 1, 6) == "GROUP:" then
		local grp = self:GetCustomGroup(viewId)
		entries = grp and self.history:GetMerged(getGroupChannelIds(grp), limit) or {}
	else
		entries = self.history:Get(viewId)
	end
	return mergeDisplayedEntries(entries, self.displayedMainAddonOutputs), title
end

function ns:OpenCopyPopup(source)
	if not ns.Config or not ns.Config.ShowCopyPopup then
		return
	end
	local entries, title
	if source == "UTILITY" then
		entries = self.history and self.history:Get("UTILITY") or {}
		title = "Loot & System"
	elseif source == "COMBAT" then
		entries = self.combatLogEntries or {}
		title = "Combat Log"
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

local function foldWhisperKey(name)
	if ns.IsSecret(name) or type(name) ~= "string" or name == "" then
		return nil
	end
	local folded = string.gsub(string.lower(name), "[%s%-]+", " ")
	folded = string.match(folded, "^%s*(.-)%s*$") or ""
	if folded == "" then
		return nil
	end
	return folded
end

function ns:UncensorChatLineByID(lineID)
	if ns.IsSecret(lineID) or type(lineID) ~= "number" then
		return false
	end
	if not (C_ChatInfo and C_ChatInfo.UncensorChatLine and C_ChatInfo.GetChatLineText) then
		return false
	end

	pcall(C_ChatInfo.UncensorChatLine, lineID)
	local okText, revealedText = pcall(C_ChatInfo.GetChatLineText, lineID)
	if not okText or revealedText == nil then
		return false
	end

	if ns.IsSecret(revealedText) then
		if self.messagePane then
			if self.worldDrawerOpen and self.messagePane.AddWorldMessage then
				self.messagePane:AddWorldMessage(revealedText)
			elseif self.messagePane.AddMessage then
				self.messagePane:AddMessage(revealedText)
			end
		end
		return true
	end

	if type(revealedText) ~= "string" or revealedText == "" then
		return false
	end
	local idStr = tostring(lineID)
	if string.find(revealedText, "|Hcensoredmessage:" .. idStr .. "|", 1, true)
		or string.find(revealedText, "|Hcensoredmessage:" .. idStr .. ":", 1, true)
	then
		return false
	end

	local updatedCount, changedChannels = 0, {}
	if self.history and self.history.UpdateTextByLineID then
		updatedCount, changedChannels = self.history:UpdateTextByLineID(lineID, revealedText)
	end
	if updatedCount and updatedCount > 0 then
		if changedChannels["UTILITY"] and ns.UI.UtilityFrame and ns.UI.UtilityFrame.RenderHistory then
			local utilLimit = (self.history and self.history.GetMaxPerChannel and self.history:GetMaxPerChannel()) or 50
			local utilEntries = self:MergeWithVolatileSecrets(self.history:Get("UTILITY"), { "UTILITY" }, utilLimit)
			ns.UI.UtilityFrame:RenderHistory(utilEntries, ns.FormatEntry)
		end
		if self.worldDrawerOpen then
			if changedChannels["WORLD"] then
				self:RenderWorldView()
			end
		else
			self:RenderActiveView()
		end
		return true
	end
	return false
end

function ns:IsChannelVisibleInSelectedView(channelId)
	if ns.IsSecret(channelId) or type(channelId) ~= "string" or channelId == "" then
		return false
	end
	local viewId = self.selectedView or "HOME"
	if viewId == "HOME" then
		local list = self:GetActiveHomeChannelIds()
		for i = 1, #list do
			if list[i] == channelId then
				return true
			end
		end
		return false
	elseif viewId == "PARTY_RAID" then
		return channelId == "PARTY" or channelId == "RAID"
	elseif viewId == "SAY_YELL" then
		return channelId == "SAY" or channelId == "YELL"
	elseif type(viewId) == "string" and string.sub(viewId, 1, 6) == "GROUP:" then
		local grp = self:GetCustomGroup(viewId)
		return grp and type(grp.channels) == "table" and grp.channels[channelId] == true
	end
	return viewId == channelId
end

function ns:OpenReactionPickerForMessage(channelId, rxKey, ts)
	if not self.history or not ns.UI or not ns.UI.ReactionPicker or not ns.UI.ReactionPicker.ShowForMessage then
		return false
	end
	if ns.IsSecret(channelId) or ns.IsSecret(rxKey) or type(channelId) ~= "string" or type(rxKey) ~= "string" then
		return false
	end
	local entry = self.history:FindEntryByRxKey(channelId, rxKey, ts)
	if not entry then
		return false
	end
	local selfShort = getLocalPlayerShortName(self)
	local activeId = nil
	if selfShort and type(entry.reactions) == "table" then
		activeId = entry.reactions[selfShort]
	end
	return ns.UI.ReactionPicker:ShowForMessage({
		channelId = channelId,
		rxKey = rxKey,
		ts = entry.ts or ts,
		activeReactionId = activeId,
		onSelect = function(reactionId)
			self:ToggleReaction(channelId, rxKey, entry.ts or ts, reactionId)
		end,
	})
end

function ns:SendReactionWire(rxKey, reactionId, entry, selfName)
	if not ns.Reactions then
		return false
	end
	local payload = ns.Reactions.EncodePayload(rxKey, reactionId, ns.IsSecret, selfName)
	if not payload then
		return false
	end
	local transport = ns.Reactions.GetTransportForRxKey(rxKey, ns.IsSecret)
	if not transport then
		return false
	end

	if transport == "BN" then
		local bnetID = entry and entry.bnetID
		if ns.IsSecret(bnetID) or bnetID == nil then
			return false
		end
		local gameAccountID = nil
		if C_BattleNet and type(C_BattleNet.GetAccountInfoByID) == "function" then
			local okInfo, info = pcall(C_BattleNet.GetAccountInfoByID, bnetID)
			if okInfo and type(info) == "table" and not ns.IsSecret(info.gameAccountInfo) and type(info.gameAccountInfo) == "table" then
				local gid = info.gameAccountInfo.gameAccountID
				if not ns.IsSecret(gid) and gid ~= nil then
					gameAccountID = gid
				end
			end
		end
		if gameAccountID == nil then
			return false
		end
		if type(BNSendGameData) == "function" then
			local ok = pcall(BNSendGameData, gameAccountID, ns.Reactions.PREFIX, payload)
			return ok
		elseif C_BattleNet and type(C_BattleNet.SendGameData) == "function" then
			local ok = pcall(C_BattleNet.SendGameData, gameAccountID, ns.Reactions.PREFIX, payload)
			return ok
		end
		return false
	end

	local sendFn = (C_ChatInfo and type(C_ChatInfo.SendAddonMessage) == "function" and C_ChatInfo.SendAddonMessage)
		or (type(SendAddonMessage) == "function" and SendAddonMessage)
		or nil
	if not sendFn then
		return false
	end

	if transport == "WHISPER" then
		local target = entry and entry.author
		if ns.IsSecret(target) or type(target) ~= "string" or target == "" then
			return false
		end
		local ok = pcall(sendFn, ns.Reactions.PREFIX, payload, "WHISPER", target)
		return ok
	end

	local ok = pcall(sendFn, ns.Reactions.PREFIX, payload, transport)
	return ok
end

function ns:ToggleReaction(channelId, rxKey, ts, reactionId)
	if not self.history or not ns.Reactions then
		return false
	end
	if ns.IsSecret(channelId) or ns.IsSecret(rxKey) or ns.IsSecret(reactionId) then
		return false
	end
	if not ns.Reactions.GetIconInfo(reactionId) then
		return false
	end
	local entry = self.history:FindEntryByRxKey(channelId, rxKey, ts)
	if not entry then
		return false
	end
	local selfShort = getLocalPlayerShortName(self)
	if not selfShort then
		return false
	end

	local current = (type(entry.reactions) == "table") and entry.reactions[selfShort] or nil
	local newId
	if current == reactionId then
		newId = nil
	else
		newId = reactionId
	end
	local matchedChannel = self.history:SetReaction({ channelId }, rxKey, selfShort, newId, entry.ts or ts)
	if not matchedChannel then
		return false
	end
	if self:IsChannelVisibleInSelectedView(matchedChannel) then
		self:RenderActiveView()
	end
	self:SendReactionWire(rxKey, newId, entry, selfShort)
	return true
end

function ns:HandleAddonMessage(prefix, payload, distribution, sender)
	if not ns.Reactions or not self.history then
		return false
	end
	if ns.IsSecret(prefix) or ns.IsSecret(payload) or ns.IsSecret(distribution) or ns.IsSecret(sender) then
		return false
	end
	if prefix ~= ns.Reactions.PREFIX or type(payload) ~= "string" or type(distribution) ~= "string" then
		return false
	end
	local rxKey, reactionId, wireSenderName = ns.Reactions.DecodePayload(payload, ns.IsSecret)
	if not rxKey then
		return false
	end
	local realm = self.router and self.router.playerRealm or ""
	local senderClean = nil
	if type(sender) == "string" and sender ~= "" then
		senderClean = stripPlayerRealm(sender, realm)
		if senderClean and string.find(senderClean, "-", 1, true) then
			senderClean = string.match(senderClean, "^([^%-]+)") or senderClean
		end
	end
	local cleanHasSpace = hasSpace(senderClean)
	local wireHasSpace = hasSpace(wireSenderName)
	local reactorName
	if cleanHasSpace then
		-- Authoritative WoW sender has full Firstname Lastname.
		reactorName = senderClean
	elseif wireHasSpace then
		reactorName = wireSenderName
	else
		reactorName = (senderClean and senderClean ~= "") and senderClean or wireSenderName
	end
	if not reactorName or reactorName == "" then
		return false
	end

	-- If this is our own echo revealing our full Forever name, cache it and clean any stale first-word key.
	local staleLocalKey = nil
	if cleanHasSpace and not hasSpace(self.cachedLocalPlayerFullName) and type(UnitName) == "function" then
		local okUn, rawSelf = pcall(UnitName, "player")
		if okUn and not ns.IsSecret(rawSelf) and type(rawSelf) == "string" and rawSelf ~= "" and not hasSpace(rawSelf) then
			local firstWord = string.match(senderClean, "^(%S+)")
			if firstWord and string.lower(firstWord) == string.lower(rawSelf) then
				self.cachedLocalPlayerFullName = senderClean
				staleLocalKey = rawSelf
			end
		end
	end

	local candidates = nil
	if distribution == "GUILD" or distribution == "OFFICER" then
		candidates = { "GUILD" }
	elseif distribution == "PARTY" then
		candidates = { "PARTY" }
	elseif distribution == "RAID" or distribution == "INSTANCE_CHAT" then
		candidates = { "RAID" }
	elseif distribution == "WHISPER" then
		candidates = {}
		if wireSenderName and wireSenderName ~= "" then
			table.insert(candidates, "DM:W:" .. string.lower(wireSenderName))
		end
		if senderClean and senderClean ~= "" then
			local cid = "DM:W:" .. string.lower(senderClean)
			if candidates[1] ~= cid then
				table.insert(candidates, cid)
			end
		end
		if #candidates == 0 then
			return false
		end
	else
		return false
	end

	if staleLocalKey then
		self.history:SetReaction(candidates, rxKey, staleLocalKey, nil)
	end
	local matchedChannel = self.history:SetReaction(candidates, rxKey, reactorName, reactionId)
	if matchedChannel and self:IsChannelVisibleInSelectedView(matchedChannel) then
		self:RenderActiveView()
	end
	return matchedChannel ~= nil
end

function ns:HandleBNAddonMessage(prefix, payload, distribution, bnetGameAccountID)
	if not ns.Reactions or not self.history then
		return false
	end
	if ns.IsSecret(prefix) or ns.IsSecret(payload) or ns.IsSecret(bnetGameAccountID) then
		return false
	end
	if prefix ~= ns.Reactions.PREFIX or type(payload) ~= "string" or bnetGameAccountID == nil then
		return false
	end
	local rxKey, reactionId, wireSenderName = ns.Reactions.DecodePayload(payload, ns.IsSecret)
	if not rxKey then
		return false
	end

	local bnetAccountID = nil
	local reactorName = (wireSenderName and wireSenderName ~= "") and wireSenderName or nil
	if C_BattleNet and type(C_BattleNet.GetGameAccountInfoByID) == "function" then
		local okG, gInfo = pcall(C_BattleNet.GetGameAccountInfoByID, bnetGameAccountID)
		if okG and type(gInfo) == "table" then
			if not ns.IsSecret(gInfo.characterName) and type(gInfo.characterName) == "string" and gInfo.characterName ~= "" then
				reactorName = gInfo.characterName
			end
		end
	end
	if C_BattleNet and type(C_BattleNet.GetNumFriends) == "function" and type(C_BattleNet.GetFriendAccountInfo) == "function" then
		local okN, numFriends = pcall(C_BattleNet.GetNumFriends)
		if okN and not ns.IsSecret(numFriends) and type(numFriends) == "number" then
			for i = 1, numFriends do
				local okF, info = pcall(C_BattleNet.GetFriendAccountInfo, i)
				if okF and type(info) == "table" and not ns.IsSecret(info.gameAccountInfo) and type(info.gameAccountInfo) == "table" then
					if info.gameAccountInfo.gameAccountID == bnetGameAccountID then
						if not ns.IsSecret(info.bnetAccountID) and info.bnetAccountID ~= nil then
							bnetAccountID = info.bnetAccountID
						end
						if not reactorName and not ns.IsSecret(info.gameAccountInfo.characterName)
							and type(info.gameAccountInfo.characterName) == "string"
							and info.gameAccountInfo.characterName ~= ""
						then
							reactorName = info.gameAccountInfo.characterName
						end
						if not reactorName and not ns.IsSecret(info.accountName) and type(info.accountName) == "string" and info.accountName ~= "" then
							reactorName = info.accountName
						end
						break
					end
				end
			end
		end
	end

	local candidates = {}
	if bnetAccountID ~= nil then
		table.insert(candidates, "DM:BN:" .. tostring(bnetAccountID))
	else
		local allChans = self.history:GetChannels()
		for i = 1, #allChans do
			local cid = allChans[i]
			if string.sub(cid, 1, 6) == "DM:BN:" then
				table.insert(candidates, cid)
			end
		end
	end
	if #candidates == 0 then
		return false
	end
	if not reactorName or reactorName == "" then
		reactorName = "Friend"
	end

	local matchedChannel = self.history:SetReaction(candidates, rxKey, reactorName, reactionId)
	if matchedChannel and self:IsChannelVisibleInSelectedView(matchedChannel) then
		self:RenderActiveView()
	end
	return matchedChannel ~= nil
end

function ns:HandleHyperlinkEnter(frame, link, text)
	if ns.IsSecret(link) or type(link) ~= "string" or not GameTooltip or not self.history or not ns.Reactions then
		return false
	end
	local rxKey, tsStr, reactionId, channelId = string.match(link, "^oysterrx:([^~]+)~(%d+)~([^~]+)~(.+)$")
	if not rxKey or not reactionId or not channelId then
		return false
	end
	local info = ns.Reactions.GetIconInfo(reactionId)
	if not info then
		return false
	end
	local entry = self.history:FindEntryByRxKey(channelId, rxKey, tonumber(tsStr))
	local reactors = {}
	if entry and type(entry.reactions) == "table" then
		for name, rxId in pairs(entry.reactions) do
			if rxId == reactionId and type(name) == "string" then
				table.insert(reactors, name)
			end
		end
		table.sort(reactors)
	end
	self.reactionTooltipActive = true
	GameTooltip:SetOwner(frame or UIParent, "ANCHOR_CURSOR")
	GameTooltip:AddLine(ns.Reactions.FormatIcon(reactionId, 16) .. " " .. info.label, 1, 0.85, 0.25)
	if #reactors > 0 then
		GameTooltip:AddLine(table.concat(reactors, ", "), 0.92, 0.94, 0.98, true)
	end
	GameTooltip:AddLine("Click to toggle reaction", 0.65, 0.70, 0.78)
	GameTooltip:Show()
	return true
end

function ns:HandleHyperlinkLeave()
	if self.reactionTooltipActive and GameTooltip then
		self.reactionTooltipActive = false
		GameTooltip:Hide()
	end
end

function ns:HandleHyperlinkClick(link, text, button)
	if ns.IsSecret(link) or type(link) ~= "string" then
		return false
	end

	local rxTsKey, rxTsStr, rxTsChan = string.match(link, "^oysterts:([^~]+)~(%d+)~(.+)$")
	if rxTsKey and rxTsChan then
		if button == "RightButton" then
			self:OpenReactionPickerForMessage(rxTsChan, rxTsKey, tonumber(rxTsStr))
		end
		return true
	end

	local rxMsgKey, rxMsgStr, rxMsgChan = string.match(link, "^oystermsg:([^~]+)~(%d+)~(.+)$")
	if rxMsgKey and rxMsgChan then
		if button == "LeftButton" then
			local now = (type(GetTime) == "function" and GetTime()) or 0
			local clickId = rxMsgChan .. "~" .. rxMsgKey .. "~" .. (rxMsgStr or "0")
			if self.lastMsgClickId == clickId and self.lastMsgClickTime and (now - self.lastMsgClickTime) <= 0.40 then
				self.lastMsgClickId = nil
				self.lastMsgClickTime = nil
				self:OpenReactionPickerForMessage(rxMsgChan, rxMsgKey, tonumber(rxMsgStr))
			else
				self.lastMsgClickId = clickId
				self.lastMsgClickTime = now
			end
		end
		return true
	end

	local rxBadgeKey, rxBadgeTsStr, rxBadgeId, rxBadgeChan = string.match(link, "^oysterrx:([^~]+)~(%d+)~([^~]+)~(.+)$")
	if rxBadgeKey and rxBadgeId and rxBadgeChan then
		if button == "LeftButton" then
			self:ToggleReaction(rxBadgeChan, rxBadgeKey, tonumber(rxBadgeTsStr), rxBadgeId)
		end
		return true
	end

	local censoredLineStr = string.match(link, "^censoredmessage:(%d+)")
	if censoredLineStr then
		local censoredLineID = tonumber(censoredLineStr)
		if censoredLineID then
			self:UncensorChatLineByID(censoredLineID)
		end
		return true
	end

	local isShiftLink = (IsModifiedClick and IsModifiedClick("CHATLINK"))
		or (button == "LeftButton" and IsShiftKeyDown and IsShiftKeyDown())
	local isPlayerOrInternalLink = (string.match(link, "^player:") ~= nil)
		or (string.match(link, "^oysterchan:") ~= nil)
		or (string.match(link, "^oysterbn:") ~= nil)
		or (string.match(link, "^oysterts:") ~= nil)
		or (string.match(link, "^oystermsg:") ~= nil)
		or (string.match(link, "^oysterrx:") ~= nil)
	if isShiftLink and not isPlayerOrInternalLink and self.inputBar and self.inputBar.InsertLink then
		local linkToInsert = (not ns.IsSecret(text) and type(text) == "string" and text ~= "") and text or link
		if self.inputBar:InsertLink(linkToInsert, true) then
			return true
		end
	end

	local inCombat = InCombatLockdown and InCombatLockdown()
	local canFocus = (not inCombat) or (self.IsAllowCombatInteractions and self:IsAllowCombatInteractions())

	local chanType, chanTarget, chanLabel = string.match(link, "^oysterchan:([^:]+):([^:]*):(.+)$")
	if chanType then
		if self.inputBar and canFocus then
			if chanType == "CHANNEL" then
				local num = tonumber(chanTarget)
				if num then
					local resolved = self.ResolveChannelNumber and self:ResolveChannelNumber(num) or nil
					local finalLabel = (resolved and resolved.shortName and ("Channel " .. num .. " (" .. resolved.shortName .. ")"))
						or ("Channel " .. num .. " (" .. chanLabel .. ")")
					if resolved then
						if resolved.isWorld then
							local worldId = resolved.worldChannelId
							local collapsedWorld = (worldId and self:ResolveCollapsedGroupForChannel(worldId))
								or self:ResolveCollapsedGroupForChannel("WORLD")
							if collapsedWorld then
								self:SwitchViewOnly(collapsedWorld)
							elseif worldId and self:IsWorldChannelInAnyVisibleGroup(worldId) then
								self:SelectChannel(worldId)
							elseif not self.worldDrawerOpen then
								self:SetWorldDrawerOpen(true)
							end
						elseif resolved.channelId and string.sub(resolved.channelId, 1, 7) == "CUSTOM:" then
							local collapsedParent = self:ResolveCollapsedGroupForChannel(resolved.channelId)
							if collapsedParent then
								self:SwitchViewOnly(collapsedParent)
							else
								self:SelectChannel(resolved.channelId)
							end
						end
					else
						local collapsedWorld = self:ResolveCollapsedGroupForChannel("WORLD")
						if collapsedWorld then
							self:SwitchViewOnly(collapsedWorld)
						elseif not self.worldDrawerOpen then
							self:SetWorldDrawerOpen(true)
						end
					end
					self.inputBar:SetTarget("CHANNEL", num, nil, finalLabel, true)
				end
			else
				local logicalChannel = nil
				if chanType == "GUILD" or chanType == "OFFICER" then
					logicalChannel = "GUILD"
				elseif chanType == "PARTY" then
					logicalChannel = "PARTY"
				elseif chanType == "RAID" or chanType == "RAID_WARNING" or chanType == "INSTANCE_CHAT" then
					logicalChannel = "RAID"
				elseif chanType == "SAY" or chanType == "EMOTE" then
					logicalChannel = "SAY"
				elseif chanType == "YELL" then
					logicalChannel = "YELL"
				end
				local collapsedParent = logicalChannel and self:ResolveCollapsedGroupForChannel(logicalChannel) or nil
				if collapsedParent then
					self:SwitchViewOnly(collapsedParent)
				elseif self.worldDrawerOpen then
					self:SetWorldDrawerOpen(false)
				end
				self.inputBar:SetTarget(chanType, nil, nil, chanLabel, true)
			end
		end
		return true
	end

	local bnIdStr, bnName = string.match(link, "^oysterbn:([^:]+):(.+)$")
	if bnIdStr then
		if self.inputBar and canFocus then
			self.inputBar:SetTarget("BN_WHISPER", bnName, tonumber(bnIdStr) or bnIdStr, bnName .. " (BN)", true)
		end
		return true
	end

	local rawPlayer = string.match(link, "^player:([^:]+)")
	if rawPlayer then
		local shiftDown = IsShiftKeyDown and IsShiftKeyDown()
		local ctrlDown = IsControlKeyDown and IsControlKeyDown()
		local altDown = IsAltKeyDown and IsAltKeyDown()
		if button == "LeftButton" and shiftDown and not ctrlDown and not altDown then
			local realm = self.router and self.router.playerRealm or ""
			local cleanName = stripPlayerRealm(rawPlayer, realm) or rawPlayer
			if self.ArmSystemMirrorWindow then
				self:ArmSystemMirrorWindow(4)
			end
			if C_FriendList and type(C_FriendList.SetWhoToUi) == "function" then
				pcall(C_FriendList.SetWhoToUi, false)
			end
			local sendWhoFn = (C_FriendList and type(C_FriendList.SendWho) == "function" and C_FriendList.SendWho)
				or (type(SendWho) == "function" and SendWho)
				or nil
			if sendWhoFn and cleanName ~= "" then
				pcall(sendWhoFn, 'n-"' .. cleanName .. '"')
				return true
			end
		end
		local modified = (IsModifiedClick and IsModifiedClick())
			or shiftDown
			or ctrlDown
			or altDown
		if button == "LeftButton" and not modified and self.inputBar and canFocus then
			local realm = self.router and self.router.playerRealm or ""
			local cleanName = stripPlayerRealm(rawPlayer, realm) or rawPlayer
			local canonicalName = self.ResolveCanonicalWhisperName and (self:ResolveCanonicalWhisperName(cleanName) or cleanName) or cleanName
			self.inputBar:SetTarget("WHISPER", canonicalName, nil, canonicalName, true)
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
				local okRow, fullName, _, _, _, _, _, _, _, isOnline, _, classFile = pcall(GetGuildRosterInfo, i)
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
	self.displayedWorldAddonOutputs = {}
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
		local worldLimit = (self.history and self.history.GetMaxPerChannel and self.history:GetMaxPerChannel()) or 50
		allEntries = self:MergeWithVolatileSecrets(allEntries, { "WORLD" }, worldLimit)
		self.messagePane:SetWorldHeader("# World / Trade (General, Trade, Services, LFG)")
		self.messagePane:RenderWorldHistory(allEntries, ns.FormatEntry)
	end
end

function ns:SetWorldDrawerOpen(isOpen, skipClearUnreads)
	self.worldDrawerOpen = isOpen and true or false
	if self.inputBar and self.inputBar.HideTargetDropdown then
		self.inputBar:HideTargetDropdown()
	end
	if ns.UI.MainFrame and ns.UI.MainFrame.SetWorldDrawerOpen then
		ns.UI.MainFrame:SetWorldDrawerOpen(self.worldDrawerOpen)
	end
	if self.worldDrawerOpen then
		if self.combatDrawerOpen then
			self.combatDrawerOpen = false
			if ns.UI.MainFrame and ns.UI.MainFrame.SetCombatDrawerOpen then
				ns.UI.MainFrame:SetCombatDrawerOpen(false)
			end
		end
		self.worldKeywordHits = 0
		self.lastWorldKeywordHit = nil
		if ns.UI.MainFrame and ns.UI.MainFrame.SetWorldGlow then
			ns.UI.MainFrame:SetWorldGlow(false)
		end
		if self.messagePane then
			self.messagePane:SetWorldMode(true)
			self.messagePane:SetKeywordWatchEnabled(self:IsKeywordWatchEnabled())
		end
		self:ClearUnreadsForChannels({ WORLD = true }, nil)
		self:RenderWorldView()
	else
		if self.messagePane then
			self.messagePane:SetWorldMode(false)
		end
		if not skipClearUnreads and not self.combatDrawerOpen then
			self:ClearUnreadsForView(self.selectedView or "HOME")
		end
	end
	if self.inputBar and self.inputBar.UpdatePill then
		self.inputBar:UpdatePill()
	end
end

function ns:OnWorldToggleClicked()
	self:SetWorldDrawerOpen(not self.worldDrawerOpen)
end

function ns:SetCombatDrawerOpen(isOpen, skipClearUnreads)
	self.combatDrawerOpen = isOpen and true or false
	if ns.UI.MainFrame and ns.UI.MainFrame.SetCombatDrawerOpen then
		ns.UI.MainFrame:SetCombatDrawerOpen(self.combatDrawerOpen)
	end
	if self.combatDrawerOpen then
		if self.EnsureCombatLogEventsEnabled then
			self:EnsureCombatLogEventsEnabled()
		end
		if self.MaybeShowCombatLogReloadHint then
			self:MaybeShowCombatLogReloadHint()
		end
		if self.worldDrawerOpen then
			self.worldDrawerOpen = false
			if ns.UI.MainFrame and ns.UI.MainFrame.SetWorldDrawerOpen then
				ns.UI.MainFrame:SetWorldDrawerOpen(false)
			end
		end
		if self.messagePane then
			if self.messagePane.SetCombatMode then
				self.messagePane:SetCombatMode(true)
			end
			local mode = self.combatFilterMode or "ALL"
			if self.messagePane.SetCombatFilterMode then
				self.messagePane:SetCombatFilterMode(mode)
			end
			if self.messagePane.RenderCombatHistory then
				self.messagePane:RenderCombatHistory(self:GetFilteredCombatLogEntries(mode))
			end
		end
	else
		if self.messagePane and self.messagePane.SetCombatMode then
			self.messagePane:SetCombatMode(false)
		end
		if not skipClearUnreads and not self.worldDrawerOpen then
			self:ClearUnreadsForView(self.selectedView or "HOME")
		end
	end
end

function ns:OnCombatToggleClicked()
	if self:IsSplitUtilityWindow() then
		return
	end
	self:SetCombatDrawerOpen(not self.combatDrawerOpen)
end

function ns:RecordPlayerClass(name, classFile)
	if ns.IsSecret(name) or type(name) ~= "string" or name == "" then
		return false
	end
	if ns.IsSecret(classFile) or type(classFile) ~= "string" or classFile == "" then
		return false
	end
	self.playerClassCache = self.playerClassCache or {}
	local cache = self.playerClassCache
	local changed = false
	local function setKey(k)
		if k and k ~= "" and cache[k] ~= classFile then
			cache[k] = classFile
			changed = true
		end
	end
	local realm = self.router and self.router.playerRealm or ""
	local clean = stripPlayerRealm(name, realm)
	setKey(string.lower(name))
	if clean and clean ~= "" then
		setKey(string.lower(clean))
	end
	local short = string.match(name, "^([^%-]+)")
	if short and short ~= "" then
		setKey(string.lower(short))
	end
	return changed
end

local function mapLocalizedClassToFile(className)
	if ns.IsSecret(className) or type(className) ~= "string" or className == "" then
		return nil
	end
	local upper = string.upper(className)
	if FALLBACK_CLASS_COLOR_HEX[upper] then
		return upper
	end
	if LOCALIZED_CLASS_NAMES_MALE then
		for k, v in pairs(LOCALIZED_CLASS_NAMES_MALE) do
			if v == className then
				return k
			end
		end
	end
	if LOCALIZED_CLASS_NAMES_FEMALE then
		for k, v in pairs(LOCALIZED_CLASS_NAMES_FEMALE) do
			if v == className then
				return k
			end
		end
	end
	return nil
end

function ns:ResolvePlayerClass(guid, authorName, bnetID)
	if not ns.IsSecret(guid) and type(guid) == "string" and guid ~= "" and type(GetPlayerInfoByGUID) == "function" then
		local ok, _, englishClass = pcall(GetPlayerInfoByGUID, guid)
		if ok and not ns.IsSecret(englishClass) and type(englishClass) == "string" and englishClass ~= "" then
			if not ns.IsSecret(authorName) and type(authorName) == "string" and authorName ~= "" then
				self:RecordPlayerClass(authorName, englishClass)
			end
			return englishClass
		end
	end
	if not ns.IsSecret(bnetID) and bnetID ~= nil and C_BattleNet and C_BattleNet.GetAccountInfoByID then
		local ok, info = pcall(C_BattleNet.GetAccountInfoByID, bnetID)
		if ok and type(info) == "table" and not ns.IsSecret(info)
			and type(info.gameAccountInfo) == "table" and not ns.IsSecret(info.gameAccountInfo)
		then
			local resolvedClass = mapLocalizedClassToFile(info.gameAccountInfo.className)
			if resolvedClass then
				local charName = info.gameAccountInfo.characterName
				if not ns.IsSecret(charName) and type(charName) == "string" and charName ~= "" then
					self:RecordPlayerClass(charName, resolvedClass)
				end
				return resolvedClass
			end
		end
	end
	if not ns.IsSecret(authorName) and type(authorName) == "string" and authorName ~= "" then
		local cache = self.playerClassCache
		if cache then
			local hit = cache[string.lower(authorName)]
			if hit then
				return hit
			end
			local realm = self.router and self.router.playerRealm or ""
			local clean = stripPlayerRealm(authorName, realm)
			if clean and cache[string.lower(clean)] then
				return cache[string.lower(clean)]
			end
			local short = string.match(authorName, "^([^%-]+)")
			if short and cache[string.lower(short)] then
				return cache[string.lower(short)]
			end
		end
		if UnitName and UnitClass then
			local okSelf, selfName = pcall(UnitName, "player")
			if okSelf and not ns.IsSecret(selfName) and type(selfName) == "string" and selfName ~= "" then
				local short = string.match(authorName, "^([^%-]+)") or authorName
				if string.lower(short) == string.lower(selfName) then
					local okCls, _, englishClass = pcall(UnitClass, "player")
					if okCls and not ns.IsSecret(englishClass) and type(englishClass) == "string" and englishClass ~= "" then
						self:RecordPlayerClass(authorName, englishClass)
						return englishClass
					end
				end
			end
		end
	end
	return nil
end

function ns:RefreshGuildRosterCache()
	local set = {}
	local onlineMap = {}
	self.guildMemberSet = set
	self.guildMemberOnline = onlineMap
	if IsInGuild and not IsInGuild() then
		return set
	end
	if not GetNumGuildMembers or not GetGuildRosterInfo then
		return set
	end
	local realm = self.router and self.router.playerRealm or ""
	local okNum, totalMembers = pcall(GetNumGuildMembers)
	if not okNum or ns.IsSecret(totalMembers) or type(totalMembers) ~= "number" or totalMembers <= 0 then
		return set
	end
	local cap = math.min(totalMembers, 1000)
	local classChanged = false
	for i = 1, cap do
		local okRow, fullName, _, _, _, _, _, _, _, isOnline, _, classFile = pcall(GetGuildRosterInfo, i)
		if okRow and not ns.IsSecret(fullName) then
			local clean = stripPlayerRealm(fullName, realm)
			if clean and clean ~= "" then
				local lower = string.lower(clean)
				set[lower] = true
				onlineMap[lower] = (not ns.IsSecret(isOnline) and isOnline == true)
				if not ns.IsSecret(classFile) and type(classFile) == "string" and classFile ~= "" then
					if self:RecordPlayerClass(clean, classFile) then
						classChanged = true
					end
				end
			end
		end
	end
	if self.sidebar then
		self:RefreshDMOnlineStatuses()
	end
	if classChanged and self.uiInitialized and self:IsClassColorNamesEnabled() then
		if self.RenderActiveView then
			self:RenderActiveView()
		end
		if self.worldDrawerOpen and self.RenderWorldView then
			self:RenderWorldView()
		end
	end
	return set
end

function ns:RefreshGroupRosterCache()
	local changed = false
	if IsInRaid and IsInRaid() and GetNumGroupMembers then
		local okNum, count = pcall(GetNumGroupMembers)
		if okNum and not ns.IsSecret(count) and type(count) == "number" and count > 0 then
			local cap = math.min(count, 40)
			for i = 1, cap do
				local memberName, classFile = nil, nil
				if GetRaidRosterInfo then
					local okRow, rName, _, _, _, _, rFile = pcall(GetRaidRosterInfo, i)
					if okRow then
						if not ns.IsSecret(rName) and type(rName) == "string" and rName ~= "" then
							memberName = rName
						end
						if not ns.IsSecret(rFile) and type(rFile) == "string" and rFile ~= "" then
							classFile = rFile
						end
					end
				end
				if (not memberName) and UnitName then
					local okU, uName = pcall(UnitName, "raid" .. i)
					if okU and not ns.IsSecret(uName) and type(uName) == "string" and uName ~= "" then
						memberName = uName
					end
				end
				if (not classFile) and UnitClass then
					local okC, _, uClass = pcall(UnitClass, "raid" .. i)
					if okC and not ns.IsSecret(uClass) and type(uClass) == "string" and uClass ~= "" then
						classFile = uClass
					end
				end
				if memberName and classFile and self:RecordPlayerClass(memberName, classFile) then
					changed = true
				end
			end
		end
	elseif IsInGroup and IsInGroup() then
		for i = 1, 4 do
			local memberName, classFile = nil, nil
			if UnitName then
				local okU, uName = pcall(UnitName, "party" .. i)
				if okU and not ns.IsSecret(uName) and type(uName) == "string" and uName ~= "" then
					memberName = uName
				end
			end
			if UnitClass then
				local okC, _, uClass = pcall(UnitClass, "party" .. i)
				if okC and not ns.IsSecret(uClass) and type(uClass) == "string" and uClass ~= "" then
					classFile = uClass
				end
			end
			if memberName and classFile and self:RecordPlayerClass(memberName, classFile) then
				changed = true
			end
		end
	end
	if UnitName and UnitClass then
		local okSelf, selfName = pcall(UnitName, "player")
		local okCls, _, selfClass = pcall(UnitClass, "player")
		if okSelf and not ns.IsSecret(selfName) and type(selfName) == "string" and selfName ~= ""
			and okCls and not ns.IsSecret(selfClass) and type(selfClass) == "string" and selfClass ~= ""
		then
			if self:RecordPlayerClass(selfName, selfClass) then
				changed = true
			end
		end
	end
	if changed and self.uiInitialized and self:IsClassColorNamesEnabled() then
		if self.RenderActiveView then
			self:RenderActiveView()
		end
		if self.worldDrawerOpen and self.RenderWorldView then
			self:RenderWorldView()
		end
	end
	return changed
end

function ns:SetDMOfflineOverride(channelId, isOfflineOrNil)
	if ns.IsSecret(channelId) or type(channelId) ~= "string" or channelId == "" then
		return
	end
	self.dmOfflineOverrides = self.dmOfflineOverrides or {}
	if isOfflineOrNil == true then
		self.dmOfflineOverrides[channelId] = true
	else
		self.dmOfflineOverrides[channelId] = nil
	end
end

function ns:FindExistingDMChannelId(targetName, existingOnly)
	local realm = self.router and self.router.playerRealm or ""
	local clean = stripPlayerRealm(targetName, realm) or targetName
	if ns.IsSecret(clean) or type(clean) ~= "string" or clean == "" then
		return nil
	end
	local lower = string.lower(clean)
	if self.sidebar and self.sidebar.activeDMs then
		local exactKey = "WHISPER:" .. clean
		if self.sidebar.activeDMs[exactKey] then
			return exactKey
		end
		for cid, dm in pairs(self.sidebar.activeDMs) do
			if type(cid) == "string" and string.sub(cid, 1, 8) == "WHISPER:" then
				local raw = string.sub(cid, 9)
				if string.lower(raw) == lower then
					return cid
				end
				if dm and not ns.IsSecret(dm.displayName) and type(dm.displayName) == "string" and string.lower(dm.displayName) == lower then
					return cid
				end
			end
		end
		local targetFolded = foldWhisperKey(clean)
		if targetFolded then
			local foldedMatch = nil
			for cid, dm in pairs(self.sidebar.activeDMs) do
				if type(cid) == "string" and string.sub(cid, 1, 8) == "WHISPER:" and cid ~= "WHISPER:SECRET" then
					local raw = string.sub(cid, 9)
					local dmDisp = (dm and not ns.IsSecret(dm.displayName) and type(dm.displayName) == "string") and dm.displayName or nil
					if foldWhisperKey(raw) == targetFolded or (dmDisp and foldWhisperKey(dmDisp) == targetFolded) then
						if hasSpace(raw) and not string.find(raw, "-", 1, true) then
							return cid
						end
						if not foldedMatch then
							foldedMatch = cid
						end
					end
				end
			end
			if foldedMatch then
				return foldedMatch
			end
		end
	end
	if existingOnly then
		return nil
	end
	return "WHISPER:" .. clean
end

function ns:ResolveCanonicalWhisperName(targetName)
	local realm = self.router and self.router.playerRealm or ""
	local clean = stripPlayerRealm(targetName, realm) or targetName
	if ns.IsSecret(clean) or type(clean) ~= "string" or clean == "" then
		return nil
	end
	local targetFolded = foldWhisperKey(clean)
	if not targetFolded then
		return clean
	end

	local existingCid = self:FindExistingDMChannelId(clean, true)
	if existingCid and existingCid ~= "WHISPER:SECRET" and string.sub(existingCid, 1, 8) == "WHISPER:" then
		local dm = self.sidebar and self.sidebar.activeDMs and self.sidebar.activeDMs[existingCid]
		local dmName = (dm and not ns.IsSecret(dm.displayName) and type(dm.displayName) == "string" and dm.displayName ~= "")
			and dm.displayName
			or string.sub(existingCid, 9)
		return dmName
	end

	if string.find(clean, "-", 1, true) and not hasSpace(clean) then
		if self.history and self.history.GetChannels then
			for _, cid in ipairs(self.history:GetChannels()) do
				if type(cid) == "string" and string.sub(cid, 1, 8) == "WHISPER:" and cid ~= "WHISPER:SECRET" then
					local raw = string.sub(cid, 9)
					if hasSpace(raw) and not string.find(raw, "-", 1, true) and foldWhisperKey(raw) == targetFolded then
						return raw
					end
				end
			end
		end
		if self.recentSpeakersOrder then
			for _, speaker in ipairs(self.recentSpeakersOrder) do
				if not ns.IsSecret(speaker) and type(speaker) == "string"
					and hasSpace(speaker) and not string.find(speaker, "-", 1, true)
					and foldWhisperKey(speaker) == targetFolded
				then
					return speaker
				end
			end
		end
		if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
			local okNum, numBN = pcall(BNGetNumFriends)
			if okNum and not ns.IsSecret(numBN) and type(numBN) == "number" and numBN > 0 then
				for i = 1, numBN do
					local okInfo, info = pcall(C_BattleNet.GetFriendAccountInfo, i)
					if okInfo and type(info) == "table" and not ns.IsSecret(info) then
						local gInfo = info.gameAccountInfo
						if type(gInfo) == "table" and not ns.IsSecret(gInfo) then
							local charName = gInfo.characterName
							if not ns.IsSecret(charName) and type(charName) == "string"
								and hasSpace(charName) and not string.find(charName, "-", 1, true)
								and foldWhisperKey(charName) == targetFolded
							then
								return charName
							end
						end
					end
				end
			end
		end
	end

	return clean
end

function ns:MergeWhisperDMInto(oldChannelId, newChannelId, canonicalName)
	if ns.IsSecret(oldChannelId) or ns.IsSecret(newChannelId) then
		return false
	end
	if type(oldChannelId) ~= "string" or type(newChannelId) ~= "string" then
		return false
	end
	if oldChannelId == newChannelId then
		return false
	end
	if string.sub(oldChannelId, 1, 8) ~= "WHISPER:" or string.sub(newChannelId, 1, 8) ~= "WHISPER:" then
		return false
	end
	if oldChannelId == "WHISPER:SECRET" or newChannelId == "WHISPER:SECRET" then
		return false
	end

	local resolvedName = (not ns.IsSecret(canonicalName) and type(canonicalName) == "string" and canonicalName ~= "")
		and canonicalName
		or string.sub(newChannelId, 9)

	if self.history then
		local oldRows = self.history:Get(oldChannelId) or {}
		if #oldRows > 0 then
			local newRows = self.history:Get(newChannelId) or {}
			local combined = {}
			local seen = {}
			local function addUnique(row)
				if type(row) ~= "table" then
					return
				end
				local key = tostring(row.ts or 0) .. "\0" .. tostring(row.event or "") .. "\0" .. tostring(row.author or "") .. "\0" .. tostring(row.text or "")
				if not seen[key] then
					seen[key] = true
					table.insert(combined, row)
				end
			end
			for _, row in ipairs(newRows) do
				addUnique(row)
			end
			for _, row in ipairs(oldRows) do
				addUnique(row)
			end
			table.sort(combined, function(a, b)
				return (a.ts or 0) < (b.ts or 0)
			end)
			self.history:Clear(oldChannelId)
			self.history:Clear(newChannelId)
			for _, row in ipairs(combined) do
				self.history:Add(newChannelId, row)
			end
		else
			self.history:Clear(oldChannelId)
		end
	end

	local oldPinned = self:IsDMPinned(oldChannelId)
	if oldPinned then
		self:SetDMPinned(newChannelId, true)
		self:SetDMPinned(oldChannelId, false)
	end

	local oldUnread = self:GetDMUnreadCount(oldChannelId)
	local newUnread = self:GetDMUnreadCount(newChannelId)
	if self.sidebar and self.sidebar.unreadCounts then
		local sbOld = self.sidebar.unreadCounts[oldChannelId]
		local sbNew = self.sidebar.unreadCounts[newChannelId]
		if type(sbOld) == "number" and sbOld > oldUnread then
			oldUnread = sbOld
		end
		if type(sbNew) == "number" and sbNew > newUnread then
			newUnread = sbNew
		end
	end
	if oldUnread > 0 then
		local totalUnread = oldUnread + newUnread
		self:SetDMUnreadCount(newChannelId, totalUnread)
		self:SetDMUnreadCount(oldChannelId, 0)
		if self.sidebar and self.sidebar.SetUnreadCount then
			self.sidebar:SetUnreadCount(newChannelId, totalUnread)
		end
	end

	if self.dmOfflineOverrides and self.dmOfflineOverrides[oldChannelId] ~= nil then
		self.dmOfflineOverrides[oldChannelId] = nil
	end

	local wasSelected = (self.selectedView == oldChannelId)
	if self.sidebar and self.sidebar.RemoveDM then
		self.sidebar:RemoveDM(oldChannelId)
	end
	if wasSelected then
		if self.sidebar and self.sidebar.EnsureDM then
			self.sidebar:EnsureDM(newChannelId, resolvedName, false, nil)
		end
		if self.SwitchViewOnly then
			self:SwitchViewOnly(newChannelId)
		else
			self.selectedView = newChannelId
		end
		if self.inputBar and self.inputBar.target and self.inputBar.target.chatType == "WHISPER" then
			self.inputBar.target.target = resolvedName
			self.inputBar.target.label = resolvedName
			if self.inputBar.UpdatePill then
				self.inputBar:UpdatePill()
			end
		end
	end
	return true
end

function ns:ConsolidateDuplicateWhisperDMs()
	local seenIds = {}
	local allIds = {}
	local function addId(cid)
		if not ns.IsSecret(cid) and type(cid) == "string"
			and string.sub(cid, 1, 8) == "WHISPER:" and cid ~= "WHISPER:SECRET"
			and not seenIds[cid]
		then
			seenIds[cid] = true
			table.insert(allIds, cid)
		end
	end
	if self.history and self.history.GetChannels then
		for _, cid in ipairs(self.history:GetChannels()) do
			addId(cid)
		end
	end
	if self.sidebar and self.sidebar.activeDMs then
		for cid in pairs(self.sidebar.activeDMs) do
			addId(cid)
		end
	end

	local groups = {}
	for _, cid in ipairs(allIds) do
		local raw = string.sub(cid, 9)
		local key = foldWhisperKey(raw)
		if key then
			local g = groups[key]
			if not g then
				g = { spaced = {}, hyphen = {} }
				groups[key] = g
			end
			if hasSpace(raw) and not string.find(raw, "-", 1, true) then
				table.insert(g.spaced, cid)
			elseif string.find(raw, "-", 1, true) and not hasSpace(raw) then
				table.insert(g.hyphen, cid)
			end
		end
	end

	for _, g in pairs(groups) do
		if #g.spaced > 0 and #g.hyphen > 0 then
			local bestCid = g.spaced[1]
			local bestActive = (self.sidebar and self.sidebar.activeDMs and self.sidebar.activeDMs[bestCid] ~= nil) or false
			local bestCount = (self.history and self.history.Count and self.history:Count(bestCid)) or 0
			for i = 2, #g.spaced do
				local cand = g.spaced[i]
				local candActive = (self.sidebar and self.sidebar.activeDMs and self.sidebar.activeDMs[cand] ~= nil) or false
				local candCount = (self.history and self.history.Count and self.history:Count(cand)) or 0
				if (candActive and not bestActive) or (candActive == bestActive and candCount > bestCount) then
					bestCid = cand
					bestActive = candActive
					bestCount = candCount
				end
			end
			local canonicalName = string.sub(bestCid, 9)
			for _, hyphenCid in ipairs(g.hyphen) do
				self:MergeWhisperDMInto(hyphenCid, bestCid, canonicalName)
			end
		end
	end
end

function ns:IsPlayerKnownOffline(targetName, isBNet, bnetID)
	if isBNet then
		if not ns.IsSecret(bnetID) and bnetID ~= nil then
			if C_BattleNet and C_BattleNet.GetAccountInfoByID then
				local ok, info = pcall(C_BattleNet.GetAccountInfoByID, bnetID)
				if ok and type(info) == "table" and not ns.IsSecret(info) then
					local gInfo = info.gameAccountInfo
					if type(gInfo) == "table" and not ns.IsSecret(gInfo) and not ns.IsSecret(gInfo.isOnline) and type(gInfo.isOnline) == "boolean" then
						return gInfo.isOnline == false
					end
				end
			end
			if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
				local okNum, numBN = pcall(BNGetNumFriends)
				if okNum and not ns.IsSecret(numBN) and type(numBN) == "number" and numBN > 0 then
					for i = 1, numBN do
						local okInfo, info = pcall(C_BattleNet.GetFriendAccountInfo, i)
						if okInfo and type(info) == "table" and not ns.IsSecret(info) and not ns.IsSecret(info.bnetAccountID) and info.bnetAccountID == bnetID then
							local gInfo = info.gameAccountInfo
							if type(gInfo) == "table" and not ns.IsSecret(gInfo) and not ns.IsSecret(gInfo.isOnline) and type(gInfo.isOnline) == "boolean" then
								return gInfo.isOnline == false
							end
						end
					end
				end
			end
		end
		return false
	end

	if ns.IsSecret(targetName) or type(targetName) ~= "string" or targetName == "" then
		return false
	end
	local realm = self.router and self.router.playerRealm or ""
	local clean = stripPlayerRealm(targetName, realm) or targetName
	local lower = string.lower(clean)

	if self.guildMemberSet and self.guildMemberSet[lower] then
		return (self.guildMemberOnline and self.guildMemberOnline[lower]) == false
	end

	if C_FriendList and C_FriendList.GetFriendInfo then
		local ok, info = pcall(C_FriendList.GetFriendInfo, clean)
		if ok and type(info) == "table" and not ns.IsSecret(info) and not ns.IsSecret(info.connected) and info.connected ~= nil then
			return info.connected == false
		end
	end

	if self.dmOfflineOverrides then
		if self.dmOfflineOverrides["WHISPER:" .. clean] == true or self.dmOfflineOverrides["WHISPER:" .. targetName] == true then
			return true
		end
		for cid, flagged in pairs(self.dmOfflineOverrides) do
			if flagged and type(cid) == "string" and string.sub(cid, 1, 8) == "WHISPER:" and string.lower(string.sub(cid, 9)) == lower then
				return true
			end
		end
	end

	return false
end

function ns:IsDMOffline(channelId)
	if ns.IsSecret(channelId) or type(channelId) ~= "string" or channelId == "" then
		return false
	end
	if self.dmOfflineOverrides and self.dmOfflineOverrides[channelId] == true then
		return true
	end
	local dm = self.sidebar and self.sidebar:GetDMInfo(channelId) or nil
	if dm then
		return self:IsPlayerKnownOffline(dm.displayName or channelId, dm.isBNet, dm.bnetID)
	end
	if string.sub(channelId, 1, 8) == "WHISPER:" then
		return self:IsPlayerKnownOffline(string.sub(channelId, 9), false, nil)
	elseif string.sub(channelId, 1, 3) == "BN:" then
		local rawId = string.sub(channelId, 4)
		return self:IsPlayerKnownOffline(nil, true, tonumber(rawId) or rawId)
	end
	return false
end

function ns:RefreshDMOnlineStatuses()
	if self.sidebar and self.sidebar.Refresh then
		self.sidebar:Refresh()
	end
	if self.messagePane and not self.worldDrawerOpen and type(self.selectedView) == "string" then
		if string.sub(self.selectedView, 1, 8) == "WHISPER:" or string.sub(self.selectedView, 1, 3) == "BN:" then
			self.messagePane:SetHeader(self:GetPaneTitle(self.selectedView))
		end
	end
	if self.inputBar and self.inputBar.UpdatePill then
		self.inputBar:UpdatePill()
	end
end

--- Which consolidated BG DM a native /r reply belongs to.
--- hintChatType: optional native chatType ("BN_WHISPER" / "WHISPER") when readable.
function ns:GetSecretReplyChannelId(hintChatType)
	if hintChatType == "BN_WHISPER" then
		return "BN:SECRET"
	elseif hintChatType == "WHISPER" then
		return "WHISPER:SECRET"
	end
	local lr = self.lastReply
	if type(lr) == "table" and lr.chatType == "REPLY" and (lr.channelId == "BN:SECRET" or lr.channelId == "WHISPER:SECRET") then
		return lr.channelId
	end
	return "WHISPER:SECRET"
end

function ns:RecordWhisperAttempt(chatType, target, bnetID)
	if ns.IsSecret(chatType) or ns.IsSecret(target) or ns.IsSecret(bnetID) then
		return
	end
	local chanId = nil
	if chatType == "BN_WHISPER" and bnetID ~= nil then
		chanId = "BN:" .. tostring(bnetID)
	elseif chatType == "WHISPER" and type(target) == "string" and target ~= "" then
		chanId = self:FindExistingDMChannelId(target, false) or ("WHISPER:" .. target)
	end
	local nowTs = time and time() or 0
	self.lastWhisperAttempt = {
		chatType = chatType,
		target = target,
		bnetID = bnetID,
		channelId = chanId,
		ts = nowTs,
	}
	-- Queue outbound BNet sends so a secret CHAT_MSG_BN_WHISPER_INFORM echo
	-- (PvP/BG lockdown hides the recipient) can still land in the right DM.
	if chatType == "BN_WHISPER" and chanId then
		self.pendingBNetOutbound = self.pendingBNetOutbound or {}
		table.insert(self.pendingBNetOutbound, {
			channelId = chanId,
			bnetID = bnetID,
			target = target,
			ts = nowTs,
		})
		while #self.pendingBNetOutbound > 20 do
			table.remove(self.pendingBNetOutbound, 1)
		end
	end
end

--- Pop the oldest recent outbound BNet send (FIFO) to attribute a secret INFORM echo.
function ns:ConsumePendingBNetOutbound(now)
	local queue = self.pendingBNetOutbound
	if type(queue) ~= "table" then
		return nil
	end
	local cur = (type(now) == "number") and now or (time and time() or 0)
	while #queue > 0 do
		local item = table.remove(queue, 1)
		if type(item) == "table" and (cur - (item.ts or 0)) <= 5 then
			return item
		end
	end
	return nil
end

function ns:AppendDMSystemMessage(channelId, text, color, now, ensureInSidebar, displayName)
	if ns.IsSecret(channelId) or type(channelId) ~= "string" or channelId == "" then
		return
	end
	if ns.IsSecret(text) or type(text) ~= "string" or text == "" then
		return
	end
	local ts = now or (time and time() or 0)
	local c = color or { r = 1.0, g = 0.45, b = 0.35 }
	if ensureInSidebar and self.sidebar and not self.sidebar:GetDMInfo(channelId) then
		local name = (not ns.IsSecret(displayName) and type(displayName) == "string" and displayName ~= "")
			and displayName
			or string.sub(channelId, 9)
		self.sidebar:EnsureDM(channelId, name, false, nil, ts)
	end
	local entry = {
		ts = ts,
		author = nil,
		text = text,
		event = "CHAT_MSG_SYSTEM",
		color = c,
	}
	if self.history then
		self.history:Add(channelId, entry)
	end
	local formatted = ns.FormatEntry(entry)
	if formatted and self.messagePane and not self.worldDrawerOpen and self.selectedView == channelId then
		self.messagePane:AddMessage(formatted, c.r, c.g, c.b)
	end
end

function ns:IsGuildMemberName(name)
	if ns.IsSecret(name) or type(name) ~= "string" or name == "" then
		return false
	end
	if IsInGuild and not IsInGuild() then
		return false
	end
	if not self.guildMemberSet or next(self.guildMemberSet) == nil then
		self:RefreshGuildRosterCache()
	end
	local realm = self.router and self.router.playerRealm or ""
	local clean = stripPlayerRealm(name, realm)
	if not clean or clean == "" then
		return false
	end
	return self.guildMemberSet and self.guildMemberSet[string.lower(clean)] == true
end

function ns.ResolveCommunityChannelName(rawName)
	if ns.IsSecret(rawName) or type(rawName) ~= "string" then
		return rawName
	end
	local clubStr, streamStr = string.match(rawName, "^[Cc]ommunity:(%d+):(%d+)$")
	if not clubStr or not streamStr or not C_Club then
		return rawName
	end
	local clubId = tonumber(clubStr)
	local streamId = tonumber(streamStr)
	local clubName, streamName = nil, nil
	if clubId and type(C_Club.GetClubInfo) == "function" then
		local okC, info = pcall(C_Club.GetClubInfo, clubId)
		if okC and type(info) == "table" and not ns.IsSecret(info.name) and type(info.name) == "string" and info.name ~= "" then
			clubName = (not ns.IsSecret(info.shortName) and type(info.shortName) == "string" and info.shortName ~= "") and info.shortName or info.name
		end
	end
	if clubId and streamId and type(C_Club.GetStreamInfo) == "function" then
		local okS, sinfo = pcall(C_Club.GetStreamInfo, clubId, streamId)
		if okS and type(sinfo) == "table" and not ns.IsSecret(sinfo.name) and type(sinfo.name) == "string" and sinfo.name ~= "" then
			streamName = sinfo.name
		end
	end
	if clubName and streamName then
		return clubName .. " - " .. streamName
	elseif clubName then
		return clubName
	end
	return rawName
end

function ns:RefreshJoinedChannels()
	local byIndex = {}
	local customOrder = {}
	local customMap = {}
	local worldOrder = {}
	local worldMap = {}

	if GetChannelList then
		local ok, raw = pcall(function()
			return { GetChannelList() }
		end)
		if ok and type(raw) == "table" then
			for i = 1, #raw, 3 do
				local idx = raw[i]
				local name = raw[i + 1]
				if not ns.IsSecret(idx) and type(idx) == "number" and idx > 0
					and not ns.IsSecret(name) and type(name) == "string" and name ~= ""
				then
					local cls = ns.Router.ClassifyChannel(name, ns.IsSecret)
					local displayName = ns.ResolveCommunityChannelName(cls.cleanName or name)
					local displayShort = ns.ResolveCommunityChannelName(cls.shortName or cls.cleanName or name)
					byIndex[idx] = {
						index = idx,
						rawName = name,
						name = displayName,
						shortName = displayShort,
						isWorld = cls.isWorld == true,
						channelId = cls.channelId,
						worldChannelId = cls.worldChannelId,
					}
					if cls.isCustom and cls.channelId and not customMap[cls.channelId] then
						table.insert(customOrder, cls.channelId)
						customMap[cls.channelId] = {
							id = cls.channelId,
							index = idx,
							name = displayName,
							rawName = name,
						}
					elseif cls.isWorld and cls.worldChannelId and not worldMap[cls.worldChannelId] then
						table.insert(worldOrder, cls.worldChannelId)
						worldMap[cls.worldChannelId] = {
							id = cls.worldChannelId,
							index = idx,
							name = displayShort,
							fullName = displayName,
							rawName = name,
							worldCategory = cls.worldCategory,
						}
					end
				end
			end
		end
	end

	self.joinedChannelsByIndex = byIndex
	self.customChannelsOrder = customOrder
	self.customChannelsMap = customMap
	self.worldChannelsOrder = worldOrder
	self.worldChannelsMap = worldMap

	if self.router and self.router.SetKnownCustomChannels then
		self.router:SetKnownCustomChannels(customOrder)
	end
	if self.sidebar and self.sidebar.Refresh then
		self.sidebar:Refresh()
	end
	if (self.selectedView or "HOME") == "HOME" and self.messagePane and not self.worldDrawerOpen then
		self:RenderActiveView()
	end
end

function ns:ResolveChannelNumber(num)
	if ns.IsSecret(num) or type(num) ~= "number" or num <= 0 then
		return nil
	end
	local rawName = nil
	if GetChannelName then
		local ok, _, chName = pcall(GetChannelName, num)
		if ok and not ns.IsSecret(chName) and type(chName) == "string" and chName ~= "" then
			rawName = chName
		end
	end
	if not rawName and self.joinedChannelsByIndex and self.joinedChannelsByIndex[num] then
		local cached = self.joinedChannelsByIndex[num]
		rawName = cached.rawName or cached.name
	end
	if not rawName then
		return nil
	end
	local cls = ns.Router.ClassifyChannel(rawName, ns.IsSecret)
	return {
		index = num,
		name = cls.cleanName or rawName,
		shortName = cls.shortName or cls.cleanName or rawName,
		isWorld = cls.isWorld == true,
		channelId = cls.channelId,
		worldChannelId = cls.worldChannelId,
	}
end

function ns:GetCustomChannelInfo(customId)
	if ns.IsSecret(customId) or type(customId) ~= "string" then
		return nil
	end
	if self.customChannelsMap and self.customChannelsMap[customId] then
		return self.customChannelsMap[customId]
	end
	return nil
end

function ns:GetAvailableCustomChannels()
	local out = {}
	if not self.customChannelsOrder or not self.customChannelsMap then
		return out
	end
	for _, cid in ipairs(self.customChannelsOrder) do
		local info = self.customChannelsMap[cid]
		if info then
			table.insert(out, info)
		end
	end
	return out
end

function ns:GetWorldChannelInfo(worldId)
	if ns.IsSecret(worldId) or type(worldId) ~= "string" then
		return nil
	end
	if self.worldChannelsMap and self.worldChannelsMap[worldId] then
		return self.worldChannelsMap[worldId]
	end
	return nil
end

function ns:GetAvailableWorldChannels()
	local out = {}
	if not self.worldChannelsOrder or not self.worldChannelsMap then
		return out
	end
	for _, wid in ipairs(self.worldChannelsOrder) do
		local info = self.worldChannelsMap[wid]
		if info then
			table.insert(out, info)
		end
	end
	return out
end

function ns:IsWorldChannelInAnyVisibleGroup(worldId)
	if ns.IsSecret(worldId) or type(worldId) ~= "string" or worldId == "" then
		return false
	end
	for _, grp in ipairs(self:GetCustomGroups()) do
		if grp and grp.id and not self:IsChannelHidden(grp.id) and type(grp.channels) == "table" then
			if grp.channels[worldId] == true or grp.channels["WORLD"] == true then
				return true
			end
		end
	end
	return false
end

function ns:IsGuildNotificationsInGuildChat()
	if self.db and self.db.profile and self.db.profile.guildNotificationsInGuildChat ~= nil then
		return self.db.profile.guildNotificationsInGuildChat == true
	end
	return true
end

function ns:SetGuildNotificationsInGuildChat(enabled)
	local flag = enabled and true or false
	if self.db and self.db.profile then
		self.db.profile.guildNotificationsInGuildChat = flag
	end
	if self.router and self.router.SetGuildNotificationsInGuildChat then
		self.router:SetGuildNotificationsInGuildChat(flag)
	end
end

function ns:IsAutoOrganizeDefaultChannels()
	if self.db and self.db.profile and self.db.profile.autoOrganizeDefaultChannels ~= nil then
		return self.db.profile.autoOrganizeDefaultChannels == true
	end
	return true
end

function ns:SetAutoOrganizeDefaultChannels(enabled)
	local flag = enabled and true or false
	if self.db and self.db.profile then
		self.db.profile.autoOrganizeDefaultChannels = flag
	end
	if flag then
		self:OrganizeDefaultChannels(false)
	end
	return flag
end

function ns:OrganizeDefaultChannels(force)
	if not force and not self:IsAutoOrganizeDefaultChannels() then
		return 0, "disabled"
	end
	if (InCombatLockdown and InCombatLockdown()) or (self.IsChatMessagingLockdown and self:IsChatMessagingLockdown()) then
		self.pendingChannelOrganize = true
		return 0, "combat"
	end
	if self.isOrganizingChannels then
		return 0, "busy"
	end
	if not ns.ChannelOrganizer then
		return 0, "unsupported"
	end

	local raw = {}
	if GetChannelList then
		local ok, list = pcall(function()
			return { GetChannelList() }
		end)
		if ok and type(list) == "table" then
			raw = list
		end
	end

	local channels = ns.ChannelOrganizer.ParseChannelList(raw, ns.IsSecret)
	local swaps = ns.ChannelOrganizer.PlanSwaps(channels, ns.IsSecret)
	if #swaps == 0 then
		self.pendingChannelOrganize = false
		self.lastOrganizeSig = nil
		return 0, "ordered"
	end

	local sig = ns.ChannelOrganizer.BuildSignature(channels, ns.IsSecret)
	local now = (type(GetTime) == "function" and GetTime()) or (time and time()) or 0
	if not force and self.lastOrganizeSig == sig and (now - (self.lastOrganizeTime or 0)) < 5 then
		return 0, "throttled"
	end

	local swapFn = (C_ChatInfo and C_ChatInfo.SwapChatChannelsByChannelIndex) or SwapChatChannelByLocalID
	if type(swapFn) ~= "function" then
		return 0, "unsupported"
	end

	self.isOrganizingChannels = true
	self.lastOrganizeSig = sig
	self.lastOrganizeTime = now
	self.pendingChannelOrganize = false

	pcall(function()
		for _, pair in ipairs(swaps) do
			pcall(swapFn, pair[1], pair[2])
		end
	end)

	self.isOrganizingChannels = false
	self:RefreshJoinedChannels()
	return #swaps, "reorganized"
end

function ns:ScheduleChannelOrganize(delay)
	if not self:IsAutoOrganizeDefaultChannels() or self.isOrganizingChannels then
		return
	end
	self.channelOrganizeToken = (self.channelOrganizeToken or 0) + 1
	local token = self.channelOrganizeToken
	if C_Timer and C_Timer.After then
		C_Timer.After(delay or 0.6, function()
			if self.channelOrganizeToken == token and self:IsAutoOrganizeDefaultChannels() then
				self:OrganizeDefaultChannels(false)
			end
		end)
	else
		self:OrganizeDefaultChannels(false)
	end
end

function ns:GetUtilityAlpha()
	if self.db and self.db.profile and type(self.db.profile.utilityAlpha) == "number" then
		return self.db.profile.utilityAlpha
	end
	return 0.40
end

function ns:SetUtilityAlpha(alpha)
	if type(alpha) ~= "number" then
		return
	end
	local clamped = math.max(0.0, math.min(1.0, alpha))
	if self.db and self.db.profile then
		self.db.profile.utilityAlpha = clamped
	end
	if ns.UI.UtilityFrame and ns.UI.UtilityFrame.ApplyAppearance then
		ns.UI.UtilityFrame:ApplyAppearance(clamped)
	end
end

function ns:IsSplitUtilityWindow()
	if self.db and self.db.profile and self.db.profile.splitUtilityWindow ~= nil then
		return self.db.profile.splitUtilityWindow == true
	end
	return false
end

function ns:IsUtilityIncludedInHome()
	if self:IsSplitUtilityWindow() then
		return false
	end
	if self.db and self.db.profile and self.db.profile.includeUtilityInHome ~= nil then
		return self.db.profile.includeUtilityInHome == true
	end
	return true
end

function ns:SetUtilityIncludedInHome(enabled)
	local flag = enabled and true or false
	if self.db and self.db.profile then
		self.db.profile.includeUtilityInHome = flag
	end
	if self.sidebar and self.sidebar.Refresh then
		self.sidebar:Refresh()
	end
	if (self.selectedView or "HOME") == "HOME" and not self.worldDrawerOpen and not self.combatDrawerOpen then
		self:RenderActiveView()
	end
	return flag
end

function ns:ApplyUtilityWindowMode()
	local split = self:IsSplitUtilityWindow()
	if split then
		if self.combatDrawerOpen then
			self:SetCombatDrawerOpen(false, true)
		end
		if self.selectedView == "UTILITY" then
			self:SelectChannel("HOME")
		end
		if self.utilityFrame and self.utilityFrame.Show then
			local mainShown = (not self.mainFrame) or (not self.mainFrame.IsShown) or self.mainFrame:IsShown()
			if mainShown then
				self.utilityFrame:Show()
			end
		end
		if ns.UI.MainFrame and ns.UI.MainFrame.SetCombatButtonVisible then
			ns.UI.MainFrame:SetCombatButtonVisible(false)
		end
	else
		if self.utilityFrame and self.utilityFrame.Hide then
			self.utilityFrame:Hide()
		end
		if ns.UI.MainFrame and ns.UI.MainFrame.SetCombatButtonVisible then
			ns.UI.MainFrame:SetCombatButtonVisible(true)
		end
	end
	if self.sidebar and self.sidebar.Refresh then
		self.sidebar:Refresh()
	end
	if self.uiInitialized and self.RenderActiveView then
		self:RenderActiveView()
	end
end

function ns:SetSplitUtilityWindow(isSplit)
	local flag = isSplit and true or false
	if self.db and self.db.profile then
		self.db.profile.splitUtilityWindow = flag
	end
	self:ApplyUtilityWindowMode()
	return flag
end

function ns:IsAutoIncludeCustomChannelsInHome()
	if self.db and self.db.profile and self.db.profile.autoIncludeCustomChannelsInHome ~= nil then
		return self.db.profile.autoIncludeCustomChannelsInHome == true
	end
	return true
end

function ns:SetAutoIncludeCustomChannelsInHome(enabled)
	local flag = enabled and true or false
	if self.db and self.db.profile then
		self.db.profile.autoIncludeCustomChannelsInHome = flag
	end
	if self.router and self.router.SetAutoIncludeCustomInHome then
		self.router:SetAutoIncludeCustomInHome(flag)
	end
	if (self.selectedView or "HOME") == "HOME" and not self.worldDrawerOpen then
		self:RenderActiveView()
	end
	if self.sidebar and self.sidebar.Refresh then
		self.sidebar:Refresh()
	end
end

function ns:IsCustomChannelInHome(customId)
	if self.router and self.router.IsCustomChannelInHome then
		return self.router:IsCustomChannelInHome(customId)
	end
	return false
end

function ns:SetCustomChannelInHome(customId, enabled)
	if ns.IsSecret(customId) or type(customId) ~= "string" then
		return
	end
	local flag = enabled and true or false
	if self.db and self.db.profile then
		self.db.profile.customChannelHome = self.db.profile.customChannelHome or {}
		self.db.profile.customChannelHome[customId] = flag
	end
	if self.router and self.router.SetCustomChannelInHome then
		self.router:SetCustomChannelInHome(customId, flag)
	end
	if (self.selectedView or "HOME") == "HOME" and not self.worldDrawerOpen then
		self:ClearUnreadsForView("HOME")
		self:RenderActiveView()
	end
	if self.sidebar and self.sidebar.Refresh then
		self.sidebar:Refresh()
	end
end

function ns:IsChannelHidden(viewId)
	if viewId == "HOME" or type(viewId) ~= "string" then
		return false
	end
	local hidden = self.db and self.db.profile and self.db.profile.hiddenChannels
	return type(hidden) == "table" and hidden[viewId] == true
end

function ns:SetChannelHidden(viewId, isHidden)
	if viewId == "HOME" or ns.IsSecret(viewId) or type(viewId) ~= "string" or viewId == "" then
		return false
	end
	if self.db and self.db.profile then
		self.db.profile.hiddenChannels = self.db.profile.hiddenChannels or {}
		if isHidden then
			self.db.profile.hiddenChannels[viewId] = true
		else
			self.db.profile.hiddenChannels[viewId] = nil
		end
	end
	if isHidden and self.selectedView == viewId then
		self:SelectChannel("HOME")
	end
	if self.sidebar and self.sidebar.Refresh then
		self.sidebar:Refresh()
	end
	return true
end

function ns:GetHiddenChannels()
	local hidden = self.db and self.db.profile and self.db.profile.hiddenChannels
	if type(hidden) ~= "table" then
		return {}
	end
	local out = {}
	for k, v in pairs(hidden) do
		if v and type(k) == "string" then
			table.insert(out, k)
		end
	end
	table.sort(out)
	return out
end

function ns:UnhideAllChannels()
	if self.db and self.db.profile then
		self.db.profile.hiddenChannels = {}
	end
	if self.sidebar and self.sidebar.Refresh then
		self.sidebar:Refresh()
	end
end

function ns:GetSidebarMode()
	if self.db and self.db.profile then
		local mode = self.db.profile.sidebarMode
		if mode == "expanded" or mode == "collapsed" or mode == "compact" then
			return mode
		end
		if self.db.profile.sidebarCollapsed == true then
			return "collapsed"
		end
	end
	return "expanded"
end

function ns:SetSidebarMode(mode)
	local valid = (mode == "collapsed" or mode == "compact") and mode or "expanded"
	if self.db and self.db.profile then
		self.db.profile.sidebarMode = valid
		self.db.profile.sidebarCollapsed = (valid == "collapsed")
	end
	if ns.UI.MainFrame then
		if ns.UI.MainFrame.SetSidebarMode then
			ns.UI.MainFrame:SetSidebarMode(valid)
		elseif ns.UI.MainFrame.SetSidebarCollapsed then
			ns.UI.MainFrame:SetSidebarCollapsed(valid == "collapsed")
		end
	end
	if self.sidebar and self.sidebar.SetCompactMode then
		self.sidebar:SetCompactMode(valid == "compact")
	end
	self:UpdateCollapsedUnreadIndicator()
	return valid
end

function ns:IsSidebarCollapsed()
	return self:GetSidebarMode() == "collapsed"
end

function ns:SetSidebarCollapsed(collapsed)
	local mode = collapsed and "collapsed" or "expanded"
	self:SetSidebarMode(mode)
	return collapsed and true or false
end

function ns:ToggleSidebarCollapsed()
	local current = self:GetSidebarMode()
	if current == "collapsed" or current == "compact" then
		self:SetSidebarMode("expanded")
	else
		self:SetSidebarMode("collapsed")
	end
	return self:IsSidebarCollapsed()
end

function ns:ToggleSidebarCompact()
	local current = self:GetSidebarMode()
	if current == "compact" then
		return self:SetSidebarMode("expanded")
	end
	return self:SetSidebarMode("compact")
end

function ns:OpenBlizzardChannelsFrame()
	if InCombatLockdown and InCombatLockdown() then
		return false
	end
	if ToggleChannelFrame then
		ToggleChannelFrame()
		return true
	elseif ToggleFriendsFrame then
		ToggleFriendsFrame(3)
		return true
	elseif ChannelFrame and ChannelFrame.Show then
		ChannelFrame:Show()
		return true
	end
	return false
end

function ns:GetCustomGroups()
	if self.db and self.db.profile and type(self.db.profile.customGroups) == "table" then
		return self.db.profile.customGroups
	end
	return {}
end

function ns:GetCustomGroup(groupId)
	if ns.IsSecret(groupId) or type(groupId) ~= "string" then
		return nil
	end
	for _, grp in ipairs(self:GetCustomGroups()) do
		if grp.id == groupId then
			return grp
		end
	end
	return nil
end

function ns:SaveCustomGroup(groupId, name, channelsMap, icon)
	if not self.db or not self.db.profile or ns.IsSecret(name) or type(name) ~= "string" then
		return nil
	end
	local cleanName = string.match(name, "^%s*(.-)%s*$") or ""
	if cleanName == "" or type(channelsMap) ~= "table" then
		return nil
	end
	local cleanChannels = {}
	for k, v in pairs(channelsMap) do
		if v and type(k) == "string" and k ~= "" then
			cleanChannels[k] = true
		end
	end
	if next(cleanChannels) == nil then
		return nil
	end

	local hasIconArg = (icon ~= nil)
	local cleanIcon = (not ns.IsSecret(icon) and type(icon) == "string" and icon ~= "") and icon or nil

	self.db.profile.customGroups = self.db.profile.customGroups or {}
	local groups = self.db.profile.customGroups
	local saved = nil
	if type(groupId) == "string" and groupId ~= "" then
		for _, grp in ipairs(groups) do
			if grp.id == groupId then
				grp.name = cleanName
				grp.channels = cleanChannels
				if hasIconArg then
					grp.icon = cleanIcon
				end
				saved = grp
				break
			end
		end
	end

	if not saved then
		local nextNum = self.db.profile.nextGroupId or (#groups + 1)
		local newId = "GROUP:" .. tostring(nextNum)
		while self:GetCustomGroup(newId) do
			nextNum = nextNum + 1
			newId = "GROUP:" .. tostring(nextNum)
		end
		self.db.profile.nextGroupId = nextNum + 1
		saved = {
			id = newId,
			name = cleanName,
			channels = cleanChannels,
			icon = cleanIcon,
		}
		table.insert(groups, saved)
	end

	if self.sidebar and self.sidebar.Refresh then
		self.sidebar:Refresh()
	end
	if self.selectedView == saved.id then
		self:RenderActiveView()
	elseif self.selectedView == "HOME" and not self.worldDrawerOpen then
		self:RenderActiveView()
	end
	return saved
end

function ns:DeleteCustomGroup(groupId)
	if not self.db or not self.db.profile or type(self.db.profile.customGroups) ~= "table" then
		return false
	end
	local groups = self.db.profile.customGroups
	local removed = false
	for i = #groups, 1, -1 do
		if groups[i].id == groupId then
			table.remove(groups, i)
			removed = true
		end
	end
	if not removed then
		return false
	end
	if self.db.profile.hiddenChannels then
		self.db.profile.hiddenChannels[groupId] = nil
	end
	if self.db.profile.collapsedGroups then
		self.db.profile.collapsedGroups[groupId] = nil
	end
	if self.selectedView == groupId then
		self:SelectChannel("HOME")
	elseif self.sidebar and self.sidebar.Refresh then
		self.sidebar:Refresh()
	end
	return true
end

function ns:ToggleChannelInGroup(groupId, channelId)
	local grp = self:GetCustomGroup(groupId)
	if not grp or type(channelId) ~= "string" or channelId == "" then
		return false
	end
	grp.channels = grp.channels or {}
	if grp.channels[channelId] then
		grp.channels[channelId] = nil
	else
		grp.channels[channelId] = true
	end
	if self.sidebar and self.sidebar.Refresh then
		self.sidebar:Refresh()
	end
	if self.selectedView == groupId then
		self:RenderActiveView()
	end
	return grp.channels[channelId] == true
end

function ns:GetDefaultSendTargetForGroup(groupId)
	local grp = self:GetCustomGroup(groupId)
	if not grp or type(grp.channels) ~= "table" then
		return { chatType = "SAY", label = "Say" }
	end
	local ch = grp.channels
	if ch.RAID and self:IsInInstanceGroup() then
		return { chatType = "INSTANCE_CHAT", label = "Instance / BG" }
	end
	if ch.RAID and IsInRaid and IsInRaid() then
		return { chatType = "RAID", label = "Raid" }
	end
	if ch.PARTY and IsInGroup and IsInGroup() then
		return { chatType = "PARTY", label = "Party" }
	end
	for _, cid in ipairs(self.customChannelsOrder or {}) do
		if ch[cid] then
			local info = self:GetCustomChannelInfo(cid)
			if info and info.index then
				return {
					chatType = "CHANNEL",
					target = info.index,
					label = "Channel " .. info.index .. " (" .. (info.name or info.index) .. ")",
				}
			end
		end
	end
	for _, wid in ipairs(self.worldChannelsOrder or {}) do
		if ch[wid] or ch.WORLD then
			local info = self:GetWorldChannelInfo(wid)
			if info and info.index then
				return {
					chatType = "CHANNEL",
					target = info.index,
					label = "Channel " .. info.index .. " (" .. (info.name or info.index) .. ")",
				}
			end
		end
	end
	if ch.GUILD and (not IsInGuild or IsInGuild()) then
		return { chatType = "GUILD", label = "Guild" }
	end
	if ch.RAID then
		return { chatType = "RAID", label = "Raid" }
	end
	if ch.PARTY then
		return { chatType = "PARTY", label = "Party" }
	end
	if ch.SAY then
		return { chatType = "SAY", label = "Say" }
	end
	if ch.YELL then
		return { chatType = "YELL", label = "Yell" }
	end
	return { chatType = "SAY", label = "Say" }
end

function ns:OpenGroupPopup(groupId, preselectChannelId)
	if ns.Config and ns.Config.ShowGroupPopup then
		ns.Config:ShowGroupPopup(groupId, preselectChannelId)
	end
end

local function channelIdToSidebarId(channelId)
	if channelId == "GUILD" then
		return "GUILD"
	elseif channelId == "PARTY" or channelId == "RAID" then
		return "PARTY_RAID"
	elseif channelId == "SAY" or channelId == "YELL" then
		return "SAY_YELL"
	elseif channelId == "UTILITY" then
		return "UTILITY"
	elseif type(channelId) == "string" and (string.sub(channelId, 1, 7) == "CUSTOM:" or string.sub(channelId, 1, 6) == "WORLD:") then
		return channelId
	end
	return nil
end

function ns:IsGroupCollapsed(groupId)
	if ns.IsSecret(groupId) or type(groupId) ~= "string" then
		return false
	end
	local collapsed = self.db and self.db.profile and self.db.profile.collapsedGroups
	return type(collapsed) == "table" and collapsed[groupId] == true
end

function ns:GetGroupingMemberChannels(groupId)
	local members = {}
	if groupId == "HOME" then
		local homeCh = (self.router and self.router.homeChannels)
			or (self.db and self.db.profile and self.db.profile.homeChannels)
			or { GUILD = true, PARTY = true, RAID = true, SAY = true, YELL = true }
		for ch, enabled in pairs(homeCh) do
			if enabled == true then
				members[ch] = true
			end
		end
		if self:IsUtilityIncludedInHome() then
			members.UTILITY = true
		end
		for _, info in ipairs(self:GetAvailableCustomChannels()) do
			if info and info.id and self:IsCustomChannelInHome(info.id) then
				members[info.id] = true
			end
		end
		local customHome = self.db and self.db.profile and self.db.profile.customChannelHome
		if type(customHome) == "table" then
			for cid, enabled in pairs(customHome) do
				if enabled == true then
					members[cid] = true
				end
			end
		end
	elseif type(groupId) == "string" and string.sub(groupId, 1, 6) == "GROUP:" then
		local grp = self:GetCustomGroup(groupId)
		if grp and type(grp.channels) == "table" then
			for ch, enabled in pairs(grp.channels) do
				if enabled then
					members[ch] = true
				end
			end
			if grp.channels.WORLD == true then
				for _, info in ipairs(self:GetAvailableWorldChannels()) do
					if info and info.id then
						members[info.id] = true
					end
				end
			end
		end
	end
	return members
end

function ns:GetCollapsedHiddenSidebarIds()
	local hidden = {}
	if self:IsGroupCollapsed("HOME") then
		for ch in pairs(self:GetGroupingMemberChannels("HOME")) do
			local sid = channelIdToSidebarId(ch)
			if sid then
				hidden[sid] = true
			end
		end
	end
	for _, grp in ipairs(self:GetCustomGroups()) do
		if grp and grp.id and not self:IsChannelHidden(grp.id) and self:IsGroupCollapsed(grp.id) then
			for ch in pairs(self:GetGroupingMemberChannels(grp.id)) do
				local sid = channelIdToSidebarId(ch)
				if sid then
					hidden[sid] = true
				end
			end
		end
	end
	return hidden
end

function ns:ResolveCollapsedGroupForChannel(channelId)
	if ns.IsSecret(channelId) or type(channelId) ~= "string" or channelId == "" then
		return nil
	end
	local isWorldKey = (string.sub(channelId, 1, 6) == "WORLD:")
	local cur = self.selectedView
	if (cur == "HOME" or (type(cur) == "string" and string.sub(cur, 1, 6) == "GROUP:"))
		and self:IsGroupCollapsed(cur)
	then
		local curMembers = self:GetGroupingMemberChannels(cur)
		if curMembers[channelId] == true or (isWorldKey and curMembers["WORLD"] == true) then
			return cur
		end
	end
	if self:IsGroupCollapsed("HOME") and self:GetGroupingMemberChannels("HOME")[channelId] == true then
		return "HOME"
	end
	for _, grp in ipairs(self:GetCustomGroups()) do
		if grp and grp.id and not self:IsChannelHidden(grp.id) and self:IsGroupCollapsed(grp.id) then
			if type(grp.channels) == "table" and (grp.channels[channelId] == true or (isWorldKey and grp.channels["WORLD"] == true)) then
				return grp.id
			end
		end
	end
	return nil
end

function ns:ResolveCollapsedGroupForSidebarId(sidebarId)
	if sidebarId == "GUILD" then
		return self:ResolveCollapsedGroupForChannel("GUILD")
	elseif sidebarId == "PARTY_RAID" then
		return self:ResolveCollapsedGroupForChannel("PARTY") or self:ResolveCollapsedGroupForChannel("RAID")
	elseif sidebarId == "SAY_YELL" then
		return self:ResolveCollapsedGroupForChannel("SAY") or self:ResolveCollapsedGroupForChannel("YELL")
	elseif sidebarId == "UTILITY" then
		return self:ResolveCollapsedGroupForChannel("UTILITY")
	elseif type(sidebarId) == "string" and (string.sub(sidebarId, 1, 7) == "CUSTOM:" or string.sub(sidebarId, 1, 6) == "WORLD:") then
		return self:ResolveCollapsedGroupForChannel(sidebarId)
	end
	return nil
end

function ns:SyncCollapsedGroupUnread(groupId)
	if not self.sidebar or (self.selectedView == groupId and not self.worldDrawerOpen) then
		return
	end
	local memberList
	if groupId == "HOME" then
		memberList = self:GetActiveHomeChannelIds()
	elseif type(groupId) == "string" and string.sub(groupId, 1, 6) == "GROUP:" then
		local grp = self:GetCustomGroup(groupId)
		memberList = grp and getGroupChannelIds(grp) or {}
	else
		return
	end

	self.unreadByChannel = self.unreadByChannel or {}
	self.mentionUnreadByChannel = self.mentionUnreadByChannel or {}
	local groupMap = self.unreadByChannel[groupId] or {}
	local mentionGroupMap = self.mentionUnreadByChannel[groupId] or {}
	local seenFallbackSidebar = {}
	local hasMention = false
	for _, ch in ipairs(memberList) do
		local sid = channelIdToSidebarId(ch)
		local byChan = sid and self.unreadByChannel[sid] or nil
		local childCount = 0
		if type(byChan) == "table" and next(byChan) ~= nil then
			childCount = byChan[ch] or 0
		elseif sid and not seenFallbackSidebar[sid] and self.sidebar.unreadCounts
			and type(self.sidebar.unreadCounts[sid]) == "number" and self.sidebar.unreadCounts[sid] > 0
		then
			seenFallbackSidebar[sid] = true
			childCount = self.sidebar.unreadCounts[sid]
		end
		if type(childCount) == "number" and childCount > 0 then
			groupMap[ch] = math.max(groupMap[ch] or 0, childCount)
		end
		local mentionByChan = sid and self.mentionUnreadByChannel[sid] or nil
		if (type(mentionByChan) == "table" and mentionByChan[ch] == true)
			or (sid and self.sidebar.HasMentionUnread and self.sidebar:HasMentionUnread(sid) and (type(mentionByChan) ~= "table" or next(mentionByChan) == nil))
		then
			mentionGroupMap[ch] = true
			hasMention = true
		end
	end

	local total = 0
	for _, c in pairs(groupMap) do
		if type(c) == "number" and c > 0 then
			total = total + c
		end
	end
	if total > 0 then
		self.unreadByChannel[groupId] = groupMap
		if hasMention then
			self.mentionUnreadByChannel[groupId] = mentionGroupMap
			if self.sidebar.SetMentionUnread then
				self.sidebar:SetMentionUnread(groupId, true)
			end
		end
		self.sidebar:SetUnreadCount(groupId, total)
	end
end

function ns:GetUnreadBreakdownForView(viewId)
	local out = {}
	local byChan = self.unreadByChannel and viewId and self.unreadByChannel[viewId]
	if type(byChan) ~= "table" then
		return out
	end
	local seen = {}
	local order = { "GUILD", "PARTY", "RAID", "SAY", "YELL", "WORLD" }
	for _, ch in ipairs(order) do
		local n = byChan[ch]
		if type(n) == "number" and n > 0 then
			seen[ch] = true
			table.insert(out, {
				channelId = ch,
				label = formatChannelKeyShort(self, ch),
				count = n,
			})
		end
	end
	local extras = {}
	for ch, n in pairs(byChan) do
		if not seen[ch] and type(ch) == "string" and type(n) == "number" and n > 0 then
			table.insert(extras, ch)
		end
	end
	table.sort(extras)
	for _, ch in ipairs(extras) do
		table.insert(out, {
			channelId = ch,
			label = formatChannelKeyShort(self, ch),
			count = byChan[ch],
		})
	end
	return out
end

function ns:SetGroupCollapsed(groupId, collapsed)
	if not self.db or not self.db.profile then
		return
	end
	if groupId ~= "HOME" and (type(groupId) ~= "string" or string.sub(groupId, 1, 6) ~= "GROUP:") then
		return
	end
	self.db.profile.collapsedGroups = self.db.profile.collapsedGroups or {}
	local flag = (collapsed == true)
	self.db.profile.collapsedGroups[groupId] = flag and true or nil
	local switchedToGroup = false
	if flag and self:ResolveCollapsedGroupForSidebarId(self.selectedView) == groupId then
		self:SwitchViewOnly(groupId)
		switchedToGroup = true
		if self.inputBar and self.inputBar.UpdatePill then
			self.inputBar:UpdatePill()
		end
	end
	if flag and not switchedToGroup then
		self:SyncCollapsedGroupUnread(groupId)
	elseif not flag and groupId == "HOME" then
		if self.unreadByChannel then
			self.unreadByChannel["HOME"] = nil
		end
		if self.sidebar and self.sidebar.ClearUnread then
			self.sidebar:ClearUnread("HOME")
		end
	end
	if self.sidebar and self.sidebar.Refresh then
		self.sidebar:Refresh()
	end
end

function ns:ToggleGroupCollapsed(groupId)
	self:SetGroupCollapsed(groupId, not self:IsGroupCollapsed(groupId))
end

function ns:GetSendTargetsForView(viewId)
	if self.worldDrawerOpen then
		local out = {}
		for _, wid in ipairs(self.worldChannelsOrder or {}) do
			local info = self:GetWorldChannelInfo(wid)
			if info and type(info.index) == "number" and info.index > 0 then
				table.insert(out, {
					chatType = "CHANNEL",
					target = info.index,
					label = "Channel " .. info.index .. " (" .. (info.name or info.index) .. ")",
				})
			end
		end
		return out
	end
	local targetView = viewId or self.selectedView or "HOME"
	local out = {}
	local function appendSendTarget(ch)
		if ch == "GUILD" then
			table.insert(out, { chatType = "GUILD", label = "Guild" })
		elseif ch == "PARTY" then
			table.insert(out, { chatType = "PARTY", label = "Party" })
		elseif ch == "RAID" then
			if self:IsInInstanceGroup() then
				table.insert(out, { chatType = "INSTANCE_CHAT", label = "Instance / BG" })
			end
			table.insert(out, { chatType = "RAID", label = "Raid" })
		elseif ch == "SAY" then
			table.insert(out, { chatType = "SAY", label = "Say" })
		elseif ch == "YELL" then
			table.insert(out, { chatType = "YELL", label = "Yell" })
		elseif type(ch) == "string" and string.sub(ch, 1, 7) == "CUSTOM:" then
			local info = self:GetCustomChannelInfo(ch)
			if info and type(info.index) == "number" and info.index > 0 then
				table.insert(out, {
					chatType = "CHANNEL",
					target = info.index,
					label = "Channel " .. info.index .. " (" .. (info.name or info.index) .. ")",
				})
			end
		elseif type(ch) == "string" and string.sub(ch, 1, 6) == "WORLD:" then
			local info = self:GetWorldChannelInfo(ch)
			if info and type(info.index) == "number" and info.index > 0 then
				table.insert(out, {
					chatType = "CHANNEL",
					target = info.index,
					label = "Channel " .. info.index .. " (" .. (info.name or info.index) .. ")",
				})
			end
		elseif ch == "WORLD" then
			for _, wid in ipairs(self.worldChannelsOrder or {}) do
				local info = self:GetWorldChannelInfo(wid)
				if info and type(info.index) == "number" and info.index > 0 then
					table.insert(out, {
						chatType = "CHANNEL",
						target = info.index,
						label = "Channel " .. info.index .. " (" .. (info.name or info.index) .. ")",
					})
				end
			end
		end
	end

	if targetView == "HOME" then
		local activeChannels = self:GetActiveHomeChannelIds()
		for _, ch in ipairs(activeChannels) do
			appendSendTarget(ch)
		end
	elseif type(targetView) == "string" and string.sub(targetView, 1, 6) == "GROUP:" then
		local grp = self:GetCustomGroup(targetView)
		if grp then
			for _, ch in ipairs(getGroupChannelIds(grp)) do
				appendSendTarget(ch)
			end
		end
	elseif targetView == "PARTY_RAID" then
		if self:IsInInstanceGroup() then
			table.insert(out, { chatType = "INSTANCE_CHAT", label = "Instance / BG" })
		end
		table.insert(out, { chatType = "PARTY", label = "Party" })
		table.insert(out, { chatType = "RAID", label = "Raid" })
	elseif targetView == "SAY_YELL" then
		table.insert(out, { chatType = "SAY", label = "Say" })
		table.insert(out, { chatType = "YELL", label = "Yell" })
		table.insert(out, { chatType = "EMOTE", label = "Emote" })
	end
	return out
end

function ns:FindParentGroupForSidebarId(sidebarId)
	if ns.IsSecret(sidebarId) or type(sidebarId) ~= "string" or sidebarId == "" then
		return nil
	end
	local splitUtility = self:IsSplitUtilityWindow()
	local isWorldKey = (string.sub(sidebarId, 1, 6) == "WORLD:")
	for _, grp in ipairs(self:GetCustomGroups()) do
		if grp and grp.id and not self:IsChannelHidden(grp.id) and type(grp.channels) == "table" then
			local ch = grp.channels
			if sidebarId == "GUILD" and ch.GUILD == true then
				return grp.id
			elseif sidebarId == "PARTY_RAID" and (ch.PARTY == true or ch.RAID == true or ch.PARTY_RAID == true) then
				return grp.id
			elseif sidebarId == "SAY_YELL" and (ch.SAY == true or ch.YELL == true or ch.SAY_YELL == true) then
				return grp.id
			elseif sidebarId == "UTILITY" and not splitUtility and ch.UTILITY == true then
				return grp.id
			elseif ch[sidebarId] == true then
				return grp.id
			elseif isWorldKey and ch.WORLD == true then
				return grp.id
			end
		end
	end
	return nil
end

function ns:GetTabCycleDMTargets()
	local out = {}
	if not self.sidebar or type(self.sidebar.dmOrder) ~= "table" or type(self.sidebar.activeDMs) ~= "table" then
		return out
	end
	for _, cid in ipairs(self.sidebar.dmOrder) do
		if type(cid) == "string" and cid ~= "WHISPER:SECRET" and cid ~= "BN:SECRET" then
			local dm = self.sidebar.activeDMs[cid]
			if dm then
				if string.sub(cid, 1, 8) == "WHISPER:" then
					local display = dm.displayName or string.sub(cid, 9)
					table.insert(out, {
						channelId = cid,
						chatType = "WHISPER",
						target = display,
						label = display,
					})
				elseif string.sub(cid, 1, 3) == "BN:" then
					local bnetID = dm.bnetID or tonumber(string.sub(cid, 4)) or string.sub(cid, 4)
					local display = dm.displayName or tostring(bnetID)
					table.insert(out, {
						channelId = cid,
						chatType = "BN_WHISPER",
						bnetID = bnetID,
						target = display,
						label = display .. " (BN)",
					})
				end
			end
		end
	end
	return out
end

function ns:GetTabCycleTargets(viewId)
	if self.worldDrawerOpen then
		return self:GetSendTargetsForView(viewId)
	end

	local targetView = viewId or self.selectedView or "HOME"
	if targetView == "HOME" or targetView == "UTILITY" then
		return self:GetSendTargetsForView("HOME")
	elseif type(targetView) == "string" and string.sub(targetView, 1, 6) == "GROUP:" then
		return self:GetSendTargetsForView(targetView)
	end

	local parentGroup = self:FindParentGroupForSidebarId(targetView)
	if parentGroup then
		return self:GetSendTargetsForView(parentGroup)
	end

	if targetView == "GUILD" or targetView == "PARTY_RAID" or targetView == "SAY_YELL"
		or (type(targetView) == "string" and string.sub(targetView, 1, 7) == "CUSTOM:" and self:IsCustomChannelInHome(targetView))
	then
		return self:GetSendTargetsForView("HOME")
	end

	return {}
end

local function sortSidebarChannelDefs(defs)
	table.sort(defs, function(a, b)
		local la = string.lower((a and (a.label or a.id)) or "")
		local lb = string.lower((b and (b.label or b.id)) or "")
		if la ~= lb then
			return la < lb
		end
		return tostring((a and a.id) or "") < tostring((b and b.id) or "")
	end)
end

function ns:GetSidebarChannels()
	local collapsedHidden = self:GetCollapsedHiddenSidebarIds()
	local availCustom = self:GetAvailableCustomChannels()
	local availWorld = self:GetAvailableWorldChannels()
	local splitUtility = self:IsSplitUtilityWindow()

	local visibleGroups = {}
	local claimedByCustomGroup = {}
	for _, grp in ipairs(self:GetCustomGroups()) do
		if grp and grp.id and not self:IsChannelHidden(grp.id) then
			table.insert(visibleGroups, grp)
			if type(grp.channels) == "table" then
				if grp.channels.GUILD then
					claimedByCustomGroup["GUILD"] = true
				end
				if grp.channels.PARTY or grp.channels.RAID or grp.channels.PARTY_RAID then
					claimedByCustomGroup["PARTY_RAID"] = true
				end
				if grp.channels.SAY or grp.channels.YELL or grp.channels.SAY_YELL then
					claimedByCustomGroup["SAY_YELL"] = true
				end
				if grp.channels.UTILITY and not splitUtility then
					claimedByCustomGroup["UTILITY"] = true
				end
				for _, info in ipairs(availCustom) do
					if info and info.id and grp.channels[info.id] then
						claimedByCustomGroup[info.id] = true
					end
				end
				for _, info in ipairs(availWorld) do
					if info and info.id and (grp.channels[info.id] or grp.channels.WORLD) then
						claimedByCustomGroup[info.id] = true
					end
				end
			end
		end
	end

	local list = {
		{
			id = "HOME",
			kind = "HOME",
			prefix = ns.FormatIconTag(self:GetChannelIcon("HOME"), 12),
			label = "Home",
			icon = self:GetChannelIcon("HOME"),
			hasCustomIcon = self:HasCustomChannelIcon("HOME"),
			isCollapsed = self:IsGroupCollapsed("HOME"),
		},
	}

	local builtins = {
		{ id = "GUILD", kind = "STATIC", prefix = "#", label = "Guild" },
		{ id = "PARTY_RAID", kind = "STATIC", prefix = "#", label = "Party / Raid" },
		{ id = "SAY_YELL", kind = "STATIC", prefix = "#", label = "Say / Yell" },
	}
	if not splitUtility then
		table.insert(builtins, { id = "UTILITY", kind = "STATIC", prefix = "#", label = "Loot & System" })
	end

	if not self:IsGroupCollapsed("HOME") then
		local homeChildren = {}
		for _, def in ipairs(builtins) do
			if not self:IsChannelHidden(def.id) and not collapsedHidden[def.id] and not claimedByCustomGroup[def.id] then
				table.insert(homeChildren, {
					id = def.id,
					kind = def.kind,
					prefix = def.prefix,
					label = def.label,
					icon = self:GetChannelIcon(def.id),
					hasCustomIcon = self:HasCustomChannelIcon(def.id),
					parentGroupId = "HOME",
				})
			end
		end
		for _, info in ipairs(availCustom) do
			if info and info.id
				and self:IsCustomChannelInHome(info.id)
				and not self:IsChannelHidden(info.id)
				and not collapsedHidden[info.id]
				and not claimedByCustomGroup[info.id]
			then
				table.insert(homeChildren, {
					id = info.id,
					kind = "CUSTOM",
					prefix = "#",
					label = info.name or info.id,
					channelIndex = info.index,
					rawName = info.rawName,
					isInHome = true,
					icon = self:GetChannelIcon(info.id),
					hasCustomIcon = self:HasCustomChannelIcon(info.id),
					parentGroupId = "HOME",
				})
			end
		end
		sortSidebarChannelDefs(homeChildren)
		for _, child in ipairs(homeChildren) do
			table.insert(list, child)
		end
	end

	for _, grp in ipairs(visibleGroups) do
		local grpCollapsed = self:IsGroupCollapsed(grp.id)
		table.insert(list, {
			id = grp.id,
			kind = "GROUP",
			prefix = "+",
			label = grp.name or grp.id,
			icon = self:GetChannelIcon(grp.id),
			hasCustomIcon = self:HasCustomChannelIcon(grp.id),
			isCollapsed = grpCollapsed,
		})
		if not grpCollapsed and type(grp.channels) == "table" then
			local grpChildren = {}
			local seenInGroup = {}
			local function addBuiltinIfMember(sid, label, matches)
				if matches and not seenInGroup[sid] and not self:IsChannelHidden(sid) then
					seenInGroup[sid] = true
					table.insert(grpChildren, {
						id = sid,
						kind = "STATIC",
						prefix = "#",
						label = label,
						icon = self:GetChannelIcon(sid),
						hasCustomIcon = self:HasCustomChannelIcon(sid),
						parentGroupId = grp.id,
					})
				end
			end
			addBuiltinIfMember("GUILD", "Guild", grp.channels.GUILD == true)
			addBuiltinIfMember("PARTY_RAID", "Party / Raid", grp.channels.PARTY == true or grp.channels.RAID == true or grp.channels.PARTY_RAID == true)
			addBuiltinIfMember("SAY_YELL", "Say / Yell", grp.channels.SAY == true or grp.channels.YELL == true or grp.channels.SAY_YELL == true)
			if not splitUtility then
				addBuiltinIfMember("UTILITY", "Loot & System", grp.channels.UTILITY == true)
			end
			for _, info in ipairs(availCustom) do
				if info and info.id and grp.channels[info.id] == true and not seenInGroup[info.id] and not self:IsChannelHidden(info.id) then
					seenInGroup[info.id] = true
					table.insert(grpChildren, {
						id = info.id,
						kind = "CUSTOM",
						prefix = "#",
						label = info.name or info.id,
						channelIndex = info.index,
						rawName = info.rawName,
						isInHome = self:IsCustomChannelInHome(info.id),
						icon = self:GetChannelIcon(info.id),
						hasCustomIcon = self:HasCustomChannelIcon(info.id),
						parentGroupId = grp.id,
					})
				end
			end
			for _, info in ipairs(availWorld) do
				if info and info.id and (grp.channels[info.id] == true or grp.channels.WORLD == true)
					and not seenInGroup[info.id] and not self:IsChannelHidden(info.id)
				then
					seenInGroup[info.id] = true
					table.insert(grpChildren, {
						id = info.id,
						kind = "WORLD_CHANNEL",
						prefix = "#",
						label = info.name or info.id,
						channelIndex = info.index,
						rawName = info.rawName,
						icon = self:GetChannelIcon(info.id),
						hasCustomIcon = self:HasCustomChannelIcon(info.id),
						parentGroupId = grp.id,
					})
				end
			end
			sortSidebarChannelDefs(grpChildren)
			for _, child in ipairs(grpChildren) do
				table.insert(list, child)
			end
		end
	end

	local ungroupedCustom = {}
	for _, info in ipairs(availCustom) do
		if info and info.id
			and not self:IsCustomChannelInHome(info.id)
			and not claimedByCustomGroup[info.id]
			and not self:IsChannelHidden(info.id)
			and not collapsedHidden[info.id]
		then
			table.insert(ungroupedCustom, {
				id = info.id,
				kind = "CUSTOM",
				prefix = "#",
				label = info.name or info.id,
				channelIndex = info.index,
				rawName = info.rawName,
				isInHome = false,
				icon = self:GetChannelIcon(info.id),
				hasCustomIcon = self:HasCustomChannelIcon(info.id),
			})
		end
	end
	sortSidebarChannelDefs(ungroupedCustom)
	for _, child in ipairs(ungroupedCustom) do
		table.insert(list, child)
	end
	return list
end

function ns:BuildChannelContextMenuItems(channelDef)
	local def = type(channelDef) == "table" and channelDef or { id = "HEADER", kind = "HEADER", label = "Channels" }
	local items = {}
	local id = def.id
	local kind = def.kind

	if kind == "HOME" then
		table.insert(items, { text = "Home Feed", isTitle = true })
		table.insert(items, {
			text = self:IsGroupCollapsed("HOME") and "Expand Grouping" or "Collapse Grouping",
			onClick = function()
				self:ToggleGroupCollapsed("HOME")
			end,
		})
		local qsDefs = {
			{ key = "G", label = "Include Guild" },
			{ key = "P", label = "Include Party" },
			{ key = "R", label = "Include Raid" },
			{ key = "S", label = "Include Say / Yell" },
		}
		for _, qs in ipairs(qsDefs) do
			local included = self.router and not self.router:IsQuickStripExcluded(qs.key)
			table.insert(items, {
				text = qs.label,
				checked = included,
				onClick = function()
					self:ToggleQuickStrip(qs.key)
				end,
			})
		end
		table.insert(items, {
			text = "Auto-Include Custom Channels",
			checked = self:IsAutoIncludeCustomChannelsInHome(),
			onClick = function()
				self:SetAutoIncludeCustomChannelsInHome(not self:IsAutoIncludeCustomChannelsInHome())
			end,
		})
		if not self:IsSplitUtilityWindow() then
			table.insert(items, {
				text = "Include Loot & System",
				checked = self:IsUtilityIncludedInHome(),
				onClick = function()
					self:SetUtilityIncludedInHome(not self:IsUtilityIncludedInHome())
				end,
			})
		end
	elseif kind == "STATIC" then
		table.insert(items, { text = def.label or id, isTitle = true })
		if id == "UTILITY" then
			table.insert(items, {
				text = "Show in Home Feed",
				checked = self:IsUtilityIncludedInHome(),
				onClick = function()
					self:SetUtilityIncludedInHome(not self:IsUtilityIncludedInHome())
				end,
			})
		end
		local qsKey = (id == "GUILD" and "G") or (id == "PARTY_RAID" and "P") or (id == "SAY_YELL" and "S") or nil
		if qsKey then
			local included = self.router and not self.router:IsQuickStripExcluded(qsKey)
			table.insert(items, {
				text = "Show in Home Feed",
				checked = included,
				onClick = function()
					if id == "PARTY_RAID" then
						local nextExcl = included
						self.router:SetQuickStripExcluded("P", nextExcl)
						self.router:SetQuickStripExcluded("R", nextExcl)
						if self.db and self.db.profile then
							self.db.profile.excludedChannels = self.router.excluded
						end
						if ns.UI.MainFrame and ns.UI.MainFrame.UpdateQuickStripPills then
							ns.UI.MainFrame:UpdateQuickStripPills(self.router)
						end
						if self.selectedView == "HOME" then
							self:RenderActiveView()
						end
					else
						self:ToggleQuickStrip(qsKey)
					end
				end,
			})
		end
	elseif kind == "CUSTOM" then
		local title = def.channelIndex and ("#" .. tostring(def.channelIndex) .. " " .. (def.label or id)) or (def.label or id)
		table.insert(items, { text = title, isTitle = true })
		table.insert(items, {
			text = "Show in Home Feed",
			checked = self:IsCustomChannelInHome(id),
			onClick = function()
				self:SetCustomChannelInHome(id, not self:IsCustomChannelInHome(id))
			end,
		})
		for _, grp in ipairs(self:GetCustomGroups()) do
			local inGrp = type(grp.channels) == "table" and grp.channels[id] == true
			table.insert(items, {
				text = "Group: " .. (grp.name or grp.id),
				checked = inGrp,
				onClick = function()
					self:ToggleChannelInGroup(grp.id, id)
				end,
			})
		end
	elseif kind == "WORLD_CHANNEL" then
		local title = def.channelIndex and ("#" .. tostring(def.channelIndex) .. " " .. (def.label or id)) or (def.label or id)
		table.insert(items, { text = title, isTitle = true })
		for _, grp in ipairs(self:GetCustomGroups()) do
			local inGrp = type(grp.channels) == "table" and grp.channels[id] == true
			table.insert(items, {
				text = "Group: " .. (grp.name or grp.id),
				checked = inGrp,
				onClick = function()
					self:ToggleChannelInGroup(grp.id, id)
				end,
			})
		end
	elseif kind == "GROUP" then
		table.insert(items, { text = def.label or "Channel Grouping", isTitle = true })
		table.insert(items, {
			text = self:IsGroupCollapsed(id) and "Expand Grouping" or "Collapse Grouping",
			onClick = function()
				self:ToggleGroupCollapsed(id)
			end,
		})
		table.insert(items, {
			text = "Edit Grouping...",
			onClick = function()
				self:OpenGroupPopup(id)
			end,
		})
		table.insert(items, {
			text = "Delete Grouping",
			onClick = function()
				self:DeleteCustomGroup(id)
			end,
		})
	else
		table.insert(items, { text = "Channels", isTitle = true })
	end

	if kind == "HOME" or kind == "STATIC" or kind == "GROUP" or kind == "CUSTOM" or kind == "WORLD_CHANNEL" then
		table.insert(items, {
			text = "Change Icon...",
			onClick = function()
				self:OpenIconPickerPopup(id, def.label or id)
			end,
		})
	end

	table.insert(items, { isSeparator = true })
	table.insert(items, {
		text = "New Channel Grouping...",
		onClick = function()
			self:OpenGroupPopup(nil, id)
		end,
	})

	if id ~= "HOME" and kind ~= "HEADER" then
		table.insert(items, {
			text = "Hide from Channels List",
			onClick = function()
				self:SetChannelHidden(id, true)
			end,
		})
	end

	if kind == "CUSTOM" and def.rawName and LeaveChannelByName then
		table.insert(items, {
			text = "Leave Channel",
			onClick = function()
				if not (InCombatLockdown and InCombatLockdown()) then
					LeaveChannelByName(def.rawName)
				end
			end,
		})
	end

	local hiddenList = self:GetHiddenChannels()
	if #hiddenList > 0 then
		table.insert(items, { isSeparator = true })
		for _, hiddenId in ipairs(hiddenList) do
			table.insert(items, {
				text = "Show Hidden: " .. formatChannelKeyShort(self, hiddenId),
				onClick = function()
					self:SetChannelHidden(hiddenId, false)
				end,
			})
		end
		if #hiddenList > 1 then
			table.insert(items, {
				text = "Show All Hidden Channels",
				onClick = function()
					self:UnhideAllChannels()
				end,
			})
		end
	end

	table.insert(items, { isSeparator = true })
	table.insert(items, {
		text = "Blizzard Channels Window...",
		onClick = function()
			self:OpenBlizzardChannelsFrame()
		end,
	})
	return items
end

function ns:SwitchViewOnly(viewId)
	if not viewId or viewId == "" then
		return
	end
	if self.worldDrawerOpen then
		self:SetWorldDrawerOpen(false, true)
	end
	if self.combatDrawerOpen then
		self:SetCombatDrawerOpen(false, true)
	end
	self.selectedView = viewId
	if self.sidebar then
		self.sidebar:SetSelected(self.selectedView)
		self:ClearUnreadsForView(self.selectedView)
	end
	self:RenderActiveView()
	if self.inputBar then
		self.inputBar.currentViewId = self.selectedView
	end
end

function ns:OnSlashTargetApplied(parsed)
	if not parsed then
		return
	end
	if parsed.isViewOnly or parsed.chatType == "HOME" then
		self:SwitchViewOnly("HOME")
		if self.inputBar and self.inputBar.SetTargetFromView then
			self.inputBar:SetTargetFromView("HOME")
		end
	elseif parsed.chatType == "CHANNEL" then
		if parsed.isWorldChannel or parsed.channelId == "WORLD" then
			local worldId = parsed.worldChannelId
			local collapsedWorld = (worldId and self:ResolveCollapsedGroupForChannel(worldId))
				or self:ResolveCollapsedGroupForChannel("WORLD")
			if collapsedWorld then
				self:SwitchViewOnly(collapsedWorld)
			elseif worldId and self:IsWorldChannelInAnyVisibleGroup(worldId) then
				self:SwitchViewOnly(worldId)
			elseif not self.worldDrawerOpen then
				self:SetWorldDrawerOpen(true)
			end
		elseif type(parsed.channelId) == "string" and string.sub(parsed.channelId, 1, 7) == "CUSTOM:" then
			self:SwitchViewOnly(self:ResolveCollapsedGroupForChannel(parsed.channelId) or parsed.channelId)
		end
	elseif parsed.chatType == "GUILD" or parsed.chatType == "OFFICER" then
		self:SwitchViewOnly(self:ResolveCollapsedGroupForChannel("GUILD") or "GUILD")
	elseif parsed.chatType == "PARTY" then
		self:SwitchViewOnly(self:ResolveCollapsedGroupForChannel("PARTY") or "PARTY_RAID")
	elseif parsed.chatType == "RAID" or parsed.chatType == "RAID_WARNING" or parsed.chatType == "INSTANCE_CHAT" then
		self:SwitchViewOnly(self:ResolveCollapsedGroupForChannel("RAID") or "PARTY_RAID")
	elseif parsed.chatType == "SAY" or parsed.chatType == "EMOTE" then
		self:SwitchViewOnly(self:ResolveCollapsedGroupForChannel("SAY") or "SAY_YELL")
	elseif parsed.chatType == "YELL" then
		self:SwitchViewOnly(self:ResolveCollapsedGroupForChannel("YELL") or "SAY_YELL")
	elseif parsed.chatType == "REPLY" or parsed.channelId == "WHISPER:SECRET" or parsed.channelId == "BN:SECRET" then
		local replyChan = parsed.channelId
		if replyChan ~= "BN:SECRET" and replyChan ~= "WHISPER:SECRET" then
			replyChan = self:GetSecretReplyChannelId()
		end
		if self.sidebar then
			if replyChan == "BN:SECRET" then
				self.sidebar:EnsureDM("BN:SECRET", "BNet (BG)", true, nil)
			else
				self.sidebar:EnsureDM("WHISPER:SECRET", "Whispers (BG)", false, nil)
			end
		end
		self:SwitchViewOnly(replyChan)
	elseif parsed.chatType == "WHISPER" then
		local targetName = (not ns.IsSecret(parsed.target) and type(parsed.target) == "string" and parsed.target ~= "") and parsed.target or nil
		if targetName and self.ResolveCanonicalWhisperName then
			targetName = self:ResolveCanonicalWhisperName(targetName) or targetName
		end
		local chanId = (targetName and self.FindExistingDMChannelId and self:FindExistingDMChannelId(targetName, false))
			or parsed.channelId
			or (targetName and ("WHISPER:" .. targetName) or nil)
		if chanId then
			local dm = self.sidebar and self.sidebar.activeDMs and self.sidebar.activeDMs[chanId]
			local canonicalDisplay = targetName or string.sub(chanId, 9)
			if string.sub(chanId, 1, 8) == "WHISPER:" and chanId ~= "WHISPER:SECRET" then
				canonicalDisplay = (dm and not ns.IsSecret(dm.displayName) and type(dm.displayName) == "string" and dm.displayName ~= "")
					and dm.displayName
					or (targetName or string.sub(chanId, 9))
			end
			if self.sidebar and canonicalDisplay then
				self.sidebar:EnsureDM(chanId, canonicalDisplay, false, nil)
			end
			if self.inputBar and self.inputBar.target and self.inputBar.target.chatType == "WHISPER"
				and self.inputBar.target.target ~= canonicalDisplay
			then
				self.inputBar.target.target = canonicalDisplay
				self.inputBar.target.label = canonicalDisplay
				if self.inputBar.UpdatePill then
					self.inputBar:UpdatePill()
				end
			end
			self:SwitchViewOnly(chanId)
		end
	elseif parsed.chatType == "BN_WHISPER" then
		local bnetID = not ns.IsSecret(parsed.bnetID) and parsed.bnetID or nil
		local targetName = (not ns.IsSecret(parsed.target) and type(parsed.target) == "string" and parsed.target ~= "") and parsed.target or nil
		local chanId = parsed.channelId or (bnetID ~= nil and ("BN:" .. tostring(bnetID)) or (targetName and ("BN:" .. targetName) or nil))
		if chanId then
			local displayName = targetName or self:ResolveBNetName(bnetID)
			if self.sidebar then
				self.sidebar:EnsureDM(chanId, displayName, true, bnetID)
			end
			self:SwitchViewOnly(chanId)
		end
	end
end

function ns:IsViewShowingRoute(selectedView, route)
	if not route then
		return false
	end
	if selectedView == "HOME" then
		if route.channelId == "UTILITY" then
			return self:IsUtilityIncludedInHome()
		end
		return route.includeInHome == true
	elseif selectedView == "GUILD" then
		return route.channelId == "GUILD"
	elseif selectedView == "PARTY_RAID" then
		return route.sidebarId == "PARTY_RAID"
	elseif selectedView == "SAY_YELL" then
		return route.sidebarId == "SAY_YELL"
	elseif type(selectedView) == "string" and string.sub(selectedView, 1, 6) == "WORLD:" then
		return route.worldChannelId == selectedView
	elseif type(selectedView) == "string" and string.sub(selectedView, 1, 6) == "GROUP:" then
		local grp = self:GetCustomGroup(selectedView)
		return grp and type(grp.channels) == "table" and (
			grp.channels[route.channelId] == true
			or (route.worldChannelId ~= nil and grp.channels[route.worldChannelId] == true)
		)
	end
	return selectedView == route.channelId
end

function ns:RecordSidebarUnread(sidebarId, channelId, allowSelected, isMention)
	if not self.sidebar or not sidebarId then
		return
	end
	if not allowSelected and self.sidebar.GetSelected and sidebarId == self.sidebar:GetSelected() then
		return
	end
	self.sidebar:IncrementUnread(sidebarId, allowSelected)
	if not ns.IsSecret(channelId) and type(channelId) == "string" and channelId ~= "" then
		self.unreadByChannel = self.unreadByChannel or {}
		self.unreadByChannel[sidebarId] = self.unreadByChannel[sidebarId] or {}
		self.unreadByChannel[sidebarId][channelId] = (self.unreadByChannel[sidebarId][channelId] or 0) + 1
		if isMention then
			self.mentionUnreadByChannel = self.mentionUnreadByChannel or {}
			self.mentionUnreadByChannel[sidebarId] = self.mentionUnreadByChannel[sidebarId] or {}
			self.mentionUnreadByChannel[sidebarId][channelId] = true
		end
	end
	if isMention and self.sidebar.SetMentionUnread then
		self.sidebar:SetMentionUnread(sidebarId, true)
	end
end

function ns:GetVisibleChannelsForView(viewId)
	local visible = {}
	local targetView = viewId or self.selectedView or "HOME"
	if targetView == "HOME" then
		local activeChannels = self:GetActiveHomeChannelIds()
		for _, ch in ipairs(activeChannels) do
			visible[ch] = true
		end
	elseif targetView == "GUILD" then
		visible.GUILD = true
	elseif targetView == "PARTY_RAID" then
		visible.PARTY = true
		visible.RAID = true
	elseif targetView == "SAY_YELL" then
		visible.SAY = true
		visible.YELL = true
	elseif type(targetView) == "string" and string.sub(targetView, 1, 6) == "GROUP:" then
		local grp = self:GetCustomGroup(targetView)
		if grp and type(grp.channels) == "table" then
			for ch, enabled in pairs(grp.channels) do
				if enabled then
					visible[ch] = true
				end
			end
		end
	elseif type(targetView) == "string" and targetView ~= "" then
		visible[targetView] = true
	end
	return visible
end

function ns:ClearUnreadsForChannels(visibleChannels, activeViewId)
	if not self.sidebar or type(visibleChannels) ~= "table" then
		return
	end
	self.unreadByChannel = self.unreadByChannel or {}
	self.mentionUnreadByChannel = self.mentionUnreadByChannel or {}
	if activeViewId then
		self.unreadByChannel[activeViewId] = nil
		self.mentionUnreadByChannel[activeViewId] = nil
		if self.sidebar.SetMentionUnread then
			self.sidebar:SetMentionUnread(activeViewId, false)
		end
	end
	local unreadCounts = self.sidebar.unreadCounts
	if type(unreadCounts) ~= "table" then
		return
	end

	local toUpdate = {}
	if activeViewId and type(unreadCounts[activeViewId]) == "number" and unreadCounts[activeViewId] > 0 then
		toUpdate[activeViewId] = 0
	end
	for sidebarId, count in pairs(unreadCounts) do
		if type(count) == "number" and count > 0 and sidebarId ~= activeViewId then
			local byChan = self.unreadByChannel[sidebarId]
			local mentionByChan = self.mentionUnreadByChannel[sidebarId]
			if type(byChan) == "table" and next(byChan) ~= nil then
				local removedAny = false
				local remaining = 0
				for ch, chCount in pairs(byChan) do
					if visibleChannels[ch] or (visibleChannels["WORLD"] == true and type(ch) == "string" and string.sub(ch, 1, 6) == "WORLD:") then
						byChan[ch] = nil
						if type(mentionByChan) == "table" then
							mentionByChan[ch] = nil
						end
						removedAny = true
					elseif type(chCount) == "number" and chCount > 0 then
						remaining = remaining + chCount
					end
				end
				if removedAny then
					if remaining <= 0 then
						self.unreadByChannel[sidebarId] = nil
						self.mentionUnreadByChannel[sidebarId] = nil
						if self.sidebar.SetMentionUnread then
							self.sidebar:SetMentionUnread(sidebarId, false)
						end
						toUpdate[sidebarId] = 0
					else
						if type(mentionByChan) ~= "table" or next(mentionByChan) == nil then
							self.mentionUnreadByChannel[sidebarId] = nil
							if self.sidebar.SetMentionUnread then
								self.sidebar:SetMentionUnread(sidebarId, false)
							end
						end
						toUpdate[sidebarId] = remaining
					end
				end
			else
				local covered = false
				if sidebarId == "GUILD" and visibleChannels.GUILD == true then
					covered = true
				elseif sidebarId == "PARTY_RAID" and visibleChannels.PARTY == true and visibleChannels.RAID == true then
					covered = true
				elseif sidebarId == "SAY_YELL" and visibleChannels.SAY == true and visibleChannels.YELL == true then
					covered = true
				elseif type(sidebarId) == "string" and string.sub(sidebarId, 1, 7) == "CUSTOM:" and visibleChannels[sidebarId] == true then
					covered = true
				elseif type(sidebarId) == "string" and string.sub(sidebarId, 1, 6) == "WORLD:" and (visibleChannels[sidebarId] == true or visibleChannels["WORLD"] == true) then
					covered = true
				elseif type(sidebarId) == "string" and string.sub(sidebarId, 1, 6) == "GROUP:" then
					local grp = self:GetCustomGroup(sidebarId)
					if grp and type(grp.channels) == "table" then
						local hasAny = false
						local allVisible = true
						for ch, enabled in pairs(grp.channels) do
							if enabled then
								hasAny = true
								local isCovered = visibleChannels[ch] == true
									or (visibleChannels["WORLD"] == true and type(ch) == "string" and string.sub(ch, 1, 6) == "WORLD:")
								if not isCovered then
									allVisible = false
									break
								end
							end
						end
						if hasAny and allVisible then
							covered = true
						end
					end
				end
				if covered then
					self.unreadByChannel[sidebarId] = nil
					self.mentionUnreadByChannel[sidebarId] = nil
					if self.sidebar.SetMentionUnread then
						self.sidebar:SetMentionUnread(sidebarId, false)
					end
					toUpdate[sidebarId] = 0
				end
			end
		end
	end

	for sidebarId, newCount in pairs(toUpdate) do
		if newCount <= 0 then
			self.sidebar:ClearUnread(sidebarId)
		else
			self.sidebar:SetUnreadCount(sidebarId, newCount)
		end
	end
end

function ns:ClearUnreadsForView(viewId)
	local targetView = viewId or self.selectedView or "HOME"
	self:ClearUnreadsForChannels(self:GetVisibleChannelsForView(targetView), targetView)
end

function ns:IncrementGroupUnreads(route, isAlreadyVisible, isMention)
	if isAlreadyVisible or not self.sidebar or not route or route.direction == "OUT" or route.isGuildSystemNotice then
		return
	end
	local allowSelected = (self.worldDrawerOpen == true)
	for _, grp in ipairs(self:GetCustomGroups()) do
		if grp and grp.id and type(grp.channels) == "table" then
			local matchesWorld = (route.worldChannelId ~= nil and grp.channels[route.worldChannelId] == true)
			if grp.channels[route.channelId] == true or matchesWorld then
				if (self.selectedView ~= grp.id) or self.worldDrawerOpen then
					local breakdownKey = matchesWorld and route.worldChannelId or route.channelId
					self:RecordSidebarUnread(grp.id, breakdownKey, allowSelected, isMention)
				end
			end
		end
	end
end

function ns:SplitBGWhispersToIndividualDMs()
	local bgEntries = self.history and self.history:Get("WHISPER:SECRET") or {}
	local bgVolatile = self.volatileSecretHistory and self.volatileSecretHistory["WHISPER:SECRET"] or nil
	local hasHistory = (#bgEntries > 0)
	local hasVolatile = (type(bgVolatile) == "table" and #bgVolatile > 0)
	if not hasHistory and not hasVolatile then
		return false
	end

	local splitDMs = {}
	local remainingEntries = {}
	local movedAny = false

	local function ensureSplitInfo(targetId, authorName, ts, isIncoming)
		local info = splitDMs[targetId]
		if not info then
			info = {
				displayName = authorName,
				lastTs = (type(ts) == "number") and ts or 0,
				inCount = 0,
			}
			splitDMs[targetId] = info
		elseif type(ts) == "number" and ts > info.lastTs then
			info.lastTs = ts
		end
		if isIncoming then
			info.inCount = info.inCount + 1
		end
	end

	if hasHistory then
		for _, e in ipairs(bgEntries) do
			if type(e) == "table" and not ns.IsSecret(e.author) and type(e.author) == "string" and e.author ~= "" then
				local targetId = "WHISPER:" .. e.author
				self.history:Add(targetId, e)
				local isIncoming = (e.event ~= "CHAT_MSG_WHISPER_INFORM")
				ensureSplitInfo(targetId, e.author, e.ts, isIncoming)
				movedAny = true
			else
				table.insert(remainingEntries, e)
			end
		end
		if movedAny then
			self.history:Clear("WHISPER:SECRET")
			for _, rem in ipairs(remainingEntries) do
				self.history:Add("WHISPER:SECRET", rem)
			end
		end
	end

	local remainingVolatile = {}
	if hasVolatile then
		local maxItems = (self.history and self.history.GetMaxPerChannel and self.history:GetMaxPerChannel()) or 50
		for _, v in ipairs(bgVolatile) do
			if type(v) == "table" and not ns.IsSecret(v.author) and type(v.author) == "string" and v.author ~= "" then
				local targetId = "WHISPER:" .. v.author
				self.volatileSecretHistory[targetId] = self.volatileSecretHistory[targetId] or {}
				table.insert(self.volatileSecretHistory[targetId], v)
				while #self.volatileSecretHistory[targetId] > maxItems do
					table.remove(self.volatileSecretHistory[targetId], 1)
				end
				ensureSplitInfo(targetId, v.author, v.ts, true)
				movedAny = true
			else
				table.insert(remainingVolatile, v)
			end
		end
		self.volatileSecretHistory["WHISPER:SECRET"] = (#remainingVolatile > 0) and remainingVolatile or nil
	end

	if not movedAny then
		return false
	end

	local bgUnread = (self.sidebar and self.sidebar.unreadCounts and self.sidebar.unreadCounts["WHISPER:SECRET"]) or 0
	local latestTargetId = nil
	local latestTs = -1
	for targetId, info in pairs(splitDMs) do
		if info.lastTs >= latestTs then
			latestTs = info.lastTs
			latestTargetId = targetId
		end
		if self.sidebar and self.sidebar.EnsureDM then
			self.sidebar:EnsureDM(targetId, info.displayName, false, nil, info.lastTs)
		end
		if bgUnread > 0 and self.selectedView ~= "WHISPER:SECRET" and self.selectedView ~= targetId and self.sidebar then
			local addCount = (info.inCount > 0) and info.inCount or 1
			self.sidebar:SetUnreadCount(targetId, (self.sidebar.unreadCounts[targetId] or 0) + addCount)
		end
	end

	local hasLeftover = (#remainingEntries > 0) or (#remainingVolatile > 0)
	if not hasLeftover and self.sidebar then
		self.sidebar:RemoveDM("WHISPER:SECRET")
		if self.selectedView == "WHISPER:SECRET" then
			self:SelectChannel(latestTargetId or "HOME")
			return true
		end
	elseif self.selectedView == "WHISPER:SECRET" then
		self:RenderActiveView()
	end
	if self.selectedView and splitDMs[self.selectedView] then
		self:RenderActiveView()
	end
	return true
end

local function normalizeClubEpochToSeconds(epoch)
	if ns.IsSecret(epoch) or type(epoch) ~= "number" then
		return nil
	end
	if epoch > 1e12 then
		return math.floor(epoch / 1000000)
	elseif epoch > 1e10 then
		return math.floor(epoch / 1000)
	end
	return math.floor(epoch)
end

local function resolveClassFileFromClubAuthor(self, author, cleanAuthor)
	if type(author) ~= "table" or ns.IsSecret(author) then
		return nil
	end
	local classFile = nil
	local classID = author.classID
	if not ns.IsSecret(classID) and type(classID) == "number" then
		if C_CreatureInfo and type(C_CreatureInfo.GetClassInfo) == "function" then
			local okInfo, info = pcall(C_CreatureInfo.GetClassInfo, classID)
			if okInfo and type(info) == "table" and not ns.IsSecret(info)
				and not ns.IsSecret(info.classFile) and type(info.classFile) == "string" and info.classFile ~= ""
			then
				classFile = info.classFile
			end
		end
		if not classFile and type(GetClassInfo) == "function" then
			local okCls, _, file = pcall(GetClassInfo, classID)
			if okCls and not ns.IsSecret(file) and type(file) == "string" and file ~= "" then
				classFile = file
			end
		end
	end
	if not classFile and type(self.ResolvePlayerClass) == "function" then
		local safeGuid = (not ns.IsSecret(author.guid) and type(author.guid) == "string" and author.guid ~= "") and author.guid or nil
		classFile = self:ResolvePlayerClass(safeGuid, cleanAuthor)
	end
	if classFile and cleanAuthor and cleanAuthor ~= "" and type(self.RecordPlayerClass) == "function" then
		self:RecordPlayerClass(cleanAuthor, classFile)
	end
	return classFile
end

local function getGuildClubStreams()
	if not C_Club or type(C_Club.GetGuildClubId) ~= "function" or type(C_Club.GetStreams) ~= "function" then
		return nil, nil
	end
	local okClub, clubId = pcall(C_Club.GetGuildClubId)
	if not okClub or ns.IsSecret(clubId) or (type(clubId) ~= "string" and type(clubId) ~= "number") or clubId == "" then
		return nil, nil
	end
	local okStreams, streams = pcall(C_Club.GetStreams, clubId)
	if not okStreams or ns.IsSecret(streams) or type(streams) ~= "table" then
		return clubId, nil
	end
	local streamMap = {}
	local guildType = Enum and Enum.ClubStreamType and Enum.ClubStreamType.Guild
	local officerType = Enum and Enum.ClubStreamType and Enum.ClubStreamType.Officer
	for idx, stream in ipairs(streams) do
		if type(stream) == "table" and not ns.IsSecret(stream) and not ns.IsSecret(stream.streamId)
			and (type(stream.streamId) == "string" or type(stream.streamId) == "number")
			and stream.streamId ~= ""
		then
			local st = not ns.IsSecret(stream.streamType) and stream.streamType or nil
			if (guildType ~= nil and st == guildType) or st == "Guild" or (guildType == nil and st == nil and idx == 1) then
				streamMap[stream.streamId] = "CHAT_MSG_GUILD"
			elseif (officerType ~= nil and st == officerType) or st == "Officer" then
				streamMap[stream.streamId] = "CHAT_MSG_OFFICER"
			end
		end
	end
	if next(streamMap) == nil then
		return clubId, nil
	end
	return clubId, streamMap
end

local function normalizeAuthorShortName(author)
	if ns.IsSecret(author) or type(author) ~= "string" or author == "" then
		return ""
	end
	local short = string.match(author, "^([^%-]+)") or author
	return string.lower(short)
end

local function getServerToLocalClockOffset()
	if type(GetServerTime) == "function" and type(time) == "function" then
		local okSrv, srvNow = pcall(GetServerTime)
		local okLoc, locNow = pcall(time)
		if okSrv and okLoc
			and not ns.IsSecret(srvNow) and not ns.IsSecret(locNow)
			and type(srvNow) == "number" and type(locNow) == "number"
		then
			return locNow - srvNow
		end
	end
	return 0
end

function ns:RecordGuildClubGapWindow(startTs, endTs)
	if ns.IsSecret(startTs) or ns.IsSecret(endTs) or type(startTs) ~= "number" or type(endTs) ~= "number" then
		return
	end
	if endTs < startTs then
		startTs, endTs = endTs, startTs
	end
	self.guildClubGapWindows = self.guildClubGapWindows or {}
	table.insert(self.guildClubGapWindows, { startTs = startTs, endTs = endTs })
	while #self.guildClubGapWindows > 20 do
		table.remove(self.guildClubGapWindows, 1)
	end
end

function ns:IsTimestampInGuildClubBackfillWindow(ts)
	if ns.IsSecret(ts) or type(ts) ~= "number" then
		return false
	end
	if type(self.guildClubSessionStartTs) ~= "number" then
		return true
	end
	if ts <= (self.guildClubSessionStartTs + 5) then
		return true
	end
	if type(self.guildClubGapWindows) == "table" then
		for i = 1, #self.guildClubGapWindows do
			local w = self.guildClubGapWindows[i]
			if type(w) == "table" and ts >= w.startTs and ts <= w.endTs then
				return true
			end
		end
	end
	return false
end

local function readClubStreamMessages(self, clubId, streamId, eventName, playerRealm, msgColor, seenCandidateKeys, candidates, serverToLocalOffset)
	if type(C_Club.GetMessageRanges) ~= "function" or type(C_Club.GetMessagesInRange) ~= "function" then
		return
	end
	local okRanges, ranges = pcall(C_Club.GetMessageRanges, clubId, streamId)
	if not okRanges or ns.IsSecret(ranges) or type(ranges) ~= "table" or #ranges == 0 then
		return
	end
	local offset = (type(serverToLocalOffset) == "number") and serverToLocalOffset or 0
	for _, r in ipairs(ranges) do
		if type(r) == "table" and not ns.IsSecret(r)
			and r.oldestMessageId ~= nil and not ns.IsSecret(r.oldestMessageId)
			and r.newestMessageId ~= nil and not ns.IsSecret(r.newestMessageId)
		then
			local okMsgs, messages = pcall(C_Club.GetMessagesInRange, clubId, streamId, r.oldestMessageId, r.newestMessageId)
			if okMsgs and not ns.IsSecret(messages) and type(messages) == "table" then
				for _, msg in ipairs(messages) do
					if type(msg) == "table" and not ns.IsSecret(msg)
						and not ns.IsSecret(msg.destroyed) and msg.destroyed ~= true
						and not ns.IsSecret(msg.content) and type(msg.content) == "string" and msg.content ~= ""
						and type(msg.messageId) == "table" and not ns.IsSecret(msg.messageId)
						and not ns.IsSecret(msg.messageId.epoch)
					then
						local ts = normalizeClubEpochToSeconds(msg.messageId.epoch)
						local authorInvalid = ns.IsSecret(msg.author)
						if not authorInvalid and type(msg.author) == "table" and ns.IsSecret(msg.author.name) then
							authorInvalid = true
						end
						if ts ~= nil and not authorInvalid then
							ts = ts + offset
							local pos = (not ns.IsSecret(msg.messageId.position) and type(msg.messageId.position) == "number")
								and msg.messageId.position or 0
							local clubMsgKey = tostring(clubId) .. ":" .. tostring(streamId) .. ":" .. tostring(msg.messageId.epoch) .. ":" .. tostring(pos)
							if not seenCandidateKeys[clubMsgKey] then
								seenCandidateKeys[clubMsgKey] = true
								local rawAuthor = (type(msg.author) == "table" and type(msg.author.name) == "string" and msg.author.name ~= "")
									and msg.author.name or nil
								local cleanAuthor = rawAuthor and stripPlayerRealm(rawAuthor, playerRealm) or nil
								local classFile = resolveClassFileFromClubAuthor(self, msg.author, cleanAuthor)
								table.insert(candidates, {
									ts = ts,
									seq = #candidates + 1,
									author = cleanAuthor,
									text = msg.content,
									event = eventName,
									color = msgColor,
									channelId = "GUILD",
									classFile = classFile,
									clubMsgKey = clubMsgKey,
									isClubKString = true,
								})
							end
						end
					end
				end
			end
		end
	end
end

function ns:ReadFreshGuildClubEntries(maxItems, targetStreamId)
	if self:IsChatMessagingLockdown() or not C_Club
		or type(C_Club.GetMessageRanges) ~= "function"
		or type(C_Club.GetMessagesInRange) ~= "function"
	then
		return {}
	end
	local clubId, streamMap = getGuildClubStreams()
	if not clubId or type(streamMap) ~= "table" then
		return {}
	end

	local playerRealm = self.router and self.router.playerRealm or ""
	local serverToLocalOffset = getServerToLocalClockOffset()
	local candidates = {}
	local seenCandidateKeys = {}

	for streamId, eventName in pairs(streamMap) do
		if targetStreamId == nil or streamId == targetStreamId then
			local msgColor = self:GetChatColor(eventName)
			readClubStreamMessages(self, clubId, streamId, eventName, playerRealm, msgColor, seenCandidateKeys, candidates, serverToLocalOffset)
		end
	end

	if #candidates == 0 then
		return {}
	end

	table.sort(candidates, function(a, b)
		if a.ts ~= b.ts then
			return a.ts < b.ts
		end
		return a.seq < b.seq
	end)

	local limit = (type(maxItems) == "number" and maxItems >= 1) and maxItems
		or ((self.history and self.history.GetMaxPerChannel and self.history:GetMaxPerChannel()) or 50)
	if #candidates > limit then
		local trimmed = {}
		for i = #candidates - limit + 1, #candidates do
			table.insert(trimmed, candidates[i])
		end
		return trimmed
	end
	return candidates
end

function ns:MergeWithVolatileClubHistory(entries, channelIds, limit)
	if type(channelIds) ~= "table" or self:IsChatMessagingLockdown() then
		return entries
	end
	local includesGuild = false
	for _, ch in ipairs(channelIds) do
		if ch == "GUILD" then
			includesGuild = true
			break
		end
	end
	if not includesGuild then
		return entries
	end

	local clubItems = self:ReadFreshGuildClubEntries(limit)
	if #clubItems == 0 then
		self.lastRenderedVolatileClubMeta = nil
		return entries
	end

	local liveBuckets = {}
	local combined = {}
	local baseSeq = 0
	if type(entries) == "table" then
		for i = 1, #entries do
			local e = entries[i]
			if e then
				baseSeq = baseSeq + 1
				local eTs = (type(e.ts) == "number") and e.ts or 0
				table.insert(combined, {
					ts = eTs,
					kindOrder = 0,
					seq = baseSeq,
					record = e,
				})
				if e.event == "CHAT_MSG_GUILD" or e.event == "CHAT_MSG_OFFICER" then
					local authKey = normalizeAuthorShortName(e.author)
					liveBuckets[e.event] = liveBuckets[e.event] or {}
					liveBuckets[e.event][authKey] = liveBuckets[e.event][authKey] or {}
					table.insert(liveBuckets[e.event][authKey], {
						ts = eTs,
						matched = false,
					})
				end
			end
		end
	end

	local addedVolatile = 0
	for i = 1, #clubItems do
		local c = clubItems[i]
		local cTs = (type(c.ts) == "number") and c.ts or 0
		local skip = not self:IsTimestampInGuildClubBackfillWindow(cTs)
		if not skip then
			local authKey = normalizeAuthorShortName(c.author)
			local bucket = c.event and liveBuckets[c.event] and liveBuckets[c.event][authKey]
			if bucket then
				local bestIdx = nil
				local bestDiff = 16
				for idx = 1, #bucket do
					local item = bucket[idx]
					if not item.matched then
						local diff = math.abs(cTs - item.ts)
						if diff <= 15 and diff < bestDiff then
							bestDiff = diff
							bestIdx = idx
						end
					end
				end
				if bestIdx then
					bucket[bestIdx].matched = true
					skip = true
				end
			end
		end
		if not skip then
			addedVolatile = addedVolatile + 1
			table.insert(combined, {
				ts = cTs,
				kindOrder = 1,
				seq = i,
				record = c,
			})
		end
	end

	if addedVolatile == 0 then
		self.lastRenderedVolatileClubMeta = nil
		return entries
	end

	table.sort(combined, function(a, b)
		if a.ts ~= b.ts then
			return a.ts < b.ts
		end
		if a.kindOrder ~= b.kindOrder then
			return a.kindOrder < b.kindOrder
		end
		return a.seq < b.seq
	end)

	local maxItems = (type(limit) == "number" and limit >= 1) and limit or 50
	local startIdx = 1
	if #combined > maxItems then
		startIdx = #combined - maxItems + 1
	end
	local out = {}
	local meta = {}
	for i = startIdx, #combined do
		local item = combined[i]
		table.insert(out, item.record)
		if item.kindOrder == 1 then
			table.insert(meta, {
				event = item.record.event,
				authKey = normalizeAuthorShortName(item.record.author),
				ts = item.ts,
			})
		end
	end
	self.lastRenderedVolatileClubMeta = (#meta > 0) and meta or nil
	return out
end

function ns:HasVolatileClubMatch(entry, windowSec)
	if type(self.lastRenderedVolatileClubMeta) ~= "table" or type(entry) ~= "table" then
		return false
	end
	if ns.IsSecret(entry.event) or ns.IsSecret(entry.author) or ns.IsSecret(entry.ts) then
		return false
	end
	local win = (type(windowSec) == "number" and windowSec >= 0) and windowSec or 15
	local evKey = type(entry.event) == "string" and entry.event or ""
	local authKey = normalizeAuthorShortName(entry.author)
	local entryTs = type(entry.ts) == "number" and entry.ts or 0
	for i = 1, #self.lastRenderedVolatileClubMeta do
		local m = self.lastRenderedVolatileClubMeta[i]
		if type(m) == "table" and m.event == evKey and m.authKey == authKey then
			if math.abs(entryTs - (m.ts or 0)) <= win then
				return true
			end
		end
	end
	return false
end

function ns:IngestGuildClubStream(clubId, streamId, eventName, reason)
	if self:IsChatMessagingLockdown() then
		return 0
	end
	if not self.history or not C_Club
		or type(C_Club.GetMessageRanges) ~= "function"
		or type(C_Club.GetMessagesInRange) ~= "function"
	then
		return 0
	end
	if ns.IsSecret(clubId) or ns.IsSecret(streamId) then
		return 0
	end

	local maxPerChannel = (self.history.GetMaxPerChannel and self.history:GetMaxPerChannel()) or 50
	local candidates = self:ReadFreshGuildClubEntries(maxPerChannel, streamId)
	if #candidates == 0 then
		return 0
	end

	local clearedVolatile = false
	if type(self.volatileSecretHistory) == "table" and self.volatileSecretHistory["GUILD"] ~= nil then
		self.volatileSecretHistory["GUILD"] = nil
		clearedVolatile = true
	end

	local existingEntries = self.history:Get("GUILD")
	local prevLatestTs = 0
	local liveItems = {}
	if type(existingEntries) == "table" then
		for i = 1, #existingEntries do
			local rec = existingEntries[i]
			if type(rec) == "table" then
				local recTs = type(rec.ts) == "number" and rec.ts or 0
				if recTs > prevLatestTs then
					prevLatestTs = recTs
				end
				if rec.event == eventName then
					table.insert(liveItems, {
						ts = recTs,
						authKey = normalizeAuthorShortName(rec.author),
						matched = false,
					})
				end
			end
		end
	end

	local streamKey = tostring(streamId)
	self.volatileClubLatestTs = self.volatileClubLatestTs or {}
	local prevStreamLatestTs = self.volatileClubLatestTs[streamKey] or 0
	local maxCandidateTs = prevStreamLatestTs
	local unmatchedCount = 0
	local newestUnmatchedTs = nil
	local hasNewerThanStream = false

	for i = 1, #candidates do
		local c = candidates[i]
		if self:IsTimestampInGuildClubBackfillWindow(c.ts) then
			if c.ts > maxCandidateTs then
				maxCandidateTs = c.ts
			end
			local cAuthKey = normalizeAuthorShortName(c.author)
			local bestIdx = nil
			local bestDiff = 16
			for idx = 1, #liveItems do
				local item = liveItems[idx]
				if not item.matched and item.authKey == cAuthKey then
					local diff = math.abs(c.ts - item.ts)
					if diff <= 15 and diff < bestDiff then
						bestDiff = diff
						bestIdx = idx
					end
				end
			end
			if bestIdx then
				liveItems[bestIdx].matched = true
			else
				unmatchedCount = unmatchedCount + 1
				if newestUnmatchedTs == nil or c.ts > newestUnmatchedTs then
					newestUnmatchedTs = c.ts
				end
				if c.ts > prevStreamLatestTs then
					hasNewerThanStream = true
				end
			end
		end
	end
	self.volatileClubLatestTs[streamKey] = maxCandidateTs

	local includeInHome = false
	if self.router then
		local homeChans = self.router.GetHomeChannels and self.router:GetHomeChannels()
		local isExcluded = self.router.IsChannelExcluded and self.router:IsChannelExcluded("GUILD")
		if type(homeChans) == "table" and homeChans.GUILD == true and not isExcluded then
			includeInHome = true
		end
	end
	local route = {
		channelId = "GUILD",
		sidebarId = "GUILD",
		includeInHome = includeInHome,
	}
	local matchesView = (self.IsViewShowingRoute and self:IsViewShowingRoute(self.selectedView or "HOME", route)) and true or false
	local isVisibleInMain = (not self.worldDrawerOpen) and (not self.combatDrawerOpen) and matchesView
	if isVisibleInMain then
		if (#candidates > 0 or clearedVolatile) and self.RenderActiveView then
			self:RenderActiveView()
		end
		if reason == "HISTORY_RECEIVED" and C_Timer and C_Timer.After and not self.pendingClubRenderRefresh then
			self.pendingClubRenderRefresh = true
			C_Timer.After(0.15, function()
				ns.pendingClubRenderRefresh = nil
				if not ns:IsChatMessagingLockdown() and ns.RenderActiveView then
					local curInclude = false
					if ns.router then
						local hChans = ns.router.GetHomeChannels and ns.router:GetHomeChannels()
						local exc = ns.router.IsChannelExcluded and ns.router:IsChannelExcluded("GUILD")
						if type(hChans) == "table" and hChans.GUILD == true and not exc then
							curInclude = true
						end
					end
					local curRoute = {
						channelId = "GUILD",
						sidebarId = "GUILD",
						includeInHome = curInclude,
					}
					if ns.IsViewShowingRoute and ns:IsViewShowingRoute(ns.selectedView or "HOME", curRoute)
						and not ns.worldDrawerOpen and not ns.combatDrawerOpen
					then
						ns:RenderActiveView()
					end
				end
			end)
		end
	elseif hasNewerThanStream and newestUnmatchedTs and newestUnmatchedTs > prevLatestTs and prevLatestTs > 0 then
		if self.sidebar then
			local allowSelected = (self.worldDrawerOpen == true)
			self:RecordSidebarUnread("GUILD", "GUILD", allowSelected)
			if route.includeInHome and self.IsGroupCollapsed and self:IsGroupCollapsed("HOME")
				and ((self.selectedView ~= "HOME") or self.worldDrawerOpen)
			then
				self:RecordSidebarUnread("HOME", "GUILD", allowSelected)
			end
		end
		if self.IncrementGroupUnreads then
			self:IncrementGroupUnreads(route, false)
		end
	end

	return unmatchedCount
end

function ns:RequestGuildClubBackfill(reason)
	if self:IsChatMessagingLockdown() then
		return
	end
	if not C_Club then
		return
	end
	local clubId, streamMap = getGuildClubStreams()
	if not clubId or type(streamMap) ~= "table" then
		return
	end
	self.guildClubBackfillThrottle = self.guildClubBackfillThrottle or {}
	local now = (type(GetTime) == "function" and GetTime()) or (type(time) == "function" and time()) or 0
	for streamId, eventName in pairs(streamMap) do
		local hasRanges = false
		if type(C_Club.GetMessageRanges) == "function" then
			local okRanges, ranges = pcall(C_Club.GetMessageRanges, clubId, streamId)
			if okRanges and not ns.IsSecret(ranges) and type(ranges) == "table" and #ranges > 0 then
				hasRanges = true
			end
		end
		if hasRanges then
			self:IngestGuildClubStream(clubId, streamId, eventName, reason)
		elseif type(C_Club.RequestMoreMessagesBefore) == "function" then
			local throttleKey = tostring(clubId) .. ":" .. tostring(streamId)
			local lastReq = self.guildClubBackfillThrottle[throttleKey] or 0
			if (now - lastReq) >= 2 then
				self.guildClubBackfillThrottle[throttleKey] = now
				local okReq, alreadyHas = pcall(C_Club.RequestMoreMessagesBefore, clubId, streamId)
				if okReq and not ns.IsSecret(alreadyHas) and alreadyHas == true then
					self:IngestGuildClubStream(clubId, streamId, eventName, reason)
				end
			end
		end
	end
end

function ns:GetDMUnreadCount(channelId)
	if ns.IsSecret(channelId) or type(channelId) ~= "string" then
		return 0
	end
	local unread = self.db and self.db.profile and self.db.profile.unreadDMs
	if type(unread) == "table" and type(unread[channelId]) == "number" and unread[channelId] > 0 then
		return math.floor(unread[channelId])
	end
	return 0
end

function ns:SetDMUnreadCount(channelId, count)
	if not self.db or not self.db.profile or ns.IsSecret(channelId) or type(channelId) ~= "string" or channelId == "" then
		return
	end
	self.db.profile.unreadDMs = self.db.profile.unreadDMs or {}
	local num = (type(count) == "number" and count > 0) and math.floor(count) or 0
	if num > 0 then
		self.db.profile.unreadDMs[channelId] = num
	else
		self.db.profile.unreadDMs[channelId] = nil
	end
end

function ns:IsDMPinned(channelId)
	if ns.IsSecret(channelId) or type(channelId) ~= "string" then
		return false
	end
	local pinned = self.db and self.db.profile and self.db.profile.pinnedDMs
	return type(pinned) == "table" and pinned[channelId] == true
end

function ns:SetDMPinned(channelId, pinned)
	if not self.db or not self.db.profile or ns.IsSecret(channelId) or type(channelId) ~= "string" or channelId == "" then
		return false
	end
	self.db.profile.pinnedDMs = self.db.profile.pinnedDMs or {}
	if pinned then
		self.db.profile.pinnedDMs[channelId] = true
	else
		self.db.profile.pinnedDMs[channelId] = nil
	end
	if self.sidebar and self.sidebar.Refresh then
		self.sidebar:Refresh()
	end
	return true
end

function ns:IgnoreDMPlayer(channelId)
	if ns.IsSecret(channelId) or type(channelId) ~= "string" then
		return false
	end
	if string.sub(channelId, 1, 8) == "WHISPER:" then
		local dm = self.sidebar and self.sidebar:GetDMInfo(channelId) or nil
		local targetName = (dm and dm.displayName) or string.sub(channelId, 9)
		if type(targetName) == "string" and targetName ~= "" and not (InCombatLockdown and InCombatLockdown()) then
			if C_FriendList and C_FriendList.AddIgnore then
				pcall(C_FriendList.AddIgnore, targetName)
			elseif AddIgnore then
				pcall(AddIgnore, targetName)
			end
		end
	end
	self:DismissDM(channelId)
	return true
end

function ns:UpdateCollapsedUnreadIndicator()
	if not ns.UI.MainFrame or not ns.UI.MainFrame.SetSidebarUnreadDMCount then
		return
	end
	local total = self.sidebar and self.sidebar.GetTotalUnreadDMs and self.sidebar:GetTotalUnreadDMs() or 0
	ns.UI.MainFrame:SetSidebarUnreadDMCount(total)
end

function ns:BuildDMContextMenuItems(channelId)
	if not self.sidebar or ns.IsSecret(channelId) or type(channelId) ~= "string" then
		return {}
	end
	local dm = self.sidebar:GetDMInfo(channelId)
	if not dm then
		return {}
	end
	local displayName = dm.displayName or channelId
	local unread = self.sidebar.unreadCounts and self.sidebar.unreadCounts[channelId] or 0
	local isPinned = self:IsDMPinned(channelId)

	local items = {
		{ text = "@ " .. displayName .. (dm.isBNet and " (BN)" or ""), isTitle = true },
	}
	if unread > 0 then
		table.insert(items, {
			text = "Mark as Read",
			onClick = function()
				self.sidebar:ClearUnread(channelId)
			end,
		})
	else
		table.insert(items, {
			text = "Mark as Unread",
			onClick = function()
				self.sidebar:SetUnreadCount(channelId, 1)
			end,
		})
	end
	table.insert(items, {
		text = "Pin in Direct Messages",
		checked = isPinned,
		onClick = function()
			self:SetDMPinned(channelId, not self:IsDMPinned(channelId))
		end,
	})
	table.insert(items, { isSeparator = true })
	table.insert(items, {
		text = "Dismiss Conversation",
		onClick = function()
			self:DismissDM(channelId)
		end,
	})
	if not dm.isBNet and string.sub(channelId, 1, 8) == "WHISPER:" and channelId ~= "WHISPER:SECRET" then
		table.insert(items, { isSeparator = true })
		table.insert(items, {
			text = "Ignore " .. displayName,
			onClick = function()
				self:IgnoreDMPlayer(channelId)
			end,
		})
	end
	return items
end

function ns:HydrateDMsFromHistory()
	if not self.history or not self.sidebar then
		return
	end
	if self.ConsolidateDuplicateWhisperDMs then
		self:ConsolidateDuplicateWhisperDMs()
	end
	local timeout = self:GetDMAutoDismissSeconds()
	local now = time and time() or 0
	local channels = self.history:GetChannels()
	for _, channelId in ipairs(channels) do
		local isWhisper = string.sub(channelId, 1, 8) == "WHISPER:"
		local isBNet = string.sub(channelId, 1, 3) == "BN:"
		if isWhisper or isBNet then
			local rows = self.history:Get(channelId)
			local last = rows[#rows]
			local savedUnread = self:GetDMUnreadCount(channelId)
			local pinned = self:IsDMPinned(channelId)
			if last and (savedUnread > 0 or pinned or timeout <= 0 or (now - (last.ts or 0)) < timeout) then
				local displayName
				if isBNet then
					local bnetID = last.bnetID or tonumber(string.sub(channelId, 4))
					displayName = self:ResolveBNetName(bnetID, last.author)
					self.sidebar:EnsureDM(channelId, displayName, true, bnetID, last.ts)
				else
					displayName = last.author or string.sub(channelId, 9)
					self.sidebar:EnsureDM(channelId, displayName, false, nil, last.ts)
				end
				if savedUnread > 0 then
					self.sidebar:SetUnreadCount(channelId, savedUnread)
				end
			end
		end
	end
	self:UpdateCollapsedUnreadIndicator()
end

function ns:InitializeDB()
	OysterChatDB = copyDefaults(OysterChatDB, DEFAULT_DB)
	self.db = OysterChatDB

	local mode = self.db.profile.sidebarMode
	if mode ~= "expanded" and mode ~= "collapsed" and mode ~= "compact" then
		mode = self.db.profile.sidebarCollapsed and "collapsed" or "expanded"
		self.db.profile.sidebarMode = mode
	end
	self.db.profile.sidebarCollapsed = (mode == "collapsed")

	if not self.db.profile.mentionsInitialized then
		if #self.db.profile.mentions == 0 and UnitName then
			local playerName = UnitName("player")
			if not ns.IsSecret(playerName) and type(playerName) == "string" and playerName ~= "" then
				table.insert(self.db.profile.mentions, playerName)
			end
		end
		self.db.profile.mentionsInitialized = true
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
	if self.history.PurgeClubEntries then
		self.history:PurgeClubEntries("GUILD")
	end
	self.router = ns.Router.New({
		homeChannels = self.db.profile.homeChannels,
		excluded = self.db.profile.excludedChannels,
		autoIncludeCustomInHome = self.db.profile.autoIncludeCustomChannelsInHome,
		customChannelHome = self.db.profile.customChannelHome,
		guildNotificationsInGuildChat = self.db.profile.guildNotificationsInGuildChat,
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
	if ns.Reactions and C_ChatInfo and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function" then
		pcall(C_ChatInfo.RegisterAddonMessagePrefix, ns.Reactions.PREFIX)
	elseif ns.Reactions and type(RegisterAddonMessagePrefix) == "function" then
		pcall(RegisterAddonMessagePrefix, ns.Reactions.PREFIX)
	end
end

function ns:InitializeUI()
	if self.uiInitialized then
		return
	end
	if not self.db then
		self:InitializeDB()
	end
	self.uiInitialized = true
	self.guildClubSessionStartTs = (type(time) == "function" and time()) or nil
	self.guildClubGapWindows = self.guildClubGapWindows or {}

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
	self:SetSidebarMode(self:GetSidebarMode())
	self.messagePane:SetKeywordWatchEnabled(self:IsKeywordWatchEnabled())
	self:RefreshJoinedChannels()
	self:RefreshGuildRosterCache()
	self:HydrateDMsFromHistory()
	self:SelectChannel("HOME")
	if self.inputBar and self.inputBar.ClearFocus then
		self.inputBar:ClearFocus()
	end

	if self.history and ns.UI.UtilityFrame then
		ns.UI.UtilityFrame:RenderHistory(self.history:Get("UTILITY"), ns.FormatEntry)
	end
	self:ApplyUtilityWindowMode()

	if ns.Config and ns.Config.Init then
		ns.Config:Init(self)
	end
	if ns.UI.MinimapButton and ns.UI.MinimapButton.Create then
		self.minimapButton = ns.UI.MinimapButton:Create(self)
	end
	self:HookDefaultChatOutput()
	self:HookCombatLogOutput()
	self:HookSystemQueryTriggers()
	self:ApplyDefaultChatSuppression()
end

function ns:HandleDefaultChatAddMessage(text, r, g, b, id)
	if self.forwardingDefaultChat then
		return
	end
	local isSilentSlash = self.inputBar and self.inputBar.executingSilentSlash == true
	local safeId = (not ns.IsSecret(id)) and id or nil
	if safeId ~= nil and not isSilentSlash then
		return
	end

	if ns.IsSecret(text) then
		local color = {
			r = (not ns.IsSecret(r) and type(r) == "number") and r or 1,
			g = (not ns.IsSecret(g) and type(g) == "number") and g or 1,
			b = (not ns.IsSecret(b) and type(b) == "number") and b or 1,
		}
		local now = time and time() or 0
		local formatted = ns.FormatEntry({
			ts = now,
			author = nil,
			text = text,
			event = "ADDON_OUTPUT",
			color = color,
		}) or text
		self:AddVolatileSecretMessage("UTILITY", now, formatted, color)
		self.forwardingDefaultChat = true
		if ns.UI.UtilityFrame then
			ns.UI.UtilityFrame:AddMessage(formatted, color.r, color.g, color.b)
		end
		if self.messagePane then
			if self.worldDrawerOpen then
				self.messagePane:AddWorldMessage(formatted, color.r, color.g, color.b)
			elseif not self.combatDrawerOpen then
				self.messagePane:AddMessage(formatted, color.r, color.g, color.b)
			end
		end
		self.forwardingDefaultChat = false
		return
	end

	if type(text) ~= "string" or text == "" then
		return
	end

	local color = {
		r = (not ns.IsSecret(r) and type(r) == "number") and r or 1,
		g = (not ns.IsSecret(g) and type(g) == "number") and g or 1,
		b = (not ns.IsSecret(b) and type(b) == "number") and b or 1,
	}

	self.forwardingDefaultChat = true
	local entry = {
		ts = time and time() or 0,
		author = nil,
		text = text,
		event = "ADDON_OUTPUT",
		color = color,
	}
	if self.history then
		self.history:Add("UTILITY", entry)
	end
	local formatted = ns.FormatEntry(entry)
	if formatted then
		if ns.UI.UtilityFrame then
			ns.UI.UtilityFrame:AddMessage(formatted, color.r, color.g, color.b)
		end
		if self.messagePane then
			if self.worldDrawerOpen then
				self.displayedWorldAddonOutputs = self.displayedWorldAddonOutputs or {}
				table.insert(self.displayedWorldAddonOutputs, entry)
				while #self.displayedWorldAddonOutputs > 50 do
					table.remove(self.displayedWorldAddonOutputs, 1)
				end
				self.messagePane:AddWorldMessage(formatted, color.r, color.g, color.b)
			elseif not self.combatDrawerOpen then
				local shownFromHistory = (not self:IsSplitUtilityWindow())
					and (self.selectedView == "UTILITY" or (self.selectedView == "HOME" and self:IsUtilityIncludedInHome()))
				if not shownFromHistory then
					self.displayedMainAddonOutputs = self.displayedMainAddonOutputs or {}
					table.insert(self.displayedMainAddonOutputs, entry)
					while #self.displayedMainAddonOutputs > 50 do
						table.remove(self.displayedMainAddonOutputs, 1)
					end
				end
				self.messagePane:AddMessage(formatted, color.r, color.g, color.b)
			end
		end
	end
	self.forwardingDefaultChat = false
end

function ns:HookDefaultChatOutput()
	if self.defaultChatHooked or not hooksecurefunc then
		return
	end
	local primary = DEFAULT_CHAT_FRAME or ChatFrame1
	if primary and type(primary.AddMessage) == "function" then
		self.defaultChatHooked = true
		hooksecurefunc(primary, "AddMessage", function(_, text, r, g, b, id)
			self:HandleDefaultChatAddMessage(text, r, g, b, id)
		end)
	end
end

local function escapeLuaPattern(str)
	return (string.gsub(str, "([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
end

local function normalizeCombatLine(txt)
	local s = txt
	s = string.gsub(s, "|H[^|]*|h(.-)|h", "%1")
	s = string.gsub(s, "|c%x%x%x%x%x%x%x%x", "")
	s = string.gsub(s, "|cn[^:]+:", "")
	s = string.gsub(s, "|r", "")
	s = string.gsub(s, "|T[^|]*|t", "")
	s = string.gsub(s, "|A[^|]*|a", "")
	s = string.gsub(s, "^%s+", "")
	s = string.gsub(s, "^%[?%d%d?:%d%d:?%d?%d?%.?%d*%]?%s*", "")
	s = string.gsub(s, "%s+", " ")
	s = string.gsub(s, "^%s*(.-)%s*$", "%1")
	return string.lower(s)
end

local function getNormalizedPlayerName()
	if type(UnitName) ~= "function" then
		return nil
	end
	local ok, raw = pcall(UnitName, "player")
	if not ok or ns.IsSecret(raw) or type(raw) ~= "string" or raw == "" then
		return nil
	end
	local short = string.match(raw, "^([^%-]+)") or raw
	short = string.gsub(short, "^%s*(.-)%s*$", "%1")
	if #short < 2 then
		return nil
	end
	return escapeLuaPattern(string.lower(short))
end

local TO_ME_SELF_PATTERNS = {
	"you die",
	"you suffer",
	"you are afflicted",
	"you take",
	"you took",
	"you are healed",
	"you gain",
	"you fade",
	"you lose",
	"you lost",
	"you fall",
	"you fell",
	"you drown",
	"you dodge",
	"you parry",
	"you parried",
	"you block",
	"you absorb",
	"you resist",
}

local TO_ME_NAME_VERBS = {
	"dies", "died",
	"suffers", "suffered",
	"takes", "took",
	"is afflicted",
	"is healed",
	"gains", "gained",
	"loses", "lost",
	"fades",
	"dodges", "dodged",
	"parries", "parried",
	"blocks", "blocked",
}

local MY_ACTIONS_EXCLUDE_YOU = {
	"^you suffer",
	"^you take",
	"^you took",
	"^you die",
	"^you are afflicted",
	"^you are healed",
	"^you fade",
	"^you lose",
	"^you lost",
	"^you fall",
	"^you fell",
	"^you drown",
}

local MY_ACTIONS_EXCLUDE_NAME_VERBS = {
	"suffers", "suffered",
	"takes", "took",
	"dies", "died",
	"is afflicted",
	"is healed",
	"fades",
	"loses", "lost",
}

local function matchesCombatFilter(entry, mode)
	if mode == "ALL" or mode == nil then
		return true
	end
	if type(entry) ~= "table" then
		return false
	end
	if entry.isDeathMarker then
		return true
	end
	if entry.filterTag ~= nil then
		return entry.filterTag == mode
	end
	local txt = entry.text
	if entry.isSecretLine or ns.IsSecret(txt) or type(txt) ~= "string" then
		return false
	end
	local lower = normalizeCombatLine(txt)
	local pname = getNormalizedPlayerName()
	if mode == "TO_ME" then
		for _, pat in ipairs(TO_ME_SELF_PATTERNS) do
			if string.find(lower, pat, 1, true) then
				return true
			end
		end
		if string.find(lower, " you[%p%s]")
			or string.find(lower, " you$")
			or string.find(lower, " your ", 1, true)
			or string.find(lower, " your[%p]")
		then
			return true
		end
		if pname then
			if string.find(lower, " " .. pname .. "[%p%s]")
				or string.find(lower, " " .. pname .. "$")
				or string.find(lower, " " .. pname .. "'s ", 1, true)
			then
				return true
			end
			for _, verb in ipairs(TO_ME_NAME_VERBS) do
				if string.find(lower, "^" .. pname .. " " .. verb) then
					return true
				end
			end
		end
		return false
	elseif mode == "MY_ACTIONS" then
		for _, pat in ipairs(MY_ACTIONS_EXCLUDE_YOU) do
			if string.find(lower, pat) then
				return false
			end
		end
		if pname then
			for _, verb in ipairs(MY_ACTIONS_EXCLUDE_NAME_VERBS) do
				if string.find(lower, "^" .. pname .. " " .. verb) then
					return false
				end
			end
		end
		if string.find(lower, "^your ")
			or string.find(lower, "^you ")
			or (pname and (string.find(lower, "^" .. pname .. "'s ") or string.find(lower, "^" .. pname .. " ")))
		then
			return true
		end
		return false
	end
	return true
end

function ns:GetFilteredCombatLogEntries(mode)
	local all = self.combatLogEntries or {}
	local active = mode or self.combatFilterMode or "ALL"
	if active == "ALL" then
		return all
	end
	if active == "DEATHS" then
		local included = {}
		for i = 1, #all do
			local e = all[i]
			if e and e.isDeathMarker then
				local startIdx = math.max(1, i - 12)
				for j = startIdx, i do
					included[j] = true
				end
			end
		end
		local out = {}
		for i = 1, #all do
			if included[i] then
				table.insert(out, all[i])
			end
		end
		return out
	end
	local out = {}
	for i = 1, #all do
		local e = all[i]
		if matchesCombatFilter(e, active) then
			table.insert(out, e)
		end
	end
	return out
end

local function findMatchingCombatPeer(entries, peerSource, text, isSecret, now)
	if type(entries) ~= "table" or #entries == 0 then
		return nil
	end
	local minIdx = math.max(1, #entries - 7)
	for i = #entries, minIdx, -1 do
		local e = entries[i]
		if e and e.source == peerSource and not e.dedupedByPeer then
			if isSecret then
				if e.isSecretLine and now ~= 0 and e.gt == now then
					return e
				end
			else
				if not e.isSecretLine and e.text == text
					and (now == 0 or math.abs(now - (e.gt or 0)) < 0.05)
				then
					return e
				end
			end
		end
	end
	return nil
end

local function isUnitColorChannel(v)
	return not ns.IsSecret(v) and type(v) == "number" and v >= 0 and v <= 1
end

local function deepCopyCombatTable(val, depth)
	if (depth or 0) > 8 or ns.IsSecret(val) or type(val) ~= "table" then
		return val
	end
	local copy = {}
	for k, v in pairs(val) do
		if not ns.IsSecret(k) then
			copy[k] = deepCopyCombatTable(v, (depth or 0) + 1)
		end
	end
	return copy
end

local function mergeBooleanMaps(a, b)
	local out = {}
	if type(a) == "table" then
		for k, v in pairs(a) do
			if not ns.IsSecret(k) and not ns.IsSecret(v) then
				out[k] = (v == true)
			end
		end
	end
	if type(b) == "table" then
		for k, v in pairs(b) do
			if not ns.IsSecret(k) and not ns.IsSecret(v) then
				out[k] = (out[k] == true) or (v == true)
			end
		end
	end
	return out
end

local function hasAnyTrueFlag(tbl)
	if type(tbl) ~= "table" then
		return false
	end
	for _, v in pairs(tbl) do
		if not ns.IsSecret(v) and v == true then
			return true
		end
	end
	return false
end

local function getCombatLogCharKey()
	if type(UnitName) ~= "function" then
		return nil
	end
	local okName, name = pcall(UnitName, "player")
	if not okName or ns.IsSecret(name) or type(name) ~= "string" or name == "" then
		return nil
	end
	local realm = ""
	if type(GetRealmName) == "function" then
		local okRealm, rawRealm = pcall(GetRealmName)
		if okRealm and not ns.IsSecret(rawRealm) and type(rawRealm) == "string" then
			realm = rawRealm
		end
	end
	return realm ~= "" and (name .. "-" .. realm) or name
end

local function isFilteredCombatLogStreamEnabled()
	local api = _G and _G.C_CombatLog
	if type(api) ~= "table" or type(api.AreFilteredEventsEnabled) ~= "function" then
		return false
	end
	local okCheck, enabled = pcall(api.AreFilteredEventsEnabled)
	return okCheck and not ns.IsSecret(enabled) and enabled == true
end

local function isCombinedCombatLogFilterActive()
	local root = _G and _G.Blizzard_CombatLog_Filters
	if type(root) ~= "table" or type(root.filters) ~= "table" then
		return false
	end
	local curIdx = (not ns.IsSecret(root.currentFilter) and type(root.currentFilter) == "number") and root.currentFilter or nil
	local active = curIdx and root.filters[curIdx] or nil
	if type(active) ~= "table" or type(active.filters) ~= "table" then
		return false
	end
	local hasSrc, hasDst = false, false
	for i = 1, #active.filters do
		local rule = active.filters[i]
		if type(rule) == "table" then
			if hasAnyTrueFlag(rule.sourceFlags) then
				hasSrc = true
			end
			if hasAnyTrueFlag(rule.destFlags) then
				hasDst = true
			end
		end
	end
	return hasSrc and hasDst
end

local function canAutoProvisionBlizzardCombatFilter(self)
	local api = _G and _G.C_CombatLog
	if type(api) ~= "table" or type(api.SetFilteredEventsEnabled) ~= "function" then
		return false
	end
	local root = _G and _G.Blizzard_CombatLog_Filters
	if type(root) ~= "table" or type(root.filters) ~= "table" or #root.filters ~= 2 then
		return false
	end
	if isCombinedCombatLogFilterActive() then
		return false
	end
	for i = 1, #root.filters do
		local p = root.filters[i]
		if type(p) ~= "table" or type(p.filters) ~= "table" or #p.filters < 2 then
			return false
		end
		if not ns.IsSecret(p.name) and p.name == "OysterChat" then
			return false
		end
	end
	local charKey = getCombatLogCharKey()
	local provisioned = self.db and self.db.profile and self.db.profile.combatLogProvisionedChars
	if charKey and type(provisioned) == "table" and provisioned[charKey] == true then
		return false
	end
	return true
end

function ns:NeedsCombatLogFilterReload()
	return canAutoProvisionBlizzardCombatFilter(self)
end

function ns:MaybeShowCombatLogReloadHint()
	if self.combatLogReloadHintShown or not self:NeedsCombatLogFilterReload() then
		return false
	end
	self.combatLogReloadHintShown = true
	self:HandleCombatLogAddMessage(
		"OysterChat: Full combat log filter (your actions + incoming hits) will activate automatically on your next /reload.",
		1.0, 0.82, 0.25, false, "HINT"
	)
	return true
end

function ns:ProvisionCombatLogFilterOnLogout()
	if not canAutoProvisionBlizzardCombatFilter(self) then
		return false
	end
	local root = _G and _G.Blizzard_CombatLog_Filters
	local f1, f2 = root.filters[1], root.filters[2]
	local r1a, r2a = f1.filters[1], f1.filters[2]
	local r1b, r2b = f2.filters[1], f2.filters[2]
	if type(r1a) ~= "table" or type(r2a) ~= "table" or type(r1b) ~= "table" or type(r2b) ~= "table" then
		return false
	end
	local preset = deepCopyCombatTable(f1, 0)
	preset.name = "OysterChat"
	preset.quickButtonName = "OysterChat"
	preset.tooltip = "All combat actions by you and targeting you (OysterChat)."
	preset.hasQuickButton = true
	preset.onQuickBar = true
	preset.filters = {
		{
			sourceFlags = mergeBooleanMaps(r1a.sourceFlags, r1b.sourceFlags),
			eventList = mergeBooleanMaps(r1a.eventList, r1b.eventList),
		},
		{
			destFlags = mergeBooleanMaps(r2a.destFlags, r2b.destFlags),
			eventList = mergeBooleanMaps(r2a.eventList, r2b.eventList),
		},
	}
	local prevFilter = (not ns.IsSecret(root.currentFilter) and type(root.currentFilter) == "number") and root.currentFilter or 1
	table.insert(root.filters, preset)
	root.previousFilter = prevFilter
	root.currentFilter = #root.filters
	local charKey = getCombatLogCharKey()
	if charKey and self.db and self.db.profile then
		self.db.profile.combatLogProvisionedChars = self.db.profile.combatLogProvisionedChars or {}
		self.db.profile.combatLogProvisionedChars[charKey] = true
	end
	return true
end

function ns:EnsureCombatLogEventsEnabled()
	local api = _G and _G.C_CombatLog
	if type(api) ~= "table" or type(api.SetFilteredEventsEnabled) ~= "function" then
		return false
	end
	if isFilteredCombatLogStreamEnabled() then
		return true
	end
	local okSet = pcall(api.SetFilteredEventsEnabled, true)
	return okSet and true or false
end

function ns:HandleCombatLogAddMessage(text, r, g, b, isDeathMarker, source, filterTag)
	if self.forwardingCombatLog or text == nil then
		return
	end
	local isSecret = ns.IsSecret(text)
	if not isSecret and (type(text) ~= "string" or text == "") then
		return
	end
	local rawNow = (type(GetTime) == "function" and GetTime()) or 0
	local now = (not ns.IsSecret(rawNow) and type(rawNow) == "number") and rawNow or 0
	if source == "EVENT" then
		self.combatLogEventActive = true
		self.lastCombatLogEventTime = now
		local peer = findMatchingCombatPeer(self.combatLogEntries, "CHATFRAME2", text, isSecret, now)
		if peer then
			peer.dedupedByPeer = true
			return
		end
	elseif source == "CHATFRAME2" then
		local peer = findMatchingCombatPeer(self.combatLogEntries, "EVENT", text, isSecret, now)
		if peer then
			peer.dedupedByPeer = true
			return
		end
		if isSecret and now ~= 0 and self.lastCombatLogEventTime == now then
			return
		end
	end
	local color = {
		r = (not ns.IsSecret(r) and type(r) == "number") and r or 1,
		g = (not ns.IsSecret(g) and type(g) == "number") and g or 1,
		b = (not ns.IsSecret(b) and type(b) == "number") and b or 1,
	}
	self.forwardingCombatLog = true
	self.combatLogEntries = self.combatLogEntries or {}
	local rec = {
		ts = time and time() or 0,
		gt = now,
		source = source,
		filterTag = filterTag,
		text = text,
		color = color,
		isSecretLine = isSecret and true or nil,
		isDeathMarker = isDeathMarker and true or nil,
	}
	table.insert(self.combatLogEntries, rec)
	while #self.combatLogEntries > 300 do
		table.remove(self.combatLogEntries, 1)
	end
	local activeMode = self.combatFilterMode or "ALL"
	if ns.UI.UtilityFrame then
		if activeMode == "DEATHS" and isDeathMarker and ns.UI.UtilityFrame.RenderCombatHistory then
			ns.UI.UtilityFrame:RenderCombatHistory(self:GetFilteredCombatLogEntries("DEATHS"))
		elseif activeMode == "ALL" or isDeathMarker or (activeMode ~= "DEATHS" and matchesCombatFilter(rec, activeMode)) then
			if ns.UI.UtilityFrame.AddCombatMessage then
				ns.UI.UtilityFrame:AddCombatMessage(text, color.r, color.g, color.b)
			end
		end
	end
	if self.messagePane then
		if activeMode == "DEATHS" and isDeathMarker and self.messagePane.RenderCombatHistory then
			self.messagePane:RenderCombatHistory(self:GetFilteredCombatLogEntries("DEATHS"))
		elseif activeMode == "ALL" or isDeathMarker or (activeMode ~= "DEATHS" and matchesCombatFilter(rec, activeMode)) then
			if self.messagePane.AddCombatMessage then
				self.messagePane:AddCombatMessage(text, color.r, color.g, color.b)
			end
		end
	end
	self.forwardingCombatLog = false
end

function ns:HandleCombatLogMessageEvent(text, arg2, arg3, arg4)
	local r, g, b
	if not ns.IsSecret(arg2) and type(arg2) == "table" then
		r, g, b = arg2.r, arg2.g, arg2.b
	elseif isUnitColorChannel(arg2) and isUnitColorChannel(arg3) and isUnitColorChannel(arg4) then
		r, g, b = arg2, arg3, arg4
	end
	self:HandleCombatLogAddMessage(text, r, g, b, false, "EVENT")
end

local UNIT_COMBAT_DEFENSIVE = {
	DODGE = true,
	PARRY = true,
	BLOCK = true,
	MISS = true,
	RESIST = true,
	ABSORB = true,
	IMMUNE = true,
}

local UNIT_COMBAT_DESCRIPTORS = {
	CRITICAL = " (Critical)",
	GLANCING = " (Glancing)",
	CRUSHING = " (Crushing)",
}

local TARGET_DEFENSIVE_PHRASES = {
	MISS = "Your attack missed ",
	DODGE = "Your attack was dodged by ",
	PARRY = "Your attack was parried by ",
	BLOCK = "Your attack was blocked by ",
	RESIST = "Your attack was resisted by ",
	ABSORB = "Your attack was absorbed by ",
	IMMUNE = "Your attack was immune on ",
}

local function safeFormat(fallback, fmt, ...)
	local ok, res = pcall(string.format, fmt, ...)
	if ok and res ~= nil then
		return res
	end
	return fallback
end

function ns:HandleUnitCombatEvent(unit, action, descriptor, amount, schoolMask)
	if isFilteredCombatLogStreamEnabled() and isCombinedCombatLogFilterActive() then
		return
	end
	local rawNow = (type(GetTime) == "function" and GetTime()) or 0
	local now = (not ns.IsSecret(rawNow) and type(rawNow) == "number") and rawNow or 0
	if self.combatLogEventActive then
		local lastEv = self.lastCombatLogEventTime or 0
		if now == 0 or lastEv == 0 or (now - lastEv) < 2.0 then
			return
		end
	end
	if ns.IsSecret(unit) or (unit ~= "player" and unit ~= "target") then
		return
	end
	if ns.IsSecret(action) or type(action) ~= "string" then
		return
	end
	local suffix = ""
	if not ns.IsSecret(descriptor) and type(descriptor) == "string" then
		suffix = UNIT_COMBAT_DESCRIPTORS[descriptor] or ""
	end
	local amtStr = nil
	local amountSecret = ns.IsSecret(amount)
	if not amountSecret and type(amount) == "number" and amount > 0 then
		amtStr = tostring(amount)
	end
	local secretAmtVal = (amountSecret and (type(amount) == "number" or type(amount) == "string")) and amount or nil
	local amtVal = secretAmtVal or amtStr
	local msg, r, g, b, filterTag
	if unit == "target" then
		if type(UnitIsUnit) == "function" then
			local okSelf, isSelf = pcall(UnitIsUnit, "target", "player")
			if okSelf and not ns.IsSecret(isSelf) and isSelf == true then
				return
			end
		end
		local targetLabel = "Target"
		if type(UnitName) == "function" then
			local okName, rawName = pcall(UnitName, "target")
			if okName and type(rawName) == "string" then
				if ns.IsSecret(rawName) or rawName ~= "" then
					targetLabel = rawName
				end
			end
		end
		if action == "WOUND" then
			filterTag = "MY_ACTIONS"
			if amtVal then
				msg = safeFormat("You hit Target.", "You hit %s for %s damage%s.", targetLabel, amtVal, suffix)
			else
				msg = safeFormat("You hit Target.", "You hit %s%s.", targetLabel, suffix)
			end
			r, g, b = 1.0, 0.90, 0.35
		elseif action == "HEAL" then
			local isFriend = false
			if type(UnitIsFriend) == "function" then
				local okFriend, friendFlag = pcall(UnitIsFriend, "player", "target")
				if okFriend and not ns.IsSecret(friendFlag) and friendFlag == true then
					isFriend = true
				end
			end
			if isFriend then
				filterTag = "MY_ACTIONS"
				if amtVal then
					msg = safeFormat("You heal Target.", "You heal %s for %s%s.", targetLabel, amtVal, suffix)
				else
					msg = safeFormat("You heal Target.", "You heal %s%s.", targetLabel, suffix)
				end
			else
				filterTag = "OTHER"
				if amtVal then
					msg = safeFormat("Target is healed.", "%s is healed for %s%s.", targetLabel, amtVal, suffix)
				else
					msg = safeFormat("Target is healed.", "%s is healed%s.", targetLabel, suffix)
				end
			end
			r, g, b = 0.35, 1.0, 0.45
		elseif UNIT_COMBAT_DEFENSIVE[action] then
			filterTag = "MY_ACTIONS"
			local phrase = TARGET_DEFENSIVE_PHRASES[action] or "Your attack failed on "
			msg = safeFormat("Your attack missed Target.", "%s%s.", phrase, targetLabel)
			r, g, b = 0.85, 0.85, 0.65
		else
			return
		end
	else
		filterTag = "TO_ME"
		if action == "WOUND" then
			if secretAmtVal then
				msg = safeFormat("You take damage.", "You take %s damage%s.", secretAmtVal, suffix)
			elseif amtStr then
				msg = "You take " .. amtStr .. " damage" .. suffix .. "."
			else
				msg = "You take damage" .. suffix .. "."
			end
			r, g, b = 1.0, 0.35, 0.35
		elseif action == "HEAL" then
			if secretAmtVal then
				msg = safeFormat("You are healed.", "You are healed for %s%s.", secretAmtVal, suffix)
			elseif amtStr then
				msg = "You are healed" .. (amtStr and (" for " .. amtStr) or "") .. suffix .. "."
			else
				msg = "You are healed" .. suffix .. "."
			end
			r, g, b = 0.35, 1.0, 0.45
		elseif UNIT_COMBAT_DEFENSIVE[action] then
			msg = "You " .. string.lower(action) .. " an attack."
			r, g, b = 0.85, 0.85, 0.65
		else
			return
		end
	end
	self:HandleCombatLogAddMessage(msg, r, g, b, false, "UNIT_COMBAT", filterTag)
end

function ns:HookCombatLogOutput()
	self:EnsureCombatLogEventsEnabled()
	if self.combatLogHooked or not hooksecurefunc then
		return
	end
	local combatFrame = _G and _G.ChatFrame2
	if combatFrame and type(combatFrame.AddMessage) == "function" then
		self.combatLogHooked = true
		hooksecurefunc(combatFrame, "AddMessage", function(_, text, r, g, b)
			self:HandleCombatLogAddMessage(text, r, g, b, false, "CHATFRAME2")
		end)
	end
end

function ns:ClearCombatLog()
	self.combatLogEntries = {}
	if ns.UI.UtilityFrame and ns.UI.UtilityFrame.ClearCombat then
		ns.UI.UtilityFrame:ClearCombat()
	end
	if self.messagePane and self.messagePane.ClearCombat then
		self.messagePane:ClearCombat()
	end
end

function ns:SelectCombatLogFilter(mode)
	if type(mode) ~= "string" or mode == "" then
		return
	end
	self:EnsureCombatLogEventsEnabled()
	self:MaybeShowCombatLogReloadHint()
	self.combatFilterMode = mode
	local filtered = self:GetFilteredCombatLogEntries(mode)
	if ns.UI.UtilityFrame and ns.UI.UtilityFrame.SetCombatFilterMode then
		ns.UI.UtilityFrame:SetCombatFilterMode(mode)
	end
	if ns.UI.UtilityFrame and ns.UI.UtilityFrame.RenderCombatHistory then
		ns.UI.UtilityFrame:RenderCombatHistory(filtered)
	end
	if self.messagePane then
		if self.messagePane.SetCombatFilterMode then
			self.messagePane:SetCombatFilterMode(mode)
		end
		if self.messagePane.RenderCombatHistory then
			self.messagePane:RenderCombatHistory(filtered)
		end
	end
end

function ns:RecordCombatDeathMarker()
	local tsText = (date and date("%H:%M:%S")) or ""
	local marker = (tsText ~= "") and ("--- You died (" .. tsText .. ") ---") or "--- You died ---"
	self:HandleCombatLogAddMessage(marker, 1.0, 0.25, 0.25, true)
end

local function formatPlayedDuration(totalSeconds)
	local sec = math.max(0, math.floor(totalSeconds))
	local d, h, m, s
	if type(ChatFrame_TimeBreakDown) == "function" then
		local ok, bd, bh, bm, bs = pcall(ChatFrame_TimeBreakDown, sec)
		if ok and type(bd) == "number" and type(bh) == "number" and type(bm) == "number" and type(bs) == "number" then
			d, h, m, s = bd, bh, bm, bs
		end
	end
	if d == nil then
		d = math.floor(sec / 86400)
		h = math.floor((sec % 86400) / 3600)
		m = math.floor((sec % 3600) / 60)
		s = math.floor(sec % 60)
	end
	local fmt = (type(TIME_DAYHOURMINUTESECOND) == "string" and TIME_DAYHOURMINUTESECOND)
		or "%d days, %d hours, %d minutes, %d seconds"
	local okFmt, res = pcall(string.format, fmt, d, h, m, s)
	if okFmt and type(res) == "string" then
		return res
	end
	return string.format("%d days, %d hours, %d minutes, %d seconds", d, h, m, s)
end

function ns:HandleTimePlayedMsg(totalTime, levelTime)
	if ns.IsSecret(totalTime) or ns.IsSecret(levelTime)
		or type(totalTime) ~= "number" or type(levelTime) ~= "number"
	then
		return false
	end
	local totalFmt = (type(TIME_PLAYED_TOTAL) == "string" and TIME_PLAYED_TOTAL) or "Total time played: %s"
	local levelFmt = (type(TIME_PLAYED_LEVEL) == "string" and TIME_PLAYED_LEVEL) or "Time played this level: %s"
	local okT, totalLine = pcall(string.format, totalFmt, formatPlayedDuration(totalTime))
	local okL, levelLine = pcall(string.format, levelFmt, formatPlayedDuration(levelTime))
	local lines = {}
	if okT and type(totalLine) == "string" and totalLine ~= "" then
		table.insert(lines, totalLine)
	end
	if okL and type(levelLine) == "string" and levelLine ~= "" then
		table.insert(lines, levelLine)
	end
	if #lines == 0 then
		return false
	end

	local now = time and time() or 0
	local color = self:GetChatColor("CHAT_MSG_SYSTEM")
	local showUtilityInMain = (not self:IsSplitUtilityWindow())
		and (not self.worldDrawerOpen)
		and (not self.combatDrawerOpen)
		and (self.selectedView == "UTILITY" or (self.selectedView == "HOME" and self:IsUtilityIncludedInHome()))

	for _, lineText in ipairs(lines) do
		local entry = {
			ts = now,
			author = nil,
			text = lineText,
			event = "CHAT_MSG_SYSTEM",
			color = color,
		}
		if self.history then
			self.history:Add("UTILITY", entry)
		end
		local formatted = ns.FormatEntry(entry)
		if formatted and ns.UI.UtilityFrame then
			ns.UI.UtilityFrame:AddMessage(formatted, color.r, color.g, color.b)
		end
		if formatted and self.messagePane then
			if showUtilityInMain then
				self.messagePane:AddMessage(formatted, color.r, color.g, color.b)
			elseif self.worldDrawerOpen then
				self.displayedWorldAddonOutputs = self.displayedWorldAddonOutputs or {}
				table.insert(self.displayedWorldAddonOutputs, entry)
				while #self.displayedWorldAddonOutputs > 50 do
					table.remove(self.displayedWorldAddonOutputs, 1)
				end
				self.messagePane:AddWorldMessage(formatted, color.r, color.g, color.b)
			elseif not self.combatDrawerOpen then
				self.displayedMainAddonOutputs = self.displayedMainAddonOutputs or {}
				table.insert(self.displayedMainAddonOutputs, entry)
				while #self.displayedMainAddonOutputs > 50 do
					table.remove(self.displayedMainAddonOutputs, 1)
				end
				self.messagePane:AddMessage(formatted, color.r, color.g, color.b)
			end
		end
	end
	return true
end

function ns:ArmSystemMirrorWindow(durationSec)
	local now = time and time() or 0
	local dur = (type(durationSec) == "number" and durationSec > 0) and durationSec or 4
	local untilTs = now + dur
	if type(self.expectingSystemMirrorUntil) ~= "number" or untilTs > self.expectingSystemMirrorUntil then
		self.expectingSystemMirrorUntil = untilTs
	end
end

function ns:IsSystemMirrorArmed(now)
	if type(self.expectingSystemMirrorUntil) ~= "number" then
		return false
	end
	local cur = (type(now) == "number") and now or (time and time() or 0)
	return cur <= self.expectingSystemMirrorUntil
end

function ns:HookSystemQueryTriggers()
	if self.systemQueryHooksInstalled or not hooksecurefunc then
		return
	end
	self.systemQueryHooksInstalled = true
	if C_FriendList and type(C_FriendList.SendWho) == "function" then
		hooksecurefunc(C_FriendList, "SendWho", function()
			self:ArmSystemMirrorWindow(4)
		end)
	end
	if type(_G and _G.SendWho) == "function" then
		hooksecurefunc("SendWho", function()
			self:ArmSystemMirrorWindow(4)
		end)
	end
	if type(_G and _G.RequestTimePlayed) == "function" then
		hooksecurefunc("RequestTimePlayed", function()
			self:ArmSystemMirrorWindow(4)
		end)
	end
	if type(_G and _G.RandomRoll) == "function" then
		hooksecurefunc("RandomRoll", function()
			self:ArmSystemMirrorWindow(4)
		end)
	end
end

function ns:HandleChatEvent(event, ...)
	if not self.router then
		return
	end
	local text, playerName, languageName, channelName, _, _, _, channelIndex, channelBaseName, languageID, lineID, guid, bnSenderID = ...
	local unknownLanguage = ns.ResolveUnknownLanguageName(event, languageName, languageID)
	local safeLineID = (not ns.IsSecret(lineID) and type(lineID) == "number") and lineID or nil
	local isCensored = false
	if safeLineID and C_ChatInfo and C_ChatInfo.IsChatLineCensored then
		local okCensored, censoredFlag = pcall(C_ChatInfo.IsChatLineCensored, safeLineID)
		if okCensored and not ns.IsSecret(censoredFlag) and censoredFlag == true then
			isCensored = true
		end
	end
	if not isCensored and not ns.IsSecret(text) and type(text) == "string" then
		if string.find(text, "|Hcensoredmessage:", 1, true) then
			isCensored = true
		end
	end
	local safeBaseName = (not ns.IsSecret(channelBaseName) and type(channelBaseName) == "string" and channelBaseName ~= "") and channelBaseName or nil
	if (event == "CHAT_MSG_BN_WHISPER" or event == "CHAT_MSG_BN_WHISPER_INFORM")
		and ns.IsSecret(bnSenderID)
		and not ns.IsSecret(playerName)
		and type(playerName) == "string"
		and playerName ~= ""
		and self.ResolveBNetTarget
	then
		local resolved = self:ResolveBNetTarget(playerName)
		if resolved and resolved.bnetID ~= nil then
			bnSenderID = resolved.bnetID
		end
	end
	local inLockdown = self:IsChatMessagingLockdown()
	if inLockdown == true then
		self.wasInChatLockdown = true
	end
	local route = self.router:Route(event, {
		text = text,
		author = playerName,
		bnetID = bnSenderID,
		channelName = safeBaseName or channelName,
		inChatLockdown = inLockdown,
		isGuildMemberFn = function(memberName)
			return self:IsGuildMemberName(memberName)
		end,
	})
	if not route then
		return
	end

	-- PvP/BG lockdown: our own BNet send echoes back with a secret recipient.
	-- We know who we just sent to from the OysterChat input bar, so keep it in that DM.
	if route.channelId == "BN:SECRET" and route.direction == "OUT" then
		local pending = self:ConsumePendingBNetOutbound(time())
		if pending and type(pending.channelId) == "string" then
			local pendingId = pending.channelId
			route.channelId = pendingId
			route.sidebarId = pendingId
			route.targets = { pendingId }
			route.isSecretAuthor = false
			route.bnetID = pending.bnetID
			bnSenderID = pending.bnetID
			local dmInfo = self.sidebar and self.sidebar.GetDMInfo and self.sidebar:GetDMInfo(pendingId)
			local knownName = (dmInfo and not ns.IsSecret(dmInfo.displayName) and type(dmInfo.displayName) == "string" and dmInfo.displayName ~= "") and dmInfo.displayName
				or ((not ns.IsSecret(pending.target) and type(pending.target) == "string" and pending.target ~= "") and pending.target or nil)
			route.author = knownName
			playerName = knownName or playerName
		end
	end

	local color = route.isGuildSystemNotice
		and { r = 0.55, g = 0.94, b = 0.55 }
		or self:GetChatColor(event, channelIndex, route.worldCategory)
	local safeIndex = (not ns.IsSecret(channelIndex) and type(channelIndex) == "number" and channelIndex > 0) and channelIndex or nil
	if route.isCustomChannel and route.channelId then
		self.customChannelsOrder = self.customChannelsOrder or {}
		self.customChannelsMap = self.customChannelsMap or {}
		local existingInfo = self.customChannelsMap[route.channelId]
		if not existingInfo then
			table.insert(self.customChannelsOrder, route.channelId)
			self.customChannelsMap[route.channelId] = {
				id = route.channelId,
				index = safeIndex,
				name = route.channelName or string.sub(route.channelId, 8),
				rawName = route.channelName or string.sub(route.channelId, 8),
			}
			if self.sidebar and self.sidebar.Refresh then
				self.sidebar:Refresh()
			end
		elseif safeIndex and existingInfo.index ~= safeIndex then
			existingInfo.index = safeIndex
			if self.sidebar and self.sidebar.Refresh then
				self.sidebar:Refresh()
			end
		end
	end
	local now = time()
	local hasSecret = ns.IsSecret(text) or ns.IsSecret(playerName)

	local displayAuthor = route.author
	local dmWasOffline = false
	if route.kind == "DM" then
		if route.isBNet and route.channelId == "BN:SECRET" and ns.IsSecret(playerName) then
			-- Identity is a secret value: leave displayAuthor nil so the secret |K name token
			-- is rendered by the client (shows the friend's real name) instead of "Battle.net Friend".
			displayAuthor = nil
		elseif route.isBNet then
			displayAuthor = self:ResolveBNetName(bnSenderID, not ns.IsSecret(playerName) and playerName or nil)
		elseif not displayAuthor and not ns.IsSecret(playerName) and type(playerName) == "string" then
			displayAuthor = playerName
		end

		if not route.isStatusReply then
			dmWasOffline = (self.dmOfflineOverrides and self.dmOfflineOverrides[route.channelId] == true)
			self:SetDMOfflineOverride(route.channelId, nil)
			if not route.isBNet and type(displayAuthor) == "string" and displayAuthor ~= "" and self.guildMemberOnline then
				local lowerAuthor = string.lower(displayAuthor)
				if self.guildMemberSet and self.guildMemberSet[lowerAuthor] then
					if self.guildMemberOnline[lowerAuthor] == false then
						dmWasOffline = true
					end
					self.guildMemberOnline[lowerAuthor] = true
				end
			end
		end

		if self.sidebar then
			local dmLabel = displayAuthor
			if route.channelId == "WHISPER:SECRET" then
				dmLabel = "Whispers (BG)"
			elseif route.channelId == "BN:SECRET" and (not dmLabel or route.isSecretAuthor) then
				dmLabel = "BNet (BG)"
			end
			local safeBnId = (not ns.IsSecret(bnSenderID)) and bnSenderID or nil
			self.sidebar:EnsureDM(route.channelId, dmLabel, route.isBNet, safeBnId, now)
			if not route.isBNet and route.channelId ~= "WHISPER:SECRET"
				and type(displayAuthor) == "string" and hasSpace(displayAuthor)
				and self.sidebar.activeDMs
			then
				local targetFolded = foldWhisperKey(displayAuthor)
				if targetFolded then
					local twins = {}
					for cid in pairs(self.sidebar.activeDMs) do
						if cid ~= route.channelId
							and type(cid) == "string"
							and string.sub(cid, 1, 8) == "WHISPER:"
							and cid ~= "WHISPER:SECRET"
							and foldWhisperKey(string.sub(cid, 9)) == targetFolded
						then
							table.insert(twins, cid)
						end
					end
					for _, twinCid in ipairs(twins) do
						self:MergeWhisperDMInto(twinCid, route.channelId, displayAuthor)
					end
				end
			end
		end

		if dmWasOffline then
			self:RefreshDMOnlineStatuses()
		end

		if route.direction == "IN" and not route.isSecretAuthor and not route.isStatusReply then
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
		elseif route.direction == "IN" and route.isSecretAuthor and not route.isStatusReply then
			-- Sender is hidden (BG lockdown). The native reply target is now this hidden sender,
			-- so /r must point at the consolidated secret DM, never a stale pre-BG friend.
			self.lastReply = {
				chatType = "REPLY",
				channelId = route.channelId,
				isBNet = route.isBNet == true,
			}
		end
	elseif route.isGuildSystemNotice then
		displayAuthor = nil
	elseif not ns.IsSecret(playerName) and type(playerName) == "string" and playerName ~= "" then
		displayAuthor = playerName
	end

	if not ns.IsSecret(guid) and type(guid) == "string" and guid ~= "" and type(UnitGUID) == "function" then
		local okPg, playerGuid = pcall(UnitGUID, "player")
		if okPg and not ns.IsSecret(playerGuid) and guid == playerGuid
			and not ns.IsSecret(displayAuthor) and hasSpace(displayAuthor)
		then
			self.cachedLocalPlayerFullName = displayAuthor
		end
	end

	local authorClassFile = nil
	if not route.isGuildSystemNotice and not route.isNpcEmote and event ~= "CHAT_MSG_TEXT_EMOTE" then
		local lookupAuthor = (not ns.IsSecret(displayAuthor) and type(displayAuthor) == "string" and displayAuthor ~= "") and displayAuthor
			or ((not ns.IsSecret(playerName) and type(playerName) == "string" and playerName ~= "") and playerName or nil)
		authorClassFile = self:ResolvePlayerClass(guid, lookupAuthor, bnSenderID)
	end

	if not hasSecret and route.kind ~= "UTILITY" and not route.isBNet and not route.isGuildSystemNotice and not route.isNpcEmote then
		self:RecordRecentSpeaker(displayAuthor)
	end

	if route.kind == "UTILITY" then
		local showUtilityInMain = (not self:IsSplitUtilityWindow())
			and (not self.worldDrawerOpen)
			and (not self.combatDrawerOpen)
			and (self.selectedView == "UTILITY" or (self.selectedView == "HOME" and self:IsUtilityIncludedInHome()))
		if hasSecret then
			local formatted = ns.FormatEntry({
				ts = now,
				author = nil,
				text = text,
				event = event,
				color = color,
			}) or text
			self:AddVolatileSecretMessage("UTILITY", now, formatted, color)
			if ns.UI.UtilityFrame then
				ns.UI.UtilityFrame:AddMessage(formatted, color.r, color.g, color.b)
			end
			if showUtilityInMain and self.messagePane then
				self.messagePane:AddMessage(formatted, color.r, color.g, color.b)
			elseif event == "CHAT_MSG_SYSTEM" and self.messagePane and self:IsSystemMirrorArmed(now) then
				if self.worldDrawerOpen then
					self.messagePane:AddWorldMessage(formatted, color.r, color.g, color.b)
				elseif not self.combatDrawerOpen then
					self.messagePane:AddMessage(formatted, color.r, color.g, color.b)
				end
			end
			return
		end
		local entry = {
			ts = now,
			author = nil,
			text = text,
			event = event,
			color = color,
			lineID = isCensored and safeLineID or nil,
			isCensored = isCensored or nil,
		}
		if self.history then
			self.history:Add("UTILITY", entry)
		end
		local formatted = ns.FormatEntry(entry)
		if formatted and ns.UI.UtilityFrame then
			ns.UI.UtilityFrame:AddMessage(formatted, color.r, color.g, color.b)
		end
		if formatted and showUtilityInMain and self.messagePane then
			self.messagePane:AddMessage(formatted, color.r, color.g, color.b)
		end

		if event == "CHAT_MSG_SYSTEM" and type(text) == "string" then
			local shouldMirror = (ns.Router and ns.Router.IsMainChatSystemNotice and ns.Router.IsMainChatSystemNotice(text, ns.IsSecret))
				or self:IsSystemMirrorArmed(now)
			if formatted and self.messagePane and shouldMirror and not showUtilityInMain then
				if self.worldDrawerOpen then
					self.displayedWorldAddonOutputs = self.displayedWorldAddonOutputs or {}
					table.insert(self.displayedWorldAddonOutputs, entry)
					while #self.displayedWorldAddonOutputs > 50 do
						table.remove(self.displayedWorldAddonOutputs, 1)
					end
					self.messagePane:AddWorldMessage(formatted, color.r, color.g, color.b)
				elseif not self.combatDrawerOpen then
					self.displayedMainAddonOutputs = self.displayedMainAddonOutputs or {}
					table.insert(self.displayedMainAddonOutputs, entry)
					while #self.displayedMainAddonOutputs > 50 do
						table.remove(self.displayedMainAddonOutputs, 1)
					end
					self.messagePane:AddMessage(formatted, color.r, color.g, color.b)
				end
			end
			local realm = self.router and self.router.playerRealm or ""
			local errTarget, errKind = nil, nil
			if ns.Router and ns.Router.ExtractWhisperError then
				errTarget, errKind = ns.Router.ExtractWhisperError(text, realm, ns.IsSecret)
			end
			if errTarget then
				local dmChanId = self:FindExistingDMChannelId(errTarget, false)
				if errKind == "OFFLINE" and dmChanId then
					self:SetDMOfflineOverride(dmChanId, true)
				end
				if dmChanId then
					self:AppendDMSystemMessage(dmChanId, text, { r = 1.0, g = 0.45, b = 0.35 }, now, true, errTarget)
					self:RefreshDMOnlineStatuses()
				end
			else
				local lowerText = string.lower(text)
				local wrongFaction = (_G and not ns.IsSecret(_G.CHAT_WRONG_FACTION) and type(_G.CHAT_WRONG_FACTION) == "string" and text == _G.CHAT_WRONG_FACTION)
				if self.lastWhisperAttempt and self.lastWhisperAttempt.channelId
					and (now - (self.lastWhisperAttempt.ts or 0)) <= 2
					and (wrongFaction or string.find(lowerText, "cannot whisper", 1, true) or string.find(lowerText, "currently ignoring", 1, true))
				then
					self:AppendDMSystemMessage(self.lastWhisperAttempt.channelId, text, { r = 1.0, g = 0.45, b = 0.35 }, now, false)
				elseif ns.Router and ns.Router.ExtractOnlineOfflinePlayer then
					local noticePlayer, noticeStatus = ns.Router.ExtractOnlineOfflinePlayer(text, nil, nil, realm, ns.IsSecret)
					if noticePlayer and noticeStatus then
						local existingDmId = self:FindExistingDMChannelId(noticePlayer, true)
						if existingDmId then
							self:SetDMOfflineOverride(existingDmId, noticeStatus == "OFFLINE" and true or nil)
							local msgColor = (noticeStatus == "OFFLINE")
								and { r = 0.72, g = 0.72, b = 0.76 }
								or { r = 0.55, g = 0.94, b = 0.55 }
							self:AppendDMSystemMessage(existingDmId, text, msgColor, now, false)
							self:RefreshDMOnlineStatuses()
						end
					end
				end
			end
		end
		return
	end

	if route.kind == "WORLD" then
		local showInMainView = (not self.worldDrawerOpen)
			and type(self.selectedView) == "string"
			and (string.sub(self.selectedView, 1, 6) == "GROUP:" or string.sub(self.selectedView, 1, 6) == "WORLD:")
			and self:IsViewShowingRoute(self.selectedView, route)

		if hasSecret then
			local secretAuthor = displayAuthor or (ns.IsSecret(playerName) and playerName or nil)
			local formatted = ns.FormatEntry({
				ts = now,
				author = secretAuthor,
				text = text,
				event = event,
				color = color,
				channelName = route.channelName,
				channelIndex = safeIndex,
				sourceChannel = route.worldCategory,
				classFile = authorClassFile,
			}) or text
			self:AddVolatileSecretMessage("WORLD", now, formatted, color)
			if route.worldChannelId then
				self:AddVolatileSecretMessage(route.worldChannelId, now, formatted, color)
			end
			if self.worldDrawerOpen and self.messagePane and (self.messagePane:GetWorldSearchQuery() == "") then
				self.messagePane:AddWorldMessage(formatted, color.r, color.g, color.b)
			elseif showInMainView and self.messagePane then
				self.messagePane:AddMessage(formatted, color.r, color.g, color.b)
			end
			if not self.worldDrawerOpen and not showInMainView and route.worldChannelId
				and self:IsWorldChannelInAnyVisibleGroup(route.worldChannelId)
			then
				self:RecordSidebarUnread(route.worldChannelId, route.worldChannelId, false)
			end
			self:IncrementGroupUnreads(route, (self.worldDrawerOpen == true) or showInMainView)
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
			classFile = authorClassFile,
			lineID = isCensored and safeLineID or nil,
			isCensored = isCensored or nil,
		}
		if self.history then
			self.history:Add("WORLD", entry)
			if route.worldChannelId then
				self.history:Add(route.worldChannelId, entry)
			end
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
			if showInMainView and self.messagePane then
				local formatted = ns.FormatEntry(entry)
				if formatted then
					self.messagePane:AddMessage(formatted, color.r, color.g, color.b)
				end
			end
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
		if not self.worldDrawerOpen and not showInMainView and route.worldChannelId
			and self:IsWorldChannelInAnyVisibleGroup(route.worldChannelId)
		then
			self:RecordSidebarUnread(route.worldChannelId, route.worldChannelId, false)
		end
		self:IncrementGroupUnreads(route, (self.worldDrawerOpen == true) or showInMainView)
		return
	end

	-- SOCIAL or DM
	local selected = self.selectedView or "HOME"
	local matchesView = self:IsViewShowingRoute(selected, route)
	local isVisibleInMain = (not self.worldDrawerOpen) and matchesView

	if hasSecret then
		local secretAuthor = nil
		if not route.isGuildSystemNotice and event ~= "CHAT_MSG_TEXT_EMOTE" then
			secretAuthor = displayAuthor or (ns.IsSecret(playerName) and playerName or nil)
		end
		local formatted = ns.FormatEntry({
			ts = now,
			author = secretAuthor,
			text = text,
			event = event,
			color = color,
			bnetID = (not ns.IsSecret(bnSenderID)) and bnSenderID or nil,
			channelName = route.channelName,
			channelIndex = safeIndex,
			sourceChannel = route.sourceChannel or route.worldCategory,
			classFile = authorClassFile,
			languageName = unknownLanguage,
		}) or text
		self:AddVolatileSecretMessage(route.channelId, now, formatted, color, (not ns.IsSecret(displayAuthor) and type(displayAuthor) == "string") and displayAuthor or nil)
		if self.messagePane and matchesView then
			self.messagePane:AddMessage(formatted, color.r, color.g, color.b)
		end
		if not isVisibleInMain and route.direction ~= "OUT" and not route.isGuildSystemNotice and self.sidebar then
			local allowSelected = (self.worldDrawerOpen == true)
			self:RecordSidebarUnread(route.sidebarId, route.channelId, allowSelected)
			if route.includeInHome and self:IsGroupCollapsed("HOME") and ((self.selectedView ~= "HOME") or self.worldDrawerOpen) then
				self:RecordSidebarUnread("HOME", route.channelId, allowSelected)
			end
		end
		self:IncrementGroupUnreads(route, isVisibleInMain)
		if route.kind == "DM" and route.direction == "IN" and self.toast and not self:IsBGNativeChatModeActive() then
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

	local entryAuthor = displayAuthor
	local entryText = text
	if route.isNpcEmote then
		entryText = formatMonsterEmoteText(text, displayAuthor)
		entryAuthor = nil
	end

	local isMentionMatch = false
	if route.kind == "SOCIAL"
		and not route.isGuildSystemNotice
		and not route.isNpcEmote
		and event ~= "CHAT_MSG_TEXT_EMOTE"
		and (MENTION_TOAST_CHANNELS[route.channelId] ~= nil or route.isCustomChannel == true)
		and self.keywordMatcher
	then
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
		if not isSelf then
			local highlighted, matched = self.keywordMatcher:HighlightMentions(entryText, self:GetCurrentPlayerMentionNames())
			if matched then
				entryText = highlighted
				isMentionMatch = true
			end
		end
	end

	local rxKey = nil
	if ns.Reactions and not route.isGuildSystemNotice and not route.isStatusReply and not route.isNpcEmote then
		rxKey = ns.Reactions.ComputeMsgKey(event, entryAuthor, entryText, ns.IsSecret)
	end

	local entry = {
		ts = now,
		author = entryAuthor,
		text = entryText,
		event = event,
		color = color,
		bnetID = (not ns.IsSecret(bnSenderID)) and bnSenderID or nil,
		channelId = route.channelId,
		channelName = route.channelName,
		channelIndex = (not ns.IsSecret(channelIndex) and type(channelIndex) == "number") and channelIndex or nil,
		sourceChannel = route.sourceChannel or route.worldCategory,
		classFile = authorClassFile,
		languageName = unknownLanguage,
		lineID = isCensored and safeLineID or nil,
		isCensored = isCensored or nil,
		isMention = isMentionMatch or nil,
		rxKey = rxKey,
	}
	if self.history then
		self.history:Add(route.channelId, entry)
	end

	local replacedVolatile = false
	if route.channelId == "GUILD"
		and (event == "CHAT_MSG_GUILD" or event == "CHAT_MSG_OFFICER")
		and self.HasVolatileClubMatch
		and self:HasVolatileClubMatch(entry, 15)
	then
		replacedVolatile = true
	end

	local formatted = ns.FormatEntry(entry)
	if self.messagePane and matchesView then
		if replacedVolatile and self.RenderActiveView then
			self:RenderActiveView()
		elseif formatted then
			self.messagePane:AddMessage(formatted, color.r, color.g, color.b)
		end
	end
	if not isVisibleInMain and route.direction ~= "OUT" and not route.isGuildSystemNotice and not route.isStatusReply and self.sidebar then
		local allowSelected = (self.worldDrawerOpen == true)
		self:RecordSidebarUnread(route.sidebarId, route.channelId, allowSelected, isMentionMatch)
		if route.includeInHome and self:IsGroupCollapsed("HOME") and ((self.selectedView ~= "HOME") or self.worldDrawerOpen) then
			self:RecordSidebarUnread("HOME", route.channelId, allowSelected, isMentionMatch)
		end
	end
	self:IncrementGroupUnreads(route, isVisibleInMain, isMentionMatch)

	if route.isGuildSystemNotice and route.guildNoticePlayer and route.guildNoticeStatus then
		local existingDmId = self:FindExistingDMChannelId(route.guildNoticePlayer, true)
		if existingDmId then
			self:SetDMOfflineOverride(existingDmId, route.guildNoticeStatus == "OFFLINE" and true or nil)
			if self.guildMemberOnline then
				self.guildMemberOnline[string.lower(route.guildNoticePlayer)] = (route.guildNoticeStatus ~= "OFFLINE")
			end
			local msgColor = (route.guildNoticeStatus == "OFFLINE")
				and { r = 0.72, g = 0.72, b = 0.76 }
				or { r = 0.55, g = 0.94, b = 0.55 }
			self:AppendDMSystemMessage(existingDmId, text, msgColor, now, false)
			self:RefreshDMOnlineStatuses()
		end
	end

	-- Floating Toasts for incoming DMs and off-channel nickname mentions
	if route.kind == "DM" and route.direction == "IN" and not route.isStatusReply and self.toast and not self:IsBGNativeChatModeActive() then
		local toastTitle = route.isBNet
			and ("Battle.net - " .. (displayAuthor or "Friend"))
			or ("Whisper from " .. (displayAuthor or "Player"))
		self.toast:ShowToast({
			channelId = route.channelId,
			title = toastTitle,
			body = text,
			color = color,
		})
	elseif isMentionMatch and not isVisibleInMain then
		local chanLabel = getMentionChannelLabel(event, route)
		local toastTarget = self:ResolveCollapsedGroupForSidebarId(route.sidebarId) or route.sidebarId
		if self.toast then
			self.toast:ShowToast({
				channelId = toastTarget,
				title = "Mention in " .. chanLabel .. " - " .. (displayAuthor or "Player"),
				body = text,
				color = { r = 1.0, g = 0.35, b = 0.25 },
			})
		end
		self:PlayMentionSound()
	end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("UPDATE_CHAT_WINDOWS")
eventFrame:RegisterEvent("UPDATE_FLOATING_CHAT_WINDOWS")
eventFrame:RegisterEvent("GUILD_ROSTER_UPDATE")
eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
eventFrame:RegisterEvent("FRIENDLIST_UPDATE")
eventFrame:RegisterEvent("BN_FRIEND_INFO_CHANGED")
eventFrame:RegisterEvent("BN_FRIEND_ACCOUNT_ONLINE")
eventFrame:RegisterEvent("BN_FRIEND_ACCOUNT_OFFLINE")
eventFrame:RegisterEvent("CHANNEL_UI_UPDATE")
eventFrame:RegisterEvent("CHAT_MSG_CHANNEL_NOTICE")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
pcall(eventFrame.RegisterEvent, eventFrame, "ADDON_RESTRICTION_STATE_CHANGED")
pcall(eventFrame.RegisterEvent, eventFrame, "PLAYER_DEAD")
pcall(eventFrame.RegisterEvent, eventFrame, "WHO_LIST_UPDATE")
pcall(eventFrame.RegisterEvent, eventFrame, "TIME_PLAYED_MSG")
pcall(eventFrame.RegisterEvent, eventFrame, "COMBAT_LOG_MESSAGE")
pcall(eventFrame.RegisterEvent, eventFrame, "UNIT_COMBAT")
pcall(eventFrame.RegisterEvent, eventFrame, "UPDATE_BINDINGS")
pcall(eventFrame.RegisterEvent, eventFrame, "PLAYER_LOGOUT")
pcall(eventFrame.RegisterEvent, eventFrame, "INITIAL_CLUBS_LOADED")
pcall(eventFrame.RegisterEvent, eventFrame, "CLUB_STREAMS_LOADED")
pcall(eventFrame.RegisterEvent, eventFrame, "CLUB_MESSAGE_HISTORY_RECEIVED")
pcall(eventFrame.RegisterEvent, eventFrame, "CHAT_MSG_ADDON")
pcall(eventFrame.RegisterEvent, eventFrame, "BN_CHAT_MSG_ADDON")
pcall(eventFrame.RegisterEvent, eventFrame, "LANGUAGE_LIST_CHANGED")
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
		local isInitialLogin, isReloadingUi = ...
		local nowTs = (type(time) == "function" and time()) or 0
		if isInitialLogin == true or isReloadingUi == true or not ns.guildClubSessionInitialized then
			ns.guildClubSessionInitialized = true
			ns.guildClubSessionStartTs = nowTs
		elseif ns.RecordGuildClubGapWindow then
			ns:RecordGuildClubGapWindow(nowTs - 20, nowTs + 5)
		end
		ns.combatLogEventActive = false
		ns.lastCombatLogEventTime = 0
		ns:EnsureCombatLogEventsEnabled()
		ns:ApplyDefaultChatSuppression()
		ns:RefreshChatLockdownState()
		if ns.uiInitialized then
			ns:SetSidebarMode(ns:GetSidebarMode())
		end
		if ns.inputBar and ns.inputBar.ClearFocus then
			ns.inputBar:ClearFocus()
		end
		if IsInGuild and IsInGuild() then
			local reqRoster = (C_GuildInfo and C_GuildInfo.GuildRoster) or GuildRoster
			if reqRoster then
				pcall(reqRoster)
			end
			ns:RefreshGuildRosterCache()
		end
		ns:RefreshGroupRosterCache()
		ns:RefreshJoinedChannels()
		ns:ScheduleChannelOrganize(1.5)
		if C_Timer and C_Timer.After then
			C_Timer.After(0, function()
				if ns.uiInitialized then
					ns:SetSidebarMode(ns:GetSidebarMode())
				end
				if ns.inputBar and ns.inputBar.ClearFocus then
					ns.inputBar:ClearFocus()
				end
			end)
			C_Timer.After(0.25, function()
				ns:EnsureCombatLogEventsEnabled()
				ns:ApplyDefaultChatSuppression()
				ns:RefreshJoinedChannels()
				ns:RefreshChatLockdownState()
			end)
			C_Timer.After(1.5, function()
				if ns.RequestGuildClubBackfill then
					ns:RequestGuildClubBackfill("LOGIN")
				end
			end)
		end
	elseif event == "INITIAL_CLUBS_LOADED" then
		if ns.RequestGuildClubBackfill then
			ns:RequestGuildClubBackfill("INITIAL_CLUBS_LOADED")
		end
	elseif event == "CLUB_STREAMS_LOADED" then
		local loadedClubId = ...
		if not ns.IsSecret(loadedClubId) and C_Club and type(C_Club.GetGuildClubId) == "function" then
			local okClub, guildClubId = pcall(C_Club.GetGuildClubId)
			if okClub and not ns.IsSecret(guildClubId) and loadedClubId == guildClubId and ns.RequestGuildClubBackfill then
				ns:RequestGuildClubBackfill("CLUB_STREAMS_LOADED")
			end
		end
	elseif event == "CLUB_MESSAGE_HISTORY_RECEIVED" then
		local evClubId, evStreamId = ...
		if not ns.IsSecret(evClubId) and not ns.IsSecret(evStreamId) then
			local guildClubId, streamMap = getGuildClubStreams()
			if guildClubId and evClubId == guildClubId and type(streamMap) == "table" and streamMap[evStreamId] then
				ns:IngestGuildClubStream(evClubId, evStreamId, streamMap[evStreamId], "HISTORY_RECEIVED")
			end
		end
	elseif event == "ZONE_CHANGED_NEW_AREA" or event == "ADDON_RESTRICTION_STATE_CHANGED" then
		if event == "ZONE_CHANGED_NEW_AREA" then
			ns.combatLogEventActive = false
			ns.lastCombatLogEventTime = 0
			ns:EnsureCombatLogEventsEnabled()
		end
		ns:RefreshChatLockdownState()
	elseif event == "PLAYER_DEAD" then
		ns:RecordCombatDeathMarker()
	elseif event == "PLAYER_LOGOUT" then
		ns:ProvisionCombatLogFilterOnLogout()
	elseif event == "COMBAT_LOG_MESSAGE" then
		ns:HandleCombatLogMessageEvent(...)
	elseif event == "UNIT_COMBAT" then
		ns:HandleUnitCombatEvent(...)
	elseif event == "WHO_LIST_UPDATE" then
		ns:ArmSystemMirrorWindow(4)
	elseif event == "CHAT_MSG_ADDON" then
		ns:HandleAddonMessage(...)
	elseif event == "BN_CHAT_MSG_ADDON" then
		ns:HandleBNAddonMessage(...)
	elseif event == "TIME_PLAYED_MSG" then
		ns:ArmSystemMirrorWindow(4)
		ns:HandleTimePlayedMsg(...)
	elseif event == "GUILD_ROSTER_UPDATE" then
		ns:RefreshGuildRosterCache()
	elseif event == "GROUP_ROSTER_UPDATE" then
		ns:RefreshGroupRosterCache()
	elseif event == "FRIENDLIST_UPDATE" or event == "BN_FRIEND_INFO_CHANGED" or event == "BN_FRIEND_ACCOUNT_ONLINE" or event == "BN_FRIEND_ACCOUNT_OFFLINE" then
		ns:RefreshDMOnlineStatuses()
	elseif event == "CHANNEL_UI_UPDATE" or event == "CHAT_MSG_CHANNEL_NOTICE" then
		ns:RefreshJoinedChannels()
		ns:ScheduleChannelOrganize(0.6)
	elseif event == "UPDATE_CHAT_WINDOWS" or event == "UPDATE_FLOATING_CHAT_WINDOWS" then
		ns:ApplyDefaultChatSuppression()
	elseif event == "UPDATE_BINDINGS" then
		if ns.inputBar and ns.inputBar.UpdateOpenChatKeyOverrides then
			ns.inputBar:UpdateOpenChatKeyOverrides(true)
		end
	elseif event == "LANGUAGE_LIST_CHANGED" then
		if ns.inputBar and ns.inputBar.UpdatePill then
			ns.inputBar:UpdatePill()
		end
	elseif event == "PLAYER_REGEN_DISABLED" then
		if ns.inputBar then
			ns.inputBar:OnCombatStart()
		end
		ns:RefreshChatLockdownState()
		if ns.toast then
			ns.toast:OnCombatStart()
		end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if ns.inputBar then
			ns.inputBar:OnCombatEnd()
		end
		ns:RefreshChatLockdownState()
		if ns.toast then
			ns.toast:OnCombatEnd()
		end
		if ns.pendingSuppressionSync then
			ns:ApplyDefaultChatSuppression()
		end
		if ns.pendingBGNativeLayoutSync then
			ns:SyncBGNativeChatLayout()
		end
		if ns.pendingChannelOrganize then
			ns.pendingChannelOrganize = false
			ns:ScheduleChannelOrganize(0.2)
		end
		ns:EnsureCombatLogEventsEnabled()
	else
		ns:HandleChatEvent(event, ...)
	end
end)
