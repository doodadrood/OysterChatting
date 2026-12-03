local addonName, ns = ...
ns = ns or {}

local Config = {}
ns.Config = Config

local type = type
local pcall = pcall
local ipairs = ipairs
local tostring = tostring
local string_find = string.find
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
	local out = "|cffffcc00[OysterChatting]|r " .. tostring(msg)
	if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
		DEFAULT_CHAT_FRAME:AddMessage(out)
	elseif print then
		print(out)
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
				if type(author) == "string" and author ~= "" then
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
				title = "OysterChatting Preview",
				body = "Click this toast when out of combat to jump to the channel and focus input.",
				color = { r = 1, g = 0.84, b = 0.35 },
			})
		end
	elseif action == "config" or action == "options" then
		if Settings and Settings.OpenToCategory and self.categoryID then
			Settings.OpenToCategory(self.categoryID)
		end
	else
		printMsg("Commands: /oyster show | hide | reset | keywords [on|off|add <w>|remove <w>|a,b] | defaultchat | toast [unlock] | config")
	end
end

function Config:RegisterSlashCommands(addon)
	self.addon = addon
	SLASH_OYSTERCHATTING1 = "/oyster"
	SlashCmdList["OYSTERCHATTING"] = function(msg)
		self:HandleSlashCommand(msg)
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
	if c.dmDismissBox then
		c.dmDismissBox:SetText(tostring(addon:GetDMAutoDismissSeconds()))
	end
	if c.toastDurationBox then
		c.toastDurationBox:SetText(tostring(addon:GetToastDuration()))
	end
	if c.maxHistoryBox then
		c.maxHistoryBox:SetText(tostring(profile.maxHistoryPerChannel or 50))
	end
	if c.keywordsBox then
		c.keywordsBox:SetText(table_concat(addon:GetKeywords(), ", "))
	end
	if c.mentionsBox then
		c.mentionsBox:SetText(table_concat(addon:GetMentions(), ", "))
	end
end

