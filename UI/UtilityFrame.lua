local addonName, ns = ...
ns = ns or {}
ns.UI = ns.UI or {}

local UtilityFrame = {}
ns.UI.UtilityFrame = UtilityFrame

function UtilityFrame:Create(addon)
	if self.frame then
		return self.frame
	end

	local frame = CreateFrame("Frame", "OysterChatUtilityFrame", UIParent, "BackdropTemplate")
	frame:SetSize(340, 200)
	frame:SetMovable(true)
	frame:SetResizable(true)
	frame:SetClampedToScreen(true)
	frame:SetFrameStrata("BACKGROUND")
	if frame.SetFrameLevel then
		frame:SetFrameLevel(1)
	end
	if frame.SetToplevel then
		frame:SetToplevel(false)
	end
	if frame.SetResizeBounds then
		frame:SetResizeBounds(265, 140, 700, 500)
	elseif frame.SetMinResize then
		frame:SetMinResize(265, 140)
		frame:SetMaxResize(700, 500)
	end

	if ns.UI.ApplyClassicBackdrop then
		ns.UI.ApplyClassicBackdrop(frame, 0.40, 0.52)
	end

	if addon and addon.RestoreFramePosition then
		addon:RestoreFramePosition("utility", frame, {
			point = "BOTTOMRIGHT",
			relPoint = "BOTTOMRIGHT",
			x = -24,
			y = 42,
			width = 340,
			height = 200,
		})
	else
		frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -24, 42)
	end

	-- Header bar
	local header = CreateFrame("Frame", nil, frame)
	header:SetHeight(24)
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
			addon:SaveFramePosition("utility", frame)
		end
	end)

	local headerBg = header:CreateTexture(nil, "BACKGROUND")
	headerBg:SetAllPoints()
	headerBg:SetColorTexture(0.08, 0.08, 0.11, 0.85)

	local headerSep = frame:CreateTexture(nil, "BORDER")
	headerSep:SetHeight(1)
	headerSep:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
	headerSep:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)
	headerSep:SetColorTexture(0.65, 0.53, 0.25, 0.65)

	local function createTabButton(text, width)
		local btn = CreateFrame("Button", nil, header, "BackdropTemplate")
		btn:SetSize(width, 18)
		if btn.RegisterForClicks then
			btn:RegisterForClicks("LeftButtonUp")
		end
		if btn.SetBackdrop then
			btn:SetBackdrop({
				bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
				edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
				tile = true,
				tileSize = 10,
				edgeSize = 8,
				insets = { left = 2, right = 2, top = 2, bottom = 2 },
			})
		end
		local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		label:SetPoint("CENTER", 0, 0)
		label:SetText(text)
		btn.label = label
		return btn
	end

	local lootTabBtn = createTabButton("Loot & System", 96)
	lootTabBtn:SetPoint("LEFT", header, "LEFT", 4, 0)
	lootTabBtn:SetScript("OnClick", function()
		self:SetActiveTab("UTILITY")
	end)

	local combatTabBtn = createTabButton("Combat", 56)
	combatTabBtn:SetPoint("LEFT", lootTabBtn, "RIGHT", 4, 0)
	combatTabBtn:SetScript("OnClick", function()
		self:SetActiveTab("COMBAT")
	end)

	local clearBtn = CreateFrame("Button", nil, header, "BackdropTemplate")
	clearBtn:SetSize(40, 16)
	clearBtn:SetPoint("RIGHT", header, "RIGHT", -4, 0)
	clearBtn:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 10,
		edgeSize = 8,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	clearBtn:SetBackdropColor(0.12, 0.12, 0.16, 0.9)
	clearBtn:SetBackdropBorderColor(0.65, 0.53, 0.25, 0.8)

	local clearText = clearBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	clearText:SetPoint("CENTER", 0, 0)
	clearText:SetText("Clear")
	clearText:SetTextColor(0.90, 0.84, 0.65)

	clearBtn:SetScript("OnClick", function()
		if self.activeTab == "COMBAT" then
			self:ClearCombat()
			if addon and addon.ClearCombatLog then
				addon:ClearCombatLog()
			end
		else
			self:Clear()
			if addon and addon.history then
				addon.history:Clear("UTILITY")
			end
		end
	end)

	local copyBtn = CreateFrame("Button", nil, header, "BackdropTemplate")
	copyBtn:SetSize(40, 16)
	copyBtn:SetPoint("RIGHT", clearBtn, "LEFT", -4, 0)
	copyBtn:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 10,
		edgeSize = 8,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	copyBtn:SetBackdropColor(0.12, 0.12, 0.16, 0.9)
	copyBtn:SetBackdropBorderColor(0.65, 0.53, 0.25, 0.8)

	local copyText = copyBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	copyText:SetPoint("CENTER", 0, 0)
	copyText:SetText("Copy")
	copyText:SetTextColor(0.90, 0.84, 0.65)

	copyBtn:SetScript("OnClick", function()
		if addon and addon.OpenCopyPopup then
			addon:OpenCopyPopup(self.activeTab == "COMBAT" and "COMBAT" or "UTILITY")
		end
	end)

	-- Combat sub-tab filter bar ("What Happened", "My Actions", "All")
	local combatFilterBar = CreateFrame("Frame", nil, frame)
	combatFilterBar:SetHeight(20)
	combatFilterBar:SetPoint("TOPLEFT", headerSep, "BOTTOMLEFT", 4, -2)
	combatFilterBar:SetPoint("TOPRIGHT", headerSep, "BOTTOMRIGHT", -4, -2)
	if combatFilterBar.Hide then
		combatFilterBar:Hide()
	end

	local combatFilterButtons = {}
	local filterDefs = {
		{ mode = "ALL", label = "All", width = 34 },
		{ mode = "DEATHS", label = "Deaths", width = 50 },
		{ mode = "TO_ME", label = "To Me", width = 48 },
		{ mode = "MY_ACTIONS", label = "My Actions", width = 74 },
	}
	local prevFilterBtn = nil
	for _, fdef in ipairs(filterDefs) do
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
		if prevFilterBtn then
			fbtn:SetPoint("LEFT", prevFilterBtn, "RIGHT", 4, 0)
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
		prevFilterBtn = fbtn
	end

	local function configureUtilityScroll(sf, maxLines)
		sf:SetFontObject(ChatFontNormal)
		sf:SetFading(false)
		sf:SetMaxLines(maxLines)
		sf:SetJustifyH("LEFT")
		sf:SetIndentedWordWrap(true)
		sf:SetHyperlinksEnabled(true)
		sf:SetScript("OnHyperlinkClick", function(_, link, text, button)
			if addon and addon.HandleHyperlinkClick then
				addon:HandleHyperlinkClick(link, text, button)
			elseif SetItemRef then
				local chatFrame = DEFAULT_CHAT_FRAME or ChatFrame1
				if chatFrame then
					SetItemRef(link, text, button, chatFrame)
				end
			end
		end)
		sf:EnableMouseWheel(true)
		sf:SetScript("OnMouseWheel", function(s, delta)
			if IsShiftKeyDown and IsShiftKeyDown() then
				if delta > 0 then
					s:ScrollToTop()
				else
					s:ScrollToBottom()
				end
				return
			end
			if delta > 0 then
				s:ScrollUp()
				s:ScrollUp()
				s:ScrollUp()
			else
				s:ScrollDown()
				s:ScrollDown()
				s:ScrollDown()
			end
		end)
	end

	-- ScrollingMessageFrame (Loot & System)
	local scrollFrame = CreateFrame("ScrollingMessageFrame", "OysterChatUtilityMessageFrame", frame)
	scrollFrame:SetPoint("TOPLEFT", headerSep, "BOTTOMLEFT", 4, -4)
	scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 8)
	configureUtilityScroll(scrollFrame, 200)

	-- ScrollingMessageFrame (Combat Log)
	local combatScrollFrame = CreateFrame("ScrollingMessageFrame", "OysterChatCombatMessageFrame", frame)
	combatScrollFrame:SetPoint("TOPLEFT", combatFilterBar, "BOTTOMLEFT", 0, -2)
	combatScrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 8)
	configureUtilityScroll(combatScrollFrame, 300)
	if combatScrollFrame.Hide then
		combatScrollFrame:Hide()
	end

	-- Resize grip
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
			addon:SaveFramePosition("utility", frame)
		end
	end)

	self.frame = frame
	self.scrollFrame = scrollFrame
	self.combatScrollFrame = combatScrollFrame
	self.combatFilterBar = combatFilterBar
	self.combatFilterButtons = combatFilterButtons
	self.lootTabBtn = lootTabBtn
	self.combatTabBtn = combatTabBtn
	self.activeTab = "UTILITY"
	self.combatFilterMode = "ALL"
	self.currentBtnBgAlpha = 0.65
	self.currentBorderAlpha = 0.52
	self.headerBg = headerBg
	self.headerSep = headerSep
	self.clearBtn = clearBtn
	self.copyBtn = copyBtn
	self.addon = addon

	local initialAlpha = (addon and addon.GetUtilityAlpha and addon:GetUtilityAlpha()) or 0.40
	self:ApplyAppearance(initialAlpha)
	self:SetActiveTab("UTILITY")
	return frame
