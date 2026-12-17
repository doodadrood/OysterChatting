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

--- Extract up to 4 characters of the first name for compact sidebar DM chips.
function Sidebar.GetCompactDMLabel(displayName, isSecretFn)
	local fn = isSecretFn or (_G and _G.issecretvalue)
	if type(fn) == "function" then
		local ok, res = pcall(fn, displayName)
		if ok and res then
			return "DM"
		end
	end
	if type(displayName) ~= "string" or displayName == "" then
		return "DM"
	end
	if string.find(displayName, "|K", 1, true) then
		return displayName
	end
	local first = string.match(displayName, "^%s*([^%s%-]+)") or displayName
	if first == "" then
		return "DM"
	end
	return string.sub(first, 1, 4)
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

	if btn.RegisterForClicks then
		btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	end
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
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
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

	local collapseIndicator = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	collapseIndicator:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 1)
	collapseIndicator:SetJustifyH("RIGHT")
	collapseIndicator:Hide()
	row.collapseIndicator = collapseIndicator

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
	self.mentionUnreads = {}
	self.activeDMs = {}
	self.dmOrder = {}
	self.channelRows = {}
	self.dmRows = {}
	self.scrollOffset = 0
	self.compactMode = (addon and addon.GetSidebarMode and addon:GetSidebarMode() == "compact") or false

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
		function(btn, mouseButton)
			if mouseButton == "RightButton" then
				self:ShowChannelContextMenu(btn, { id = "HEADER", kind = "HEADER", label = "Channels" })
			elseif addon and addon.OpenGroupPopup then
				addon:OpenGroupPopup(nil)
			end
		end,
		"New Channel Grouping",
		"Left-click: Combine channels into a custom group tab. Right-click: Channel options."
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

	local scrollFrame = CreateFrame("ScrollFrame", "OysterChatSidebarScrollFrame", container)
	scrollFrame:SetPoint("TOPLEFT", channelsHeaderBar, "BOTTOMLEFT", 0, -2)
	scrollFrame:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
	scrollFrame:EnableMouseWheel(true)
	self.scrollFrame = scrollFrame

	local scrollChild = CreateFrame("Frame", nil, scrollFrame)
	scrollChild:SetSize(self.compactMode and 42 or 148, 220)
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
	if self.mentionUnreads then
		self.mentionUnreads[self.selectedId] = nil
	end
	if self.activeDMs[self.selectedId] then
		self.activeDMs[self.selectedId].lastActivity = nowTimestamp()
	end
	if isDMChannel(self.selectedId) and self.addon and self.addon.SetDMUnreadCount then
		self.addon:SetDMUnreadCount(self.selectedId, 0)
	end
	self:Refresh()
end

function Sidebar:IncrementUnread(sidebarId, allowSelected)
	if not sidebarId or (not allowSelected and sidebarId == self.selectedId) then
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
	if self.mentionUnreads then
		self.mentionUnreads[sidebarId] = nil
	end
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
	if num <= 0 and self.mentionUnreads then
		self.mentionUnreads[sidebarId] = nil
	end
	if isDMChannel(sidebarId) and self.addon and self.addon.SetDMUnreadCount then
		self.addon:SetDMUnreadCount(sidebarId, num)
	end
	self:Refresh()
end

function Sidebar:SetMentionUnread(sidebarId, flag)
	if not sidebarId then
		return
	end
	self.mentionUnreads = self.mentionUnreads or {}
	self.mentionUnreads[sidebarId] = flag and true or nil
	self:Refresh()
end

function Sidebar:HasMentionUnread(sidebarId)
	if not sidebarId or not self.mentionUnreads then
		return false
	end
	return self.mentionUnreads[sidebarId] == true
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

function Sidebar:SetCompactMode(isCompact)
	self.compactMode = isCompact and true or false
	if self.scrollChild and self.scrollChild.SetWidth then
		self.scrollChild:SetWidth(self.compactMode and 42 or 148)
	end
	self:Refresh()
end

