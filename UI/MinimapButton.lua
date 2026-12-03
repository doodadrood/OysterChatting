local addonName, ns = ...
ns = ns or {}
ns.UI = ns.UI or {}

local MinimapButton = {}
ns.UI.MinimapButton = MinimapButton

local ICON_TEXTURE = "Interface\\Icons\\INV_Misc_Shell_03"
local DEFAULT_ANGLE = 220

local function getSavedTable(addon)
	if addon and addon.db and addon.db.profile then
		if type(addon.db.profile.minimap) ~= "table" then
			addon.db.profile.minimap = { hide = false, minimapPos = DEFAULT_ANGLE }
		else
			if addon.db.profile.minimap.minimapPos == nil then
				addon.db.profile.minimap.minimapPos = DEFAULT_ANGLE
			end
			if addon.db.profile.minimap.hide == nil then
				addon.db.profile.minimap.hide = false
			end
		end
		return addon.db.profile.minimap
	end
	return { hide = false, minimapPos = DEFAULT_ANGLE }
end

local function calcAtan2(y, x)
	if math.atan2 then
		return math.atan2(y, x)
	end
	if _G and _G.atan2 then
		return _G.atan2(y, x)
	end
	if x == 0 then
		if y >= 0 then
			return math.pi / 2
		end
		return -math.pi / 2
	end
	local a = math.atan(y / x)
	if x < 0 then
		a = a + math.pi
	end
	return a
end

local function handleButtonClick(addon, mouseButton)
	if not addon then
		return
	end
	if mouseButton == "RightButton" then
		if addon.ToggleWindows then
			addon:ToggleWindows()
		end
	else
		if addon.OpenConfig then
			addon:OpenConfig()
		end
	end
end

local function populateTooltip(tt)
	if not tt or not tt.AddLine then
		return
	end
	tt:AddLine("OysterChatting", 1, 0.84, 0.35)
	tt:AddLine("Left-click: Open Settings", 1, 1, 1)
	tt:AddLine("Right-click: Show / Hide Chat Windows", 1, 1, 1)
	tt:AddLine("Drag: Move around the minimap", 0.75, 0.75, 0.80)
end

