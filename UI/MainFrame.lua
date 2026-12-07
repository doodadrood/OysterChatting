local addonName, ns = ...
ns = ns or {}
ns.UI = ns.UI or {}

local MainFrame = {}
ns.UI.MainFrame = MainFrame

local CLASSIC_BACKDROP = {
	bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = true,
	tileSize = 16,
	edgeSize = 14,
	insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local QUICK_STRIP_PILLS = {
	{ key = "G", label = "G", name = "Guild" },
	{ key = "P", label = "P", name = "Party" },
	{ key = "R", label = "R", name = "Raid" },
	{ key = "S", label = "S", name = "Say / Yell" },
}

function ns.UI.ApplyClassicBackdrop(frame, bgAlpha, borderAlpha)
	if not frame or not frame.SetBackdrop then
		return
	end
	frame:SetBackdrop(CLASSIC_BACKDROP)
	frame:SetBackdropColor(0.05, 0.05, 0.07, bgAlpha ~= nil and bgAlpha or 0.85)
	frame:SetBackdropBorderColor(0.78, 0.65, 0.32, borderAlpha ~= nil and borderAlpha or 0.95)
end

local function createPillButton(parent, pill, addon)
	local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
	btn:SetSize(24, 18)
	btn:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 12,
		edgeSize = 10,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	btn:SetBackdropColor(0.12, 0.14, 0.18, 0.9)
	btn:SetBackdropBorderColor(0.65, 0.55, 0.28, 0.85)

	local text = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	text:SetPoint("CENTER", 0, 0)
	text:SetText(pill.label)
	btn.labelText = text
	btn.pillKey = pill.key
	btn.pillLabel = pill.label
	btn.pillName = pill.name

	btn:SetScript("OnClick", function()
		if addon and addon.ToggleQuickStrip then
			addon:ToggleQuickStrip(pill.key)
		end
	end)

	btn:SetScript("OnEnter", function(self)
		if not GameTooltip then
			return
		end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(self.pillName .. " in Home Feed", 1, 0.82, 0)
		local excluded = addon and addon.router and addon.router:IsQuickStripExcluded(self.pillKey)
		if excluded then
			GameTooltip:AddLine("Muted in Home (still logged in sidebar). Click to restore.", 0.9, 0.35, 0.35, true)
		else
			GameTooltip:AddLine("Active in Home. Click to mute from Home feed.", 0.75, 0.85, 0.95, true)
		end
		GameTooltip:Show()
	end)

	btn:SetScript("OnLeave", function()
		if GameTooltip then
			GameTooltip:Hide()
		end
	end)

	return btn
end

function MainFrame:Create(addon)
	if self.frame then
		return self.frame
	end

	local frame = CreateFrame("Frame", "OysterChatMainFrame", UIParent, "BackdropTemplate")
	frame:SetSize(560, 340)
	frame:SetMovable(true)
	frame:SetResizable(true)
	frame:SetClampedToScreen(true)
	frame:SetFrameStrata("MEDIUM")
	if frame.SetResizeBounds then
		frame:SetResizeBounds(420, 260, 1000, 700)
	elseif frame.SetMinResize then
		frame:SetMinResize(420, 260)
		frame:SetMaxResize(1000, 700)
	end

	ns.UI.ApplyClassicBackdrop(frame, 0.85)

	if addon and addon.RestoreFramePosition then
		addon:RestoreFramePosition("main", frame, {
			point = "BOTTOMLEFT",
			relPoint = "BOTTOMLEFT",
			x = 24,
			y = 42,
			width = 560,
			height = 340,
		})
	else
		frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 24, 42)
	end

	-- Header Bar
	local header = CreateFrame("Frame", nil, frame)
	header:SetHeight(28)
	header:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -5)
	header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -5)
	header:EnableMouse(true)
	header:RegisterForDrag("LeftButton")
	header:SetScript("OnDragStart", function()
		if InCombatLockdown and InCombatLockdown() then
			return
		end
		frame:StartMoving()
	end)
	header:SetScript("OnDragStop", function()
		frame:StopMovingOrSizing()
		if addon and addon.SaveFramePosition then
			addon:SaveFramePosition("main", frame)
		end
	end)
	frame.header = header

	local headerBg = header:CreateTexture(nil, "BACKGROUND")
	headerBg:SetAllPoints()
	headerBg:SetColorTexture(0.08, 0.08, 0.11, 0.85)

	local headerSep = frame:CreateTexture(nil, "BORDER")
	headerSep:SetHeight(1)
	headerSep:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
	headerSep:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)
	headerSep:SetColorTexture(0.65, 0.53, 0.25, 0.65)

	local sidebarToggleBtn = CreateFrame("Button", nil, header, "BackdropTemplate")
	sidebarToggleBtn:SetSize(20, 18)
	sidebarToggleBtn:SetPoint("LEFT", header, "LEFT", 6, 0)
	if sidebarToggleBtn.RegisterForClicks then
		sidebarToggleBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	end
	sidebarToggleBtn:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 10,
		edgeSize = 8,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	sidebarToggleBtn:SetBackdropColor(0.12, 0.14, 0.18, 0.9)
	sidebarToggleBtn:SetBackdropBorderColor(0.65, 0.55, 0.28, 0.85)

	local toggleText = sidebarToggleBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	toggleText:SetPoint("CENTER", 0, 0)
	toggleText:SetText("<")
	toggleText:SetTextColor(0.96, 0.88, 0.62)
	sidebarToggleBtn.labelText = toggleText

	sidebarToggleBtn:SetScript("OnClick", function(_, button)
		if button == "RightButton" then
			if addon and addon.ToggleSidebarCompact then
				addon:ToggleSidebarCompact()
			else
				self:SetSidebarMode(self.sidebarMode == "compact" and "expanded" or "compact")
			end
			return
		end
		if addon and addon.ToggleSidebarCollapsed then
			addon:ToggleSidebarCollapsed()
		else
			self:SetSidebarMode(self.sidebarMode == "expanded" and "collapsed" or "expanded")
		end
	end)
	sidebarToggleBtn:SetScript("OnEnter", function(btn)
		btn:SetBackdropColor(0.20, 0.22, 0.28, 0.96)
		if GameTooltip then
			GameTooltip:SetOwner(btn, "ANCHOR_TOP")
			local modeLabel = "Expanded"
			if self.sidebarMode == "collapsed" then
				modeLabel = "Collapsed"
			elseif self.sidebarMode == "compact" then
				modeLabel = "Compact Icon Strip"
			end
			GameTooltip:AddLine("Channels Sidebar (" .. modeLabel .. ")", 1, 0.82, 0)
			GameTooltip:AddLine("Left-click: Expand / Collapse sidebar", 0.75, 0.85, 0.95, true)
			GameTooltip:AddLine("Right-click: Toggle compact icon strip (v)", 0.75, 0.85, 0.95, true)
			if (self.unreadDMCount or 0) > 0 then
				GameTooltip:AddLine("Unread Direct Messages: " .. tostring(self.unreadDMCount), 1.0, 0.55, 1.0, true)
			end
			GameTooltip:Show()
		end
	end)
	sidebarToggleBtn:SetScript("OnLeave", function(btn)
		self:SetSidebarUnreadDMCount(self.unreadDMCount)
		if GameTooltip then
			GameTooltip:Hide()
		end
	end)
	frame.sidebarToggleBtn = sidebarToggleBtn

	local iconBtn = CreateFrame("Button", nil, header)
	iconBtn:SetSize(18, 18)
	iconBtn:SetPoint("LEFT", sidebarToggleBtn, "RIGHT", 5, 0)
	if iconBtn.RegisterForClicks then
		iconBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	end

	local icon = iconBtn:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	icon:SetTexture("Interface\\Icons\\INV_Misc_Shell_03")
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	local iconHighlight = iconBtn:CreateTexture(nil, "HIGHLIGHT")
	iconHighlight:SetAllPoints()
	iconHighlight:SetColorTexture(1, 0.88, 0.45, 0.25)

	iconBtn:SetScript("OnClick", function()
		if addon and addon.OpenConfig then
			addon:OpenConfig()
		end
	end)
	iconBtn:SetScript("OnEnter", function(btn)
		if GameTooltip and GameTooltip.SetOwner then
			GameTooltip:SetOwner(btn, "ANCHOR_TOP")
			GameTooltip:AddLine("OysterChat Settings", 1, 0.82, 0)
			GameTooltip:AddLine("Click to open OysterChat options.", 0.75, 0.85, 0.95, true)
			GameTooltip:Show()
		end
	end)
	iconBtn:SetScript("OnLeave", function()
		if GameTooltip and GameTooltip.Hide then
			GameTooltip:Hide()
		end
	end)
	frame.iconBtn = iconBtn
	frame.icon = icon

	local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	title:SetPoint("LEFT", iconBtn, "RIGHT", 6, 0)
	title:SetText("OysterChat")
	title:SetTextColor(1, 0.84, 0.35)
	frame.title = title

	local bgModeBadge = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	bgModeBadge:SetPoint("RIGHT", header, "RIGHT", -8, 0)
	bgModeBadge:SetText("Blizzard Chat Restriction")
	bgModeBadge:SetTextColor(0.95, 0.78, 0.35)
	if bgModeBadge.Hide then
		bgModeBadge:Hide()
	end
	frame.bgModeBadge = bgModeBadge

	-- World / Trade Toggle Button (top-right, Phase 3 swap & keyword alert)
	local worldBtn = CreateFrame("Button", nil, header, "BackdropTemplate")
	worldBtn:SetSize(114, 20)
	worldBtn:SetPoint("RIGHT", header, "RIGHT", -4, 0)
	worldBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	worldBtn:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 12,
		edgeSize = 10,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	worldBtn:SetBackdropColor(0.10, 0.12, 0.16, 0.9)
	worldBtn:SetBackdropBorderColor(0.75, 0.62, 0.30, 0.9)

	local worldGlow = worldBtn:CreateTexture(nil, "ARTWORK")
	worldGlow:SetPoint("TOPLEFT", worldBtn, "TOPLEFT", 2, -2)
	worldGlow:SetPoint("BOTTOMRIGHT", worldBtn, "BOTTOMRIGHT", -2, 2)
	worldGlow:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
	worldGlow:SetBlendMode("ADD")
	worldGlow:SetVertexColor(1.0, 0.80, 0.18, 0.85)
	worldGlow:Hide()
	worldBtn.glowTexture = worldGlow

	local glowAnim = worldGlow:CreateAnimationGroup()
	glowAnim:SetLooping("BOUNCE")
	local alphaAnim = glowAnim:CreateAnimation("Alpha")
	alphaAnim:SetFromAlpha(0.15)
	alphaAnim:SetToAlpha(0.80)
	alphaAnim:SetDuration(0.85)
	alphaAnim:SetSmoothing("IN_OUT")
	worldBtn.glowAnim = glowAnim

	local worldText = worldBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	worldText:SetPoint("CENTER", 0, 0)
	worldText:SetText("World / Trade")
	worldText:SetTextColor(0.95, 0.88, 0.65)
	worldBtn.labelText = worldText

	local initialMode = (addon and addon.GetSidebarMode and addon:GetSidebarMode()) or "expanded"
	self.addon = addon
	self.sidebarMode = initialMode
	self.sidebarCollapsed = (initialMode == "collapsed")
	self.unreadDMCount = 0
	self.worldDrawerOpen = false
	self.worldGlowActive = false
	self.worldGlowKeyword = nil
	self.worldGlowHits = 0
	self.worldBtnHovered = false

	worldBtn:SetScript("OnClick", function(btn, button)
		if button == "RightButton" then
			if addon and addon.ToggleKeywordPopup then
				addon:ToggleKeywordPopup(btn)
			elseif addon and addon.ToggleKeywordWatch then
				addon:ToggleKeywordWatch()
			end
		else
			if addon and addon.OnWorldToggleClicked then
				addon:OnWorldToggleClicked()
			end
		end
	end)
	worldBtn:SetScript("OnEnter", function(btn)
		self.worldBtnHovered = true
		self:UpdateWorldButtonVisuals()
		if not GameTooltip then
			return
		end
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:AddLine("World / Trade Drawer", 1, 0.82, 0)
		if self.worldDrawerOpen then
			GameTooltip:AddLine("Left-click: Return to Social chat", 0.75, 0.85, 0.95, true)
		else
			GameTooltip:AddLine("Left-click: Swap to General, Trade, Services, LFG", 0.75, 0.85, 0.95, true)
		end
		local watchOn = addon and addon.IsKeywordWatchEnabled and addon:IsKeywordWatchEnabled()
		local keywords = addon and addon.GetKeywords and addon:GetKeywords() or {}
		local kwList = (#keywords > 0) and table.concat(keywords, ", ") or "(none)"
		if watchOn then
			GameTooltip:AddLine("Keyword Watcher: ON (" .. kwList .. ")", 0.45, 0.95, 0.45, true)
		else
			GameTooltip:AddLine("Keyword Watcher: OFF", 0.70, 0.70, 0.72, true)
		end
		GameTooltip:AddLine("Right-click: Configure keyword watcher & phrases", 0.65, 0.65, 0.70, true)
		if self.worldGlowActive and self.worldGlowKeyword then
			GameTooltip:AddLine("Keyword hit: \"" .. tostring(self.worldGlowKeyword) .. "\" (" .. tostring(self.worldGlowHits or 1) .. ")", 1, 0.85, 0.25, true)
		end
		GameTooltip:Show()
	end)
	worldBtn:SetScript("OnLeave", function()
		self.worldBtnHovered = false
		self:UpdateWorldButtonVisuals()
		if GameTooltip then
			GameTooltip:Hide()
		end
	end)
	frame.worldButton = worldBtn

	-- Combat Log Toggle Button (right next to World / Trade in Combined mode)
	local combatBtn = CreateFrame("Button", nil, header, "BackdropTemplate")
	combatBtn:SetSize(58, 20)
	combatBtn:SetPoint("RIGHT", worldBtn, "LEFT", -4, 0)
	combatBtn:RegisterForClicks("LeftButtonUp")
	combatBtn:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 12,
		edgeSize = 10,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	combatBtn:SetBackdropColor(0.10, 0.12, 0.16, 0.9)
	combatBtn:SetBackdropBorderColor(0.75, 0.62, 0.30, 0.9)

	local combatText = combatBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	combatText:SetPoint("CENTER", 0, 0)
	combatText:SetText("Combat")
	combatText:SetTextColor(0.95, 0.88, 0.65)
	combatBtn.labelText = combatText

	self.combatDrawerOpen = false
	self.combatBtnHovered = false
	self.combatButtonVisible = true

	combatBtn:SetScript("OnClick", function()
		if addon and addon.OnCombatToggleClicked then
			addon:OnCombatToggleClicked()
		end
	end)
	combatBtn:SetScript("OnEnter", function(btn)
		self.combatBtnHovered = true
		self:UpdateCombatButtonVisuals()
		if not GameTooltip then
			return
		end
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:AddLine("Combat Log", 1, 0.82, 0)
		if self.combatDrawerOpen then
			GameTooltip:AddLine("Left-click: Return to Social chat", 0.75, 0.85, 0.95, true)
		else
			GameTooltip:AddLine("Left-click: Swap to Combat Log (All, Deaths, To Me, My Actions)", 0.75, 0.85, 0.95, true)
		end
		GameTooltip:Show()
	end)
	combatBtn:SetScript("OnLeave", function()
		self.combatBtnHovered = false
		self:UpdateCombatButtonVisuals()
		if GameTooltip then
			GameTooltip:Hide()
		end
	end)
	frame.combatButton = combatBtn

	-- Quick-Strip Filter Pills ([G] [P] [R] [S])
	local pillsHolder = CreateFrame("Frame", nil, header)
	pillsHolder:SetSize(112, 20)
	pillsHolder:SetPoint("RIGHT", combatBtn, "LEFT", -6, 0)
	frame.pillsHolder = pillsHolder
	frame.quickStripPills = {}

	local prevPill = nil
	for _, pillDef in ipairs(QUICK_STRIP_PILLS) do
		local pillBtn = createPillButton(pillsHolder, pillDef, addon)
		if prevPill then
			pillBtn:SetPoint("LEFT", prevPill, "RIGHT", 4, 0)
		else
			pillBtn:SetPoint("LEFT", pillsHolder, "LEFT", 0, 0)
		end
		frame.quickStripPills[pillDef.key] = pillBtn
		prevPill = pillBtn
	end

	-- Body Container
	local body = CreateFrame("Frame", nil, frame)
	body:SetPoint("TOPLEFT", headerSep, "BOTTOMLEFT", 0, -2)
	body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 6)
	frame.body = body

	-- Left Sidebar Container
	local sidebarContainer = CreateFrame("Frame", nil, body)
	sidebarContainer:SetWidth((self.sidebarMode == "compact") and 42 or 148)
	sidebarContainer:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
	sidebarContainer:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
	frame.sidebarContainer = sidebarContainer

	local divider = body:CreateTexture(nil, "BORDER")
	divider:SetWidth(1)
	divider:SetPoint("TOPLEFT", sidebarContainer, "TOPRIGHT", 2, 0)
	divider:SetPoint("BOTTOMLEFT", sidebarContainer, "BOTTOMRIGHT", 2, 0)
	divider:SetColorTexture(0.65, 0.53, 0.25, 0.55)
	frame.divider = divider

	-- Right Container (MessagePane + InputBar)
	local rightContainer = CreateFrame("Frame", nil, body)
	rightContainer:SetPoint("TOPLEFT", divider, "TOPRIGHT", 4, 0)
	rightContainer:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
	frame.rightContainer = rightContainer

	local inputContainer = CreateFrame("Frame", nil, rightContainer)
	inputContainer:SetHeight(28)
	inputContainer:SetPoint("BOTTOMLEFT", rightContainer, "BOTTOMLEFT", 0, 0)
	inputContainer:SetPoint("BOTTOMRIGHT", rightContainer, "BOTTOMRIGHT", 0, 0)
	frame.inputContainer = inputContainer

	local paneContainer = CreateFrame("Frame", nil, rightContainer)
	paneContainer:SetPoint("TOPLEFT", rightContainer, "TOPLEFT", 0, 0)
	paneContainer:SetPoint("TOPRIGHT", rightContainer, "TOPRIGHT", 0, 0)
	paneContainer:SetPoint("BOTTOM", inputContainer, "TOP", 0, 4)
	frame.paneContainer = paneContainer

	-- Bottom-Right Resize Grip
	local resizeGrip = CreateFrame("Button", nil, frame)
	resizeGrip:SetSize(16, 16)
	resizeGrip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
	resizeGrip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	resizeGrip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	resizeGrip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	resizeGrip:SetScript("OnMouseDown", function(_, button)
		if button == "LeftButton" and not (InCombatLockdown and InCombatLockdown()) then
			frame:StartSizing("BOTTOMRIGHT")
		end
	end)
	resizeGrip:SetScript("OnMouseUp", function()
		frame:StopMovingOrSizing()
		if addon and addon.SaveFramePosition then
			addon:SaveFramePosition("main", frame)
		end
	end)
	frame.resizeGrip = resizeGrip

	self.frame = frame
	self:SetSidebarMode(self.sidebarMode)
	return frame