function Sidebar:AcquireChannelRow(index)
	local row = self.channelRows[index]
	if row then
		return row
	end
	row = createRowButton(self.scrollChild, function(btn, button)
		if button == "RightButton" then
			self:ShowChannelContextMenu(btn, btn.channelDef)
		elseif button == "MiddleButton" then
			local def = btn.channelDef
			if def and (def.kind == "HOME" or def.kind == "GROUP")
				and self.addon and self.addon.ToggleGroupCollapsed
			then
				self:HideContextMenu()
				self.addon:ToggleGroupCollapsed(def.id)
			end
		elseif btn.channelId and self.addon and self.addon.SelectChannel then
			self:HideContextMenu()
			self.addon:SelectChannel(btn.channelId)
		end
	end)
	row:SetScript("OnEnter", function(btn)
		if GameTooltip and GameTooltip.SetOwner and btn.channelDef then
			local def = btn.channelDef
			local title = def.label or def.id or "Channel"
			if (def.kind == "CUSTOM" or def.kind == "WORLD_CHANNEL") and def.channelIndex then
				title = "#" .. tostring(def.channelIndex) .. " " .. title
			end
			GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
			GameTooltip:AddLine(title, 1, 0.84, 0.35)
			local unread = self.unreadCounts[btn.channelId] or 0
			if unread > 0 then
				if self:HasMentionUnread(btn.channelId) then
					GameTooltip:AddLine("Unread: " .. tostring(unread) .. " (Mention!)", 1.0, 0.30, 0.30)
				else
					GameTooltip:AddLine("Unread: " .. tostring(unread), 0.75, 0.90, 1.0)
				end
				if (def.kind == "HOME" or def.kind == "GROUP") and self.addon and self.addon.GetUnreadBreakdownForView then
					local breakdown = self.addon:GetUnreadBreakdownForView(btn.channelId)
					for _, item in ipairs(breakdown) do
						GameTooltip:AddLine("  " .. item.label .. ": " .. tostring(item.count), 0.85, 0.92, 1.0)
					end
				end
			end
			if def.kind == "HOME" or def.kind == "GROUP" then
				GameTooltip:AddLine(def.isCollapsed and "Grouping: Collapsed" or "Grouping: Expanded", 0.95, 0.84, 0.40)
				GameTooltip:AddLine("Left-click: View channel", 0.75, 0.85, 0.95)
				GameTooltip:AddLine("Middle-click: Collapse / expand grouping", 0.75, 0.85, 0.95)
				GameTooltip:AddLine("Right-click: Collapse/expand & options", 0.65, 0.65, 0.72)
			else
				GameTooltip:AddLine("Left-click: View channel", 0.75, 0.85, 0.95)
				GameTooltip:AddLine("Right-click: Channel & icon options", 0.65, 0.65, 0.72)
			end
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", function()
		if GameTooltip and GameTooltip.Hide then
			GameTooltip:Hide()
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
		elseif button == "MiddleButton" then
			if btn.channelId then
				self:HideContextMenu()
				if self.addon and self.addon.DismissDM then
					self.addon:DismissDM(btn.channelId)
				else
					self:RemoveDM(btn.channelId)
				end
			end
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
		if not self.compactMode and btn.closeBtn then
			btn.closeBtn:Show()
		end
		if GameTooltip and GameTooltip.SetOwner and btn.channelId then
			local dm = self.activeDMs[btn.channelId]
			if dm then
				GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
				local name = dm.displayName or btn.channelId
				if dm.isBNet then
					name = name .. " (Battle.net)"
				end
				GameTooltip:AddLine(name, 1, 0.84, 0.35)
				if self.addon and self.addon.IsDMOffline and self.addon:IsDMOffline(btn.channelId) then
					GameTooltip:AddLine("Status: Offline", 0.88, 0.46, 0.42)
				end
				local unread = self.unreadCounts[btn.channelId] or 0
				if unread > 0 then
					GameTooltip:AddLine("Unread: " .. tostring(unread), 1.0, 0.55, 1.0)
				end
				if self.addon and self.addon.IsDMPinned and self.addon:IsDMPinned(btn.channelId) then
					GameTooltip:AddLine("Pinned", 0.96, 0.88, 0.55)
				end
				GameTooltip:AddLine("Left-click: Reply", 0.75, 0.85, 0.95)
				GameTooltip:AddLine("Middle-click: Dismiss conversation", 0.75, 0.85, 0.95)
				GameTooltip:AddLine("Right-click: Mark Read / Pin / Dismiss", 0.65, 0.65, 0.72)
				GameTooltip:Show()
			end
		end
	end)
	row:SetScript("OnLeave", function(btn)
		if btn.closeBtn and not btn.closeBtn:IsMouseOver() then
			btn.closeBtn:Hide()
		end
		if GameTooltip and GameTooltip.Hide then
			GameTooltip:Hide()
		end
	end)

	self.dmRows[index] = row
	return row
