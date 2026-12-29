local addonName, ns = ...
ns = ns or {}
ns.UI = ns.UI or {}

local MessagePane = {}
ns.UI.MessagePane = MessagePane

local function configureScrollFrame(scrollFrame, addon)
	scrollFrame:SetFontObject(ChatFontNormal)
	scrollFrame:SetFading(false)
	scrollFrame:SetMaxLines(200)
	scrollFrame:SetJustifyH("LEFT")
	scrollFrame:SetIndentedWordWrap(true)
	scrollFrame:SetHyperlinksEnabled(true)
	scrollFrame:SetScript("OnHyperlinkClick", function(_, link, text, button)
		if addon and addon.HandleHyperlinkClick then
			addon:HandleHyperlinkClick(link, text, button)
		elseif SetItemRef then
			local chatFrame = DEFAULT_CHAT_FRAME or ChatFrame1
			if chatFrame then
				SetItemRef(link, text, button, chatFrame)
			end
		end
	end)
	scrollFrame:SetScript("OnHyperlinkEnter", function(self, link, text)
		if addon and addon.HandleHyperlinkEnter then
			addon:HandleHyperlinkEnter(self, link, text)
		end
	end)
	scrollFrame:SetScript("OnHyperlinkLeave", function(self, link, text)
		if addon and addon.HandleHyperlinkLeave then
			addon:HandleHyperlinkLeave(self, link, text)
		end
	end)
	scrollFrame:EnableMouseWheel(true)
	scrollFrame:SetScript("OnMouseWheel", function(self, delta)
		if IsShiftKeyDown and IsShiftKeyDown() then
			if delta > 0 then
				self:ScrollToTop()
			else
				self:ScrollToBottom()
			end
			return
		end
		if delta > 0 then
			self:ScrollUp()
			self:ScrollUp()
			self:ScrollUp()
		else
			self:ScrollDown()
			self:ScrollDown()
			self:ScrollDown()
		end
	end)
end

local function populateScrollFrame(scrollFrame, entries, formatFn)
	if not scrollFrame then
		return
	end
	scrollFrame:Clear()
	if type(entries) ~= "table" then
		return
	end
	for i = 1, #entries do
		local entry = entries[i]
		if entry then
			local formatted = formatFn and formatFn(entry) or entry.text
			if formatted then
				local color = entry.color or {}
				scrollFrame:AddMessage(formatted, color.r or 1, color.g or 1, color.b or 1)
			end
		end
	end
end

local function createHeaderCopyButton(parent, addon, copySource)
	local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
	btn:SetSize(44, 16)
	btn:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 10,
		edgeSize = 8,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	btn:SetBackdropColor(0.12, 0.12, 0.16, 0.9)
	btn:SetBackdropBorderColor(0.65, 0.53, 0.25, 0.8)

	local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	label:SetPoint("CENTER", 0, 0)
	label:SetText("Copy")
	label:SetTextColor(0.90, 0.84, 0.65)

	btn:SetScript("OnClick", function()
		if addon and addon.OpenCopyPopup then
			addon:OpenCopyPopup(copySource or "MAIN")
		end
	end)
	btn:SetScript("OnEnter", function(b)
		b:SetBackdropColor(0.20, 0.20, 0.26, 0.95)
		if GameTooltip then
			GameTooltip:SetOwner(b, "ANCHOR_TOP")
			GameTooltip:AddLine("Copy Chat", 1, 0.82, 0)
			GameTooltip:AddLine("Open a plain-text popup of this channel for highlighting and Ctrl+C.", 0.75, 0.85, 0.95, true)
			GameTooltip:Show()
		end
	end)
	btn:SetScript("OnLeave", function(b)
		b:SetBackdropColor(0.12, 0.12, 0.16, 0.9)
		if GameTooltip then
			GameTooltip:Hide()
		end
	end)
	return btn
end