end

function MainFrame:UpdateQuickStripPills(router)
	if not self.frame or not self.frame.quickStripPills or not router then
		return
	end
	for key, btn in pairs(self.frame.quickStripPills) do
		local excluded = router:IsQuickStripExcluded(key)
		if excluded then
			btn.labelText:SetText("-" .. btn.pillLabel)
			btn.labelText:SetTextColor(0.85, 0.35, 0.35)
			btn:SetBackdropColor(0.18, 0.08, 0.08, 0.9)
			btn:SetBackdropBorderColor(0.55, 0.25, 0.25, 0.85)
		else
			btn.labelText:SetText(btn.pillLabel)
			btn.labelText:SetTextColor(0.98, 0.85, 0.42)
			btn:SetBackdropColor(0.12, 0.14, 0.18, 0.9)
			btn:SetBackdropBorderColor(0.65, 0.55, 0.28, 0.85)
		end
	end
end

function MainFrame:UpdateWorldButtonVisuals()
	local btn = self.frame and self.frame.worldButton
	if not btn then
		return
	end
	if self.worldDrawerOpen then
		if self.worldBtnHovered then
			btn:SetBackdropColor(0.30, 0.25, 0.13, 0.98)
		else
			btn:SetBackdropColor(0.24, 0.20, 0.10, 0.95)
		end
		btn:SetBackdropBorderColor(1.0, 0.84, 0.35, 1.0)
		btn.labelText:SetTextColor(1.0, 0.94, 0.65)
	elseif self.worldGlowActive then
		if self.worldBtnHovered then
			btn:SetBackdropColor(0.26, 0.21, 0.10, 0.98)
		else
			btn:SetBackdropColor(0.20, 0.16, 0.08, 0.95)
		end
		btn:SetBackdropBorderColor(1.0, 0.82, 0.22, 1.0)
		btn.labelText:SetTextColor(1.0, 0.92, 0.55)
	else
		if self.worldBtnHovered then
			btn:SetBackdropColor(0.18, 0.20, 0.26, 0.95)
		else
			btn:SetBackdropColor(0.10, 0.12, 0.16, 0.9)
		end
		btn:SetBackdropBorderColor(0.75, 0.62, 0.30, 0.9)
		btn.labelText:SetTextColor(0.95, 0.88, 0.65)
	end
