local addonName, ns = ...
ns = ns or {}
ns.UI = ns.UI or {}

local Sidebar = {}
ns.UI.Sidebar = Sidebar

local STATIC_CHANNELS = {
	{ id = "HOME", kind = "HOME", prefix = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12|t", label = "Home" },
	{ id = "GUILD", kind = "STATIC", prefix = "#", label = "Guild" },
	{ id = "PARTY_RAID", kind = "STATIC", prefix = "#", label = "Party / Raid" },
	{ id = "SAY_YELL", kind = "STATIC", prefix = "#", label = "Say / Yell" },
}

local function isDMChannel(channelId)
	return type(channelId) == "string"
		and (string.sub(channelId, 1, 8) == "WHISPER:" or string.sub(channelId, 1, 3) == "BN:")
end

local function nowTimestamp()
	if time then
		return time()
	end
	if os and os.time then
		return os.time()
	end
	return 0
end

local function createHeaderMiniButton(parent, label, width, onClick, tooltipTitle, tooltipBody)
	local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
	btn:SetSize(width or 18, 16)
	btn:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 10,
		edgeSize = 8,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	btn:SetBackdropColor(0.12, 0.14, 0.18, 0.90)
	btn:SetBackdropBorderColor(0.65, 0.55, 0.28, 0.85)

	local text = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	text:SetPoint("CENTER", 0, 0)
	text:SetText(label)
	text:SetTextColor(0.95, 0.86, 0.55)
	btn.labelText = text

	btn:SetScript("OnClick", onClick)
	btn:SetScript("OnEnter", function(b)
		b:SetBackdropColor(0.20, 0.22, 0.28, 0.96)
		if GameTooltip and tooltipTitle then
			GameTooltip:SetOwner(b, "ANCHOR_TOP")
			GameTooltip:AddLine(tooltipTitle, 1, 0.82, 0)
			if tooltipBody then
				GameTooltip:AddLine(tooltipBody, 0.75, 0.85, 0.95, true)
			end
			GameTooltip:Show()
		end
	end)
	btn:SetScript("OnLeave", function(b)
		b:SetBackdropColor(0.12, 0.14, 0.18, 0.90)
		if GameTooltip then
			GameTooltip:Hide()
		end
	end)
	return btn
end

local function createRowButton(parent, onClick)
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(20)
	if row.RegisterForClicks then
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	end

	local bg = row:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.85, 0.70, 0.25, 0)
	row.bg = bg

	local hover = row:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	hover:SetColorTexture(1, 1, 1, 0.08)

	local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	label:SetPoint("LEFT", row, "LEFT", 6, 0)
	label:SetPoint("RIGHT", row, "RIGHT", -28, 0)
	label:SetJustifyH("LEFT")
	if label.SetWordWrap then
		label:SetWordWrap(false)
	end
	row.label = label

	local badge = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	badge:SetPoint("RIGHT", row, "RIGHT", -4, 0)
	badge:SetJustifyH("RIGHT")
	badge:SetTextColor(1, 0.82, 0.25)
	badge:Hide()
	row.badge = badge

	if onClick then
		row:SetScript("OnClick", onClick)
	end
	return row
end

