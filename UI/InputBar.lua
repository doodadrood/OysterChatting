local addonName, ns = ...
ns = ns or {}
ns.UI = ns.UI or {}

local InputBar = {}
ns.UI.InputBar = InputBar

local MAX_AUTOCOMPLETE_ROWS = 8
local AUTOCOMPLETE_ROW_HEIGHT = 20

local TARGET_COLORS = {
	GUILD = { 0.25, 1.0, 0.25 },
	OFFICER = { 0.25, 0.75, 0.25 },
	PARTY = { 0.67, 0.67, 1.0 },
	RAID = { 1.0, 0.50, 0.0 },
	RAID_WARNING = { 1.0, 0.28, 0.0 },
	INSTANCE_CHAT = { 1.0, 0.50, 0.0 },
	SAY = { 1.0, 1.0, 1.0 },
	YELL = { 1.0, 0.25, 0.25 },
	WHISPER = { 1.0, 0.50, 1.0 },
	BN_WHISPER = { 0.0, 0.80, 1.0 },
	CHANNEL = { 1.0, 0.75, 0.75 },
}

local function sendChatCompat(msg, chatType, target)
	if C_ChatInfo and C_ChatInfo.SendChatMessage then
		C_ChatInfo.SendChatMessage(msg, chatType, nil, target)
	elseif SendChatMessage then
		SendChatMessage(msg, chatType, nil, target)
	end
end

local function isTrimmedEmpty(text)
	return string.match(text, "^%s*$") ~= nil
end