function MessagePane:Create(parent, addon)
	local container = CreateFrame("Frame", nil, parent)
	container:SetAllPoints()

	-- Social view container (Home, Guild, Party/Raid, Say/Yell, DMs)
	local socialContainer = CreateFrame("Frame", nil, container)
	socialContainer:SetAllPoints()

	local header = CreateFrame("Frame", nil, socialContainer)
	header:SetHeight(20)
	header:SetPoint("TOPLEFT", socialContainer, "TOPLEFT", 0, 0)
	header:SetPoint("TOPRIGHT", socialContainer, "TOPRIGHT", 0, 0)

	local headerBg = header:CreateTexture(nil, "BACKGROUND")
	headerBg:SetAllPoints()
	headerBg:SetColorTexture(0.09, 0.09, 0.12, 0.65)

	local socialCopyBtn = createHeaderCopyButton(header, addon)
	socialCopyBtn:SetPoint("RIGHT", header, "RIGHT", -4, 0)

	local title = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	title:SetPoint("LEFT", header, "LEFT", 6, 0)
	title:SetPoint("RIGHT", socialCopyBtn, "LEFT", -6, 0)
	title:SetJustifyH("LEFT")
	if title.SetWordWrap then
		title:SetWordWrap(false)
	end
	title:SetText("# Home")
	title:SetTextColor(0.92, 0.86, 0.68)

	local scrollFrame = CreateFrame("ScrollingMessageFrame", "OysterChatMessageFrame", socialContainer)
	scrollFrame:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 4, -4)
	scrollFrame:SetPoint("BOTTOMRIGHT", socialContainer, "BOTTOMRIGHT", -4, 2)
	configureScrollFrame(scrollFrame, addon)

	-- World / Trade swap-in-place container (General, Trade, Services, LFG)
	local worldContainer = CreateFrame("Frame", nil, container)
	worldContainer:SetAllPoints()
	worldContainer:Hide()

	local worldHeader = CreateFrame("Frame", nil, worldContainer)
	worldHeader:SetHeight(22)
	worldHeader:SetPoint("TOPLEFT", worldContainer, "TOPLEFT", 0, 0)
	worldHeader:SetPoint("TOPRIGHT", worldContainer, "TOPRIGHT", 0, 0)

	local worldHeaderBg = worldHeader:CreateTexture(nil, "BACKGROUND")
	worldHeaderBg:SetAllPoints()
	worldHeaderBg:SetColorTexture(0.09, 0.09, 0.12, 0.65)

	local watchBtn = CreateFrame("Button", nil, worldHeader, "BackdropTemplate")
	watchBtn:SetSize(86, 18)
	watchBtn:SetPoint("RIGHT", worldHeader, "RIGHT", -4, 0)
	watchBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	watchBtn:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 10,
		edgeSize = 8,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	watchBtn:SetBackdropColor(0.10, 0.16, 0.10, 0.90)
	watchBtn:SetBackdropBorderColor(0.45, 0.72, 0.38, 0.90)

	local watchIcon = watchBtn:CreateTexture(nil, "ARTWORK")
	watchIcon:SetSize(12, 12)
	watchIcon:SetPoint("LEFT", watchBtn, "LEFT", 5, 0)
	watchIcon:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_03")
	watchIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	local watchText = watchBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	watchText:SetPoint("LEFT", watchIcon, "RIGHT", 4, 0)
	watchText:SetPoint("RIGHT", watchBtn, "RIGHT", -4, 0)
	watchText:SetJustifyH("LEFT")
	watchText:SetText("Watch: ON")
	watchBtn.labelText = watchText
	watchBtn.icon = watchIcon

	watchBtn:SetScript("OnClick", function(btn, button)
		if button == "RightButton" then
			if addon and addon.ToggleKeywordPopup then
				addon:ToggleKeywordPopup(btn)
			end
		else
			if addon and addon.ToggleKeywordWatch then
				addon:ToggleKeywordWatch()
			end
		end
	end)
	watchBtn:SetScript("OnEnter", function(btn)
		if not GameTooltip then
			return
		end
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:AddLine("Keyword Watcher", 1, 0.82, 0)
		local enabled = addon and addon.IsKeywordWatchEnabled and addon:IsKeywordWatchEnabled()
		local keywords = addon and addon.GetKeywords and addon:GetKeywords() or {}
		local kwStr = (#keywords > 0) and table.concat(keywords, ", ") or "(none)"
		if enabled then
			GameTooltip:AddLine("Active: pulses the World / Trade button when a keyword appears while this drawer is closed.", 0.45, 0.95, 0.45, true)
		else
			GameTooltip:AddLine("Paused: keyword alerts are disabled.", 0.78, 0.78, 0.82, true)
		end
		GameTooltip:AddLine("Keywords: " .. kwStr, 0.95, 0.86, 0.55, true)
		GameTooltip:AddLine("Left-click: Toggle watcher ON/OFF", 0.65, 0.65, 0.70, true)
		GameTooltip:AddLine("Right-click: Edit watched phrases", 0.65, 0.65, 0.70, true)
		GameTooltip:Show()
	end)
	watchBtn:SetScript("OnLeave", function()
		if GameTooltip then
			GameTooltip:Hide()
		end
	end)

	local worldCopyBtn = createHeaderCopyButton(worldHeader, addon)
	worldCopyBtn:SetPoint("RIGHT", watchBtn, "LEFT", -4, 0)

	local worldTitle = worldHeader:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	worldTitle:SetPoint("LEFT", worldHeader, "LEFT", 6, 0)
	worldTitle:SetPoint("RIGHT", worldCopyBtn, "LEFT", -6, 0)
	worldTitle:SetJustifyH("LEFT")
	if worldTitle.SetWordWrap then
		worldTitle:SetWordWrap(false)
	end
	worldTitle:SetText("# World / Trade (General, Trade, Services, LFG)")
	worldTitle:SetTextColor(0.95, 0.88, 0.65)

	-- Live Search / Filter Bar
	local searchBar = CreateFrame("Frame", nil, worldContainer, "BackdropTemplate")
	searchBar:SetHeight(24)
	searchBar:SetPoint("TOPLEFT", worldHeader, "BOTTOMLEFT", 0, -3)
	searchBar:SetPoint("TOPRIGHT", worldHeader, "BOTTOMRIGHT", 0, -3)
	searchBar:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 12,
		edgeSize = 10,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	searchBar:SetBackdropColor(0.03, 0.03, 0.05, 0.92)
	searchBar:SetBackdropBorderColor(0.55, 0.45, 0.22, 0.78)

	local filterLabel = searchBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	filterLabel:SetPoint("LEFT", searchBar, "LEFT", 7, 0)
	filterLabel:SetText("Filter:")
	filterLabel:SetTextColor(0.85, 0.72, 0.35)

	local searchClearBtn = CreateFrame("Button", nil, searchBar)
	searchClearBtn:SetSize(16, 16)
	searchClearBtn:SetPoint("RIGHT", searchBar, "RIGHT", -5, 0)
	searchClearBtn:Hide()

	local clearText = searchClearBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	clearText:SetPoint("CENTER", 0, 0)
	clearText:SetText("x")
	clearText:SetTextColor(0.82, 0.42, 0.42)
	searchClearBtn.text = clearText

	searchClearBtn:SetScript("OnEnter", function(btn)
		btn.text:SetTextColor(1, 0.25, 0.25)
	end)
	searchClearBtn:SetScript("OnLeave", function(btn)
		btn.text:SetTextColor(0.82, 0.42, 0.42)
	end)

	local searchBox = CreateFrame("EditBox", "OysterChatWorldSearchBox", searchBar)
	searchBox:SetAutoFocus(false)
	if searchBox.ClearFocus then
		searchBox:ClearFocus()
	end
	searchBox:SetFontObject(ChatFontNormal)
	searchBox:SetMaxLetters(100)
	searchBox:SetAltArrowKeyMode(false)
	searchBox:SetPoint("LEFT", filterLabel, "RIGHT", 6, 0)
	searchBox:SetPoint("RIGHT", searchClearBtn, "LEFT", -4, 0)
	searchBox:SetHeight(18)

	local searchPlaceholder = searchBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	searchPlaceholder:SetPoint("LEFT", searchBox, "LEFT", 2, 0)
	searchPlaceholder:SetPoint("RIGHT", searchBox, "RIGHT", -2, 0)
	searchPlaceholder:SetJustifyH("LEFT")
	searchPlaceholder:SetText("Search General, Trade, Services, LFG...")
	searchPlaceholder:SetTextColor(0.48, 0.48, 0.54)

	self.worldSearchQuery = ""

	searchClearBtn:SetScript("OnClick", function()
		searchBox:SetText("")
		searchBox:ClearFocus()
	end)

	searchBox:SetScript("OnTextChanged", function(box)
		local text = box:GetText()
		if addon and addon.IsSecret and addon.IsSecret(text) then
			return
		end
		if type(text) ~= "string" then
			text = ""
		end
		self.worldSearchQuery = text
		if text == "" then
			searchPlaceholder:Show()
			searchClearBtn:Hide()
		else
			searchPlaceholder:Hide()
			searchClearBtn:Show()
		end
		if addon and addon.RenderWorldView then
			addon:RenderWorldView(text)
		end
	end)

	searchBox:SetScript("OnEnterPressed", function(box)
		box:ClearFocus()
	end)
	searchBox:SetScript("OnEscapePressed", function(box)
		box:ClearFocus()
	end)

	local worldScrollFrame = CreateFrame("ScrollingMessageFrame", "OysterChatWorldMessageFrame", worldContainer)
	worldScrollFrame:SetPoint("TOPLEFT", searchBar, "BOTTOMLEFT", 4, -4)
	worldScrollFrame:SetPoint("BOTTOMRIGHT", worldContainer, "BOTTOMRIGHT", -4, 2)
	configureScrollFrame(worldScrollFrame, addon)

	-- Combat Log swap-in-place container (when Utility window is in Combined mode)
	local combatContainer = CreateFrame("Frame", nil, container)
	combatContainer:SetAllPoints()
	combatContainer:Hide()

	local combatHeader = CreateFrame("Frame", nil, combatContainer)
	combatHeader:SetHeight(22)
	combatHeader:SetPoint("TOPLEFT", combatContainer, "TOPLEFT", 0, 0)
	combatHeader:SetPoint("TOPRIGHT", combatContainer, "TOPRIGHT", 0, 0)

	local combatHeaderBg = combatHeader:CreateTexture(nil, "BACKGROUND")
	combatHeaderBg:SetAllPoints()
	combatHeaderBg:SetColorTexture(0.09, 0.09, 0.12, 0.65)

	local combatClearBtn = CreateFrame("Button", nil, combatHeader, "BackdropTemplate")
	combatClearBtn:SetSize(40, 16)
	combatClearBtn:SetPoint("RIGHT", combatHeader, "RIGHT", -4, 0)
	combatClearBtn:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 10,
		edgeSize = 8,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	combatClearBtn:SetBackdropColor(0.12, 0.12, 0.16, 0.9)
	combatClearBtn:SetBackdropBorderColor(0.65, 0.53, 0.25, 0.8)

	local combatClearLabel = combatClearBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	combatClearLabel:SetPoint("CENTER", 0, 0)
	combatClearLabel:SetText("Clear")
	combatClearLabel:SetTextColor(0.90, 0.84, 0.65)

	combatClearBtn:SetScript("OnClick", function()
		self:ClearCombat()
		if addon and addon.ClearCombatLog then
			addon:ClearCombatLog()
		end
	end)

	local combatCopyBtn = createHeaderCopyButton(combatHeader, addon, "COMBAT")
	combatCopyBtn:SetPoint("RIGHT", combatClearBtn, "LEFT", -4, 0)

	local combatTitle = combatHeader:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	combatTitle:SetPoint("LEFT", combatHeader, "LEFT", 6, 0)
	combatTitle:SetPoint("RIGHT", combatCopyBtn, "LEFT", -6, 0)
	combatTitle:SetJustifyH("LEFT")
	if combatTitle.SetWordWrap then
		combatTitle:SetWordWrap(false)
	end
	combatTitle:SetText("# Combat Log")
	combatTitle:SetTextColor(0.95, 0.88, 0.65)

	local combatFilterBar = CreateFrame("Frame", nil, combatContainer)
	combatFilterBar:SetHeight(20)
	combatFilterBar:SetPoint("TOPLEFT", combatHeader, "BOTTOMLEFT", 4, -2)
	combatFilterBar:SetPoint("TOPRIGHT", combatHeader, "BOTTOMRIGHT", -4, -2)

	local combatFilterButtons = {}
	local combatFilterDefs = {
		{ mode = "ALL", label = "All", width = 34 },
		{ mode = "DEATHS", label = "Deaths", width = 50 },
		{ mode = "TO_ME", label = "To Me", width = 48 },
		{ mode = "MY_ACTIONS", label = "My Actions", width = 74 },
	}
	local prevCombatFilterBtn = nil
	for _, fdef in ipairs(combatFilterDefs) do
		local fbtn = CreateFrame("Button", nil, combatFilterBar, "BackdropTemplate")
		fbtn:SetSize(fdef.width, 16)
		if fbtn.RegisterForClicks then
			fbtn:RegisterForClicks("LeftButtonUp")
		end
		if fbtn.SetBackdrop then
			fbtn:SetBackdrop({
				bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
				edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
				tile = true,
				tileSize = 10,
				edgeSize = 8,
				insets = { left = 2, right = 2, top = 2, bottom = 2 },
			})
		end
		if prevCombatFilterBtn then
			fbtn:SetPoint("LEFT", prevCombatFilterBtn, "RIGHT", 4, 0)
		else
			fbtn:SetPoint("LEFT", combatFilterBar, "LEFT", 0, 0)
		end
		local flabel = fbtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		flabel:SetPoint("CENTER", 0, 0)
		flabel:SetText(fdef.label)
		fbtn.label = flabel
		fbtn.mode = fdef.mode
		fbtn:SetScript("OnClick", function()
			self:SetCombatFilterMode(fdef.mode)
			if addon and addon.SelectCombatLogFilter then
				addon:SelectCombatLogFilter(fdef.mode)
			end
		end)
		combatFilterButtons[fdef.mode] = fbtn
		prevCombatFilterBtn = fbtn
	end

	local combatScrollFrame = CreateFrame("ScrollingMessageFrame", "OysterChatMainCombatFrame", combatContainer)
	combatScrollFrame:SetPoint("TOPLEFT", combatFilterBar, "BOTTOMLEFT", 0, -4)
	combatScrollFrame:SetPoint("BOTTOMRIGHT", combatContainer, "BOTTOMRIGHT", -4, 2)
	configureScrollFrame(combatScrollFrame, addon)
	combatScrollFrame:SetMaxLines(300)

	self.container = container
	self.socialContainer = socialContainer
	self.header = header
	self.title = title
	self.scrollFrame = scrollFrame

	self.worldContainer = worldContainer
	self.worldHeader = worldHeader
	self.worldTitle = worldTitle
	self.watchBtn = watchBtn
	self.searchBar = searchBar
	self.searchBox = searchBox
	self.searchPlaceholder = searchPlaceholder
	self.searchClearBtn = searchClearBtn
	self.worldScrollFrame = worldScrollFrame
	self.worldMode = false

	self.combatContainer = combatContainer
	self.combatHeader = combatHeader
	self.combatTitle = combatTitle
	self.combatFilterBar = combatFilterBar
	self.combatFilterButtons = combatFilterButtons
	self.combatFilterMode = "ALL"
	self.combatScrollFrame = combatScrollFrame
	self.combatMode = false

	self.addon = addon
	self:SetCombatFilterMode("ALL")
	return self
end

function MessagePane:SetHeader(titleText)
	if self.title then
		self.title:SetText(titleText or "")
	end
end

function MessagePane:Clear()
	if self.scrollFrame then
		self.scrollFrame:Clear()
	end
end

function MessagePane:AddMessage(text, r, g, b)
	if not self.scrollFrame then
		return
	end
	self.scrollFrame:AddMessage(text, r or 1, g or 1, b or 1)
end

function MessagePane:RenderHistory(entries, formatFn)
	populateScrollFrame(self.scrollFrame, entries, formatFn)
end

function MessagePane:SetWorldMode(isOpen)
	self.worldMode = isOpen and true or false
	if self.worldMode then
		self.combatMode = false
		if self.socialContainer then
			self.socialContainer:Hide()
		end
		if self.combatContainer then
			self.combatContainer:Hide()
		end
		if self.worldContainer then
			self.worldContainer:Show()
		end
	else
		if self.searchBox and self.searchBox.HasFocus and self.searchBox:HasFocus() then
			self.searchBox:ClearFocus()
		end
		if self.worldContainer then
			self.worldContainer:Hide()
		end
		if not self.combatMode and self.socialContainer then
			self.socialContainer:Show()
		end
	end
end

function MessagePane:IsWorldMode()
	return self.worldMode == true
end

function MessagePane:SetCombatMode(isOpen)
	self.combatMode = isOpen and true or false
	if self.combatMode then
		self.worldMode = false
		if self.searchBox and self.searchBox.HasFocus and self.searchBox:HasFocus() then
			self.searchBox:ClearFocus()
		end
		if self.socialContainer then
			self.socialContainer:Hide()
		end
		if self.worldContainer then
			self.worldContainer:Hide()
		end
		if self.combatContainer then
			self.combatContainer:Show()
		end
	else
		if self.combatContainer then
			self.combatContainer:Hide()
		end
		if not self.worldMode and self.socialContainer then
			self.socialContainer:Show()
		end
	end
end

function MessagePane:IsCombatMode()
	return self.combatMode == true
end

function MessagePane:SetCombatFilterMode(mode)
	self.combatFilterMode = (type(mode) == "string" and mode ~= "") and mode or "ALL"
	if not self.combatFilterButtons then
		return
	end
	for btnMode, btn in pairs(self.combatFilterButtons) do
		local isActive = (btnMode == self.combatFilterMode)
		if btn.SetBackdropColor then
			if isActive then
				btn:SetBackdropColor(0.22, 0.17, 0.08, 0.95)
			else
				btn:SetBackdropColor(0.10, 0.10, 0.14, 0.85)
			end
		end
		if btn.SetBackdropBorderColor then
			if isActive then
				btn:SetBackdropBorderColor(0.95, 0.78, 0.35, 0.95)
			else
				btn:SetBackdropBorderColor(0.45, 0.38, 0.20, 0.75)
			end
		end
		if btn.label and btn.label.SetTextColor then
			if isActive then
				btn.label:SetTextColor(1.0, 0.86, 0.38)
			else
				btn.label:SetTextColor(0.72, 0.70, 0.64)
			end
		end
	end
end

function MessagePane:AddCombatMessage(text, r, g, b)
	if not self.combatScrollFrame then
		return
	end
	local atBottom = (not self.combatScrollFrame.AtBottom) or (self.combatScrollFrame:AtBottom() ~= false)
	self.combatScrollFrame:AddMessage(text, r or 1, g or 1, b or 1)
	if atBottom and self.combatScrollFrame.ScrollToBottom then
		self.combatScrollFrame:ScrollToBottom()
	end
end

function MessagePane:RenderCombatHistory(entries, formatFn)
	populateScrollFrame(self.combatScrollFrame, entries, formatFn)
end

function MessagePane:ClearCombat()
	if self.combatScrollFrame then
		self.combatScrollFrame:Clear()
	end
end

function MessagePane:GetCombatScrollFrame()
	return self.combatScrollFrame
end

function MessagePane:SetWorldHeader(titleText)
	if self.worldTitle then
		self.worldTitle:SetText(titleText or "")
	end
end

function MessagePane:SetKeywordWatchEnabled(enabled)
	local btn = self.watchBtn
	if not btn then
		return
	end
	if enabled then
		btn.labelText:SetText("Watch: ON")
		btn.labelText:SetTextColor(0.55, 0.95, 0.50)
		btn:SetBackdropColor(0.10, 0.16, 0.10, 0.90)
		btn:SetBackdropBorderColor(0.45, 0.72, 0.38, 0.90)
		if btn.icon then
			btn.icon:SetDesaturated(false)
			btn.icon:SetVertexColor(1, 1, 1)
		end
	else
		btn.labelText:SetText("Watch: OFF")
		btn.labelText:SetTextColor(0.68, 0.68, 0.72)
		btn:SetBackdropColor(0.12, 0.12, 0.15, 0.90)
		btn:SetBackdropBorderColor(0.45, 0.45, 0.50, 0.78)
		if btn.icon then
			btn.icon:SetDesaturated(true)
			btn.icon:SetVertexColor(0.7, 0.7, 0.7)
		end
	end
end

function MessagePane:GetWorldSearchQuery()
	return self.worldSearchQuery or ""
end

function MessagePane:ClearWorldSearch()
	self.worldSearchQuery = ""
	if self.searchBox then
		self.searchBox:SetText("")
	end
	if self.searchPlaceholder then
		self.searchPlaceholder:Show()
	end
	if self.searchClearBtn then
		self.searchClearBtn:Hide()
	end
end

function MessagePane:AddWorldMessage(text, r, g, b)
	if not self.worldScrollFrame then
		return
	end
	self.worldScrollFrame:AddMessage(text, r or 1, g or 1, b or 1)
end

function MessagePane:RenderWorldHistory(entries, formatFn)
	populateScrollFrame(self.worldScrollFrame, entries, formatFn)
end

function MessagePane:GetFrame()
	return self.container
end

function MessagePane:GetContainer()
	return self.container
end

function MessagePane:GetScrollFrame()
	return self.scrollFrame
end

function MessagePane:GetWorldScrollFrame()
	return self.worldScrollFrame
end