end

function UtilityFrame:RefreshTabStyles()
	local btnA = self.currentBtnBgAlpha or 0.65
	local borderA = self.currentBorderAlpha or 0.52
	local function styleTab(btn, isActive)
		if not btn then
			return
		end
		if btn.SetBackdropColor then
			if isActive then
				btn:SetBackdropColor(0.20, 0.16, 0.08, math.min(0.95, btnA + 0.15))
			else
				btn:SetBackdropColor(0.10, 0.10, 0.14, btnA)
			end
		end
		if btn.SetBackdropBorderColor then
			if isActive then
				btn:SetBackdropBorderColor(0.95, 0.78, 0.35, math.min(0.95, borderA + 0.25))
			else
				btn:SetBackdropBorderColor(0.45, 0.38, 0.20, borderA)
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
	styleTab(self.lootTabBtn, self.activeTab ~= "COMBAT")
	styleTab(self.combatTabBtn, self.activeTab == "COMBAT")
end

function UtilityFrame:RefreshCombatFilterStyles()
	local btnA = self.currentBtnBgAlpha or 0.65
	local borderA = self.currentBorderAlpha or 0.52
	local activeMode = self.combatFilterMode or "ALL"
	if not self.combatFilterButtons then
		return
	end
	for mode, btn in pairs(self.combatFilterButtons) do
		local isActive = (mode == activeMode)
		if btn.SetBackdropColor then
			if isActive then
				btn:SetBackdropColor(0.22, 0.17, 0.08, math.min(0.95, btnA + 0.15))
			else
				btn:SetBackdropColor(0.10, 0.10, 0.14, btnA)
			end
		end
		if btn.SetBackdropBorderColor then
			if isActive then
				btn:SetBackdropBorderColor(0.95, 0.78, 0.35, math.min(0.95, borderA + 0.25))
			else
				btn:SetBackdropBorderColor(0.45, 0.38, 0.20, borderA)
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