function Sidebar:Create(parent, addon)
	self.addon = addon
	self.parent = parent
	self.selectedId = "HOME"
	self.unreadCounts = {}
	self.activeDMs = {}
	self.dmOrder = {}
	self.channelRows = {}
	self.dmRows = {}
	self.scrollOffset = 0

	local container = CreateFrame("Frame", nil, parent)
	container:SetAllPoints()
	self.container = container

	local channelsHeaderBar = CreateFrame("Button", nil, container)
	channelsHeaderBar:SetHeight(20)
	channelsHeaderBar:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -2)
	channelsHeaderBar:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, -2)
	if channelsHeaderBar.RegisterForClicks then
		channelsHeaderBar:RegisterForClicks("RightButtonUp")
	end
	channelsHeaderBar:SetScript("OnClick", function(btn, button)
		if button == "RightButton" then
			self:ShowChannelContextMenu(btn, { id = "HEADER", kind = "HEADER", label = "Channels" })
		end
	end)
	self.channelsHeaderBar = channelsHeaderBar

	local blizzChBtn = createHeaderMiniButton(
		channelsHeaderBar,
		"Ch",
		22,
		function()
			if addon and addon.OpenBlizzardChannelsFrame then
				addon:OpenBlizzardChannelsFrame()
			end
		end,
		"Blizzard Channels",
		"Open WoW's Channels window to create, join, leave, or configure private channels."
	)
	blizzChBtn:SetPoint("RIGHT", channelsHeaderBar, "RIGHT", -2, 0)
	self.blizzChBtn = blizzChBtn

	local addGroupBtn = createHeaderMiniButton(
		channelsHeaderBar,
		"+",
		16,
		function()
			if addon and addon.OpenGroupPopup then
				addon:OpenGroupPopup(nil)
			end
		end,
		"New Channel Grouping",
		"Combine private channels, Raid, Party, etc. into a custom channel tab."
	)
	addGroupBtn:SetPoint("RIGHT", blizzChBtn, "LEFT", -3, 0)
	self.addGroupBtn = addGroupBtn

	local channelsHeader = channelsHeaderBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	channelsHeader:SetPoint("LEFT", channelsHeaderBar, "LEFT", 6, 0)
	channelsHeader:SetPoint("RIGHT", addGroupBtn, "LEFT", -4, 0)
	channelsHeader:SetJustifyH("LEFT")
	channelsHeader:SetText("CHANNELS")
	channelsHeader:SetTextColor(0.78, 0.65, 0.32)
	self.channelsHeader = channelsHeader

	local scrollFrame = CreateFrame("ScrollFrame", "OysterChattingSidebarScrollFrame", container)
	scrollFrame:SetPoint("TOPLEFT", channelsHeaderBar, "BOTTOMLEFT", 0, -2)
	scrollFrame:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
	scrollFrame:EnableMouseWheel(true)
	self.scrollFrame = scrollFrame

	local scrollChild = CreateFrame("Frame", nil, scrollFrame)
	scrollChild:SetSize(148, 220)
	scrollFrame:SetScrollChild(scrollChild)
	self.scrollChild = scrollChild

	scrollFrame:SetScript("OnSizeChanged", function(sf, w)
		if self.scrollChild and w and w > 10 then
			self.scrollChild:SetWidth(w)
		end
	end)

	scrollFrame:SetScript("OnMouseWheel", function(sf, delta)
		local range = (sf.GetVerticalScrollRange and sf:GetVerticalScrollRange()) or 0
		if range <= 0 then
			return
		end
		local step = 20
		local current = (sf.GetVerticalScroll and sf:GetVerticalScroll()) or self.scrollOffset or 0
		local nextVal = current - (delta > 0 and step or -step)
		if nextVal < 0 then
			nextVal = 0
		elseif nextVal > range then
			nextVal = range
		end
		self.scrollOffset = nextVal
		if sf.SetVerticalScroll then
			sf:SetVerticalScroll(nextVal)
		end
	end)

	local dmHeader = scrollChild:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	dmHeader:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 6, -4)
	dmHeader:SetText("DIRECT MESSAGES")
	dmHeader:SetTextColor(0.78, 0.65, 0.32)
	self.dmHeader = dmHeader

	local dmListHolder = CreateFrame("Frame", nil, scrollChild)
	dmListHolder:SetPoint("TOPLEFT", dmHeader, "BOTTOMLEFT", -6, -4)
	dmListHolder:SetPoint("RIGHT", scrollChild, "RIGHT", 0, 0)
	dmListHolder:SetHeight(20)
	self.dmListHolder = dmListHolder

	if C_Timer and C_Timer.NewTicker then
		self.dismissTicker = C_Timer.NewTicker(15, function()
			self:PruneExpiredDMs()
		end)
	end

	self:Refresh()
	return self
end

function Sidebar:GetSelected()
	return self.selectedId
end

