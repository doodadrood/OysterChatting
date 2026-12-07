local addonName, ns = ...
ns = ns or {}
ns.UI = ns.UI or {}

local Toast = {}
ns.UI.Toast = Toast

local MAX_TOASTS = 3
local TOAST_WIDTH = 300
local TOAST_HEIGHT = 56
local TOAST_GAP = 6
local MAX_BODY_PREVIEW = 110

local DEFAULT_ANCHOR_POS = {
	point = "TOP",
	relPoint = "TOP",
	x = 0,
	y = -110,
	width = TOAST_WIDTH,
	height = TOAST_HEIGHT,
}

local function isSecret(addon, val)
	if val == nil then
		return false
	end
	if addon and type(addon.IsSecret) == "function" then
		return addon.IsSecret(val)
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

local function applyToastBackdrop(frame, bgAlpha)
	if ns.UI and type(ns.UI.ApplyClassicBackdrop) == "function" then
		ns.UI.ApplyClassicBackdrop(frame, bgAlpha or 0.92)
	elseif frame and frame.SetBackdrop then
		frame:SetBackdrop({
			bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true,
			tileSize = 16,
			edgeSize = 14,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		frame:SetBackdropColor(0.05, 0.05, 0.07, bgAlpha or 0.92)
		frame:SetBackdropBorderColor(0.78, 0.65, 0.32, 0.95)
	end
end

local function formatBodyPreview(addon, body, isSecretBody)
	if isSecretBody or isSecret(addon, body) then
		return "New message received - click to view"
	end
	if type(body) ~= "string" then
		return ""
	end
	if #body > MAX_BODY_PREVIEW then
		return string.sub(body, 1, MAX_BODY_PREVIEW - 3) .. "..."
	end
	return body
end

function Toast:Create(addon)
	if self.anchor then
		return self
	end

	self.addon = addon
	self.inCombat = InCombatLockdown and InCombatLockdown() or false
	self.unlocked = false
	self.pool = {}
	self.activeOrder = {}

	local anchor = CreateFrame("Frame", "OysterChatToastAnchor", UIParent, "BackdropTemplate")
	anchor:SetSize(TOAST_WIDTH, TOAST_HEIGHT)
	anchor:SetMovable(true)
	anchor:SetClampedToScreen(true)
	anchor:SetFrameStrata("DIALOG")
	anchor:EnableMouse(false)
	anchor:RegisterForDrag("LeftButton")
	applyToastBackdrop(anchor, 0.85)
	if anchor.SetBackdropBorderColor then
		anchor:SetBackdropBorderColor(1.0, 0.82, 0.25, 0.95)
	end

	local anchorLabel = anchor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	anchorLabel:SetPoint("CENTER", anchor, "CENTER", 0, 0)
	anchorLabel:SetText("OysterChat Toast Anchor (Drag to move)")
	anchorLabel:SetTextColor(1.0, 0.88, 0.45)
	anchor.label = anchorLabel

	anchor:SetScript("OnDragStart", function(f)
		if InCombatLockdown and InCombatLockdown() then
			return
		end
		f:StartMoving()
	end)
	anchor:SetScript("OnDragStop", function(f)
		f:StopMovingOrSizing()
		if addon and addon.SaveFramePosition then
			addon:SaveFramePosition("toast", f)
		end
	end)
	anchor:Hide()
	self.anchor = anchor

	if addon and addon.RestoreFramePosition then
		addon:RestoreFramePosition("toast", anchor, DEFAULT_ANCHOR_POS)
	else
		anchor:SetPoint(DEFAULT_ANCHOR_POS.point, UIParent, DEFAULT_ANCHOR_POS.relPoint, DEFAULT_ANCHOR_POS.x, DEFAULT_ANCHOR_POS.y)
	end

	for i = 1, MAX_TOASTS do
		self.pool[i] = self:CreateToastCard(i)
	end

	return self
end

function Toast:CreateToastCard(index)
	local card = CreateFrame("Button", "OysterChatToast" .. index, UIParent, "BackdropTemplate")
	card:SetSize(TOAST_WIDTH, TOAST_HEIGHT)
	card:SetFrameStrata("DIALOG")
	card:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	applyToastBackdrop(card, 0.92)

	local accentBar = card:CreateTexture(nil, "ARTWORK")
	accentBar:SetWidth(3)
	accentBar:SetPoint("TOPLEFT", card, "TOPLEFT", 4, -5)
	accentBar:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 4, 5)
	accentBar:SetColorTexture(1, 0.82, 0.25, 0.95)
	card.accentBar = accentBar

	local icon = card:CreateTexture(nil, "ARTWORK")
	icon:SetSize(18, 18)
	icon:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -8)
	icon:SetTexture("Interface\\Icons\\INV_Misc_Shell_03")
	if icon.SetTexCoord then
		icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
	card.icon = icon

	local hintText = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	hintText:SetPoint("TOPRIGHT", card, "TOPRIGHT", -10, -8)
	hintText:SetJustifyH("RIGHT")
	hintText:SetTextColor(0.65, 0.65, 0.70)
	hintText:SetText("Click to reply")
	card.hintText = hintText

	local titleText = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	titleText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
	titleText:SetPoint("RIGHT", hintText, "LEFT", -6, 0)
	titleText:SetJustifyH("LEFT")
	if titleText.SetWordWrap then
		titleText:SetWordWrap(false)
	end
	titleText:SetTextColor(1, 0.86, 0.38)
	card.titleText = titleText

	local bodyText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	bodyText:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -4)
	bodyText:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -10, 6)
	bodyText:SetJustifyH("LEFT")
	if bodyText.SetJustifyV then
		bodyText:SetJustifyV("TOP")
	end
	if bodyText.SetWordWrap then
		bodyText:SetWordWrap(true)
	end
	bodyText:SetTextColor(0.92, 0.92, 0.95)
	card.bodyText = bodyText

	if card.CreateAnimationGroup then
		local fadeAnim = card:CreateAnimationGroup()
		local alpha = fadeAnim:CreateAnimation("Alpha")
		alpha:SetFromAlpha(1)
		alpha:SetToAlpha(0)
		alpha:SetDuration(0.25)
		fadeAnim:SetScript("OnFinished", function()
			card:Hide()
			card:SetAlpha(1)
			self:RemoveFromActiveOrder(card)
			self:Reflow()
		end)
		card.fadeAnim = fadeAnim
	end

	card:SetScript("OnClick", function(c, button)
		if button == "RightButton" then
			self:DismissCard(c, true)
			return
		end
		if (self.inCombat or (InCombatLockdown and InCombatLockdown())) and not self:CanInteractInCombat() then
			return
		end
		local targetChannelId = c.targetChannelId
		self:DismissCard(c, true)
		if self.addon then
			if self.addon.ShowWindows then
				self.addon:ShowWindows()
			end
			if targetChannelId and self.addon.SelectChannel then
				self.addon:SelectChannel(targetChannelId)
			end
			local inLockdown = self.addon.IsChatMessagingLockdown and self.addon:IsChatMessagingLockdown() == true
			local isBNet = type(targetChannelId) == "string" and string.sub(targetChannelId, 1, 3) == "BN:"
			if not (inLockdown and not isBNet) then
				if self.addon.inputBar and self.addon.inputBar.Focus then
					self.addon.inputBar:Focus()
				end
			end
		end
	end)

	card:EnableMouse((not self.inCombat) or self:CanInteractInCombat())
	card:Hide()
	return card