function InputBar:Create(parent, addon)
	self.addon = addon
	self.parent = parent
	self.inCombat = InCombatLockdown and InCombatLockdown() or false
	self.currentViewId = "HOME"
	self.allowNativeChatOnce = false
	self.executingSilentSlash = false
	self.redirectPending = false
	self.updatingNativeAlpha = false
	self.autoCompleteMatches = {}
	self.autoCompleteIndex = 1
	self.autoCompleteVisible = false
	self.autoCompleteRows = {}

	local defaultSocial = (IsInGuild and IsInGuild()) and "GUILD" or "SAY"
	local defaultLabel = (defaultSocial == "GUILD") and "Guild" or "Say"
	self.lastSocialTarget = {
		chatType = defaultSocial,
		label = defaultLabel,
	}
	self.target = {
		chatType = defaultSocial,
		target = nil,
		bnetID = nil,
		label = defaultLabel,
	}

	local bar = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	bar:SetAllPoints()
	bar:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 12,
		edgeSize = 10,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	bar:SetBackdropColor(0.03, 0.03, 0.05, 0.92)
	bar:SetBackdropBorderColor(0.55, 0.45, 0.22, 0.85)
	self.bar = bar

	local pill = CreateFrame("Frame", nil, bar)
	pill:SetHeight(20)
	pill:SetPoint("LEFT", bar, "LEFT", 6, 0)
	self.pill = pill

	local pillText = pill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	pillText:SetPoint("LEFT", pill, "LEFT", 0, 0)
	pillText:SetJustifyH("LEFT")
	self.pillText = pillText

	local editBox = CreateFrame("EditBox", "OysterChattingInputBox", bar)
	editBox:SetAutoFocus(false)
	editBox:SetFontObject(ChatFontNormal)
	editBox:SetHistoryLines(32)
	editBox:SetMaxLetters(255)
	editBox:SetAltArrowKeyMode(false)
	editBox:SetPoint("LEFT", pillText, "RIGHT", 6, 0)
	editBox:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
	editBox:SetHeight(20)
	self.editBox = editBox

	editBox:SetScript("OnTextChanged", function(box, userInput)
		if not userInput or self.inCombat then
			return
		end
		local text = box:GetText()
		if addon and addon.IsSecret and addon.IsSecret(text) then
			return
		end
		if type(text) ~= "string" then
			return
		end
		if addon and addon.slashParser then
			local replyCtx = addon.GetLastReply and addon:GetLastReply() or nil
			local candidates = nil
			if string.sub(text, 1, 1) == "/" and addon.GetWhisperCandidates then
				candidates = addon:GetWhisperCandidates()
			end
			local resolveChannelFn = nil
			if addon.ResolveChannelNumber then
				resolveChannelFn = function(num)
					return addon:ResolveChannelNumber(num)
				end
			end
			local parsed = addon.slashParser:Parse(text, {
				lastReply = replyCtx,
				candidates = candidates,
				resolveChannel = resolveChannelFn,
			})
			if parsed then
				if parsed.isReply and not parsed.target and not parsed.bnetID then
					return
				end
				self:HideAutoComplete()
				self:ApplyParsedTarget(parsed)
				local remainder = parsed.remainder or ""
				box:SetText(remainder)
				box:SetCursorPosition(#remainder)
				return
			end
		end
		self:UpdateAutoComplete(text)
	end)

	editBox:SetScript("OnTabPressed", function()
		if self.inCombat or not self.autoCompleteVisible or #self.autoCompleteMatches == 0 then
			return
		end
		if #self.autoCompleteMatches == 1 then
			self:CommitAutoCompleteCandidate(self.autoCompleteMatches[1])
			return
		end
		local reverse = IsShiftKeyDown and IsShiftKeyDown()
		if reverse then
			self.autoCompleteIndex = self.autoCompleteIndex - 1
			if self.autoCompleteIndex < 1 then
				self.autoCompleteIndex = #self.autoCompleteMatches
			end
		else
			self.autoCompleteIndex = self.autoCompleteIndex + 1
			if self.autoCompleteIndex > #self.autoCompleteMatches then
				self.autoCompleteIndex = 1
			end
		end
		self:RefreshAutoCompleteHighlight()
	end)

	editBox:SetScript("OnKeyDown", function(_, key)
		if self.inCombat or not self.autoCompleteVisible or #self.autoCompleteMatches == 0 then
			return
		end
		if key == "DOWN" then
			self.autoCompleteIndex = self.autoCompleteIndex + 1
			if self.autoCompleteIndex > #self.autoCompleteMatches then
				self.autoCompleteIndex = 1
			end
			self:RefreshAutoCompleteHighlight()
		elseif key == "UP" then
			self.autoCompleteIndex = self.autoCompleteIndex - 1
			if self.autoCompleteIndex < 1 then
				self.autoCompleteIndex = #self.autoCompleteMatches
			end
			self:RefreshAutoCompleteHighlight()
		end
	end)

	editBox:SetScript("OnEnterPressed", function(box)
		if self.inCombat or (InCombatLockdown and InCombatLockdown()) then
			box:ClearFocus()
			return
		end
		if IsControlKeyDown and IsControlKeyDown() then
			self:HideAutoComplete()
			self:OpenNativeChat("")
			return
		end
		if self.autoCompleteVisible and self.autoCompleteMatches[self.autoCompleteIndex] then
			self:CommitAutoCompleteCandidate(self.autoCompleteMatches[self.autoCompleteIndex])
			return
		end

		local text = box:GetText()
		if addon and addon.IsSecret and addon.IsSecret(text) then
			box:ClearFocus()
			return
		end
		if type(text) ~= "string" or isTrimmedEmpty(text) then
			box:SetText("")
			box:ClearFocus()
			return
		end

		-- Forward non-overridden Blizzard/addon slash commands (/reload, /who, /oyster, /shf) safely out of combat
		if string.sub(text, 1, 1) == "/" then
			box:AddHistoryLine(text)
			box:SetText("")
			box:ClearFocus()
			if ChatFrame1EditBox then
				local shouldSuppress = addon and addon.IsSuppressDefaultChat and addon:IsSuppressDefaultChat()
				local inEditMode = EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive and EditModeManagerFrame:IsEditModeActive()
				self.executingSilentSlash = true
				if shouldSuppress and not inEditMode then
					self:SetNativeBoxAlpha(ChatFrame1EditBox, 0)
				end
				ChatFrame1EditBox:SetText(text)
				local sendFn = (ChatFrameUtil and ChatFrameUtil.SendText) or ChatEdit_SendText
				if sendFn then
					pcall(sendFn, ChatFrame1EditBox, 0)
				end
				ChatFrame1EditBox:SetText("")
				if ChatFrame1EditBox.ClearFocus then
					ChatFrame1EditBox:ClearFocus()
				end
				if shouldSuppress and not inEditMode then
					self:SetNativeBoxAlpha(ChatFrame1EditBox, 0)
				end
				self.executingSilentSlash = false
			end
			return
		end

		local t = self.target
		if t.chatType == "BN_WHISPER" and t.bnetID then
			if BNSendWhisper then
				BNSendWhisper(t.bnetID, text)
			end
		elseif t.chatType == "WHISPER" and t.target then
			sendChatCompat(text, "WHISPER", t.target)
		else
			sendChatCompat(text, t.chatType or "SAY", t.target)
		end

		box:AddHistoryLine(text)
		box:SetText("")
		box:ClearFocus()
	end)

	editBox:SetScript("OnEscapePressed", function(box)
		if self.autoCompleteVisible then
			self:HideAutoComplete()
			return
		end
		box:SetText("")
		box:ClearFocus()
	end)

	editBox:SetScript("OnEditFocusLost", function()
		if not self.autoCompleteVisible then
			return
		end
		if C_Timer and C_Timer.After then
			C_Timer.After(0.05, function()
				if self.editBox and not self.editBox:HasFocus() then
					self:HideAutoComplete()
				end
			end)
		else
			self:HideAutoComplete()
		end
	end)

	self:CreateAutoCompleteFrame()

	if not self.linkHookInstalled and hooksecurefunc and ChatEdit_InsertLink then
		self.linkHookInstalled = true
		hooksecurefunc("ChatEdit_InsertLink", function(link)
			if InCombatLockdown and InCombatLockdown() then
				return
			end
			if addon and addon.IsSecret and addon.IsSecret(link) then
				return
			end
			if self.editBox and self.editBox:HasFocus() and type(link) == "string" then
				self.editBox:Insert(link)
			end
		end)
	end

	if not self.nativeBoxHooked and ChatFrame1EditBox and ChatFrame1EditBox.HookScript then
		self.nativeBoxHooked = true
		ChatFrame1EditBox:HookScript("OnEditFocusLost", function(nativeBox)
			self.allowNativeChatOnce = false
			local shouldSuppress = addon and addon.IsSuppressDefaultChat and addon:IsSuppressDefaultChat()
			local inEditMode = EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive and EditModeManagerFrame:IsEditModeActive()
			if shouldSuppress and not inEditMode then
				self:SetNativeBoxAlpha(nativeBox, 0)
			end
		end)
		ChatFrame1EditBox:HookScript("OnEditFocusGained", function(nativeBox)
			if self.executingSilentSlash then
				local shouldSuppress = addon and addon.IsSuppressDefaultChat and addon:IsSuppressDefaultChat()
				local inEditMode = EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive and EditModeManagerFrame:IsEditModeActive()
				if shouldSuppress and not inEditMode then
					self:SetNativeBoxAlpha(nativeBox, 0)
				end
				return
			end
			if self.inCombat or (InCombatLockdown and InCombatLockdown()) or self.allowNativeChatOnce then
				if nativeBox.SetIgnoreParentAlpha then
					nativeBox:SetIgnoreParentAlpha(true)
				end
				self:SetNativeBoxAlpha(nativeBox, 1)
				return
			end
			if IsControlKeyDown and IsControlKeyDown() then
				self.allowNativeChatOnce = true
				if nativeBox.SetIgnoreParentAlpha then
					nativeBox:SetIgnoreParentAlpha(true)
				end
				self:SetNativeBoxAlpha(nativeBox, 1)
				return
			end
			local mainVisible = addon and addon.mainFrame and addon.mainFrame.IsShown and addon.mainFrame:IsShown()
			if not mainVisible then
				self:SetNativeBoxAlpha(nativeBox, 1)
				return
			end

			self:SetNativeBoxAlpha(nativeBox, 0)

			local function performRedirect()
				self.redirectPending = false
				if self.inCombat or (InCombatLockdown and InCombatLockdown()) or self.allowNativeChatOnce then
					self:SetNativeBoxAlpha(nativeBox, 1)
					return
				end

				local prefill = ""
				if nativeBox.GetText then
					local raw = nativeBox:GetText()
					if not (addon and addon.IsSecret and addon.IsSecret(raw)) and type(raw) == "string" then
						prefill = raw
					end
				end

				if nativeBox.GetAttribute then
					local attrType = nativeBox:GetAttribute("chatType")
					local tellTarget = nativeBox:GetAttribute("tellTarget")
					local safeType = not (addon and addon.IsSecret and addon.IsSecret(attrType)) and attrType or nil
					local safeTarget = not (addon and addon.IsSecret and addon.IsSecret(tellTarget)) and tellTarget or nil
					if safeType == "WHISPER" and type(safeTarget) == "string" and safeTarget ~= "" then
						self.target = {
							chatType = "WHISPER",
							target = safeTarget,
							label = safeTarget,
						}
						self:UpdatePill()
					elseif safeType == "BN_WHISPER" then
						local lastReply = addon and addon.GetLastReply and addon:GetLastReply() or nil
						if type(lastReply) == "table" and lastReply.chatType == "BN_WHISPER" and lastReply.bnetID then
							self:ApplyParsedTarget({
								chatType = "BN_WHISPER",
								target = lastReply.target,
								bnetID = lastReply.bnetID,
								label = (lastReply.target or tostring(lastReply.bnetID)) .. " (BN)",
							})
						end
					end
				end

				if ChatEdit_DeactivateChat then
					ChatEdit_DeactivateChat(nativeBox)
				elseif nativeBox.Deactivate then
					nativeBox:Deactivate()
				else
					nativeBox:SetText("")
					nativeBox:ClearFocus()
					nativeBox:Hide()
				end

				local shouldSuppress = addon and addon.IsSuppressDefaultChat and addon:IsSuppressDefaultChat()
				local inEditMode = EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive and EditModeManagerFrame:IsEditModeActive()
				self:SetNativeBoxAlpha(nativeBox, (shouldSuppress and not inEditMode) and 0 or 1)
				self:Focus(prefill)
			end

			if C_Timer and C_Timer.After then
				if not self.redirectPending then
					self.redirectPending = true
					C_Timer.After(0, performRedirect)
				end
			else
				performRedirect()
			end
		end)
	end

	self:UpdatePill()
	if self.inCombat then
		self:OnCombatStart()
	end
	return self
end

function InputBar:IsNativeChatAllowed()
	if self.allowNativeChatOnce then
		return true
	end
	local combat = self.inCombat or (InCombatLockdown and InCombatLockdown())
	if combat and ChatFrame1EditBox and ChatFrame1EditBox.HasFocus and ChatFrame1EditBox:HasFocus() then
		return true
	end
	return false
end

function InputBar:SetNativeBoxAlpha(nativeBox, alpha)
	if not nativeBox or not nativeBox.SetAlpha then
		return
	end
	self.updatingNativeAlpha = true
	nativeBox:SetAlpha(alpha)
	self.updatingNativeAlpha = false
end

function InputBar:OpenNativeChat(prefill)
	self.allowNativeChatOnce = true
	if self.editBox then
		self.editBox:ClearFocus()
	end
	if ChatFrame1EditBox then
		if ChatFrame1EditBox.SetIgnoreParentAlpha then
			ChatFrame1EditBox:SetIgnoreParentAlpha(true)
		end
		self:SetNativeBoxAlpha(ChatFrame1EditBox, 1)
	end
	local openFn = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
	if openFn then
		openFn(prefill or "")
	end
end

function InputBar:SetTarget(chatType, target, bnetID, label, focusNow)
	if not chatType then
		return
	end
	self.target = {
		chatType = chatType,
		target = target,
		bnetID = bnetID,
		label = label or chatType,
	}
	if chatType == "GUILD" or chatType == "OFFICER" or chatType == "PARTY" or chatType == "RAID"
		or chatType == "RAID_WARNING" or chatType == "INSTANCE_CHAT" or chatType == "SAY" or chatType == "YELL"
	then
		self.lastSocialTarget = {
			chatType = chatType,
			label = label or chatType,
		}
	end
	self:HideAutoComplete()
	self:UpdatePill()
	if focusNow ~= false then
		self:Focus()
	end
end

function InputBar:ApplyParsedTarget(parsed)
	if not parsed then
		return
	end
	self.target = {
		chatType = parsed.chatType,
		target = parsed.target,
		bnetID = parsed.bnetID,
		label = parsed.label or parsed.chatType,
	}
	if parsed.chatType == "GUILD" or parsed.chatType == "PARTY" or parsed.chatType == "RAID"
		or parsed.chatType == "RAID_WARNING" or parsed.chatType == "SAY" or parsed.chatType == "YELL"
	then
		self.lastSocialTarget = {
			chatType = parsed.chatType,
			label = parsed.label or parsed.chatType,
		}
	end
	if type(self.currentViewId) == "string" and string.sub(self.currentViewId, 1, 6) == "GROUP:" then
		self.lastGroupTargets = self.lastGroupTargets or {}
		self.lastGroupTargets[self.currentViewId] = {
			chatType = self.target.chatType,
			target = self.target.target,
			bnetID = self.target.bnetID,
			label = self.target.label,
		}
	end
	self:UpdatePill()
	if self.addon and self.addon.OnSlashTargetApplied then
		self.addon:OnSlashTargetApplied(parsed)
		self:UpdatePill()
	end
end

function InputBar:SetTargetFromView(channelId, dmInfo)
	self.currentViewId = channelId or "HOME"
	if self.currentViewId == "HOME" then
		local social = self.lastSocialTarget
		if social.chatType == "GUILD" and IsInGuild and not IsInGuild() then
			social = { chatType = "SAY", label = "Say" }
		end
		self.target = {
			chatType = social.chatType,
			target = nil,
			bnetID = nil,
			label = social.label,
		}
	elseif self.currentViewId == "GUILD" then
		self.target = { chatType = "GUILD", label = "Guild" }
		self.lastSocialTarget = { chatType = "GUILD", label = "Guild" }
	elseif self.currentViewId == "PARTY_RAID" then
		local inRaid = IsInRaid and IsInRaid()
		local chatType = inRaid and "RAID" or "PARTY"
		local label = inRaid and "Raid" or "Party"
		self.target = { chatType = chatType, label = label }
		self.lastSocialTarget = { chatType = chatType, label = label }
	elseif self.currentViewId == "SAY_YELL" then
		self.target = { chatType = "SAY", label = "Say" }
		self.lastSocialTarget = { chatType = "SAY", label = "Say" }
	elseif string.sub(self.currentViewId, 1, 7) == "CUSTOM:" then
		local info = self.addon and self.addon.GetCustomChannelInfo and self.addon:GetCustomChannelInfo(self.currentViewId) or nil
		if info and type(info.index) == "number" and info.index > 0 then
			self.target = {
				chatType = "CHANNEL",
				target = info.index,
				label = "Channel " .. info.index .. " (" .. (info.name or info.index) .. ")",
			}
		else
			local social = self.lastSocialTarget
			self.target = {
				chatType = social.chatType,
				target = nil,
				bnetID = nil,
				label = social.label,
			}
		end
	elseif string.sub(self.currentViewId, 1, 6) == "GROUP:" then
		self.lastGroupTargets = self.lastGroupTargets or {}
		local remembered = self.lastGroupTargets[self.currentViewId]
		if remembered then
			self.target = {
				chatType = remembered.chatType,
				target = remembered.target,
				bnetID = remembered.bnetID,
				label = remembered.label,
			}
		elseif self.addon and self.addon.GetDefaultSendTargetForGroup then
			local defTarget = self.addon:GetDefaultSendTargetForGroup(self.currentViewId)
			if defTarget then
				self.target = {
					chatType = defTarget.chatType,
					target = defTarget.target,
					bnetID = defTarget.bnetID,
					label = defTarget.label,
				}
			end
		end
	elseif string.sub(self.currentViewId, 1, 8) == "WHISPER:" then
		local targetName = (dmInfo and dmInfo.displayName) or string.sub(self.currentViewId, 9)
		self.target = {
			chatType = "WHISPER",
			target = targetName,
			label = targetName,
		}
	elseif string.sub(self.currentViewId, 1, 3) == "BN:" then
		local bnetID = (dmInfo and dmInfo.bnetID) or tonumber(string.sub(self.currentViewId, 4)) or string.sub(self.currentViewId, 4)
		local display = (dmInfo and dmInfo.displayName) or tostring(bnetID)
		self.target = {
			chatType = "BN_WHISPER",
			bnetID = bnetID,
			target = display,
			label = display .. " (BN)",
		}
	end
	self:UpdatePill()
end

function InputBar:UpdatePill()
	if not self.pillText or not self.pill then
		return
	end
	if self.inCombat then
		self.pillText:SetText("[Combat -> Native Chat] >")
		self.pillText:SetTextColor(0.95, 0.45, 0.35)
		if self.editBox and self.editBox.SetTextColor then
			self.editBox:SetTextColor(0.95, 0.45, 0.35)
		end
		if self.bar and self.bar.SetBackdropBorderColor then
			self.bar:SetBackdropBorderColor(0.75, 0.32, 0.25, 0.85)
		end
		self.pill:SetWidth(math.max(40, self.pillText:GetStringWidth() or 120))
		return
	end

	local t = self.target
	local inWorldDrawer = self.addon and self.addon.worldDrawerOpen == true
	local prefix
	if inWorldDrawer or t.chatType == "WHISPER" or t.chatType == "BN_WHISPER" or t.chatType == "CHANNEL" then
		prefix = t.label or t.chatType or "Say"
	elseif self.currentViewId == "HOME" then
		prefix = "Home -> " .. (t.label or "Say")
	elseif type(self.currentViewId) == "string" and string.sub(self.currentViewId, 1, 6) == "GROUP:" then
		local grp = self.addon and self.addon.GetCustomGroup and self.addon:GetCustomGroup(self.currentViewId) or nil
		local grpName = (grp and grp.name) or "Group"
		prefix = grpName .. " -> " .. (t.label or "Say")
	else
		prefix = t.label or t.chatType or "Say"
	end
	self.pillText:SetText("[" .. prefix .. "] >")

	local r, g, b
	if ChatTypeInfo then
		local info = nil
		if t.chatType == "CHANNEL" and type(t.target) == "number" then
			info = ChatTypeInfo["CHANNEL" .. tostring(t.target)]
		elseif type(t.chatType) == "string" then
			info = ChatTypeInfo[t.chatType]
		end
		if info and type(info.r) == "number" and type(info.g) == "number" and type(info.b) == "number" then
			r, g, b = info.r, info.g, info.b
		end
	end
	if not r then
		local c = TARGET_COLORS[t.chatType] or TARGET_COLORS.SAY
		r, g, b = c[1], c[2], c[3]
	end
	self.pillText:SetTextColor(r, g, b)
	if self.editBox and self.editBox.SetTextColor then
		self.editBox:SetTextColor(r, g, b)
	end
	if self.bar and self.bar.SetBackdropBorderColor then
		self.bar:SetBackdropBorderColor(r, g, b, 0.72)
	end
	self.pill:SetWidth(math.max(36, self.pillText:GetStringWidth() or 70))
end

function InputBar:CreateAutoCompleteFrame()
	if self.autoCompleteFrame or not self.bar then
		return
	end
	local ac = CreateFrame("Frame", "OysterChattingAutoCompleteFrame", self.bar, "BackdropTemplate")
	ac:SetSize(290, 40)
	ac:SetPoint("BOTTOMLEFT", self.bar, "TOPLEFT", 0, 4)
	if ac.SetFrameStrata then
		ac:SetFrameStrata("DIALOG")
	end
	if ac.SetClampedToScreen then
		ac:SetClampedToScreen(true)
	end
	if ns.UI and ns.UI.ApplyClassicBackdrop then
		ns.UI.ApplyClassicBackdrop(ac, 0.95)
	elseif ac.SetBackdrop then
		ac:SetBackdrop({
			bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true,
			tileSize = 16,
			edgeSize = 14,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		ac:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
		ac:SetBackdropBorderColor(0.78, 0.65, 0.32, 0.95)
	end

	for i = 1, MAX_AUTOCOMPLETE_ROWS do
		local row = CreateFrame("Button", nil, ac)
		row:SetHeight(AUTOCOMPLETE_ROW_HEIGHT)
		row:SetPoint("TOPLEFT", ac, "TOPLEFT", 6, -(6 + (i - 1) * AUTOCOMPLETE_ROW_HEIGHT))
		row:SetPoint("TOPRIGHT", ac, "TOPRIGHT", -6, -(6 + (i - 1) * AUTOCOMPLETE_ROW_HEIGHT))

		local bg = row:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(0.78, 0.65, 0.32, 0)
		row.bg = bg

		local tag = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		tag:SetPoint("RIGHT", row, "RIGHT", -4, 0)
		tag:SetJustifyH("RIGHT")
		tag:SetTextColor(0.62, 0.62, 0.68)
		row.tag = tag

		local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		label:SetPoint("LEFT", row, "LEFT", 6, 0)
		label:SetPoint("RIGHT", tag, "LEFT", -6, 0)
		label:SetJustifyH("LEFT")
		if label.SetWordWrap then
			label:SetWordWrap(false)
		end
		row.label = label

		row:SetScript("OnEnter", function(r)
			if r.index then
				self.autoCompleteIndex = r.index
				self:RefreshAutoCompleteHighlight()
			end
		end)
		row:SetScript("OnMouseDown", function(r)
			if r.candidate then
				self:CommitAutoCompleteCandidate(r.candidate)
			end
		end)

		row:Hide()
		self.autoCompleteRows[i] = row
	end

	local hint = ac:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	hint:SetPoint("BOTTOMLEFT", ac, "BOTTOMLEFT", 8, 5)
	hint:SetPoint("BOTTOMRIGHT", ac, "BOTTOMRIGHT", -8, 5)
	hint:SetJustifyH("LEFT")
	hint:SetText("Tab: cycle | Enter/Click: select | Esc: close")
	hint:SetTextColor(0.58, 0.58, 0.64)
	ac.hint = hint

	ac:Hide()
	self.autoCompleteFrame = ac
end

function InputBar:RefreshAutoCompleteHighlight()
	for i = 1, #self.autoCompleteRows do
		local row = self.autoCompleteRows[i]
		if row and row.bg then
			if i == self.autoCompleteIndex and row:IsShown() then
				row.bg:SetColorTexture(0.78, 0.65, 0.32, 0.28)
			else
				row.bg:SetColorTexture(0.78, 0.65, 0.32, 0)
			end
		end
	end
end

function InputBar:ShowAutoComplete(matches)
	if not self.autoCompleteFrame or type(matches) ~= "table" or #matches == 0 then
		self:HideAutoComplete()
		return
	end
	self.autoCompleteMatches = matches
	self.autoCompleteIndex = 1
	self.autoCompleteVisible = true

	local count = math.min(#matches, MAX_AUTOCOMPLETE_ROWS)
	for i = 1, MAX_AUTOCOMPLETE_ROWS do
		local row = self.autoCompleteRows[i]
		local cand = matches[i]
		if row and cand and i <= count then
			row.index = i
			row.candidate = cand
			local display = cand.displayName or cand.name or ""
			row.label:SetText(display)

			local r, g, b = 0.94, 0.94, 0.96
			if cand.chatType == "BN_WHISPER" then
				r, g, b = 0.0, 0.80, 1.0
			elseif cand.classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cand.classFile] then
				local cc = RAID_CLASS_COLORS[cand.classFile]
				r, g, b = cc.r, cc.g, cc.b
			end
			if not cand.online then
				r, g, b = r * 0.58, g * 0.58, b * 0.58
			end
			row.label:SetTextColor(r, g, b)

			local sub = cand.subText or cand.source or ""
			if not cand.online and sub ~= "" then
				sub = sub .. " (Off)"
			end
			row.tag:SetText(sub)
			row:Show()
		elseif row then
			row.candidate = nil
			row:Hide()
		end
	end

	self.autoCompleteFrame:SetHeight(12 + count * AUTOCOMPLETE_ROW_HEIGHT + 18)
	self.autoCompleteFrame:Show()
	self:RefreshAutoCompleteHighlight()
end

function InputBar:HideAutoComplete()
	self.autoCompleteVisible = false
	self.autoCompleteMatches = {}
	self.autoCompleteIndex = 1
	if self.autoCompleteFrame then
		self.autoCompleteFrame:Hide()
	end
end

function InputBar:CommitAutoCompleteCandidate(candidate)
	if not candidate then
		return
	end
	if candidate.chatType == "BN_WHISPER" and candidate.bnetID ~= nil then
		local display = candidate.displayName or candidate.name or tostring(candidate.bnetID)
		self.target = {
			chatType = "BN_WHISPER",
			bnetID = candidate.bnetID,
			target = display,
			label = display .. " (BN)",
		}
	else
		local targetName = candidate.name or candidate.displayName
		self.target = {
			chatType = "WHISPER",
			target = targetName,
			bnetID = nil,
			label = targetName,
		}
	end
	self:UpdatePill()
	self:HideAutoComplete()
	if self.editBox then
		self.editBox:SetText("")
		if self.editBox.SetCursorPosition then
			self.editBox:SetCursorPosition(0)
		end
		self.editBox:SetFocus()
	end
end

function InputBar:UpdateAutoComplete(text)
	local acMod = (ns and ns.AutoComplete) or (self.addon and self.addon.AutoComplete)
	if not acMod or not acMod.ExtractWhisperQuery or not acMod.FilterCandidates then
		self:HideAutoComplete()
		return
	end
	local isSecretFn = self.addon and self.addon.IsSecret or nil
	local wq = acMod.ExtractWhisperQuery(text, isSecretFn)
	if not wq then
		self:HideAutoComplete()
		return
	end
	local candidates = self.addon and self.addon.GetWhisperCandidates and self.addon:GetWhisperCandidates() or {}
	local matches = acMod.FilterCandidates(candidates, wq.query, { maxResults = MAX_AUTOCOMPLETE_ROWS }, isSecretFn)
	if #matches > 0 then
		self:ShowAutoComplete(matches)
	else
		self:HideAutoComplete()
	end
end

function InputBar:OnCombatStart()
	self.inCombat = true
	self.allowNativeChatOnce = false
	self:HideAutoComplete()
	if self.editBox then
		self.editBox:ClearFocus()
		self.editBox:EnableMouse(false)
	end
	self:UpdatePill()
end

function InputBar:OnCombatEnd()
	self.inCombat = false
	if self.editBox then
		self.editBox:EnableMouse(true)
	end
	self:UpdatePill()
end

function InputBar:Focus(prefillText)
	if self.inCombat or (InCombatLockdown and InCombatLockdown()) then
		return
	end
	if self.editBox then
		if not (self.addon and self.addon.IsSecret and self.addon.IsSecret(prefillText))
			and type(prefillText) == "string" and prefillText ~= ""
		then
			self.editBox:SetText(prefillText)
			if self.editBox.SetCursorPosition then
				self.editBox:SetCursorPosition(#prefillText)
			end
		end
		self.editBox:SetFocus()
	end
end