function Sidebar:SetSelected(channelId)
	self.selectedId = channelId or "HOME"
	self.unreadCounts[self.selectedId] = 0
	if self.activeDMs[self.selectedId] then
		self.activeDMs[self.selectedId].lastActivity = nowTimestamp()
	end
	if isDMChannel(self.selectedId) and self.addon and self.addon.SetDMUnreadCount then
		self.addon:SetDMUnreadCount(self.selectedId, 0)
	end
	self:Refresh()
end

function Sidebar:IncrementUnread(sidebarId)
	if not sidebarId or sidebarId == self.selectedId then
		return
	end
	local nextCount = (self.unreadCounts[sidebarId] or 0) + 1
	self.unreadCounts[sidebarId] = nextCount
	if isDMChannel(sidebarId) and self.addon and self.addon.SetDMUnreadCount then
		self.addon:SetDMUnreadCount(sidebarId, nextCount)
	end
	self:Refresh()
end

function Sidebar:ClearUnread(sidebarId)
	if not sidebarId then
		return
	end
	self.unreadCounts[sidebarId] = 0
	if self.activeDMs[sidebarId] then
		self.activeDMs[sidebarId].lastActivity = nowTimestamp()
	end
	if isDMChannel(sidebarId) and self.addon and self.addon.SetDMUnreadCount then
		self.addon:SetDMUnreadCount(sidebarId, 0)
	end
	self:Refresh()
end

function Sidebar:SetUnreadCount(sidebarId, count)
	if not sidebarId then
		return
	end
	local num = (type(count) == "number" and count > 0) and math.floor(count) or 0
	self.unreadCounts[sidebarId] = num
	if isDMChannel(sidebarId) and self.addon and self.addon.SetDMUnreadCount then
		self.addon:SetDMUnreadCount(sidebarId, num)
	end
	self:Refresh()
end

function Sidebar:GetTotalUnreadDMs()
	local total = 0
	for channelId in pairs(self.activeDMs) do
		local c = self.unreadCounts[channelId]
		if type(c) == "number" and c > 0 then
			total = total + c
		end
	end
	return total
end

function Sidebar:EnsureDM(channelId, displayName, isBNet, bnetID, ts)
	if not channelId then
		return nil
	end
	local now = ts or nowTimestamp()
	local existing = self.activeDMs[channelId]
	if existing then
		if displayName and displayName ~= "" then
			existing.displayName = displayName
		end
		if isBNet ~= nil then
			existing.isBNet = isBNet and true or false
		end
		if bnetID ~= nil then
			existing.bnetID = bnetID
		end
		if now >= (existing.lastActivity or 0) then
			existing.lastActivity = now
			for i = #self.dmOrder, 1, -1 do
				if self.dmOrder[i] == channelId then
					table.remove(self.dmOrder, i)
				end
			end
			table.insert(self.dmOrder, 1, channelId)
		end
	else
		existing = {
			channelId = channelId,
			displayName = displayName or channelId,
			isBNet = isBNet and true or false,
			bnetID = bnetID,
			lastActivity = now,
		}
		self.activeDMs[channelId] = existing
		table.insert(self.dmOrder, 1, channelId)
	end
	self:Refresh()
	return existing
end

function Sidebar:GetDMInfo(channelId)
	return self.activeDMs[channelId]
end

function Sidebar:RemoveDM(channelId)
	if not channelId or not self.activeDMs[channelId] then
		return false
	end
	self.activeDMs[channelId] = nil
	self.unreadCounts[channelId] = nil
	if isDMChannel(channelId) and self.addon and self.addon.SetDMUnreadCount then
		self.addon:SetDMUnreadCount(channelId, 0)
	end
	for i = #self.dmOrder, 1, -1 do
		if self.dmOrder[i] == channelId then
			table.remove(self.dmOrder, i)
		end
	end
	self:Refresh()
	return true
end