function MinimapButton:UpdatePosition()
	local btn = self.button
	if not btn or not Minimap then
		return
	end
	-- Do not fight external minimap button collectors (e.g. OneForAll's MinimapCollectorBar)
	if btn.GetParent and btn:GetParent() ~= Minimap then
		return
	end
	local saved = getSavedTable(self.addon)
	local angle = type(saved.minimapPos) == "number" and saved.minimapPos or DEFAULT_ANGLE
	local half = ((Minimap.GetWidth and Minimap:GetWidth()) or 140) / 2
	local radius = half + 5
	local r = math.rad(angle)
	local x, y = math.cos(r), math.sin(r)
	local shape = (GetMinimapShape and GetMinimapShape()) or "ROUND"
	if shape == "SQUARE" then
		local m = math.max(math.abs(x), math.abs(y))
		if m > 0 then
			x, y = x / m, y / m
		end
		radius = half + 4
	end
	btn:ClearAllPoints()
	btn:SetPoint("CENTER", Minimap, "CENTER", x * radius, y * radius)
end

function MinimapButton:RegisterAddonCompartment(addon)
	if self.compartmentAdded then
		return
	end
	if type(AddonCompartmentFrame) == "table" and type(AddonCompartmentFrame.RegisterAddon) == "function" then
		self.compartmentAdded = true
		pcall(AddonCompartmentFrame.RegisterAddon, AddonCompartmentFrame, {
			text = "OysterChatting",
			icon = ICON_TEXTURE,
			notCheckable = true,
			func = function()
				if addon and addon.OpenConfig then
					addon:OpenConfig()
				end
			end,
			funcOnEnter = function(anchor)
				if GameTooltip and GameTooltip.SetOwner then
					GameTooltip:SetOwner(anchor, "ANCHOR_LEFT")
					GameTooltip:AddLine("OysterChatting", 1, 0.84, 0.35)
					GameTooltip:AddLine("Click: Open Settings", 1, 1, 1)
					GameTooltip:Show()
				end
			end,
			funcOnLeave = function()
				if GameTooltip and GameTooltip.Hide then
					GameTooltip:Hide()
				end
			end,
		})
	end
end

function MinimapButton:Create(addon)
	if self.initialized then
		self:SetShown(getSavedTable(addon).hide ~= true)
		return self
	end
	self.addon = addon
	self.initialized = true

	local saved = getSavedTable(addon)

	-- Path A: Optional LibDBIcon-1.0 / LibDataBroker-1.1
	if type(LibStub) == "table" or type(LibStub) == "function" then
		local LDB = LibStub("LibDataBroker-1.1", true)
		local LDBI = LibStub("LibDBIcon-1.0", true)
		if LDB and LDBI and LDB.NewDataObject and LDBI.Register then
			local dataObj = LDB:NewDataObject("OysterChatting", {
				type = "launcher",
				icon = ICON_TEXTURE,
				OnClick = function(_, mouseButton)
					handleButtonClick(self.addon, mouseButton)
				end,
				OnTooltipShow = function(tt)
					populateTooltip(tt)
				end,
			})
			if dataObj and pcall(LDBI.Register, LDBI, "OysterChatting", dataObj, saved) then
				self.ldbIcon = LDBI
				self.ldbObj = dataObj
				if LDBI.GetMinimapButton then
					self.button = LDBI:GetMinimapButton("OysterChatting")
				end
				self:RegisterAddonCompartment(addon)
				self:SetShown(saved.hide ~= true)
				return self
			end
		end
	end

	-- Path B: Zero-dependency standalone Minimap button (compatible with OneForAll's MinimapCollector)
	if Minimap then
		local btn = CreateFrame("Button", "OysterChattingMinimapButton", Minimap)
		btn:SetSize(31, 31)
		if btn.SetFrameStrata then
			btn:SetFrameStrata("MEDIUM")
		end
		if btn.SetFrameLevel then
			local mmLevel = (Minimap.GetFrameLevel and Minimap:GetFrameLevel()) or 0
			btn:SetFrameLevel(mmLevel + 8)
		end
		if btn.RegisterForClicks then
			btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		end
		if btn.RegisterForDrag then
			btn:RegisterForDrag("LeftButton")
		end

		local bg = btn:CreateTexture(nil, "BACKGROUND")
		bg:SetSize(24, 24)
		bg:SetPoint("CENTER", 0, 0)
		bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
		btn.bg = bg

		local icon = btn:CreateTexture(nil, "ARTWORK")
		icon:SetSize(18, 18)
		icon:SetPoint("CENTER", 0, 0)
		icon:SetTexture(ICON_TEXTURE)
		if icon.SetTexCoord then
			icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		end
		if btn.CreateMaskTexture and icon.AddMaskTexture then
			local mask = btn:CreateMaskTexture()
			mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			mask:SetAllPoints(icon)
			icon:AddMaskTexture(mask)
			btn.iconMask = mask
		end
		btn.icon = icon

		local border = btn:CreateTexture(nil, "OVERLAY")
		border:SetSize(53, 53)
		border:SetPoint("TOPLEFT", 0, 0)
		border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
		btn.border = border

		local hl = btn:CreateTexture(nil, "HIGHLIGHT")
		hl:SetSize(31, 31)
		hl:SetPoint("CENTER", 0, 0)
		hl:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
		if hl.SetBlendMode then
			hl:SetBlendMode("ADD")
		end
		btn.hl = hl

		local function updateDragging(b)
			if not Minimap or not (b.GetParent and b:GetParent() == Minimap) then
				b:SetScript("OnUpdate", nil)
				b.dragging = nil
				return
			end
			if not Minimap.GetCenter or not UIParent or not UIParent.GetEffectiveScale or not GetCursorPosition then
				return
			end
			local mx, my = Minimap:GetCenter()
			if not mx or not my then
				return
			end
			local scale = UIParent:GetEffectiveScale() or 1
			if scale == 0 then
				scale = 1
			end
			local cx, cy = GetCursorPosition()
			cx, cy = cx / scale, cy / scale
			local angle = math.deg(calcAtan2(cy - my, cx - mx))
			if angle < 0 then
				angle = angle + 360
			end
			local tbl = getSavedTable(self.addon)
			tbl.minimapPos = angle
			self:UpdatePosition()
		end

		local function stopDragging(b)
			b:SetScript("OnUpdate", nil)
			b.dragging = nil
		end

		btn:SetScript("OnClick", function(_, mouseButton)
			handleButtonClick(self.addon, mouseButton)
		end)
		btn:SetScript("OnDragStart", function(b)
			if b.GetParent and b:GetParent() ~= Minimap then
				return
			end
			b.dragging = true
			b:SetScript("OnUpdate", updateDragging)
		end)
		btn:SetScript("OnDragStop", stopDragging)
		btn:SetScript("OnHide", stopDragging)

		btn:SetScript("OnEnter", function(b)
			if GameTooltip and GameTooltip.SetOwner then
				GameTooltip:SetOwner(b, "ANCHOR_LEFT")
				populateTooltip(GameTooltip)
				GameTooltip:Show()
			end
		end)
		btn:SetScript("OnLeave", function()
			if GameTooltip and GameTooltip.Hide then
				GameTooltip:Hide()
			end
		end)

		self.button = btn
		self:UpdatePosition()

		if Minimap.HookScript and not self.minimapHooked then
			self.minimapHooked = true
			Minimap:HookScript("OnSizeChanged", function()
				self:UpdatePosition()
			end)
		end
	end

	self:RegisterAddonCompartment(addon)
	self:SetShown(saved.hide ~= true)
	return self
end

function MinimapButton:SetShown(shown)
	local flag = shown and true or false
	local saved = getSavedTable(self.addon)
	saved.hide = not flag
	if self.ldbIcon then
		if flag and self.ldbIcon.Show then
			pcall(self.ldbIcon.Show, self.ldbIcon, "OysterChatting")
		elseif not flag and self.ldbIcon.Hide then
			pcall(self.ldbIcon.Hide, self.ldbIcon, "OysterChatting")
		end
	elseif self.button then
		if flag then
			if self.button.Show then
				self.button:Show()
			end
			self:UpdatePosition()
		elseif self.button.Hide then
			self.button:Hide()
		end
	end
end

function MinimapButton:IsShown()
	if self.button and self.button.IsShown then
		return self.button:IsShown() and true or false
	end
	return getSavedTable(self.addon).hide ~= true
end