function UtilityFrame:SetActiveTab(tabId)
	local targetTab = (tabId == "COMBAT") and "COMBAT" or "UTILITY"
	self.activeTab = targetTab
	if targetTab == "COMBAT" then
		if self.scrollFrame and self.scrollFrame.Hide then
			self.scrollFrame:Hide()
		end
		if self.combatFilterBar and self.combatFilterBar.Show then
			self.combatFilterBar:Show()
		end
		if self.combatScrollFrame and self.combatScrollFrame.Show then
			self.combatScrollFrame:Show()
		end
		if self.addon and self.addon.SelectCombatLogFilter then
			self.addon:SelectCombatLogFilter(self.combatFilterMode or "ALL")
		elseif self.combatScrollFrame and self.combatScrollFrame.ScrollToBottom then
			self.combatScrollFrame:ScrollToBottom()
		end
	else
		if self.combatFilterBar and self.combatFilterBar.Hide then
			self.combatFilterBar:Hide()
		end
		if self.combatScrollFrame and self.combatScrollFrame.Hide then
			self.combatScrollFrame:Hide()
		end
		if self.scrollFrame and self.scrollFrame.Show then
			self.scrollFrame:Show()
		end
	end
	self:RefreshTabStyles()
	self:RefreshCombatFilterStyles()
end