end

function MainFrame:SetWorldDrawerOpen(isOpen)
	self.worldDrawerOpen = isOpen and true or false
	if self.worldDrawerOpen then
		self:SetWorldGlow(false)
	else
		self:UpdateWorldButtonVisuals()
	end
end

function MainFrame:UpdateCombatButtonVisuals()
	local btn = self.frame and self.frame.combatButton
	if not btn then
		return
	end
	if self.combatDrawerOpen then
		if self.combatBtnHovered then
			btn:SetBackdropColor(0.30, 0.25, 0.13, 0.98)
		else
			btn:SetBackdropColor(0.24, 0.20, 0.10, 0.95)
		end
		btn:SetBackdropBorderColor(1.0, 0.84, 0.35, 1.0)
		btn.labelText:SetTextColor(1.0, 0.94, 0.65)
	else
		if self.combatBtnHovered then
			btn:SetBackdropColor(0.18, 0.20, 0.26, 0.95)
		else
			btn:SetBackdropColor(0.10, 0.12, 0.16, 0.9)
		end
		btn:SetBackdropBorderColor(0.75, 0.62, 0.30, 0.9)
		btn.labelText:SetTextColor(0.95, 0.88, 0.65)
	end
end

function MainFrame:SetCombatDrawerOpen(isOpen)
	self.combatDrawerOpen = isOpen and true or false
	self:UpdateCombatButtonVisuals()