end

function Sidebar:EnsureContextMenu()
	if self.contextMenu then
		return self.contextMenu
	end

	local catcher = CreateFrame("Button", "OysterChatContextCatcher", UIParent)
	catcher:SetAllPoints(UIParent)
	if catcher.SetFrameStrata then
		catcher:SetFrameStrata("DIALOG")
	end
	if catcher.SetFrameLevel then
		catcher:SetFrameLevel(90)
	end
	catcher:EnableMouse(true)
	if catcher.RegisterForClicks then
		catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
	end
	catcher:Hide()
	catcher:SetScript("OnClick", function()
		self:HideContextMenu()
	end)
	self.contextCatcher = catcher

	local menu = CreateFrame("Frame", "OysterChatContextMenu", UIParent, "BackdropTemplate")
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
		table.insert(UISpecialFrames, "OysterChatContextMenu")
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

local function formatChannelRowText(def, addon, compact)
	local iconTag = nil
	if def.icon then
		if addon and addon.FormatIconTag then
			iconTag = addon.FormatIconTag(def.icon, compact and 16 or 12)
		elseif ns.FormatIconTag then
			iconTag = ns.FormatIconTag(def.icon, compact and 16 or 12)
		end
	end

	if compact then
		if iconTag and iconTag ~= "" then
			return iconTag
		end
		if def.kind == "HOME" then
			return def.prefix or "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:16:16|t"
		elseif def.kind == "GROUP" then
			return "|cffd4af37+|r"
		elseif (def.kind == "CUSTOM" or def.kind == "WORLD_CHANNEL") and def.channelIndex then
			return "#" .. tostring(def.channelIndex)
		end
		return def.prefix or "#"
	end

	if def.kind == "HOME" then
		local homePrefix = (iconTag and iconTag ~= "") and iconTag or (def.prefix or "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12|t")
		return homePrefix .. " " .. (def.label or "Home")
	elseif def.kind == "GROUP" then
		if def.hasCustomIcon and iconTag and iconTag ~= "" then
			return iconTag .. " " .. (def.label or "Group")
		end
		return "|cffd4af37+|r " .. (def.label or "Group")
	elseif def.kind == "CUSTOM" or def.kind == "WORLD_CHANNEL" then
		if def.hasCustomIcon and iconTag and iconTag ~= "" then
			return iconTag .. " " .. (def.label or def.id)
		end
		local numPrefix = def.channelIndex and ("#" .. tostring(def.channelIndex) .. " ") or "# "
		return numPrefix .. (def.label or def.id)
	end
	if def.hasCustomIcon and iconTag and iconTag ~= "" then
		return iconTag .. " " .. (def.label or def.id)
	end
	return (def.prefix or "#") .. " " .. (def.label or def.id)
end