end

function Toast:RemoveFromActiveOrder(card)
	for i = #self.activeOrder, 1, -1 do
		if self.activeOrder[i] == card then
			table.remove(self.activeOrder, i)
		end
	end
end

function Toast:Reflow()
	if not self.anchor then
		return
	end
	local prevCard = nil
	for i = 1, #self.activeOrder do
		local card = self.activeOrder[i]
		if card and card:IsShown() then
			card:ClearAllPoints()
			if not prevCard then
				card:SetPoint("TOP", self.anchor, "TOP", 0, 0)
			else
				card:SetPoint("TOP", prevCard, "BOTTOM", 0, -TOAST_GAP)
			end
			prevCard = card
		end
	end
end

function Toast:DismissCard(card, immediate)
	if not card then
		return
	end
	if card.timer and card.timer.Cancel then
		card.timer:Cancel()
		card.timer = nil
	end
	if immediate or not card.fadeAnim then
		if card.fadeAnim and card.fadeAnim.IsPlaying and card.fadeAnim:IsPlaying() then
			card.fadeAnim:Stop()
		end
		card:Hide()
		card:SetAlpha(1)
		self:RemoveFromActiveOrder(card)
		self:Reflow()
	else
		if not (card.fadeAnim.IsPlaying and card.fadeAnim:IsPlaying()) then
			card.fadeAnim:Play()
		end
	end