end

function MainFrame:SetCombatButtonVisible(visible)
	self.combatButtonVisible = visible and true or false
	local frame = self.frame
	if not frame then
		return
	end
	local btn = frame.combatButton
	if btn then
		if self.combatButtonVisible and btn.Show then
			btn:Show()
		elseif not self.combatButtonVisible and btn.Hide then
			btn:Hide()
		end
	end
	if frame.pillsHolder and frame.pillsHolder.ClearAllPoints and frame.pillsHolder.SetPoint then
		frame.pillsHolder:ClearAllPoints()
		if self.combatButtonVisible and btn then
			frame.pillsHolder:SetPoint("RIGHT", btn, "LEFT", -6, 0)
		elseif frame.worldButton then
			frame.pillsHolder:SetPoint("RIGHT", frame.worldButton, "LEFT", -8, 0)
		end
	end
end

function MainFrame:SetWorldGlow(active, keyword, hitCount)
	self.worldGlowActive = active and true or false
	if self.worldGlowActive then
		self.worldGlowKeyword = keyword
		self.worldGlowHits = hitCount or 1
	else
		self.worldGlowKeyword = nil
		self.worldGlowHits = 0
	end

	local btn = self.frame and self.frame.worldButton
	if btn and btn.glowTexture and btn.glowAnim then
		if self.worldGlowActive then
			btn.glowTexture:Show()
			if not btn.glowAnim:IsPlaying() then
				btn.glowAnim:Play()
			end
		else
			if btn.glowAnim:IsPlaying() then
				btn.glowAnim:Stop()
			end
			btn.glowTexture:Hide()
		end
	end
	self:UpdateWorldButtonVisuals()