function Sidebar:PruneExpiredDMs(now)
	local timeout = 300
	if self.addon and self.addon.GetDMAutoDismissSeconds then
		timeout = self.addon:GetDMAutoDismissSeconds() or 300
	end
	if timeout <= 0 then
		return
	end
	local current = now or nowTimestamp()
	local expired = {}
	for _, channelId in ipairs(self.dmOrder) do
		local dm = self.activeDMs[channelId]
		local unread = self.unreadCounts[channelId] or 0
		local isSelected = (channelId == self.selectedId)
		local isPinned = self.addon and self.addon.IsDMPinned and self.addon:IsDMPinned(channelId)
		if dm and unread <= 0 and not isSelected and not isPinned and (current - (dm.lastActivity or 0)) >= timeout then
			table.insert(expired, channelId)
		end
	end
	for _, channelId in ipairs(expired) do
		if self.addon and self.addon.DismissDM then
			self.addon:DismissDM(channelId)
		else
			self:RemoveDM(channelId)
		end
	end
end

function Sidebar:AcquireChannelRow(index)
	local row = self.channelRows[index]
	if row then
		return row
	end
	row = createRowButton(self.scrollChild, function(btn, button)
		if button == "RightButton" then
			self:ShowChannelContextMenu(btn, btn.channelDef)
		elseif btn.channelId and self.addon and self.addon.SelectChannel then
			self:HideContextMenu()
			self.addon:SelectChannel(btn.channelId)
		end
	end)
	self.channelRows[index] = row
	return row
end

function Sidebar:AcquireDMRow(index)
	local row = self.dmRows[index]
	if row then
		return row
	end

	row = createRowButton(self.dmListHolder, function(btn, button)
		if button == "RightButton" then
			self:ShowDMContextMenu(btn, btn.channelId)
		elseif btn.channelId and self.addon and self.addon.SelectChannel then
			self:HideContextMenu()
			self.addon:SelectChannel(btn.channelId)
		end
	end)

	row.label:ClearAllPoints()
	row.label:SetPoint("LEFT", row, "LEFT", 6, 0)
	row.label:SetPoint("RIGHT", row, "RIGHT", -38, 0)

	row.badge:ClearAllPoints()
	row.badge:SetPoint("RIGHT", row, "RIGHT", -18, 0)

	local closeBtn = CreateFrame("Button", nil, row)
	closeBtn:SetSize(14, 14)
	closeBtn:SetPoint("RIGHT", row, "RIGHT", -2, 0)
	closeBtn:Hide()

	local closeText = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	closeText:SetPoint("CENTER", 0, 0)
	closeText:SetText("x")
	closeText:SetTextColor(0.82, 0.42, 0.42)
	closeBtn.text = closeText

	closeBtn:SetScript("OnEnter", function(btn)
		btn.text:SetTextColor(1, 0.25, 0.25)
		btn:Show()
	end)
	closeBtn:SetScript("OnLeave", function(btn)
		btn.text:SetTextColor(0.82, 0.42, 0.42)
		if not row:IsMouseOver() then
			btn:Hide()
		end
	end)
	closeBtn:SetScript("OnClick", function()
		if row.channelId then
			if self.addon and self.addon.DismissDM then
				self.addon:DismissDM(row.channelId)
			else
				self:RemoveDM(row.channelId)
			end
		end
	end)
	row.closeBtn = closeBtn

	row:SetScript("OnEnter", function(btn)
		btn.closeBtn:Show()
	end)
	row:SetScript("OnLeave", function(btn)
		if not btn.closeBtn:IsMouseOver() then
			btn.closeBtn:Hide()
		end
	end)

	self.dmRows[index] = row
	return row
end

