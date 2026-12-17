local addonName, ns = ...
ns = ns or {}

local Config = {}
ns.Config = Config

local type = type
local pcall = pcall
local pairs = pairs
local ipairs = ipairs
local tonumber = tonumber
local tostring = tostring
local string_find = string.find
local string_format = string.format
local string_gmatch = string.gmatch
local string_gsub = string.gsub
local string_lower = string.lower
local string_match = string.match
local table_concat = table.concat
local table_insert = table.insert

local COPY_EVENT_TAGS = {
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
}

local COPY_WORLD_TAGS = {
	GENERAL = "[General]",
	TRADE = "[Trade]",
	SERVICES = "[Services]",
	LFG = "[LFG]",
}

local HOME_CHANNEL_OPTIONS = {
	{ key = "GUILD", label = "Guild" },
	{ key = "PARTY", label = "Party" },
	{ key = "RAID", label = "Raid" },
	{ key = "SAY", label = "Say" },
	{ key = "YELL", label = "Yell" },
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

local function printMsg(msg)
	local out = "|cffffcc00[OysterChat]|r " .. tostring(msg)
	if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
		DEFAULT_CHAT_FRAME:AddMessage(out)
	elseif print then
		print(out)
	end
end

local function printOrganizeResult(count, status)
	if status == "combat" then
		printMsg("Cannot reorganize channels during combat or chat restriction; queued for when combat ends.")
	elseif status == "reorganized" then
		printMsg("Reorganized default channels (" .. tostring(count) .. " swap" .. (count == 1 and "" or "s") .. ").")
	elseif status == "ordered" then
		printMsg("Default channels are already in canonical order.")
	elseif status == "unsupported" then
		printMsg("Channel reordering API is unavailable in this client.")
	else
		printMsg("Channel organization skipped.")
	end
end

--- Parse a comma-separated list into trimmed, case-insensitively deduplicated strings.
function Config.ParseCommaList(str, isSecretFn)
	local result = {}
	if checkSecret(isSecretFn, str) or type(str) ~= "string" then
		return result
	end
	local seen = {}
	for part in string_gmatch(str, "([^,]+)") do
		local cleaned = trim(part)
		if cleaned ~= "" then
			local key = string_lower(cleaned)
			if not seen[key] then
				seen[key] = true
				table_insert(result, cleaned)
			end
		end
	end
	return result
end

--- Parse `/oyster <action> [rest]` command arguments safely.
function Config.ParseCommand(msg, isSecretFn)
	if checkSecret(isSecretFn, msg) then
		return { action = "help", rest = "" }
	end
	if type(msg) ~= "string" then
		return { action = "help", rest = "" }
	end
	local trimmed = trim(msg)
	if trimmed == "" then
		return { action = "help", rest = "" }
	end
	local cmd, rest = string_match(trimmed, "^(%S+)%s*(.-)$")
	if not cmd or cmd == "" then
		return { action = "help", rest = "" }
	end
	return {
		action = string_lower(cmd),
		rest = trim(rest or ""),
	}
end

--- Strip WoW color/hyperlink/texture escape sequences while preserving link display text.
function Config.StripWoWEscapes(str, isSecretFn)
	if checkSecret(isSecretFn, str) or type(str) ~= "string" then
		return ""
	end
	local s = str
	s = string_gsub(s, "|H[^|]*|h(.-)|h", "%1")
	s = string_gsub(s, "|c%x%x%x%x%x%x%x%x", "")
	s = string_gsub(s, "|r", "")
	s = string_gsub(s, "|T[^|]*|t", "")
	s = string_gsub(s, "|A[^|]*|a", "")
	s = string_gsub(s, "|n", "\n")
	return s
end

--- Format non-secret history entries into clean plain text suitable for highlighting/copying.
function Config.BuildCopyText(entries, isSecretFn)
	if checkSecret(isSecretFn, entries) or type(entries) ~= "table" then
		return ""
	end
	local lines = {}
	for _, entry in ipairs(entries) do
		if not checkSecret(isSecretFn, entry) and type(entry) == "table" then
			local text = entry.text
			local author = entry.author
			local channelName = entry.channelName
			local sourceChannel = entry.sourceChannel
			if not checkSecret(isSecretFn, text)
				and not checkSecret(isSecretFn, author)
				and not checkSecret(isSecretFn, channelName)
				and not checkSecret(isSecretFn, sourceChannel)
				and type(text) == "string"
			then
				local tsStr = ""
				if type(entry.ts) == "number" and date then
					tsStr = "[" .. date("%H:%M", entry.ts) .. "] "
				end
				local tag = COPY_EVENT_TAGS[entry.event]
				if entry.event == "CHAT_MSG_CHANNEL" then
					tag = COPY_WORLD_TAGS[sourceChannel]
					if not tag then
						tag = (type(channelName) == "string" and channelName ~= "") and ("[" .. channelName .. "]") or "[World]"
					end
				end
				local tagStr = tag and (tag .. " ") or ""
				local cleanText = Config.StripWoWEscapes(text, isSecretFn)
				if entry.event == "CHAT_MSG_TEXT_EMOTE" then
					table_insert(lines, tsStr .. tagStr .. cleanText)
				elseif entry.event == "CHAT_MSG_MONSTER_EMOTE" or entry.event == "CHAT_MSG_RAID_BOSS_EMOTE" then
					local body = cleanText
					if type(author) == "string" and author ~= "" then
						local ok, res = pcall(string_format, cleanText, author)
						if ok and type(res) == "string" then
							body = res
						else
							body = string_gsub(cleanText, "%%s", function()
								return author
							end)
						end
					end
					table_insert(lines, tsStr .. tagStr .. body)
				elseif entry.event == "CHAT_MSG_EMOTE" then
					if type(author) == "string" and author ~= "" then
						table_insert(lines, tsStr .. tagStr .. author .. " " .. cleanText)
					else
						table_insert(lines, tsStr .. tagStr .. cleanText)
					end
				elseif type(author) == "string" and author ~= "" then
					table_insert(lines, tsStr .. tagStr .. author .. ": " .. cleanText)
				else
					table_insert(lines, tsStr .. tagStr .. cleanText)
				end
			end
		end
	end
	return table_concat(lines, "\n")
end

local function createClassicButton(parent, label, width, height, onClick)
	local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
	btn:SetSize(width or 110, height or 22)
	btn:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 12,
		edgeSize = 10,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	btn:SetBackdropColor(0.12, 0.14, 0.18, 0.92)
	btn:SetBackdropBorderColor(0.75, 0.62, 0.30, 0.90)

	local text = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	text:SetPoint("CENTER", 0, 0)
	text:SetText(label)
	text:SetTextColor(0.96, 0.88, 0.62)
	btn.labelText = text

	btn:SetScript("OnClick", onClick)
	btn:SetScript("OnEnter", function(b)
		b:SetBackdropColor(0.20, 0.22, 0.28, 0.96)
	end)
	btn:SetScript("OnLeave", function(b)
		b:SetBackdropColor(0.12, 0.14, 0.18, 0.92)
	end)
	return btn
end

local function createCheckbox(parent, label, onClick)
	local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	cb:SetSize(24, 24)
	local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
	text:SetText(label)
	cb.labelText = text
	cb:SetScript("OnClick", function(btn)
		onClick(btn:GetChecked() and true or false)
	end)
	return cb
end

local function createEditBox(parent, width, height, numeric)
	local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
	box:SetSize(width or 220, height or 22)
	box:SetAutoFocus(false)
	box:SetFontObject(ChatFontNormal)
	if numeric and box.SetNumeric then
		box:SetNumeric(true)
	end
	box:SetTextInsets(6, 6, 2, 2)
	box:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 12,
		edgeSize = 10,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	box:SetBackdropColor(0.03, 0.03, 0.05, 0.95)
	box:SetBackdropBorderColor(0.55, 0.45, 0.22, 0.85)
	box:SetScript("OnEscapePressed", function(b) b:ClearFocus() end)
	return box
end

function Config:HandleKeywordsCommand(rest)
	local addon = self.addon
	if not addon then
		return
	end
	if rest == "" then
		local watchState = (addon.IsKeywordWatchEnabled and addon:IsKeywordWatchEnabled()) and "ON" or "OFF"
		local kws = addon.GetKeywords and addon:GetKeywords() or {}
		local kwStr = (#kws > 0) and table_concat(kws, ", ") or "(none)"
		printMsg("Keyword Watcher: " .. watchState .. " | Keywords: " .. kwStr)
		return
	end

	local lowerRest = string_lower(rest)
	if lowerRest == "on" then
		addon:SetKeywordWatchEnabled(true)
		printMsg("Keyword Watcher enabled.")
		return
	elseif lowerRest == "off" then
		addon:SetKeywordWatchEnabled(false)
		printMsg("Keyword Watcher disabled.")
		return
	elseif lowerRest == "toggle" then
		addon:ToggleKeywordWatch()
		local state = addon:IsKeywordWatchEnabled() and "enabled" or "disabled"
		printMsg("Keyword Watcher " .. state .. ".")
		return
	end

	local subCmd, arg = string_match(rest, "^(%S+)%s+(.-)$")
	local subLower = subCmd and string_lower(subCmd) or ""
	if subLower == "add" and arg and trim(arg) ~= "" then
		local term = trim(arg)
		local current = addon:GetKeywords()
		local exists = false
		for _, kw in ipairs(current) do
			if string_lower(kw) == string_lower(term) then
				exists = true
				break
			end
		end
		if not exists then
			table_insert(current, term)
			addon:SetKeywords(current)
		end
		printMsg("Keywords: " .. table_concat(addon:GetKeywords(), ", "))
		return
	elseif (subLower == "remove" or subLower == "del") and arg and trim(arg) ~= "" then
		local targetLower = string_lower(trim(arg))
		local updated = {}
		for _, kw in ipairs(addon:GetKeywords()) do
			if string_lower(kw) ~= targetLower then
				table_insert(updated, kw)
			end
		end
		addon:SetKeywords(updated)
		local kws = addon:GetKeywords()
		printMsg("Keywords: " .. ((#kws > 0) and table_concat(kws, ", ") or "(none)"))
		return
	end

	local parsed = Config.ParseCommaList(rest, addon.IsSecret)
	addon:SetKeywords(parsed)
	local kws = addon:GetKeywords()
	printMsg("Keywords updated: " .. ((#kws > 0) and table_concat(kws, ", ") or "(none)"))
end

function Config:HandleSlashCommand(msg)
	local addon = self.addon
	if not addon then
		return
	end

	local parsed = Config.ParseCommand(msg, addon.IsSecret)
	local action = parsed.action
	local rest = parsed.rest

	if action == "show" then
		addon:ShowWindows()
		printMsg("Windows shown.")
	elseif action == "hide" then
		addon:HideWindows()
		printMsg("Windows hidden. Type /oyster show to reopen.")
	elseif action == "reset" then
		if InCombatLockdown and InCombatLockdown() then
			printMsg("Cannot reset frame positions during combat.")
			return
		end
		addon:ResetPositions()
		printMsg("Window and toast positions reset to defaults.")
	elseif action == "keywords" then
		self:HandleKeywordsCommand(rest)
	elseif action == "mentions" then
		local arg = trim(rest or "")
		if arg == "" then
			local list = addon.GetMentions and addon:GetMentions() or {}
			printMsg("Mention nicknames: " .. (#list > 0 and table_concat(list, ", ") or "(none; current character name is always matched)"))
		else
			local parsed = Config.ParseCommaList(arg, addon.IsSecret)
			addon:SetMentions(parsed)
			self:RefreshPanel()
			printMsg("Mention nicknames updated: " .. (#parsed > 0 and table_concat(parsed, ", ") or "(none)"))
		end
	elseif action == "defaultchat" then
		local nextSuppress = not addon:IsSuppressDefaultChat()
		addon:SetSuppressDefaultChat(nextSuppress)
		if nextSuppress then
			printMsg("Blizzard default ChatFrame1 suppressed (Edit Mode-safe).")
		else
			printMsg("Blizzard default ChatFrame1 restored.")
		end
	elseif action == "toast" then
		if string_lower(rest) == "unlock" then
			if addon.toast then
				local ok = addon.toast:ToggleAnchor()
				if not ok then
					printMsg("Cannot unlock toast anchor during combat.")
				elseif addon.toast:IsUnlocked() then
					printMsg("Toast anchor unlocked - drag to reposition, or run /oyster toast unlock to lock.")
				else
					printMsg("Toast anchor locked.")
				end
			end
		elseif addon.toast then
			addon.toast:ShowToast({
				channelId = "HOME",
				title = "OysterChat Preview",
				body = "Click this toast when out of combat to jump to the channel and focus input.",
				color = { r = 1, g = 0.84, b = 0.35 },
			})
		end
	elseif action == "channels" then
		if InCombatLockdown and InCombatLockdown() then
			printMsg("Cannot open Blizzard Channels frame during combat.")
			return
		end
		if addon.OpenBlizzardChannelsFrame then
			addon:OpenBlizzardChannelsFrame()
		end
	elseif action == "fixchannels" or action == "sortchannels" then
		if addon.OrganizeDefaultChannels then
			local count, status = addon:OrganizeDefaultChannels(true)
			printOrganizeResult(count, status)
		end
	elseif action == "sidebar" then
		local modeArg = string_lower(rest or "")
		if (modeArg == "compact" or modeArg == "icon" or modeArg == "mini") and addon.SetSidebarMode then
			addon:SetSidebarMode("compact")
			printMsg("Sidebar set to compact icon strip.")
		elseif (modeArg == "expand" or modeArg == "expanded") and addon.SetSidebarMode then
			addon:SetSidebarMode("expanded")
			printMsg("Sidebar expanded.")
		elseif (modeArg == "collapse" or modeArg == "collapsed") and addon.SetSidebarMode then
			addon:SetSidebarMode("collapsed")
			printMsg("Sidebar collapsed.")
		elseif addon.ToggleSidebarCollapsed then
			local collapsed = addon:ToggleSidebarCollapsed()
			printMsg("Sidebar " .. (collapsed and "collapsed." or "expanded."))
		end
	elseif action == "minimap" then
		if addon.SetMinimapButtonShown and addon.IsMinimapButtonShown then
			local shown = addon:SetMinimapButtonShown(not addon:IsMinimapButtonShown())
			self:RefreshPanel()
			if shown then
				printMsg("Minimap button shown.")
			else
				printMsg("Minimap button hidden. Type /oyster minimap to restore.")
			end
		end
	elseif action == "group" or action == "groups" then
		if addon.OpenGroupPopup then
			addon:OpenGroupPopup(nil)
		end
	elseif action == "utilityalpha" then
		local pct = tonumber(rest)
		if pct then
			addon:SetUtilityAlpha(pct / 100)
			self:RefreshPanel()
			printMsg("Loot & System opacity set to " .. tostring(math.floor(math.max(0, math.min(100, pct)) + 0.5)) .. "%.")
		else
			local cur = addon.GetUtilityAlpha and addon:GetUtilityAlpha() or 0.40
			printMsg("Loot & System opacity: " .. tostring(math.floor(cur * 100 + 0.5)) .. "%. Usage: /oyster utilityalpha <0-100>")
		end
	elseif action == "config" or action == "options" then
		if Settings and Settings.OpenToCategory and self.categoryID then
			Settings.OpenToCategory(self.categoryID)
		end
	else
		printMsg("Commands: /oyster show | hide | reset | minimap | keywords [...] | mentions [...] | channels | fixchannels | sidebar | group | utilityalpha <0-100> | defaultchat | toast [unlock] | config")
	end
end

function Config:RegisterSlashCommands(addon)
	self.addon = addon
	SLASH_OYSTERCHAT1 = "/oyster"
	SlashCmdList["OYSTERCHAT"] = function(msg)
		self:HandleSlashCommand(msg)
	end
	SLASH_OYSTERCHATHOME1 = "/h"
	SLASH_OYSTERCHATHOME2 = "/home"
	SlashCmdList["OYSTERCHATHOME"] = function()
		if self.addon and self.addon.SelectChannel then
			self.addon:SelectChannel("HOME")
		end
	end
end

function Config:RefreshPanel()
	local addon = self.addon
	if not addon or not self.panelControls then
		return
	end
	local c = self.panelControls
	local profile = addon.db and addon.db.profile or {}

	if c.homeChecks and profile.homeChannels then
		for key, cb in pairs(c.homeChecks) do
			cb:SetChecked(profile.homeChannels[key] == true)
		end
	end
	if c.suppressCheck then
		c.suppressCheck:SetChecked(addon:IsSuppressDefaultChat())
	end
	if c.watchCheck then
		c.watchCheck:SetChecked(addon:IsKeywordWatchEnabled())
	end
	if c.guildNoticesCheck and addon.IsGuildNotificationsInGuildChat then
		c.guildNoticesCheck:SetChecked(addon:IsGuildNotificationsInGuildChat())
	end
	if c.autoCustomHomeCheck and addon.IsAutoIncludeCustomChannelsInHome then
		c.autoCustomHomeCheck:SetChecked(addon:IsAutoIncludeCustomChannelsInHome())
	end
	if c.minimapCheck and addon.IsMinimapButtonShown then
		c.minimapCheck:SetChecked(addon:IsMinimapButtonShown())
	end
	if c.combatClickCheck and addon.IsAllowCombatInteractions then
		c.combatClickCheck:SetChecked(addon:IsAllowCombatInteractions())
	end
	if c.autoCloseCombatCheck and addon.IsAutoCloseInputOnCombat then
		c.autoCloseCombatCheck:SetChecked(addon:IsAutoCloseInputOnCombat())
	end
	if c.classColorCheck and addon.IsClassColorNamesEnabled then
		c.classColorCheck:SetChecked(addon:IsClassColorNamesEnabled())
	end
	if c.chatEasterEggsCheck and addon.IsChatIconEasterEggsEnabled then
		c.chatEasterEggsCheck:SetChecked(addon:IsChatIconEasterEggsEnabled())
	end
	if c.splitUtilityCheck and addon.IsSplitUtilityWindow then
		c.splitUtilityCheck:SetChecked(addon:IsSplitUtilityWindow())
	end
	if c.bgNativeCheck and addon.IsUseNativeChatInBG then
		c.bgNativeCheck:SetChecked(addon:IsUseNativeChatInBG())
	end
	if c.autoOrganizeChannelsCheck and addon.IsAutoOrganizeDefaultChannels then
		c.autoOrganizeChannelsCheck:SetChecked(addon:IsAutoOrganizeDefaultChannels())
	end
	if c.dmDismissBox then
		c.dmDismissBox:SetText(tostring(addon:GetDMAutoDismissSeconds()))
	end
	if c.toastDurationBox then
		c.toastDurationBox:SetText(tostring(addon:GetToastDuration()))
	end
	if c.maxHistoryBox then
		c.maxHistoryBox:SetText(tostring(profile.maxHistoryPerChannel or 50))
	end
	if c.utilityAlphaBox and addon.GetUtilityAlpha then
		c.utilityAlphaBox:SetText(tostring(math.floor(addon:GetUtilityAlpha() * 100 + 0.5)))
	end
	if c.keywordsBox then
		c.keywordsBox:SetText(table_concat(addon:GetKeywords(), ", "))
	end
	if c.mentionsBox then
		c.mentionsBox:SetText(table_concat(addon:GetMentions(), ", "))
	end
	if c.mentionSoundCheck and addon.IsMentionSoundEnabled then
		c.mentionSoundCheck:SetChecked(addon:IsMentionSoundEnabled())
	end
	if c.mentionSoundBtn and c.mentionSoundBtn.label and addon.GetMentionSound then
		local curId = addon:GetMentionSound()
		local curLabel = "Subtle (Soft Chime)"
		for _, opt in ipairs(ns.MENTION_SOUNDS or {}) do
			if opt.id == curId then
				curLabel = opt.label
				break
			end
		end
		c.mentionSoundBtn.label:SetText(curLabel .. "  v")
	end
end

function Config:RegisterSettingsPanel(addon)
	if self.panel or not Settings or not Settings.RegisterCanvasLayoutCategory or not Settings.RegisterAddOnCategory then
		return
	end
	self.addon = addon

	local panel = CreateFrame("Frame", "OysterChatSettingsPanel", UIParent)
	local controls = { homeChecks = {} }
	self.panel = panel
	self.panelControls = controls

	-- Header
	local icon = panel:CreateTexture(nil, "ARTWORK")
	icon:SetSize(24, 24)
	icon:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
	icon:SetTexture("Interface\\Icons\\INV_Misc_Shell_03")
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	local version = ""
	if C_AddOns and C_AddOns.GetAddOnMetadata then
		version = C_AddOns.GetAddOnMetadata(addonName or "OysterChat", "Version") or ""
	end

	local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("LEFT", icon, "RIGHT", 8, 2)
	title:SetText("OysterChat" .. (version ~= "" and ("  |cff888888v" .. version .. "|r") or ""))

	local sub = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	sub:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -6)
	sub:SetText("Calm social chat, World/Trade drawer, floating toasts, and Midnight secret-value safety.")
	sub:SetTextColor(0.78, 0.78, 0.84)

	local scrollFrame = CreateFrame("ScrollFrame", "OysterChatSettingsScrollFrame", panel, "UIPanelScrollFrameTemplate")
	scrollFrame:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -8)
	scrollFrame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -28, 12)
	controls.scrollFrame = scrollFrame

	local content = CreateFrame("Frame", "OysterChatSettingsScrollContent", scrollFrame)
	content:SetSize(560, 640)
	scrollFrame:SetScrollChild(content)
	controls.scrollContent = content

	-- Home Feed Channels
	local homeHeader = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	homeHeader:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -2)
	homeHeader:SetText("Home Feed Channels")

	local prevCb = nil
	for _, opt in ipairs(HOME_CHANNEL_OPTIONS) do
		local cb = createCheckbox(content, opt.label, function(checked)
			addon:SetHomeChannelEnabled(opt.key, checked)
		end)
		if prevCb then
			cb:SetPoint("LEFT", prevCb, "RIGHT", 58, 0)
		else
			cb:SetPoint("TOPLEFT", homeHeader, "BOTTOMLEFT", -2, -4)
		end
		controls.homeChecks[opt.key] = cb
		prevCb = cb
	end

	-- General Options
	local genHeader = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	genHeader:SetPoint("TOPLEFT", controls.homeChecks.GUILD, "BOTTOMLEFT", 2, -10)
	genHeader:SetText("General & Suppression")

	local suppressCheck = createCheckbox(content, "Suppress Blizzard default ChatFrame1 (Edit Mode-safe)", function(checked)
		addon:SetSuppressDefaultChat(checked)
	end)
	suppressCheck:SetPoint("TOPLEFT", genHeader, "BOTTOMLEFT", -2, -4)
	controls.suppressCheck = suppressCheck

	local watchCheck = createCheckbox(content, "Enable World / Trade keyword watcher", function(checked)
		addon:SetKeywordWatchEnabled(checked)
	end)
	watchCheck:SetPoint("TOPLEFT", suppressCheck, "BOTTOMLEFT", 0, 2)
	controls.watchCheck = watchCheck

	local guildNoticesCheck = createCheckbox(content, "Show guild login/logout notices in Guild chat", function(checked)
		if addon.SetGuildNotificationsInGuildChat then
			addon:SetGuildNotificationsInGuildChat(checked)
		end
	end)
	guildNoticesCheck:SetPoint("TOPLEFT", watchCheck, "BOTTOMLEFT", 0, 2)
	controls.guildNoticesCheck = guildNoticesCheck

	local autoCustomHomeCheck = createCheckbox(content, "Auto-include joined custom channels in Home", function(checked)
		if addon.SetAutoIncludeCustomChannelsInHome then
			addon:SetAutoIncludeCustomChannelsInHome(checked)
		end
	end)
	autoCustomHomeCheck:SetPoint("TOPLEFT", guildNoticesCheck, "BOTTOMLEFT", 0, 2)
	controls.autoCustomHomeCheck = autoCustomHomeCheck

	local minimapCheck = createCheckbox(content, "Show minimap button", function(checked)
		if addon.SetMinimapButtonShown then
			addon:SetMinimapButtonShown(checked)
		end
	end)
	minimapCheck:SetPoint("TOPLEFT", autoCustomHomeCheck, "BOTTOMLEFT", 0, 2)
	controls.minimapCheck = minimapCheck

	local combatClickCheck = createCheckbox(content, "Allow clicking toasts & chat links to focus chat in combat", function(checked)
		if addon.SetAllowCombatInteractions then
			addon:SetAllowCombatInteractions(checked)
		end
	end)
	combatClickCheck:SetPoint("TOPLEFT", minimapCheck, "BOTTOMLEFT", 0, 2)
	controls.combatClickCheck = combatClickCheck

	local autoCloseCombatCheck = createCheckbox(content, "Auto-close chat input when entering combat", function(checked)
		if addon.SetAutoCloseInputOnCombat then
			addon:SetAutoCloseInputOnCombat(checked)
		end
	end)
	autoCloseCombatCheck:SetPoint("TOPLEFT", combatClickCheck, "BOTTOMLEFT", 0, 2)
	controls.autoCloseCombatCheck = autoCloseCombatCheck

	local classColorCheck = createCheckbox(content, "Color character names by class", function(checked)
		if addon.SetClassColorNamesEnabled then
			addon:SetClassColorNamesEnabled(checked)
		end
	end)
	classColorCheck:SetPoint("TOPLEFT", autoCloseCombatCheck, "BOTTOMLEFT", 0, 2)
	controls.classColorCheck = classColorCheck

	local chatEasterEggsCheck = createCheckbox(content, "Enable fun chat icon easter eggs ({oyster}, {murloc}, etc.)", function(checked)
		if addon.SetChatIconEasterEggsEnabled then
			addon:SetChatIconEasterEggsEnabled(checked)
		end
	end)
	chatEasterEggsCheck:SetPoint("TOPLEFT", classColorCheck, "BOTTOMLEFT", 0, 2)
	controls.chatEasterEggsCheck = chatEasterEggsCheck

	local splitUtilityCheck = createCheckbox(content, "Split Loot & System / Combat into separate window", function(checked)
		if addon.SetSplitUtilityWindow then
			addon:SetSplitUtilityWindow(checked)
		end
	end)
	splitUtilityCheck:SetPoint("TOPLEFT", chatEasterEggsCheck, "BOTTOMLEFT", 0, 2)
	controls.splitUtilityCheck = splitUtilityCheck

	local bgNativeCheck = createCheckbox(content, "Use Blizzard native chat during chat restrictions (BGs / Bosses)", function(checked)
		if addon.SetUseNativeChatInBG then
			addon:SetUseNativeChatInBG(checked)
		end
	end)
	bgNativeCheck:SetPoint("TOPLEFT", splitUtilityCheck, "BOTTOMLEFT", 0, 2)
	controls.bgNativeCheck = bgNativeCheck

	local autoOrganizeChannelsCheck = createCheckbox(content, "Auto-organize default channels (/1 General, /2 Trade, /3 LocalDefense)", function(checked)
		if addon.SetAutoOrganizeDefaultChannels then
			addon:SetAutoOrganizeDefaultChannels(checked)
		end
	end)
	autoOrganizeChannelsCheck:SetPoint("TOPLEFT", bgNativeCheck, "BOTTOMLEFT", 0, 2)
	controls.autoOrganizeChannelsCheck = autoOrganizeChannelsCheck

	-- Numeric Settings
	local timingHeader = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	timingHeader:SetPoint("TOPLEFT", autoOrganizeChannelsCheck, "BOTTOMLEFT", 2, -10)
	timingHeader:SetText("Timers, Opacity & History")

	local dmLabel = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	dmLabel:SetPoint("TOPLEFT", timingHeader, "BOTTOMLEFT", 0, -8)
	dmLabel:SetText("DM Auto-Dismiss (sec, 0=off):")

	local dmBox = createEditBox(content, 64, 22, true)
	dmBox:SetPoint("LEFT", dmLabel, "RIGHT", 8, 0)
	dmBox:SetScript("OnEnterPressed", function(b)
		addon:SetDMAutoDismissSeconds(tonumber(b:GetText()))
		b:ClearFocus()
		self:RefreshPanel()
	end)
	controls.dmDismissBox = dmBox

	local toastLabel = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	toastLabel:SetPoint("LEFT", dmBox, "RIGHT", 18, 0)
	toastLabel:SetText("Toast Duration (sec):")

	local toastBox = createEditBox(content, 54, 22, true)
	toastBox:SetPoint("LEFT", toastLabel, "RIGHT", 8, 0)
	toastBox:SetScript("OnEnterPressed", function(b)
		addon:SetToastDuration(tonumber(b:GetText()))
		b:ClearFocus()
		self:RefreshPanel()
	end)
	controls.toastDurationBox = toastBox

	local histLabel = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	histLabel:SetPoint("TOPLEFT", dmLabel, "BOTTOMLEFT", 0, -10)
	histLabel:SetText("Max History / Channel (10-200):")

	local histBox = createEditBox(content, 64, 22, true)
	histBox:SetPoint("LEFT", histLabel, "RIGHT", 8, 0)
	histBox:SetScript("OnEnterPressed", function(b)
		addon:SetMaxHistoryPerChannel(tonumber(b:GetText()))
		b:ClearFocus()
		self:RefreshPanel()
	end)
	controls.maxHistoryBox = histBox

	local utilAlphaLabel = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	utilAlphaLabel:SetPoint("LEFT", histBox, "RIGHT", 18, 0)
	utilAlphaLabel:SetText("Loot & System Opacity (%):")

	local utilAlphaBox = createEditBox(content, 54, 22, true)
	utilAlphaBox:SetPoint("LEFT", utilAlphaLabel, "RIGHT", 8, 0)
	utilAlphaBox:SetScript("OnEnterPressed", function(b)
		local pct = tonumber(b:GetText())
		if pct and addon.SetUtilityAlpha then
			addon:SetUtilityAlpha(pct / 100)
		end
		b:ClearFocus()
		self:RefreshPanel()
	end)
	controls.utilityAlphaBox = utilAlphaBox

	local applyNumsBtn = createClassicButton(content, "Apply Numbers", 104, 22, function()
		addon:SetDMAutoDismissSeconds(tonumber(dmBox:GetText()))
		addon:SetToastDuration(tonumber(toastBox:GetText()))
		addon:SetMaxHistoryPerChannel(tonumber(histBox:GetText()))
		local pct = tonumber(utilAlphaBox:GetText())
		if pct and addon.SetUtilityAlpha then
			addon:SetUtilityAlpha(pct / 100)
		end
		self:RefreshPanel()
	end)
	applyNumsBtn:SetPoint("LEFT", utilAlphaBox, "RIGHT", 14, 0)

	-- Keywords & Mentions
	local kwHeader = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	kwHeader:SetPoint("TOPLEFT", histLabel, "BOTTOMLEFT", 0, -12)
	kwHeader:SetText("Keywords & Mention Triggers (comma-separated)")

	local kwLabel = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	kwLabel:SetPoint("TOPLEFT", kwHeader, "BOTTOMLEFT", 0, -8)
	kwLabel:SetText("World Keywords:")

	local kwBox = createEditBox(content, 282, 22, false)
	kwBox:SetPoint("LEFT", kwLabel, "RIGHT", 28, 0)
	kwBox:SetScript("OnEnterPressed", function(b)
		addon:SetKeywords(Config.ParseCommaList(b:GetText(), addon.IsSecret))
		b:ClearFocus()
		self:RefreshPanel()
	end)
	controls.keywordsBox = kwBox

	local menLabel = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	menLabel:SetPoint("TOPLEFT", kwLabel, "BOTTOMLEFT", 0, -10)
	menLabel:SetText("Mention Nicknames:")

	local menBox = createEditBox(content, 282, 22, false)
	menBox:SetPoint("LEFT", kwBox, "LEFT", 0, 0)
	menBox:SetPoint("TOP", menLabel, "TOP", 0, 4)
	menBox:SetScript("OnEnterPressed", function(b)
		addon:SetMentions(Config.ParseCommaList(b:GetText(), addon.IsSecret))
		b:ClearFocus()
		self:RefreshPanel()
	end)
	controls.mentionsBox = menBox

	local saveListsBtn = createClassicButton(content, "Save Lists", 96, 22, function()
		addon:SetKeywords(Config.ParseCommaList(kwBox:GetText(), addon.IsSecret))
		addon:SetMentions(Config.ParseCommaList(menBox:GetText(), addon.IsSecret))
		self:RefreshPanel()
	end)
	saveListsBtn:SetPoint("LEFT", menBox, "RIGHT", 10, 0)

	local mentionSoundCheck = createCheckbox(content, "Play Sound on Mention", function(checked)
		if addon.SetMentionSoundEnabled then
			addon:SetMentionSoundEnabled(checked)
		end
		self:RefreshPanel()
	end)
	mentionSoundCheck:SetPoint("TOPLEFT", menLabel, "BOTTOMLEFT", -2, -10)
	controls.mentionSoundCheck = mentionSoundCheck

	local soundMenu = CreateFrame("Frame", nil, panel, "BackdropTemplate")
	soundMenu:SetFrameStrata("DIALOG")
	if soundMenu.SetBackdrop then
		soundMenu:SetBackdrop({
			bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true,
			tileSize = 12,
			edgeSize = 10,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		soundMenu:SetBackdropColor(0.08, 0.08, 0.11, 0.96)
		soundMenu:SetBackdropBorderColor(0.75, 0.62, 0.28, 0.90)
	end
	soundMenu:Hide()

	local mentionSoundBtn = CreateFrame("Button", nil, content, "BackdropTemplate")
	mentionSoundBtn:SetSize(166, 22)
	mentionSoundBtn:SetPoint("LEFT", mentionSoundCheck.labelText, "RIGHT", 12, 0)
	if mentionSoundBtn.SetBackdrop then
		mentionSoundBtn:SetBackdrop({
			bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true,
			tileSize = 10,
			edgeSize = 8,
			insets = { left = 2, right = 2, top = 2, bottom = 2 },
		})
		mentionSoundBtn:SetBackdropColor(0.10, 0.10, 0.14, 0.90)
		mentionSoundBtn:SetBackdropBorderColor(0.60, 0.50, 0.24, 0.85)
	end
	local soundBtnLabel = mentionSoundBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	soundBtnLabel:SetPoint("LEFT", mentionSoundBtn, "LEFT", 8, 0)
	soundBtnLabel:SetPoint("RIGHT", mentionSoundBtn, "RIGHT", -8, 0)
	if soundBtnLabel.SetJustifyH then
		soundBtnLabel:SetJustifyH("LEFT")
	end
	soundBtnLabel:SetText("Subtle (Soft Chime)  v")
	mentionSoundBtn.label = soundBtnLabel

	local soundOpts = ns.MENTION_SOUNDS or {
		{ id = "SUBTLE", label = "Subtle (Soft Chime)" },
		{ id = "MURLOC", label = "Murloc (Mrglglgl!)" },
	}
	soundMenu:SetSize(166, (#soundOpts * 20) + 8)
	soundMenu:SetPoint("TOPLEFT", mentionSoundBtn, "BOTTOMLEFT", 0, -2)
	for idx, opt in ipairs(soundOpts) do
		local item = CreateFrame("Button", nil, soundMenu)
		item:SetSize(158, 18)
		item:SetPoint("TOPLEFT", soundMenu, "TOPLEFT", 4, -4 - ((idx - 1) * 20))
		local hl = item:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(0.75, 0.62, 0.28, 0.25)
		local ilabel = item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		ilabel:SetPoint("LEFT", item, "LEFT", 6, 0)
		ilabel:SetText(opt.label)
		item:SetScript("OnClick", function()
			if addon.SetMentionSound then
				addon:SetMentionSound(opt.id)
			end
			soundMenu:Hide()
			self:RefreshPanel()
		end)
	end
	mentionSoundBtn:SetScript("OnClick", function()
		if soundMenu:IsShown() then
			soundMenu:Hide()
		else
			soundMenu:Show()
		end
	end)
	controls.mentionSoundBtn = mentionSoundBtn

	local testSoundBtn = createClassicButton(content, "Test", 52, 22, function()
		if addon.PlayMentionSound then
			local curSound = addon.GetMentionSound and addon:GetMentionSound() or "SUBTLE"
			addon:PlayMentionSound(curSound)
		end
	end)
	testSoundBtn:SetPoint("LEFT", mentionSoundBtn, "RIGHT", 8, 0)

	-- Actions
	local actHeader = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	actHeader:SetPoint("TOPLEFT", mentionSoundCheck, "BOTTOMLEFT", 2, -12)
	actHeader:SetText("Window & Toast Controls")

	local anchorBtn = createClassicButton(content, "Toggle Toast Anchor", 136, 22, function()
		if addon.toast and not addon.toast:ToggleAnchor() then
			printMsg("Cannot unlock toast anchor during combat.")
		end
	end)
	anchorBtn:SetPoint("TOPLEFT", actHeader, "BOTTOMLEFT", 0, -6)

	local testToastBtn = createClassicButton(content, "Test Toast", 96, 22, function()
		if addon.toast then
			addon.toast:ShowToast({
				channelId = "HOME",
				title = "OysterChat Test",
				body = "Sample toast notification - click out of combat to focus input.",
				color = { r = 1, g = 0.84, b = 0.35 },
			})
		end
	end)
	testToastBtn:SetPoint("LEFT", anchorBtn, "RIGHT", 8, 0)

	local showBtn = createClassicButton(content, "Show Windows", 106, 22, function()
		addon:ShowWindows()
	end)
	showBtn:SetPoint("LEFT", testToastBtn, "RIGHT", 8, 0)

	local resetBtn = createClassicButton(content, "Reset Positions", 112, 22, function()
		if InCombatLockdown and InCombatLockdown() then
			printMsg("Cannot reset positions during combat.")
			return
		end
		addon:ResetPositions()
		self:RefreshPanel()
	end)
	resetBtn:SetPoint("LEFT", showBtn, "RIGHT", 8, 0)

	local blizzChBtn = createClassicButton(content, "Blizzard Channels", 136, 22, function()
		if addon.OpenBlizzardChannelsFrame then
			addon:OpenBlizzardChannelsFrame()
		end
	end)
	blizzChBtn:SetPoint("TOPLEFT", anchorBtn, "BOTTOMLEFT", 0, -6)

	local newGroupBtn = createClassicButton(content, "New Channel Grouping", 144, 22, function()
		if addon.OpenGroupPopup then
			addon:OpenGroupPopup(nil)
		end
	end)
	newGroupBtn:SetPoint("LEFT", blizzChBtn, "RIGHT", 8, 0)

	local unhideBtn = createClassicButton(content, "Show Hidden Channels", 148, 22, function()
		if addon.UnhideAllChannels then
			addon:UnhideAllChannels()
			printMsg("All hidden channels restored to sidebar.")
		end
	end)
	unhideBtn:SetPoint("LEFT", newGroupBtn, "RIGHT", 8, 0)

	local fixChannelsBtn = createClassicButton(content, "Fix Channels", 96, 22, function()
		if addon.OrganizeDefaultChannels then
			local count, status = addon:OrganizeDefaultChannels(true)
			printOrganizeResult(count, status)
		end
	end)
	fixChannelsBtn:SetPoint("LEFT", unhideBtn, "RIGHT", 8, 0)

	local function updateScrollContentHeight()
		if scrollFrame.GetWidth and content.SetWidth then
			local sw = scrollFrame:GetWidth()
			if type(sw) == "number" and sw > 40 then
				content:SetWidth(math.max(460, sw - 6))
			end
		end
		local needed = 640
		local topY = content.GetTop and content:GetTop() or nil
		local botY = blizzChBtn.GetBottom and blizzChBtn:GetBottom() or nil
		if type(topY) == "number" and type(botY) == "number" then
			needed = math.ceil((topY - botY) + 24)
		end
		if content.SetHeight then
			content:SetHeight(math.max(400, needed))
		end
		if scrollFrame.UpdateScrollChildRect then
			scrollFrame:UpdateScrollChildRect()
		end
	end

	if scrollFrame.EnableMouseWheel then
		scrollFrame:EnableMouseWheel(true)
	end
	scrollFrame:SetScript("OnMouseWheel", function(sf, delta)
		if soundMenu and soundMenu.Hide then
			soundMenu:Hide()
		end
		local cur = sf.GetVerticalScroll and sf:GetVerticalScroll() or 0
		local maxScroll = sf.GetVerticalScrollRange and sf:GetVerticalScrollRange() or 0
		if type(cur) ~= "number" then
			cur = 0
		end
		if type(maxScroll) ~= "number" or maxScroll < 0 then
			maxScroll = 0
		end
		local step = 28
		local nextScroll = math.max(0, math.min(maxScroll, cur - (delta or 0) * step))
		if sf.SetVerticalScroll then
			sf:SetVerticalScroll(nextScroll)
		end
	end)
	scrollFrame:SetScript("OnSizeChanged", function()
		updateScrollContentHeight()
	end)

	panel:SetScript("OnShow", function()
		updateScrollContentHeight()
		self:RefreshPanel()
	end)
	panel:SetScript("OnHide", function()
		if soundMenu and soundMenu.Hide then
			soundMenu:Hide()
		end
	end)

	local category = Settings.RegisterCanvasLayoutCategory(panel, "OysterChat")
	Settings.RegisterAddOnCategory(category)
	self.category = category
	if category and category.GetID then
		self.categoryID = category:GetID()
	end
end

function Config:ShowKeywordPopup(anchorFrame)
	local addon = self.addon
	if not addon then
		return
	end
	if not self.keywordPopup then
		local popup = CreateFrame("Frame", "OysterChatKeywordPopup", UIParent, "BackdropTemplate")
		popup:SetSize(340, 224)
		popup:SetFrameStrata("DIALOG")
		popup:SetMovable(true)
		popup:SetClampedToScreen(true)
		popup:EnableMouse(true)
		popup:RegisterForDrag("LeftButton")
		popup:SetScript("OnDragStart", function(f)
			if not (InCombatLockdown and InCombatLockdown()) then
				f:StartMoving()
			end
		end)
		popup:SetScript("OnDragStop", function(f)
			f:StopMovingOrSizing()
		end)

		if ns.UI and ns.UI.ApplyClassicBackdrop then
			ns.UI.ApplyClassicBackdrop(popup, 0.94)
		end

		if UISpecialFrames then
			table_insert(UISpecialFrames, "OysterChatKeywordPopup")
		end

		local icon = popup:CreateTexture(nil, "ARTWORK")
		icon:SetSize(16, 16)
		icon:SetPoint("TOPLEFT", popup, "TOPLEFT", 12, -11)
		icon:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_03")
		icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

		local title = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
		title:SetText("Keyword Watcher Settings")
		title:SetTextColor(1, 0.84, 0.35)

		local closeBtn = createClassicButton(popup, "x", 20, 18, function()
			popup:Hide()
		end)
		closeBtn:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -8, -8)

		local watchCheck = createCheckbox(popup, "Enable World / Trade Keyword Watcher", function(checked)
			addon:SetKeywordWatchEnabled(checked)
		end)
		watchCheck:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", -2, -10)
		popup.watchCheck = watchCheck

		local kwLabel = popup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		kwLabel:SetPoint("TOPLEFT", watchCheck, "BOTTOMLEFT", 2, -8)
		kwLabel:SetText("Watched Phrases (comma-separated):")

		local kwHint = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		kwHint:SetPoint("LEFT", kwLabel, "RIGHT", 6, 0)
		kwHint:SetText("(e.g. strat, enchant)")
		kwHint:SetTextColor(0.55, 0.55, 0.62)

		local kwBox = createEditBox(popup, 314, 22, false)
		kwBox:SetPoint("TOPLEFT", kwLabel, "BOTTOMLEFT", 0, -4)
		popup.kwBox = kwBox

		local menLabel = popup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		menLabel:SetPoint("TOPLEFT", kwBox, "BOTTOMLEFT", 0, -10)
		menLabel:SetText("Mention Nicknames (comma-separated):")

		local menHint = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		menHint:SetPoint("LEFT", menLabel, "RIGHT", 6, 0)
		menHint:SetText("(e.g. Pulleda Hammy, Ham)")
		menHint:SetTextColor(0.55, 0.55, 0.62)

		local menBox = createEditBox(popup, 314, 22, false)
		menBox:SetPoint("TOPLEFT", menLabel, "BOTTOMLEFT", 0, -4)
		popup.menBox = menBox

		local function saveAndClose()
			addon:SetKeywords(Config.ParseCommaList(kwBox:GetText(), addon.IsSecret))
			addon:SetMentions(Config.ParseCommaList(menBox:GetText(), addon.IsSecret))
			self:RefreshPanel()
			popup:Hide()
		end

		kwBox:SetScript("OnEnterPressed", saveAndClose)
		menBox:SetScript("OnEnterPressed", saveAndClose)
		kwBox:SetScript("OnEscapePressed", function() popup:Hide() end)
		menBox:SetScript("OnEscapePressed", function() popup:Hide() end)

		local saveBtn = createClassicButton(popup, "Save", 90, 22, saveAndClose)
		saveBtn:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -12, 12)

		local cancelBtn = createClassicButton(popup, "Cancel", 90, 22, function()
			popup:Hide()
		end)
		cancelBtn:SetPoint("RIGHT", saveBtn, "LEFT", -8, 0)

		self.keywordPopup = popup
	end

	local popup = self.keywordPopup
	popup.watchCheck:SetChecked(addon:IsKeywordWatchEnabled())
	popup.kwBox:SetText(table_concat(addon:GetKeywords(), ", "))
	popup.menBox:SetText(table_concat(addon:GetMentions(), ", "))

	popup:ClearAllPoints()
	if anchorFrame and anchorFrame.GetRight then
		popup:SetPoint("TOPRIGHT", anchorFrame, "BOTTOMRIGHT", 0, -4)
	else
		popup:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
	end
	popup:Show()
	popup.kwBox:SetFocus()
	if popup.kwBox.SetCursorPosition then
		popup.kwBox:SetCursorPosition(#(popup.kwBox:GetText() or ""))
	end
end

function Config:ToggleKeywordPopup(anchorFrame)
	if self.keywordPopup and self.keywordPopup:IsShown() then
		self.keywordPopup:Hide()
		return
	end
	self:ShowKeywordPopup(anchorFrame)
end

function Config:ShowCopyPopup(titleText, plainText)
	if not self.copyFrame then
		local f = CreateFrame("Frame", "OysterChatCopyFrame", UIParent, "BackdropTemplate")
		f:SetSize(520, 340)
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
		f:SetFrameStrata("DIALOG")
		f:SetMovable(true)
		f:SetResizable(true)
		f:SetClampedToScreen(true)
		f:EnableMouse(true)
		f:RegisterForDrag("LeftButton")
		if f.SetResizeBounds then
			f:SetResizeBounds(360, 220, 900, 650)
		elseif f.SetMinResize then
			f:SetMinResize(360, 220)
			f:SetMaxResize(900, 650)
		end
		f:SetScript("OnDragStart", function(frame)
			if not (InCombatLockdown and InCombatLockdown()) then
				frame:StartMoving()
			end
		end)
		f:SetScript("OnDragStop", function(frame)
			frame:StopMovingOrSizing()
		end)

		if ns.UI and ns.UI.ApplyClassicBackdrop then
			ns.UI.ApplyClassicBackdrop(f, 0.94)
		end

		if UISpecialFrames then
			table_insert(UISpecialFrames, "OysterChatCopyFrame")
		end

		local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -12)
		title:SetText("Copy Chat")
		title:SetTextColor(1, 0.84, 0.35)
		f.title = title

		local closeBtn = createClassicButton(f, "x", 20, 18, function()
			f:Hide()
		end)
		closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)

		local selectAllBtn = createClassicButton(f, "Select All", 78, 18, function()
			if f.editBox then
				f.editBox:SetFocus()
				f.editBox:HighlightText()
			end
		end)
		selectAllBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)

		title:SetPoint("RIGHT", selectAllBtn, "LEFT", -8, 0)
		title:SetJustifyH("LEFT")

		local hint = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		hint:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 10)
		hint:SetText("Highlight text and press Ctrl+C to copy. Press Escape to close.")
		hint:SetTextColor(0.65, 0.65, 0.72)

		local scrollFrame = CreateFrame("ScrollFrame", "OysterChatCopyScrollFrame", f, "UIPanelScrollFrameTemplate")
		scrollFrame:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -34)
		scrollFrame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -32, 30)
		f.scrollFrame = scrollFrame

		local editBox = CreateFrame("EditBox", "OysterChatCopyEditBox", scrollFrame)
		editBox:SetMultiLine(true)
		editBox:SetAutoFocus(false)
		editBox:SetFontObject(ChatFontNormal)
		editBox:SetWidth(470)
		editBox:SetScript("OnEscapePressed", function()
			f:Hide()
		end)
		scrollFrame:SetScrollChild(editBox)
		f.editBox = editBox

		scrollFrame:SetScript("OnSizeChanged", function(sf, w)
			if f.editBox and w and w > 20 then
				f.editBox:SetWidth(w - 8)
			end
		end)

		local resizeGrip = CreateFrame("Button", nil, f)
		resizeGrip:SetSize(16, 16)
		resizeGrip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
		resizeGrip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
		resizeGrip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
		resizeGrip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
		resizeGrip:SetScript("OnMouseDown", function(_, button)
			if button == "LeftButton" and not (InCombatLockdown and InCombatLockdown()) then
				f:StartSizing("BOTTOMRIGHT")
			end
		end)
		resizeGrip:SetScript("OnMouseUp", function()
			f:StopMovingOrSizing()
		end)

		self.copyFrame = f
	end

	local f = self.copyFrame
	f.title:SetText("Copy Chat - " .. (titleText or "Chat"))
	local text = (type(plainText) == "string") and plainText or ""
	f.editBox:SetText(text)
	local sw = f.scrollFrame:GetWidth()
	if sw and sw > 20 then
		f.editBox:SetWidth(sw - 8)
	end
	f:Show()
	if f.scrollFrame.UpdateScrollChildRect then
		f.scrollFrame:UpdateScrollChildRect()
	end
	if f.scrollFrame.GetVerticalScrollRange and f.scrollFrame.SetVerticalScroll then
		f.scrollFrame:SetVerticalScroll(f.scrollFrame:GetVerticalScrollRange() or 0)
	end
	f.editBox:SetFocus()
end

local function createIconGrid(parent, cols, btnSize, pitch, onSelect)
	local buttons = {}
	local selectedTex = nil
	local icons = ns.CHANNEL_ICONS or {}

	local function refreshHighlight()
		for _, b in ipairs(buttons) do
			if b.iconTexture == selectedTex then
				b:SetBackdropColor(0.28, 0.22, 0.10, 0.98)
				b:SetBackdropBorderColor(1.0, 0.84, 0.25, 1.0)
			else
				b:SetBackdropColor(0.10, 0.11, 0.15, 0.92)
				b:SetBackdropBorderColor(0.35, 0.30, 0.18, 0.65)
			end
		end
	end

	for i, iconDef in ipairs(icons) do
		local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
		btn:SetSize(btnSize, btnSize)
		btn:SetBackdrop({
			bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true,
			tileSize = 10,
			edgeSize = 8,
			insets = { left = 2, right = 2, top = 2, bottom = 2 },
		})
		local col = (i - 1) % cols
		local row = math.floor((i - 1) / cols)
		btn:SetPoint("TOPLEFT", parent, "TOPLEFT", col * pitch, -row * pitch)

		local tex = btn:CreateTexture(nil, "ARTWORK")
		tex:SetPoint("TOPLEFT", btn, "TOPLEFT", 3, -3)
		tex:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -3, 3)
		tex:SetTexture(iconDef.texture)
		if not string_find(iconDef.texture, "UI-RaidTargetingIcon", 1, true) and tex.SetTexCoord then
			tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		end

		btn.iconTexture = iconDef.texture
		btn.iconName = iconDef.name
		btn:SetScript("OnClick", function(b)
			selectedTex = b.iconTexture
			refreshHighlight()
			if onSelect then
				onSelect(b.iconTexture, b.iconName)
			end
		end)
		btn:SetScript("OnEnter", function(b)
			b:SetBackdropColor(0.22, 0.22, 0.28, 0.96)
			if GameTooltip and GameTooltip.SetOwner then
				GameTooltip:SetOwner(b, "ANCHOR_TOP")
				GameTooltip:AddLine(b.iconName or "Icon", 1, 0.84, 0.35)
				GameTooltip:Show()
			end
		end)
		btn:SetScript("OnLeave", function()
			refreshHighlight()
			if GameTooltip and GameTooltip.Hide then
				GameTooltip:Hide()
			end
		end)
		table_insert(buttons, btn)
	end

	return {
		buttons = buttons,
		SetSelected = function(_, texture)
			selectedTex = texture
			refreshHighlight()
		end,
	}
end

function Config:ShowIconPickerPopup(channelId, label)
	local addon = self.addon
	if not addon or not channelId then
		return
	end

	if not self.iconPickerPopup then
		local popup = CreateFrame("Frame", "OysterChatIconPickerPopup", UIParent, "BackdropTemplate")
		popup:SetSize(240, 236)
		popup:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
		popup:SetFrameStrata("DIALOG")
		popup:SetMovable(true)
		popup:SetClampedToScreen(true)
		popup:EnableMouse(true)
		popup:RegisterForDrag("LeftButton")
		popup:SetScript("OnDragStart", function(f)
			if not (InCombatLockdown and InCombatLockdown()) then
				f:StartMoving()
			end
		end)
		popup:SetScript("OnDragStop", function(f)
			f:StopMovingOrSizing()
		end)

		if ns.UI and ns.UI.ApplyClassicBackdrop then
			ns.UI.ApplyClassicBackdrop(popup, 0.95, 0.95)
		end

		if UISpecialFrames then
			table_insert(UISpecialFrames, "OysterChatIconPickerPopup")
		end

		local title = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		title:SetPoint("TOPLEFT", popup, "TOPLEFT", 12, -12)
		title:SetPoint("RIGHT", popup, "RIGHT", -34, 0)
		title:SetJustifyH("LEFT")
		title:SetText("Choose Channel Icon")
		title:SetTextColor(1, 0.84, 0.35)
		popup.title = title

		local closeBtn = createClassicButton(popup, "x", 20, 18, function()
			popup:Hide()
		end)
		closeBtn:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -8, -8)

		local gridHolder = CreateFrame("Frame", nil, popup)
		gridHolder:SetPoint("TOPLEFT", popup, "TOPLEFT", 22, -36)
		gridHolder:SetSize(196, 140)
		popup.gridHolder = gridHolder

		popup.iconGrid = createIconGrid(gridHolder, 6, 26, 34, function(texture)
			if popup.targetChannelId and addon.SetChannelIcon then
				addon:SetChannelIcon(popup.targetChannelId, texture)
			end
			popup:Hide()
		end)

		local resetBtn = createClassicButton(popup, "Reset Default", 104, 22, function()
			if popup.targetChannelId and addon.SetChannelIcon then
				addon:SetChannelIcon(popup.targetChannelId, nil)
			end
			popup:Hide()
		end)
		resetBtn:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", 12, 12)
		popup.resetBtn = resetBtn

		local cancelBtn = createClassicButton(popup, "Cancel", 86, 22, function()
			popup:Hide()
		end)
		cancelBtn:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -12, 12)
		popup.cancelBtn = cancelBtn

		self.iconPickerPopup = popup
	end

	local popup = self.iconPickerPopup
	popup.targetChannelId = channelId
	popup.title:SetText("Icon: " .. (label or channelId))
	local currentIcon = addon.GetChannelIcon and addon:GetChannelIcon(channelId) or nil
	popup.iconGrid:SetSelected(currentIcon)
	popup:Show()
end

function Config:ShowGroupPopup(groupId, preselectChannelId)
	local addon = self.addon
	if not addon then
		return
	end

	if not self.groupPopup then
		local popup = CreateFrame("Frame", "OysterChatGroupPopup", UIParent, "BackdropTemplate")
		popup:SetSize(380, 290)
		popup:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
		popup:SetFrameStrata("DIALOG")
		popup:SetMovable(true)
		popup:SetClampedToScreen(true)
		popup:EnableMouse(true)
		popup:RegisterForDrag("LeftButton")
		popup:SetScript("OnDragStart", function(f)
			if not (InCombatLockdown and InCombatLockdown()) then
				f:StartMoving()
			end
		end)
		popup:SetScript("OnDragStop", function(f)
			f:StopMovingOrSizing()
		end)

		if ns.UI and ns.UI.ApplyClassicBackdrop then
			ns.UI.ApplyClassicBackdrop(popup, 0.95, 0.95)
		end

		if UISpecialFrames then
			table_insert(UISpecialFrames, "OysterChatGroupPopup")
		end

		local title = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		title:SetPoint("TOPLEFT", popup, "TOPLEFT", 12, -12)
		title:SetText("Create Channel Grouping")
		title:SetTextColor(1, 0.84, 0.35)
		popup.title = title

		local closeBtn = createClassicButton(popup, "x", 20, 18, function()
			popup:Hide()
		end)
		closeBtn:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -8, -8)

		local nameLabel = popup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		nameLabel:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -14)
		nameLabel:SetText("Group Name:")

		local nameBox = createEditBox(popup, 354, 22, false)
		nameBox:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 0, -4)
		popup.nameBox = nameBox

		local iconLabel = popup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		iconLabel:SetPoint("TOPLEFT", nameBox, "BOTTOMLEFT", 0, -10)
		iconLabel:SetText("Group Icon:")

		local iconHolder = CreateFrame("Frame", nil, popup)
		iconHolder:SetPoint("TOPLEFT", iconLabel, "BOTTOMLEFT", 0, -4)
		iconHolder:SetSize(336, 54)
		popup.iconHolder = iconHolder
		popup.iconGrid = createIconGrid(iconHolder, 12, 24, 28, function(texture)
			popup.selectedIcon = texture
		end)

		local chLabel = popup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		chLabel:SetPoint("TOPLEFT", iconHolder, "BOTTOMLEFT", 0, -8)
		chLabel:SetText("Include Channels:")
		popup.chLabel = chLabel

		local checksHolder = CreateFrame("Frame", nil, popup)
		checksHolder:SetPoint("TOPLEFT", chLabel, "BOTTOMLEFT", -2, -4)
		checksHolder:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -12, 0)
		checksHolder:SetHeight(120)
		popup.checksHolder = checksHolder
		popup.channelCheckPool = {}

		local errText = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		errText:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", 12, 40)
		errText:SetPoint("RIGHT", popup, "RIGHT", -12, 0)
		errText:SetJustifyH("LEFT")
		errText:SetTextColor(0.95, 0.35, 0.35)
		errText:SetText("")
		popup.errText = errText

		local function saveGroup()
			local rawName = popup.nameBox:GetText()
			if addon.IsSecret and addon.IsSecret(rawName) then
				return
			end
			local cleanName = trim(type(rawName) == "string" and rawName or "")
			if cleanName == "" then
				popup.errText:SetText("Please enter a group name.")
				return
			end
			local selectedMap = {}
			local anySelected = false
			for _, cb in ipairs(popup.channelCheckPool) do
				if cb:IsShown() and cb.channelKey and cb:GetChecked() then
					selectedMap[cb.channelKey] = true
					anySelected = true
				end
			end
			if not anySelected then
				popup.errText:SetText("Select at least one channel to include.")
				return
			end
			if addon.SaveCustomGroup then
				addon:SaveCustomGroup(popup.editingGroupId, cleanName, selectedMap, popup.selectedIcon)
			end
			popup:Hide()
		end

		local saveBtn = createClassicButton(popup, "Save", 86, 22, saveGroup)
		saveBtn:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -12, 12)
		popup.saveBtn = saveBtn

		local cancelBtn = createClassicButton(popup, "Cancel", 86, 22, function()
			popup:Hide()
		end)
		cancelBtn:SetPoint("RIGHT", saveBtn, "LEFT", -8, 0)
		popup.cancelBtn = cancelBtn

		local deleteBtn = createClassicButton(popup, "Delete", 78, 22, function()
			if popup.editingGroupId and addon.DeleteCustomGroup then
				addon:DeleteCustomGroup(popup.editingGroupId)
			end
			popup:Hide()
		end)
		deleteBtn:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", 12, 12)
		popup.deleteBtn = deleteBtn

		nameBox:SetScript("OnEnterPressed", saveGroup)
		nameBox:SetScript("OnEscapePressed", function()
			popup:Hide()
		end)

		self.groupPopup = popup
	end

	local popup = self.groupPopup
	local existingGroup = (groupId and addon.GetCustomGroup) and addon:GetCustomGroup(groupId) or nil
	popup.editingGroupId = existingGroup and existingGroup.id or nil
	popup.errText:SetText("")

	if existingGroup then
		popup.title:SetText("Edit Channel Grouping")
		popup.nameBox:SetText(existingGroup.name or "")
		popup.selectedIcon = (existingGroup.icon and existingGroup.icon ~= "")
			and existingGroup.icon
			or (ns.DEFAULT_CHANNEL_ICONS and ns.DEFAULT_CHANNEL_ICONS.GROUP)
		popup.deleteBtn:Show()
	else
		popup.title:SetText("Create Channel Grouping")
		popup.nameBox:SetText("")
		popup.selectedIcon = ns.DEFAULT_CHANNEL_ICONS and ns.DEFAULT_CHANNEL_ICONS.GROUP or nil
		popup.deleteBtn:Hide()
	end
	if popup.iconGrid then
		popup.iconGrid:SetSelected(popup.selectedIcon)
	end

	local checkedSet = {}
	if existingGroup and type(existingGroup.channels) == "table" then
		for k, v in pairs(existingGroup.channels) do
			if v then
				checkedSet[k] = true
			end
		end
	elseif type(preselectChannelId) == "string" and preselectChannelId ~= "" then
		if preselectChannelId == "PARTY_RAID" then
			checkedSet["PARTY"] = true
			checkedSet["RAID"] = true
		elseif preselectChannelId == "SAY_YELL" then
			checkedSet["SAY"] = true
			checkedSet["YELL"] = true
		elseif preselectChannelId ~= "HOME" and preselectChannelId ~= "HEADER" then
			checkedSet[preselectChannelId] = true
		end
	end

	local availWorld = (addon.GetAvailableWorldChannels and addon:GetAvailableWorldChannels()) or {}
	if checkedSet["WORLD"] == true and #availWorld > 0 then
		checkedSet["WORLD"] = nil
		for _, ch in ipairs(availWorld) do
			if ch and ch.id then
				checkedSet[ch.id] = true
			end
		end
	end

	local options = {
		{ key = "GUILD", label = "Guild & Officer" },
		{ key = "PARTY", label = "Party" },
		{ key = "RAID", label = "Raid & Instance" },
		{ key = "SAY", label = "Say" },
		{ key = "YELL", label = "Yell" },
	}
	local seenKeys = {}
	for _, opt in ipairs(options) do
		seenKeys[opt.key] = true
	end

	for _, ch in ipairs(availWorld) do
		if ch and ch.id and not seenKeys[ch.id] then
			seenKeys[ch.id] = true
			local prefix = ch.index and ("#" .. tostring(ch.index) .. " ") or "# "
			table_insert(options, { key = ch.id, label = prefix .. (ch.name or ch.id) })
		end
	end

	if addon.GetAvailableCustomChannels then
		for _, ch in ipairs(addon:GetAvailableCustomChannels()) do
			if ch and ch.id and not seenKeys[ch.id] then
				seenKeys[ch.id] = true
				local prefix = ch.index and ("#" .. tostring(ch.index) .. " ") or "# "
				table_insert(options, { key = ch.id, label = prefix .. (ch.name or ch.id) })
			end
		end
	end

	for k, v in pairs(checkedSet) do
		if v and not seenKeys[k] then
			seenKeys[k] = true
			if k == "WORLD" then
				table_insert(options, { key = k, label = "World / Trade" })
			else
				local worldSuffix = string_match(k, "^WORLD:(.+)$")
				if worldSuffix then
					local display = (addon.FormatWorldChannelKey and addon.FormatWorldChannelKey(k)) or worldSuffix
					table_insert(options, { key = k, label = "# " .. display })
				else
					local display = string_match(k, "^CUSTOM:(.+)$") or k
					table_insert(options, { key = k, label = "# " .. display })
				end
			end
		end
	end

	for _, cb in ipairs(popup.channelCheckPool) do
		cb:Hide()
	end

	for i, opt in ipairs(options) do
		local cb = popup.channelCheckPool[i]
		if not cb then
			cb = createCheckbox(popup.checksHolder, opt.label, function() end)
			cb:SetScript("OnClick", function()
				popup.errText:SetText("")
			end)
			popup.channelCheckPool[i] = cb
		end
		local col = (i - 1) % 2
		local row = math.floor((i - 1) / 2)
		cb:ClearAllPoints()
		cb:SetPoint("TOPLEFT", popup.checksHolder, "TOPLEFT", col * 176, -row * 24)
		cb.channelKey = opt.key
		cb.labelText:SetText(opt.label)
		cb:SetChecked(checkedSet[opt.key] == true)
		cb:Show()
	end

	local numRows = math.max(1, math.ceil(#options / 2))
	local gridHeight = numRows * 24 + 6
	popup.checksHolder:SetHeight(gridHeight)
	popup:SetHeight(236 + gridHeight)
	popup:Show()
	popup.nameBox:SetFocus()
end

function Config:Init(addon)
	self.addon = addon
	self:RegisterSlashCommands(addon)
	self:RegisterSettingsPanel(addon)
end