end

function MainFrame:SetSidebarMode(mode)
	local valid = (mode == "collapsed" or mode == "compact") and mode or "expanded"
	self.sidebarMode = valid
	self.sidebarCollapsed = (valid == "collapsed")
	local frame = self.frame
	if not frame then
		return
	end
	if valid == "collapsed" then
		if frame.sidebarContainer and frame.sidebarContainer.Hide then
			frame.sidebarContainer:Hide()
		end
		if frame.divider and frame.divider.Hide then
			frame.divider:Hide()
		end
		if frame.rightContainer and frame.body then
			frame.rightContainer:ClearAllPoints()
			frame.rightContainer:SetPoint("TOPLEFT", frame.body, "TOPLEFT", 2, 0)
			frame.rightContainer:SetPoint("BOTTOMRIGHT", frame.body, "BOTTOMRIGHT", 0, 0)
		end
	else
		if frame.sidebarContainer then
			if frame.sidebarContainer.SetWidth then
				frame.sidebarContainer:SetWidth(valid == "compact" and 42 or 148)
			end
			if frame.sidebarContainer.Show then
				frame.sidebarContainer:Show()
			end
		end
		if frame.divider and frame.divider.Show then
			frame.divider:Show()
		end
		if frame.rightContainer and frame.divider and frame.body then
			frame.rightContainer:ClearAllPoints()
			frame.rightContainer:SetPoint("TOPLEFT", frame.divider, "TOPRIGHT", 4, 0)
			frame.rightContainer:SetPoint("BOTTOMRIGHT", frame.body, "BOTTOMRIGHT", 0, 0)
		end
	end
	self:SetSidebarUnreadDMCount(self.unreadDMCount)