end

function Toast:AcquireCard()
	for i = 1, #self.pool do
		local card = self.pool[i]
		if not card:IsShown() then
			return card
		end
	end
	local oldest = self.activeOrder[1] or self.pool[1]
	if oldest then
		self:DismissCard(oldest, true)
	end
	return oldest
end

function Toast:ShowToast(payload)
	if type(payload) ~= "table" or not self.anchor then
		return nil
	end

	local card = self:AcquireCard()
	if not card then
		return nil
	end

	if card.timer and card.timer.Cancel then
		card.timer:Cancel()
		card.timer = nil
	end
	if card.fadeAnim and card.fadeAnim.IsPlaying and card.fadeAnim:IsPlaying() then
		card.fadeAnim:Stop()
	end
	card:SetAlpha(1)

	local color = payload.color or {}
	local r = color.r or 1
	local g = color.g or 0.82
	local b = color.b or 0.25
	if card.accentBar then
		card.accentBar:SetColorTexture(r, g, b, 0.95)
	end

	local title = "OysterChat"
	if not isSecret(self.addon, payload.title) and type(payload.title) == "string" and payload.title ~= "" then
		title = payload.title
	end
	card.titleText:SetText(title)
	card.titleText:SetTextColor(r, g, b)

	local preview = formatBodyPreview(self.addon, payload.body, payload.isSecretBody)
	card.bodyText:SetText(preview)

	card.targetChannelId = (not isSecret(self.addon, payload.channelId) and type(payload.channelId) == "string") and payload.channelId or "HOME"

	local inCombat = self.inCombat or (InCombatLockdown and InCombatLockdown() or false)
	local canClick = (not inCombat) or self:CanInteractInCombat()
	card:EnableMouse(canClick)
	card.hintText:SetText(canClick and "Click to reply" or "In Combat")

	self:RemoveFromActiveOrder(card)
	table.insert(self.activeOrder, card)
	card:Show()
	self:Reflow()

	local duration = 5
	if self.addon and self.addon.GetToastDuration then
		duration = self.addon:GetToastDuration() or 5
	end
	if duration > 0 and C_Timer and C_Timer.NewTimer then
		card.timer = C_Timer.NewTimer(duration, function()
			card.timer = nil
			self:DismissCard(card, false)
		end)
	end

	return card
end

function Toast:SetUnlocked(unlocked)
	if not self.anchor then
		return false
	end
	if unlocked and (self.inCombat or (InCombatLockdown and InCombatLockdown())) then
		return false
	end
	self.unlocked = unlocked and true or false
	if self.unlocked then
		self.anchor:EnableMouse(true)
		self.anchor:Show()
	else
		self.anchor:EnableMouse(false)
		self.anchor:Hide()
	end
	return true
end

function Toast:IsUnlocked()
	return self.unlocked == true
end

function Toast:ToggleAnchor()
	return self:SetUnlocked(not self.unlocked)
end

function Toast:ResetPosition()
	if not self.anchor or (InCombatLockdown and InCombatLockdown()) then
		return false
	end
	self.anchor:SetSize(TOAST_WIDTH, TOAST_HEIGHT)
	self.anchor:ClearAllPoints()
	self.anchor:SetPoint(DEFAULT_ANCHOR_POS.point, UIParent, DEFAULT_ANCHOR_POS.relPoint, DEFAULT_ANCHOR_POS.x, DEFAULT_ANCHOR_POS.y)
	self:Reflow()
	return true
end

function Toast:CanInteractInCombat()
	return self.addon and self.addon.IsAllowCombatInteractions and self.addon:IsAllowCombatInteractions() == true
end

function Toast:SyncCombatMouse()
	local inCombat = self.inCombat or (InCombatLockdown and InCombatLockdown() or false)
	local canClick = (not inCombat) or self:CanInteractInCombat()
	for i = 1, #self.pool do
		local card = self.pool[i]
		if card then
			card:EnableMouse(canClick)
			if card:IsShown() and card.hintText then
				card.hintText:SetText(canClick and "Click to reply" or "In Combat")
			end
		end
	end
end

function Toast:OnCombatStart()
	self.inCombat = true
	self:SetUnlocked(false)
	self:SyncCombatMouse()
end

function Toast:OnCombatEnd()
	self.inCombat = false
	self:SyncCombatMouse()
end