function Sidebar:EnsureContextMenu()
	if self.contextMenu then
		return self.contextMenu
	end

	local catcher = CreateFrame("Button", "OysterChattingContextCatcher", UIParent)
	catcher:SetAllPoints(UIParent)
	if catcher.SetFrameStrata then
		catcher:SetFrameStrata("DIALOG")
	end
	if catcher.SetFrameLevel then
		catcher:SetFrameLevel(90)
	end
	catcher:EnableMouse(true)
	if catcher.RegisterForClicks then
		catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	end
	catcher:Hide()
	catcher:SetScript("OnClick", function()
		self:HideContextMenu()
	end)
	self.contextCatcher = catcher

	local menu = CreateFrame("Frame", "OysterChattingContextMenu", UIParent, "BackdropTemplate")
	menu:SetSize(224, 60)
	if menu.SetFrameStrata then
		menu:SetFrameStrata("DIALOG")
	end
	if menu.SetFrameLevel then
		menu:SetFrameLevel(100)
	end
	if menu.SetClampedToScreen then
		menu:SetClampedToScreen(true)
	end
	menu:EnableMouse(true)
	if ns.UI and ns.UI.ApplyClassicBackdrop then
		ns.UI.ApplyClassicBackdrop(menu, 0.96, 0.95)
	end

	if UISpecialFrames then
		table.insert(UISpecialFrames, "OysterChattingContextMenu")
	end

	menu:SetScript("OnHide", function()
		if self.contextCatcher then
			self.contextCatcher:Hide()
		end
	end)

	menu.rows = {}
	menu.seps = {}
	self.contextMenu = menu
	return menu
end

function Sidebar:HideContextMenu()
	if self.contextMenu and self.contextMenu.Hide then
		self.contextMenu:Hide()
	end
	if self.contextCatcher and self.contextCatcher.Hide then
		self.contextCatcher:Hide()
	end
end

function Sidebar:ShowChannelContextMenu(anchorFrame, channelDef)
	if not self.addon or not self.addon.BuildChannelContextMenuItems then
		return
	end
	local items = self.addon:BuildChannelContextMenuItems(channelDef)
	self:ShowContextMenuItems(anchorFrame, items)
end

function Sidebar:ShowDMContextMenu(anchorFrame, channelId)
	if not channelId or not self.addon or not self.addon.BuildDMContextMenuItems then
		return
	end
	local items = self.addon:BuildDMContextMenuItems(channelId)
	self:ShowContextMenuItems(anchorFrame, items)
end

function Sidebar:ShowContextMenuItems(anchorFrame, items)
	if type(items) ~= "table" or #items == 0 then
		return
	end

	local menu = self:EnsureContextMenu()
	for _, r in ipairs(menu.rows) do
		r:Hide()
	end
	for _, s in ipairs(menu.seps) do
		s:Hide()
	end

	local yOffset = -6
	local rowIdx = 0
	local sepIdx = 0
	local maxWidth = 200

	for _, item in ipairs(items) do
		if item.isSeparator then
			sepIdx = sepIdx + 1
			local sep = menu.seps[sepIdx]
			if not sep then
				sep = menu:CreateTexture(nil, "ARTWORK")
				sep:SetHeight(1)
				sep:SetColorTexture(0.65, 0.53, 0.25, 0.55)
				menu.seps[sepIdx] = sep
			end
			sep:ClearAllPoints()
			sep:SetPoint("TOPLEFT", menu, "TOPLEFT", 8, yOffset - 3)
			sep:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -8, yOffset - 3)
			sep:Show()
			yOffset = yOffset - 7
		else
			rowIdx = rowIdx + 1
			local btn = menu.rows[rowIdx]
			if not btn then
				btn = CreateFrame("Button", nil, menu)
				btn:SetHeight(18)

				local hl = btn:CreateTexture(nil, "HIGHLIGHT")
				hl:SetAllPoints()
				hl:SetColorTexture(0.78, 0.65, 0.32, 0.22)
				btn.hl = hl

				local text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
				text:SetPoint("LEFT", btn, "LEFT", 8, 0)
				text:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
				text:SetJustifyH("LEFT")
				if text.SetWordWrap then
					text:SetWordWrap(false)
				end
				btn.text = text

				btn:SetScript("OnClick", function(b)
					if b.menuItem and not b.menuItem.isTitle and not b.menuItem.disabled and b.menuItem.onClick then
						local fn = b.menuItem.onClick
						self:HideContextMenu()
						fn()
					end
				end)

				menu.rows[rowIdx] = btn
			end

			btn.menuItem = item
			local prefix = ""
			if item.checked == true then
				prefix = "[x] "
			elseif item.checked == false then
				prefix = "[ ] "
			end
			local fullText = prefix .. (item.text or "")
			btn.text:SetText(fullText)

			if item.isTitle then
				btn.text:SetTextColor(1, 0.84, 0.35)
				btn.hl:SetColorTexture(0, 0, 0, 0)
			elseif item.disabled then
				btn.text:SetTextColor(0.50, 0.50, 0.54)
				btn.hl:SetColorTexture(0, 0, 0, 0)
			else
				btn.text:SetTextColor(0.92, 0.92, 0.96)
				btn.hl:SetColorTexture(0.78, 0.65, 0.32, 0.22)
			end

			local sw = (btn.text.GetStringWidth and btn.text:GetStringWidth()) or (#fullText * 6)
			if sw + 24 > maxWidth then
				maxWidth = math.min(320, sw + 24)
			end

			btn:ClearAllPoints()
			btn:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, yOffset)
			btn:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -6, yOffset)
			btn:Show()
			yOffset = yOffset - 19
		end
	end

	local totalHeight = math.abs(yOffset) + 6
	menu:SetSize(maxWidth, totalHeight)
	menu:ClearAllPoints()

	if GetCursorPosition and UIParent and UIParent.GetEffectiveScale then
		local cx, cy = GetCursorPosition()
		local scale = UIParent:GetEffectiveScale() or 1
		if scale == 0 then
			scale = 1
		end
		menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (cx / scale) + 4, (cy / scale) - 4)
	elseif anchorFrame then
		menu:SetPoint("TOPLEFT", anchorFrame, "TOPRIGHT", 2, 0)
	else
		menu:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	end

	if self.contextCatcher then
		self.contextCatcher:Show()
	end
	menu:Show()