end

function MainFrame:SetSidebarCollapsed(collapsed)
	self:SetSidebarMode(collapsed and "collapsed" or "expanded")
end

function MainFrame:SetSidebarUnreadDMCount(count)
	self.unreadDMCount = (type(count) == "number" and count > 0) and math.floor(count) or 0
	local frame = self.frame
	local btn = frame and frame.sidebarToggleBtn
	if not btn then
		return
	end
	local mode = self.sidebarMode or (self.sidebarCollapsed and "collapsed" or "expanded")
	if mode == "collapsed" and self.unreadDMCount > 0 then
		if btn.labelText then
			btn.labelText:SetText(">!")
			btn.labelText:SetTextColor(1.0, 0.55, 1.0)
		end
		if btn.SetBackdropColor then
			btn:SetBackdropColor(0.26, 0.10, 0.26, 0.95)
		end
		if btn.SetBackdropBorderColor then
			btn:SetBackdropBorderColor(0.95, 0.45, 0.95, 0.95)
		end
	else
		local glyph = "<"
		if mode == "collapsed" then
			glyph = ">"
		elseif mode == "compact" then
			glyph = "v"
		end
		if btn.labelText then
			btn.labelText:SetText(glyph)
			btn.labelText:SetTextColor(0.96, 0.88, 0.62)
		end
		if btn.SetBackdropColor then
			btn:SetBackdropColor(0.12, 0.14, 0.18, 0.9)
		end
		if btn.SetBackdropBorderColor then
			btn:SetBackdropBorderColor(0.65, 0.55, 0.28, 0.85)
		end
	end
