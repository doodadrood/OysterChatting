local addonName, ns = ...
ns = ns or {}
ns.UI = ns.UI or {}

local Sidebar = {}
ns.UI.Sidebar = Sidebar

local STATIC_CHANNELS = {
	{ id = "HOME", prefix = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12|t", label = "Home" },
	{ id = "GUILD", prefix = "#", label = "Guild" },
	{ id = "PARTY_RAID", prefix = "#", label = "Party / Raid" },
	{ id = "SAY_YELL", prefix = "#", label = "Say / Yell" },
}

local function createRowButton(parent, onClick)
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(20)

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

	row:SetScript("OnClick", onClick)
	return row
end

function Sidebar:Create(parent, addon)
	self.addon = addon
	self.parent = parent
	self.selectedId = "HOME"
	self.unreadCounts = {}
	self.activeDMs = {}
	self.dmOrder = {}
	self.staticRows = {}
	self.dmRows = {}

	local container = CreateFrame("Frame", nil, parent)
	container:SetAllPoints()
	self.container = container

	local channelsHeader = container:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	channelsHeader:SetPoint("TOPLEFT", container, "TOPLEFT", 6, -4)
	channelsHeader:SetText("CHANNELS")
	channelsHeader:SetTextColor(0.78, 0.65, 0.32)

	local anchorTop = channelsHeader
	for _, def in ipairs(STATIC_CHANNELS) do
		local row = createRowButton(container, function()
			if addon and addon.SelectChannel then
				addon:SelectChannel(def.id)
			end
		end)
		row:SetPoint("TOPLEFT", anchorTop, "BOTTOMLEFT", anchorTop == channelsHeader and -6 or 0, anchorTop == channelsHeader and -4 or -2)
		row:SetPoint("RIGHT", container, "RIGHT", 0, 0)
		row.channelId = def.id
		row.baseText = def.prefix .. " " .. def.label
		row.label:SetText(row.baseText)
		self.staticRows[def.id] = row
		anchorTop = row
	end

	local dmHeader = container:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	dmHeader:SetPoint("TOPLEFT", anchorTop, "BOTTOMLEFT", 6, -12)
	dmHeader:SetText("DIRECT MESSAGES")
	dmHeader:SetTextColor(0.78, 0.65, 0.32)
	self.dmHeader = dmHeader

	local dmListHolder = CreateFrame("Frame", nil, container)
	dmListHolder:SetPoint("TOPLEFT", dmHeader, "BOTTOMLEFT", -6, -4)
	dmListHolder:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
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
	self:Refresh()
end

function Sidebar:IncrementUnread(sidebarId)
	if not sidebarId or sidebarId == self.selectedId then
		return
	end
	self.unreadCounts[sidebarId] = (self.unreadCounts[sidebarId] or 0) + 1
	self:Refresh()
end

function Sidebar:ClearUnread(sidebarId)
	if not sidebarId then
		return
	end
	self.unreadCounts[sidebarId] = 0
	self:Refresh()
end

function Sidebar:EnsureDM(channelId, displayName, isBNet, bnetID, ts)
	if not channelId then
		return nil
	end
	local now = ts or time()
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
		existing.lastActivity = now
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
	local current = now or time()
	local expired = {}
	for _, channelId in ipairs(self.dmOrder) do
		local dm = self.activeDMs[channelId]
		if dm and (current - (dm.lastActivity or 0)) >= timeout then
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

function Sidebar:AcquireDMRow(index)
	local row = self.dmRows[index]
	if row then
		return row
	end

	row = createRowButton(self.dmListHolder, function(btn)
		if btn.channelId and self.addon and self.addon.SelectChannel then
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

function Sidebar:Refresh()
	for _, def in ipairs(STATIC_CHANNELS) do
		local row = self.staticRows[def.id]
		if row then
			local selected = (self.selectedId == def.id)
			local unread = self.unreadCounts[def.id] or 0
			if selected then
				row.bg:SetColorTexture(0.78, 0.65, 0.32, 0.22)
				row.label:SetTextColor(1, 0.90, 0.55)
			elseif unread > 0 then
				row.bg:SetColorTexture(0.25, 0.38, 0.55, 0.14)
				row.label:SetTextColor(0.98, 0.98, 1)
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
			local dotIcon = "|TInterface\\FriendsFrame\\StatusIcon-Online:11:11|t "
			row.label:SetText(dotIcon .. nameText)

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
end