function Sidebar:Refresh()
	local compact = self.compactMode == true
	if self.scrollChild and self.scrollChild.SetWidth then
		self.scrollChild:SetWidth(compact and 42 or 148)
	end
	local defs = (self.addon and self.addon.GetSidebarChannels and self.addon:GetSidebarChannels()) or STATIC_CHANNELS

	if compact then
		if self.channelsHeader then
			self.channelsHeader:Hide()
		end
		if self.blizzChBtn then
			self.blizzChBtn:Hide()
		end
		if self.addGroupBtn and self.channelsHeaderBar then
			self.addGroupBtn:SetSize(24, 16)
			self.addGroupBtn:ClearAllPoints()
			self.addGroupBtn:SetPoint("CENTER", self.channelsHeaderBar, "CENTER", 0, 0)
		end
	else
		if self.channelsHeader then
			self.channelsHeader:Show()
		end
		if self.blizzChBtn then
			self.blizzChBtn:Show()
		end
		if self.addGroupBtn and self.blizzChBtn then
			self.addGroupBtn:SetSize(16, 16)
			self.addGroupBtn:ClearAllPoints()
			self.addGroupBtn:SetPoint("RIGHT", self.blizzChBtn, "LEFT", -3, 0)
		end
	end

	local prevChannelRow = nil
	local channelCount = 0
	local extraSectionGaps = 0
	for _, def in ipairs(defs) do
		channelCount = channelCount + 1
		local row = self:AcquireChannelRow(channelCount)
		row.channelId = def.id
		row.channelDef = def
		row:SetHeight(compact and 24 or 20)
		local isGrouping = (def.kind == "HOME" or def.kind == "GROUP")
		row.label:ClearAllPoints()
		if compact then
			row.label:SetPoint("LEFT", row, "LEFT", 2, 0)
			row.label:SetPoint("RIGHT", row, "RIGHT", -2, 0)
			if row.label.SetJustifyH then
				row.label:SetJustifyH("CENTER")
			end
			if row.badge then
				row.badge:ClearAllPoints()
				row.badge:SetPoint("TOPRIGHT", row, "TOPRIGHT", -2, -1)
				if row.badge.SetJustifyH then
					row.badge:SetJustifyH("RIGHT")
				end
			end
			if row.collapseIndicator then
				if isGrouping then
					row.collapseIndicator:ClearAllPoints()
					row.collapseIndicator:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 1)
					row.collapseIndicator:SetText(def.isCollapsed and "+" or "-")
					if def.isCollapsed then
						row.collapseIndicator:SetTextColor(0.95, 0.82, 0.35)
					else
						row.collapseIndicator:SetTextColor(0.62, 0.62, 0.68)
					end
					row.collapseIndicator:Show()
				else
					row.collapseIndicator:Hide()
				end
			end
		else
			local leftIndent = (def.parentGroupId ~= nil) and 14 or 6
			row.label:SetPoint("LEFT", row, "LEFT", leftIndent, 0)
			row.label:SetPoint("RIGHT", row, "RIGHT", isGrouping and -38 or -28, 0)
			if row.label.SetJustifyH then
				row.label:SetJustifyH("LEFT")
			end
			if row.badge then
				row.badge:ClearAllPoints()
				row.badge:SetPoint("RIGHT", row, "RIGHT", isGrouping and -16 or -4, 0)
				if row.badge.SetJustifyH then
					row.badge:SetJustifyH("RIGHT")
				end
			end
			if row.collapseIndicator then
				if isGrouping then
					row.collapseIndicator:ClearAllPoints()
					row.collapseIndicator:SetPoint("RIGHT", row, "RIGHT", -4, 0)
					row.collapseIndicator:SetText(def.isCollapsed and "+" or "-")
					if def.isCollapsed then
						row.collapseIndicator:SetTextColor(0.95, 0.82, 0.35)
					else
						row.collapseIndicator:SetTextColor(0.62, 0.62, 0.68)
					end
					row.collapseIndicator:Show()
				else
					row.collapseIndicator:Hide()
				end
			end
		end
		row.label:SetText(formatChannelRowText(def, self.addon, compact))

		row:ClearAllPoints()
		if prevChannelRow then
			local rowGap = (def.kind == "GROUP") and -6 or -2
			if def.kind == "GROUP" then
				extraSectionGaps = extraSectionGaps + 1
			end
			row:SetPoint("TOPLEFT", prevChannelRow, "BOTTOMLEFT", 0, rowGap)
		else
			row:SetPoint("TOPLEFT", self.scrollChild, "TOPLEFT", 0, -2)
		end
		row:SetPoint("RIGHT", self.scrollChild, "RIGHT", 0, 0)

		local selected = (self.selectedId == def.id)
		local unread = self.unreadCounts[def.id] or 0
		local hasMention = (unread > 0) and self:HasMentionUnread(def.id)
		if selected then
			row.bg:SetColorTexture(0.78, 0.65, 0.32, 0.22)
			row.label:SetTextColor(1, 0.90, 0.55)
		elseif unread > 0 then
			if hasMention then
				row.bg:SetColorTexture(0.65, 0.14, 0.14, 0.24)
				row.label:SetTextColor(1.0, 0.85, 0.85)
			else
				row.bg:SetColorTexture(0.25, 0.38, 0.55, 0.14)
				row.label:SetTextColor(0.98, 0.98, 1)
			end
		elseif def.kind == "CUSTOM" then
			row.bg:SetColorTexture(0, 0, 0, 0)
			row.label:SetTextColor(0.92, 0.78, 0.78)
		elseif def.kind == "WORLD_CHANNEL" then
			row.bg:SetColorTexture(0, 0, 0, 0)
			row.label:SetTextColor(0.90, 0.84, 0.70)
		elseif def.kind == "GROUP" then
			row.bg:SetColorTexture(0, 0, 0, 0)
			row.label:SetTextColor(0.95, 0.88, 0.65)
		else
			row.bg:SetColorTexture(0, 0, 0, 0)
			row.label:SetTextColor(0.78, 0.78, 0.82)
		end

		if unread > 0 then
			if row.badge and row.badge.SetTextColor then
				if hasMention then
					row.badge:SetTextColor(1.0, 0.22, 0.22)
				else
					row.badge:SetTextColor(1, 0.82, 0.25)
				end
			end
			if compact then
				row.badge:SetText(unread > 9 and "9+" or tostring(unread))
			else
				row.badge:SetText("(" .. unread .. ")")
			end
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
		if compact then
			self.dmHeader:SetText("DM")
			if self.dmHeader.SetJustifyH then
				self.dmHeader:SetJustifyH("CENTER")
			end
			if prevChannelRow then
				self.dmHeader:SetPoint("TOPLEFT", prevChannelRow, "BOTTOMLEFT", 2, -10)
			else
				self.dmHeader:SetPoint("TOPLEFT", self.scrollChild, "TOPLEFT", 2, -4)
			end
			self.dmHeader:SetPoint("RIGHT", self.scrollChild, "RIGHT", -2, 0)
		else
			self.dmHeader:SetText("DIRECT MESSAGES")
			if self.dmHeader.SetJustifyH then
				self.dmHeader:SetJustifyH("LEFT")
			end
			if prevChannelRow then
				self.dmHeader:SetPoint("TOPLEFT", prevChannelRow, "BOTTOMLEFT", 6, -10)
			else
				self.dmHeader:SetPoint("TOPLEFT", self.scrollChild, "TOPLEFT", 6, -4)
			end
		end
	end

	if self.dmListHolder and self.dmHeader then
		self.dmListHolder:ClearAllPoints()
		self.dmListHolder:SetPoint("TOPLEFT", self.dmHeader, "BOTTOMLEFT", compact and -2 or -6, -4)
		self.dmListHolder:SetPoint("RIGHT", self.scrollChild, "RIGHT", 0, 0)
	end

	local prevRow = nil
	local visibleCount = 0
	for _, channelId in ipairs(self.dmOrder) do
		local dm = self.activeDMs[channelId]
		if dm then
			visibleCount = visibleCount + 1
			local row = self:AcquireDMRow(visibleCount)
			row.channelId = channelId
			row:SetHeight(compact and 22 or 20)
			row:ClearAllPoints()
			if prevRow then
				row:SetPoint("TOPLEFT", prevRow, "BOTTOMLEFT", 0, -2)
			else
				row:SetPoint("TOPLEFT", self.dmListHolder, "TOPLEFT", 0, 0)
			end
			row:SetPoint("RIGHT", self.dmListHolder, "RIGHT", 0, 0)

			local selected = (self.selectedId == channelId)
			local unread = self.unreadCounts[channelId] or 0
			local isOffline = self.addon and self.addon.IsDMOffline and self.addon:IsDMOffline(channelId) == true

			if compact then
				row.label:ClearAllPoints()
				row.label:SetPoint("LEFT", row, "LEFT", 2, 0)
				row.label:SetPoint("RIGHT", row, "RIGHT", -2, 0)
				if row.label.SetJustifyH then
					row.label:SetJustifyH("CENTER")
				end
				if row.badge then
					row.badge:ClearAllPoints()
					row.badge:SetPoint("TOPRIGHT", row, "TOPRIGHT", -2, -1)
				end
				row.label:SetText(Sidebar.GetCompactDMLabel(dm.displayName, self.addon and self.addon.IsSecret))
				if selected then
					row.bg:SetColorTexture(0.78, 0.65, 0.32, 0.22)
					row.label:SetTextColor(1, 0.92, 0.65)
				elseif unread > 0 then
					row.bg:SetColorTexture(0.45, 0.22, 0.45, 0.24)
					row.label:SetTextColor(1, 0.95, 1)
				elseif isOffline then
					row.bg:SetColorTexture(0, 0, 0, 0)
					row.label:SetTextColor(0.54, 0.54, 0.58)
				elseif dm.isBNet then
					row.bg:SetColorTexture(0, 0, 0, 0)
					row.label:SetTextColor(0.55, 0.85, 1.0)
				else
					row.bg:SetColorTexture(0, 0, 0, 0)
					row.label:SetTextColor(0.95, 0.72, 0.95)
				end
				if row.closeBtn then
					row.closeBtn:Hide()
				end
			else
				row.label:ClearAllPoints()
				row.label:SetPoint("LEFT", row, "LEFT", 6, 0)
				row.label:SetPoint("RIGHT", row, "RIGHT", -38, 0)
				if row.label.SetJustifyH then
					row.label:SetJustifyH("LEFT")
				end
				if row.badge then
					row.badge:ClearAllPoints()
					row.badge:SetPoint("RIGHT", row, "RIGHT", -18, 0)
				end

				local nameText = dm.displayName or channelId
				if dm.isBNet then
					nameText = nameText .. " (BN)"
				end
				if isOffline then
					nameText = nameText .. " (Off)"
				end
				local pinPrefix = (self.addon and self.addon.IsDMPinned and self.addon:IsDMPinned(channelId)) and "|cffd4af37*|r " or ""
				local dotIcon = isOffline
					and "|TInterface\\FriendsFrame\\StatusIcon-Offline:11:11|t "
					or "|TInterface\\FriendsFrame\\StatusIcon-Online:11:11|t "
				row.label:SetText(dotIcon .. pinPrefix .. nameText)

				if selected then
					row.bg:SetColorTexture(0.78, 0.65, 0.32, 0.22)
					row.label:SetTextColor(1, 0.92, 0.65)
				elseif unread > 0 then
					row.bg:SetColorTexture(0.45, 0.22, 0.45, 0.20)
					row.label:SetTextColor(1, 0.95, 1)
				elseif isOffline then
					row.bg:SetColorTexture(0, 0, 0, 0)
					row.label:SetTextColor(0.54, 0.54, 0.58)
				else
					row.bg:SetColorTexture(0, 0, 0, 0)
					row.label:SetTextColor(0.84, 0.84, 0.88)
				end

				if row.closeBtn and not row:IsMouseOver() and not row.closeBtn:IsMouseOver() then
					row.closeBtn:Hide()
				end
			end

			if unread > 0 then
				if compact then
					row.badge:SetText(unread > 9 and "9+" or tostring(unread))
				else
					row.badge:SetText("(" .. unread .. ")")
				end
				row.badge:Show()
			else
				row.badge:Hide()
			end

			row:Show()
			prevRow = row
		end
	end

	for i = visibleCount + 1, #self.dmRows do
		self.dmRows[i]:Hide()
	end

	local chStep = compact and 26 or 22
	local dmStep = compact and 24 or 22
	if self.dmListHolder then
		local dmHeight = (visibleCount > 0) and (visibleCount * dmStep + 4) or 20
		self.dmListHolder:SetHeight(dmHeight)
	end

	if self.scrollChild then
		local channelsHeight = (channelCount > 0) and (channelCount * chStep + 4 + extraSectionGaps * 4) or 4
		local dmSectionHeight = 10 + 16 + ((visibleCount > 0) and (visibleCount * dmStep + 8) or 20)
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