end

function MainFrame:SetBGNativeMode(active)
	self.bgNativeMode = active and true or false
	local frame = self.frame
	if not frame then
		return
	end
	if self.bgNativeMode then
		if not self.savedFrameStrata and frame.GetFrameStrata then
			self.savedFrameStrata = frame:GetFrameStrata()
		end
		if frame.SetFrameStrata then
			frame:SetFrameStrata("BACKGROUND")
		end
		for _, w in ipairs({ frame.body, frame.sidebarToggleBtn, frame.worldButton, frame.combatButton, frame.pillsHolder }) do
			if w and w.Hide then
				w:Hide()
			end
		end
		if frame.bgModeBadge and frame.bgModeBadge.Show then
			frame.bgModeBadge:Show()
		end
		if frame.iconBtn and frame.header and frame.iconBtn.ClearAllPoints and frame.iconBtn.SetPoint then
			frame.iconBtn:ClearAllPoints()
			frame.iconBtn:SetPoint("LEFT", frame.header, "LEFT", 6, 0)
		end
	else
		if frame.SetFrameStrata then
			frame:SetFrameStrata(self.savedFrameStrata or "MEDIUM")
		end
		self.savedFrameStrata = nil
		for _, w in ipairs({ frame.body, frame.sidebarToggleBtn, frame.worldButton, frame.pillsHolder }) do
			if w and w.Show then
				w:Show()
			end
		end
		self:SetCombatButtonVisible(self.combatButtonVisible)
		if frame.bgModeBadge and frame.bgModeBadge.Hide then
			frame.bgModeBadge:Hide()
		end
		if frame.iconBtn and frame.sidebarToggleBtn and frame.iconBtn.ClearAllPoints and frame.iconBtn.SetPoint then
			frame.iconBtn:ClearAllPoints()
			frame.iconBtn:SetPoint("LEFT", frame.sidebarToggleBtn, "RIGHT", 5, 0)
		end
	end
end

function MainFrame:GetFrame()
	return self.frame
end
