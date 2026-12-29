local addonName, ns = ...
ns = ns or {}
ns.UI = ns.UI or {}

local ReactionPicker = {}
ns.UI.ReactionPicker = ReactionPicker

local BTN_SIZE = 26
local ICON_SIZE = 20
local BTN_GAP = 4
local PAD_X = 6
local PAD_Y = 6

local function ensureFrame(self)
	if self.frame then
		return self.frame
	end
	if not CreateFrame then
		return nil
	end

	local list = (ns.Reactions and ns.Reactions.LIST) or {}
	local count = #list
	local width = (PAD_X * 2) + (count * BTN_SIZE) + (math.max(0, count - 1) * BTN_GAP)
	local height = (PAD_Y * 2) + BTN_SIZE

	local frame = CreateFrame("Frame", "OysterChatReactionPicker", UIParent, "BackdropTemplate")
	frame:SetSize(width, height)
	frame:SetFrameStrata("DIALOG")
	frame:SetFrameLevel(100)
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:Hide()

	if frame.SetBackdrop then
		frame:SetBackdrop({
			bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true,
			tileSize = 12,
			edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		frame:SetBackdropColor(0.06, 0.06, 0.09, 0.96)
		frame:SetBackdropBorderColor(0.78, 0.64, 0.28, 0.95)
	end

	if type(UISpecialFrames) == "table" then
		local exists = false
		for i = 1, #UISpecialFrames do
			if UISpecialFrames[i] == "OysterChatReactionPicker" then
				exists = true
				break
			end
		end
		if not exists then
			table.insert(UISpecialFrames, "OysterChatReactionPicker")
		end
	end

	self.buttons = {}
	for i = 1, count do
		local rx = list[i]
		local btn = CreateFrame("Button", nil, frame, "BackdropTemplate")
		btn:SetSize(BTN_SIZE, BTN_SIZE)
		btn:SetPoint("LEFT", frame, "LEFT", PAD_X + (i - 1) * (BTN_SIZE + BTN_GAP), 0)
		if btn.SetBackdrop then
			btn:SetBackdrop({
				bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
				edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
				tile = true,
				tileSize = 8,
				edgeSize = 8,
				insets = { left = 2, right = 2, top = 2, bottom = 2 },
			})
			btn:SetBackdropColor(0.12, 0.12, 0.16, 0.90)
			btn:SetBackdropBorderColor(0.35, 0.35, 0.42, 0.70)
		end

		local tex = btn:CreateTexture(nil, "ARTWORK")
		tex:SetSize(ICON_SIZE, ICON_SIZE)
		tex:SetPoint("CENTER", 0, 0)
		tex:SetTexture(rx.icon)
		if tex.SetTexCoord then
			tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		end
		btn.icon = tex
		btn.reactionId = rx.id
		btn.reactionLabel = rx.label

		btn:SetScript("OnClick", function(b)
			local ctx = self.context
			self:Hide()
			if ctx and type(ctx.onSelect) == "function" then
				ctx.onSelect(b.reactionId)
			end
		end)
		btn:SetScript("OnEnter", function(b)
			local isActive = self.context and self.context.activeReactionId == b.reactionId
			if b.SetBackdropColor then
				b:SetBackdropColor(isActive and 0.28 or 0.20, isActive and 0.22 or 0.20, isActive and 0.08 or 0.28, 0.98)
			end
			if b.SetBackdropBorderColor then
				b:SetBackdropBorderColor(0.95, 0.78, 0.32, 1.0)
			end
			if GameTooltip then
				GameTooltip:SetOwner(b, "ANCHOR_TOP")
				GameTooltip:AddLine(b.reactionLabel or b.reactionId, 1, 0.85, 0.25)
				GameTooltip:AddLine(isActive and "Click to remove" or "Click to react", 0.78, 0.82, 0.88)
				GameTooltip:Show()
			end
		end)
		btn:SetScript("OnLeave", function(b)
			self:StyleButton(b)
			if GameTooltip then
				GameTooltip:Hide()
			end
		end)

		self.buttons[i] = btn
	end

	-- Dismiss when clicking outside the picker frame.
	if frame.RegisterEvent and frame.SetScript then
		frame:SetScript("OnShow", function(f)
			pcall(f.RegisterEvent, f, "GLOBAL_MOUSE_DOWN")
		end)
		frame:SetScript("OnHide", function(f)
			pcall(f.UnregisterEvent, f, "GLOBAL_MOUSE_DOWN")
			self.context = nil
			if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(f) then
				GameTooltip:Hide()
			end
		end)
		frame:SetScript("OnEvent", function(f, event)
			if event == "GLOBAL_MOUSE_DOWN" and f:IsShown() then
				local over = f.IsMouseOver and f:IsMouseOver()
				if not over then
					self:Hide()
				end
			end
		end)
	end

	self.frame = frame
	return frame
end

function ReactionPicker:StyleButton(btn)
	if not btn then
		return
	end
	local isActive = self.context and self.context.activeReactionId == btn.reactionId
	if btn.SetBackdropColor then
		if isActive then
			btn:SetBackdropColor(0.24, 0.19, 0.08, 0.96)
		else
			btn:SetBackdropColor(0.12, 0.12, 0.16, 0.90)
		end
	end
	if btn.SetBackdropBorderColor then
		if isActive then
			btn:SetBackdropBorderColor(0.95, 0.78, 0.30, 0.95)
		else
			btn:SetBackdropBorderColor(0.35, 0.35, 0.42, 0.70)
		end
	end
end

function ReactionPicker:ShowForMessage(opts)
	if type(opts) ~= "table" then
		return false
	end
	local frame = ensureFrame(self)
	if not frame then
		return false
	end

	self.context = {
		channelId = opts.channelId,
		rxKey = opts.rxKey,
		ts = opts.ts,
		activeReactionId = opts.activeReactionId,
		onSelect = opts.onSelect,
	}

	if self.buttons then
		for i = 1, #self.buttons do
			self:StyleButton(self.buttons[i])
		end
	end

	local scale = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
	if not scale or scale <= 0 then
		scale = 1
	end
	local cx, cy = 0, 0
	if GetCursorPosition then
		local rx, ry = GetCursorPosition()
		if type(rx) == "number" and type(ry) == "number" then
			cx = rx / scale
			cy = ry / scale
		end
	end

	frame:ClearAllPoints()
	frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", cx - 10, cy + 8)
	frame:Show()
	return true
end

function ReactionPicker:Hide()
	if self.frame then
		self.frame:Hide()
	end
	self.context = nil
end

function ReactionPicker:IsShown()
	return self.frame ~= nil and self.frame.IsShown ~= nil and self.frame:IsShown() == true
end

return ReactionPicker