end

local function formatChannelRowText(def)
	if def.kind == "HOME" then
		return (def.prefix or "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12|t") .. " " .. (def.label or "Home")
	elseif def.kind == "GROUP" then
		return "|cffd4af37+|r " .. (def.label or "Group")
	elseif def.kind == "CUSTOM" then
		local numPrefix = def.channelIndex and ("#" .. tostring(def.channelIndex) .. " ") or "# "
		return numPrefix .. (def.label or def.id)
	end
	return (def.prefix or "#") .. " " .. (def.label or def.id)
end

function Sidebar:Refresh()
	local defs = (self.addon and self.addon.GetSidebarChannels and self.addon:GetSidebarChannels()) or STATIC_CHANNELS

	local prevChannelRow = nil
	local channelCount = 0
	for _, def in ipairs(defs) do
		channelCount = channelCount + 1
		local row = self:AcquireChannelRow(channelCount)
		row.channelId = def.id
		row.channelDef = def
		row.label:SetText(formatChannelRowText(def))

		row:ClearAllPoints()
		if prevChannelRow then
			row:SetPoint("TOPLEFT", prevChannelRow, "BOTTOMLEFT", 0, -2)
		else
			row:SetPoint("TOPLEFT", self.scrollChild, "TOPLEFT", 0, -2)
		end
		row:SetPoint("RIGHT", self.scrollChild, "RIGHT", 0, 0)

		local selected = (self.selectedId == def.id)
		local unread = self.unreadCounts[def.id] or 0
		if selected then
			row.bg:SetColorTexture(0.78, 0.65, 0.32, 0.22)
			row.label:SetTextColor(1, 0.90, 0.55)
		elseif unread > 0 then
			row.bg:SetColorTexture(0.25, 0.38, 0.55, 0.14)
			row.label:SetTextColor(0.98, 0.98, 1)
		elseif def.kind == "CUSTOM" then
			row.bg:SetColorTexture(0, 0, 0, 0)
			row.label:SetTextColor(0.92, 0.78, 0.78)
		elseif def.kind == "GROUP" then
			row.bg:SetColorTexture(0, 0, 0, 0)
			row.label:SetTextColor(0.95, 0.88, 0.65)
		else
			row.bg:SetColorTexture(0, 0, 0, 0)
			row.label:SetTextColor(0.78, 0.78, 0.82)
		end

		if unread > 0 then
			row.badge:SetText("(" .. unread .. ")")
			row.badge:Show()
		else
			row.badge:Hide()
		end

		row:Show()
		prevChannelRow = row
	end

	for i = channelCount + 1, #self.channelRows do
		self.channelRows[i]:Hide()
	end

	if self.dmHeader then
		self.dmHeader:ClearAllPoints()
		if prevChannelRow then
			self.dmHeader:SetPoint("TOPLEFT", prevChannelRow, "BOTTOMLEFT", 6, -10)
		else
			self.dmHeader:SetPoint("TOPLEFT", self.scrollChild, "TOPLEFT", 6, -4)
		end
	end

	local prevRow = nil
	local visibleCount = 0
	for _, channelId in ipairs(self.dmOrder) do
		local dm = self.activeDMs[channelId]
		if dm then
			visibleCount = visibleCount + 1
			local row = self:AcquireDMRow(visibleCount)
			row.channelId = channelId
			row:ClearAllPoints()
			if prevRow then
				row:SetPoint("TOPLEFT", prevRow, "BOTTOMLEFT", 0, -2)
			else
				row:SetPoint("TOPLEFT", self.dmListHolder, "TOPLEFT", 0, 0)
			end
			row:SetPoint("RIGHT", self.dmListHolder, "RIGHT", 0, 0)

			local nameText = dm.displayName or channelId
			if dm.isBNet then
				nameText = nameText .. " (BN)"
			end
			local pinPrefix = (self.addon and self.addon.IsDMPinned and self.addon:IsDMPinned(channelId)) and "|cffd4af37*|r " or ""
			local dotIcon = "|TInterface\\FriendsFrame\\StatusIcon-Online:11:11|t "
			row.label:SetText(dotIcon .. pinPrefix .. nameText)

			local selected = (self.selectedId == channelId)
			local unread = self.unreadCounts[channelId] or 0
			if selected then
				row.bg:SetColorTexture(0.78, 0.65, 0.32, 0.22)
				row.label:SetTextColor(1, 0.92, 0.65)
			elseif unread > 0 then
				row.bg:SetColorTexture(0.45, 0.22, 0.45, 0.20)
				row.label:SetTextColor(1, 0.95, 1)
			else
				row.bg:SetColorTexture(0, 0, 0, 0)
				row.label:SetTextColor(0.84, 0.84, 0.88)
			end

			if unread > 0 then
				row.badge:SetText("(" .. unread .. ")")
				row.badge:Show()
			else
				row.badge:Hide()
			end

			if not row:IsMouseOver() and not row.closeBtn:IsMouseOver() then
				row.closeBtn:Hide()
			end
			row:Show()
			prevRow = row
		end
	end

	for i = visibleCount + 1, #self.dmRows do
		self.dmRows[i]:Hide()
	end

	if self.dmListHolder then
		local dmHeight = (visibleCount > 0) and (visibleCount * 22 + 4) or 20
		self.dmListHolder:SetHeight(dmHeight)
	end

	if self.scrollChild then
		local channelsHeight = (channelCount > 0) and (channelCount * 22 + 4) or 4
		local dmSectionHeight = 10 + 16 + ((visibleCount > 0) and (visibleCount * 22 + 8) or 20)
		local totalHeight = math.max(120, channelsHeight + dmSectionHeight)
		self.scrollChild:SetHeight(totalHeight)
	end

	if self.scrollFrame and self.scrollFrame.GetVerticalScrollRange and self.scrollFrame.SetVerticalScroll then
		local range = self.scrollFrame:GetVerticalScrollRange() or 0
		if (self.scrollOffset or 0) > range then
			self.scrollOffset = range
			self.scrollFrame:SetVerticalScroll(range)
		end
	end

	if self.addon and self.addon.UpdateCollapsedUnreadIndicator then
		self.addon:UpdateCollapsedUnreadIndicator()
	end
end