function Config:RegisterSettingsPanel(addon)
	if self.panel or not Settings or not Settings.RegisterCanvasLayoutCategory or not Settings.RegisterAddOnCategory then
		return
	end
	self.addon = addon

	local panel = CreateFrame("Frame", "OysterChattingSettingsPanel", UIParent)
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
		version = C_AddOns.GetAddOnMetadata(addonName or "OysterChatting", "Version") or ""
	end

	local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("LEFT", icon, "RIGHT", 8, 2)
	title:SetText("OysterChatting" .. (version ~= "" and ("  |cff888888v" .. version .. "|r") or ""))

	local sub = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	sub:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -6)
	sub:SetText("Calm social chat, World/Trade drawer, floating toasts, and Midnight secret-value safety.")
	sub:SetTextColor(0.78, 0.78, 0.84)

	-- Home Feed Channels
	local homeHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	homeHeader:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -14)
	homeHeader:SetText("Home Feed Channels")

	local prevCb = nil
	for _, opt in ipairs(HOME_CHANNEL_OPTIONS) do
		local cb = createCheckbox(panel, opt.label, function(checked)
			addon:SetHomeChannelEnabled(opt.key, checked)
		end)
		if prevCb then
			cb:SetPoint("LEFT", prevCb, "RIGHT", 58, 0)
		else
			cb:SetPoint("TOPLEFT", homeHeader, "BOTTOMLEFT", -2, -6)
		end
		controls.homeChecks[opt.key] = cb
		prevCb = cb
	end

	-- General Options
	local genHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	genHeader:SetPoint("TOPLEFT", controls.homeChecks.GUILD, "BOTTOMLEFT", 2, -14)
	genHeader:SetText("General & Suppression")

	local suppressCheck = createCheckbox(panel, "Suppress Blizzard default ChatFrame1 (Edit Mode-safe)", function(checked)
		addon:SetSuppressDefaultChat(checked)
	end)
	suppressCheck:SetPoint("TOPLEFT", genHeader, "BOTTOMLEFT", -2, -6)
	controls.suppressCheck = suppressCheck

	local watchCheck = createCheckbox(panel, "Enable World / Trade keyword watcher", function(checked)
		addon:SetKeywordWatchEnabled(checked)
	end)
	watchCheck:SetPoint("TOPLEFT", suppressCheck, "BOTTOMLEFT", 0, -2)
	controls.watchCheck = watchCheck

	-- Numeric Settings
	local timingHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	timingHeader:SetPoint("TOPLEFT", watchCheck, "BOTTOMLEFT", 2, -14)
	timingHeader:SetText("Timers & History")

	local dmLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	dmLabel:SetPoint("TOPLEFT", timingHeader, "BOTTOMLEFT", 0, -10)
	dmLabel:SetText("DM Auto-Dismiss (sec, 0=off):")

	local dmBox = createEditBox(panel, 64, 22, true)
	dmBox:SetPoint("LEFT", dmLabel, "RIGHT", 8, 0)
	dmBox:SetScript("OnEnterPressed", function(b)
		addon:SetDMAutoDismissSeconds(tonumber(b:GetText()))
		b:ClearFocus()
		self:RefreshPanel()
	end)
	controls.dmDismissBox = dmBox

	local toastLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	toastLabel:SetPoint("LEFT", dmBox, "RIGHT", 18, 0)
	toastLabel:SetText("Toast Duration (sec):")

	local toastBox = createEditBox(panel, 54, 22, true)
	toastBox:SetPoint("LEFT", toastLabel, "RIGHT", 8, 0)
	toastBox:SetScript("OnEnterPressed", function(b)
		addon:SetToastDuration(tonumber(b:GetText()))
		b:ClearFocus()
		self:RefreshPanel()
	end)
	controls.toastDurationBox = toastBox

	local histLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	histLabel:SetPoint("TOPLEFT", dmLabel, "BOTTOMLEFT", 0, -14)
	histLabel:SetText("Max History / Channel (10-200):")

	local histBox = createEditBox(panel, 64, 22, true)
	histBox:SetPoint("LEFT", histLabel, "RIGHT", 8, 0)
	histBox:SetScript("OnEnterPressed", function(b)
		addon:SetMaxHistoryPerChannel(tonumber(b:GetText()))
		b:ClearFocus()
		self:RefreshPanel()
	end)
	controls.maxHistoryBox = histBox

	local applyNumsBtn = createClassicButton(panel, "Apply Numbers", 104, 22, function()
		addon:SetDMAutoDismissSeconds(tonumber(dmBox:GetText()))
		addon:SetToastDuration(tonumber(toastBox:GetText()))
		addon:SetMaxHistoryPerChannel(tonumber(histBox:GetText()))
		self:RefreshPanel()
	end)
	applyNumsBtn:SetPoint("LEFT", histBox, "RIGHT", 14, 0)

	-- Keywords & Mentions
	local kwHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	kwHeader:SetPoint("TOPLEFT", histLabel, "BOTTOMLEFT", 0, -18)
	kwHeader:SetText("Keywords & Mention Triggers (comma-separated)")

	local kwLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	kwLabel:SetPoint("TOPLEFT", kwHeader, "BOTTOMLEFT", 0, -10)
	kwLabel:SetText("World Keywords:")

	local kwBox = createEditBox(panel, 300, 22, false)
	kwBox:SetPoint("LEFT", kwLabel, "RIGHT", 10, 0)
	kwBox:SetScript("OnEnterPressed", function(b)
		addon:SetKeywords(Config.ParseCommaList(b:GetText(), addon.IsSecret))
		b:ClearFocus()
		self:RefreshPanel()
	end)
	controls.keywordsBox = kwBox

	local menLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	menLabel:SetPoint("TOPLEFT", kwLabel, "BOTTOMLEFT", 0, -14)
	menLabel:SetText("Mention Names:")

	local menBox = createEditBox(panel, 300, 22, false)
	menBox:SetPoint("LEFT", kwBox, "LEFT", 0, 0)
	menBox:SetPoint("TOP", menLabel, "TOP", 0, 4)
	menBox:SetScript("OnEnterPressed", function(b)
		addon:SetMentions(Config.ParseCommaList(b:GetText(), addon.IsSecret))
		b:ClearFocus()
		self:RefreshPanel()
	end)
	controls.mentionsBox = menBox

	local saveListsBtn = createClassicButton(panel, "Save Lists", 96, 22, function()
		addon:SetKeywords(Config.ParseCommaList(kwBox:GetText(), addon.IsSecret))
		addon:SetMentions(Config.ParseCommaList(menBox:GetText(), addon.IsSecret))
		self:RefreshPanel()
	end)
	saveListsBtn:SetPoint("LEFT", menBox, "RIGHT", 10, 0)

	-- Actions
	local actHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	actHeader:SetPoint("TOPLEFT", menLabel, "BOTTOMLEFT", 0, -20)
	actHeader:SetText("Window & Toast Controls")

	local anchorBtn = createClassicButton(panel, "Toggle Toast Anchor", 136, 22, function()
		if addon.toast and not addon.toast:ToggleAnchor() then
			printMsg("Cannot unlock toast anchor during combat.")
		end
	end)
	anchorBtn:SetPoint("TOPLEFT", actHeader, "BOTTOMLEFT", 0, -8)

	local testToastBtn = createClassicButton(panel, "Test Toast", 96, 22, function()
		if addon.toast then
			addon.toast:ShowToast({
				channelId = "HOME",
				title = "OysterChatting Test",
				body = "Sample toast notification - click out of combat to focus input.",
				color = { r = 1, g = 0.84, b = 0.35 },
			})
		end
	end)
	testToastBtn:SetPoint("LEFT", anchorBtn, "RIGHT", 8, 0)

	local showBtn = createClassicButton(panel, "Show Windows", 106, 22, function()
		addon:ShowWindows()
	end)
	showBtn:SetPoint("LEFT", testToastBtn, "RIGHT", 8, 0)

	local resetBtn = createClassicButton(panel, "Reset Positions", 112, 22, function()
		if InCombatLockdown and InCombatLockdown() then
			printMsg("Cannot reset positions during combat.")
			return
		end
		addon:ResetPositions()
		self:RefreshPanel()
	end)
	resetBtn:SetPoint("LEFT", showBtn, "RIGHT", 8, 0)

	panel:SetScript("OnShow", function()
		self:RefreshPanel()
	end)

	local category = Settings.RegisterCanvasLayoutCategory(panel, "OysterChatting")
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
		local popup = CreateFrame("Frame", "OysterChattingKeywordPopup", UIParent, "BackdropTemplate")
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
			table_insert(UISpecialFrames, "OysterChattingKeywordPopup")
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
		menLabel:SetText("Mention Names (for Toast alerts):")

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
		local f = CreateFrame("Frame", "OysterChattingCopyFrame", UIParent, "BackdropTemplate")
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
			table_insert(UISpecialFrames, "OysterChattingCopyFrame")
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

		local scrollFrame = CreateFrame("ScrollFrame", "OysterChattingCopyScrollFrame", f, "UIPanelScrollFrameTemplate")
		scrollFrame:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -34)
		scrollFrame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -32, 30)
		f.scrollFrame = scrollFrame

		local editBox = CreateFrame("EditBox", "OysterChattingCopyEditBox", scrollFrame)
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

function Config:Init(addon)
	self.addon = addon
	self:RegisterSlashCommands(addon)
	self:RegisterSettingsPanel(addon)
end
