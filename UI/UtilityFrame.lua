local addonName, ns = ...
ns = ns or {}
ns.UI = ns.UI or {}

local UtilityFrame = {}
ns.UI.UtilityFrame = UtilityFrame

function UtilityFrame:Create(addon)
	if self.frame then
		return self.frame
	end

	local frame = CreateFrame("Frame", "OysterChattingUtilityFrame", UIParent, "BackdropTemplate")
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
		frame:SetResizeBounds(240, 140, 700, 500)
	elseif frame.SetMinResize then
		frame:SetMinResize(240, 140)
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

	local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	title:SetPoint("LEFT", header, "LEFT", 6, 0)
	title:SetText("Loot & System")
	title:SetTextColor(1, 0.84, 0.35)

	local clearBtn = CreateFrame("Button", nil, header, "BackdropTemplate")
	clearBtn:SetSize(44, 16)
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
		self:Clear()
		if addon and addon.history then
			addon.history:Clear("UTILITY")
		end
	end)

	local copyBtn = CreateFrame("Button", nil, header, "BackdropTemplate")
	copyBtn:SetSize(44, 16)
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
			addon:OpenCopyPopup("UTILITY")
		end
	end)

	-- ScrollingMessageFrame
	local scrollFrame = CreateFrame("ScrollingMessageFrame", "OysterChattingUtilityMessageFrame", frame)
	scrollFrame:SetPoint("TOPLEFT", headerSep, "BOTTOMLEFT", 4, -4)
	scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 8)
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
	scrollFrame:EnableMouseWheel(true)
	scrollFrame:SetScript("OnMouseWheel", function(s, delta)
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
	self.headerBg = headerBg
	self.headerSep = headerSep
	self.clearBtn = clearBtn
	self.copyBtn = copyBtn
	self.addon = addon

	local initialAlpha = (addon and addon.GetUtilityAlpha and addon:GetUtilityAlpha()) or 0.40
	self:ApplyAppearance(initialAlpha)
	return frame
end

function UtilityFrame:ApplyAppearance(bgAlpha)
	local raw = type(bgAlpha) == "number" and bgAlpha or 0.40
	local a = math.max(0.0, math.min(1.0, raw))
	local borderA = math.min(0.85, a + 0.12)
	local headerA = math.min(0.85, a + 0.05)
	local sepA = math.min(0.65, a + 0.05)
	local btnBgA = math.min(0.85, a + 0.25)
	local frameA = math.max(0.45, math.min(1.0, a + 0.45))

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
end

function UtilityFrame:AddMessage(text, r, g, b)
	if not self.scrollFrame then
		return
	end
	self.scrollFrame:AddMessage(text, r or 1, g or 1, b or 1)
end

function UtilityFrame:Clear()
	if self.scrollFrame then
		self.scrollFrame:Clear()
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