function UtilityFrame:GetActiveTab()
	return self.activeTab or "UTILITY"
end

function UtilityFrame:SetCombatFilterMode(mode)
	if type(mode) ~= "string" or mode == "" then
		return
	end
	self.combatFilterMode = mode
	self:RefreshCombatFilterStyles()
end

function UtilityFrame:ApplyAppearance(bgAlpha)
	local raw = type(bgAlpha) == "number" and bgAlpha or 0.40
	local a = math.max(0.0, math.min(1.0, raw))
	local borderA = math.min(0.85, a + 0.12)
	local headerA = math.min(0.85, a + 0.05)
	local sepA = math.min(0.65, a + 0.05)
	local btnBgA = math.min(0.85, a + 0.25)
	local frameA = math.max(0.45, math.min(1.0, a + 0.45))

	self.currentBtnBgAlpha = btnBgA
	self.currentBorderAlpha = borderA

	if self.frame then
		if ns.UI.ApplyClassicBackdrop then
			ns.UI.ApplyClassicBackdrop(self.frame, a, borderA)
		end
		if self.frame.SetAlpha then
			self.frame:SetAlpha(frameA)
		end
	end
	if self.headerBg and self.headerBg.SetColorTexture then
		self.headerBg:SetColorTexture(0.08, 0.08, 0.11, headerA)
	end
	if self.headerSep and self.headerSep.SetColorTexture then
		self.headerSep:SetColorTexture(0.65, 0.53, 0.25, sepA)
	end
	if self.clearBtn and self.clearBtn.SetBackdropColor then
		self.clearBtn:SetBackdropColor(0.12, 0.12, 0.16, btnBgA)
		if self.clearBtn.SetBackdropBorderColor then
			self.clearBtn:SetBackdropBorderColor(0.65, 0.53, 0.25, borderA)
		end
	end
	if self.copyBtn and self.copyBtn.SetBackdropColor then
		self.copyBtn:SetBackdropColor(0.12, 0.12, 0.16, btnBgA)
		if self.copyBtn.SetBackdropBorderColor then
			self.copyBtn:SetBackdropBorderColor(0.65, 0.53, 0.25, borderA)
		end
	end
	self:RefreshTabStyles()
	self:RefreshCombatFilterStyles()
end

function UtilityFrame:AddMessage(text, r, g, b)
	if not self.scrollFrame then
		return
	end
	self.scrollFrame:AddMessage(text, r or 1, g or 1, b or 1)
end

function UtilityFrame:AddCombatMessage(text, r, g, b)
	if not self.combatScrollFrame then
		return
	end
	local atBottom = (not self.combatScrollFrame.AtBottom) or (self.combatScrollFrame:AtBottom() ~= false)
	self.combatScrollFrame:AddMessage(text, r or 1, g or 1, b or 1)
	if atBottom and self.combatScrollFrame.ScrollToBottom then
		self.combatScrollFrame:ScrollToBottom()
	end
end

function UtilityFrame:Clear()
	if self.scrollFrame then
		self.scrollFrame:Clear()
	end
end

function UtilityFrame:ClearCombat()
	if self.combatScrollFrame then
		self.combatScrollFrame:Clear()
	end
end

function UtilityFrame:RenderHistory(entries, formatFn)
	if not self.scrollFrame then
		return
	end
	self.scrollFrame:Clear()
	if type(entries) ~= "table" then
		return
	end
	for i = 1, #entries do
		local entry = entries[i]
		if entry then
			local formatted = formatFn and formatFn(entry) or entry.text
			if formatted then
				local c = entry.color or {}
				self.scrollFrame:AddMessage(formatted, c.r or 1, c.g or 1, c.b or 1)
			end
		end
	end
end

function UtilityFrame:RenderCombatHistory(entries, formatFn)
	if not self.combatScrollFrame then
		return
	end
	self.combatScrollFrame:Clear()
	if type(entries) ~= "table" then
		return
	end
	for i = 1, #entries do
		local entry = entries[i]
		if entry then
			local formatted = formatFn and formatFn(entry) or entry.text
			if formatted then
				local c = entry.color or {}
				self.combatScrollFrame:AddMessage(formatted, c.r or 1, c.g or 1, c.b or 1)
			end
		end
	end
end
