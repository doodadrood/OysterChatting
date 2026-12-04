local addonName, ns = ...
ns = ns or {}
ns.UI = ns.UI or {}

local InputBar = {}
ns.UI.InputBar = InputBar

local MAX_AUTOCOMPLETE_ROWS = 8
local AUTOCOMPLETE_ROW_HEIGHT = 20
local MAX_CHAT_LETTERS = 255

local TARGET_COLORS = {
	GUILD = { 0.25, 1.0, 0.25 },
	OFFICER = { 0.25, 0.75, 0.25 },
	PARTY = { 0.67, 0.67, 1.0 },
	RAID = { 1.0, 0.50, 0.0 },
	RAID_WARNING = { 1.0, 0.28, 0.0 },
	INSTANCE_CHAT = { 1.0, 0.50, 0.0 },
	SAY = { 1.0, 1.0, 1.0 },
	YELL = { 1.0, 0.25, 0.25 },
	EMOTE = { 1.0, 0.50, 0.25 },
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

local function resolveSlashCommand(text)
	if type(text) ~= "string" then
		return "BLIZZARD_NATIVE", nil, nil, ""
	end
	local cmdRaw, args = string.match(text, "^(/[^%s]+)%s*(.-)$")
	if not cmdRaw then
		return "BLIZZARD_NATIVE", nil, nil, ""
	end
	local cmdUpper = string.upper(cmdRaw)

	if hash_SecureCmdList and hash_SecureCmdList[cmdUpper] then
		return "PROTECTED", nil, cmdRaw, args
	end
	if (cmdUpper == "/RELOAD" or cmdUpper == "/RL") and type(ReloadUI) == "function" then
		return "SAFE", ReloadUI, cmdRaw, args
	end
	if hash_SlashCmdList and type(hash_SlashCmdList[cmdUpper]) == "function" then
		return "SAFE", hash_SlashCmdList[cmdUpper], cmdRaw, args
	end
	if SlashCmdList and _G then
		for key, handler in pairs(SlashCmdList) do
			if type(key) == "string" and type(handler) == "function" then
				local idx = 1
				while true do
					local alias = _G["SLASH_" .. key .. idx]
					if type(alias) ~= "string" then
						break
					end
					if string.upper(alias) == cmdUpper then
						return "SAFE", handler, cmdRaw, args
					end
					idx = idx + 1
				end
			end
		end
	end
	if hash_EmoteTokenList and type(hash_EmoteTokenList[cmdUpper]) == "string" and type(DoEmote) == "function" then
		local emoteToken = hash_EmoteTokenList[cmdUpper]
		return "SAFE", function(emoteArgs)
			DoEmote(emoteToken, (emoteArgs ~= "" and emoteArgs) or nil)
		end, cmdRaw, args
	end
	return "BLIZZARD_NATIVE", nil, cmdRaw, args
end

function InputBar:Create(parent, addon)
	self.addon = addon
	self.parent = parent
	self.inCombat = InCombatLockdown and InCombatLockdown() or false
	self.isFocused = false
	self.currentViewId = "HOME"
	self.allowNativeChatOnce = false
	self.executingSilentSlash = false
	self.pendingCombatSlash = nil
	self.redirectPending = false
	self.updatingNativeAlpha = false
	self.lastLinkInsertTime = nil
	self.lastLinkInsertText = nil
	self.pendingBNetTellTarget = nil
	self.pendingBNetTellTime = nil
	self.pendingWhisperTellTarget = nil
	self.pendingWhisperTellTime = nil
	self.autoCompleteMatches = {}
	self.autoCompleteIndex = 1
	self.autoCompleteVisible = false
	self.autoCompleteRows = {}
	self.targetDropdownVisible = false
	self.targetDropdownRows = {}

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

	local focusOutline = CreateFrame("Frame", nil, bar)
	focusOutline:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 1)
	focusOutline:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1)
	if focusOutline.SetFrameLevel and bar.GetFrameLevel then
		focusOutline:SetFrameLevel((bar:GetFrameLevel() or 1) + 2)
	end
	local function makeEdge(isHorizontal, pointA, relA, pointB, relB)
		local edge = focusOutline:CreateTexture(nil, "OVERLAY")
		if isHorizontal and edge.SetHeight then
			edge:SetHeight(2)
		elseif not isHorizontal and edge.SetWidth then
			edge:SetWidth(2)
		end
		if edge.SetPoint then
			edge:SetPoint(pointA, focusOutline, relA, 0, 0)
			edge:SetPoint(pointB, focusOutline, relB, 0, 0)
		end
		return edge
	end

	focusOutline.edges = {
		makeEdge(true, "TOPLEFT", "TOPLEFT", "TOPRIGHT", "TOPRIGHT"),
		makeEdge(true, "BOTTOMLEFT", "BOTTOMLEFT", "BOTTOMRIGHT", "BOTTOMRIGHT"),
		makeEdge(false, "TOPLEFT", "TOPLEFT", "BOTTOMLEFT", "BOTTOMLEFT"),
		makeEdge(false, "TOPRIGHT", "TOPRIGHT", "BOTTOMRIGHT", "BOTTOMRIGHT"),
	}
	if focusOutline.CreateAnimationGroup then
		local pulseAnim = focusOutline:CreateAnimationGroup()
		pulseAnim:SetLooping("BOUNCE")
		local alphaAnim = pulseAnim:CreateAnimation("Alpha")
		alphaAnim:SetFromAlpha(0.55)
		alphaAnim:SetToAlpha(1.0)
		alphaAnim:SetDuration(0.55)
		alphaAnim:SetSmoothing("IN_OUT")
		focusOutline.pulseAnim = pulseAnim
	end
	focusOutline:Hide()
	self.focusOutline = focusOutline

	local typingBadge = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	typingBadge:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
	typingBadge:SetJustifyH("RIGHT")
	if typingBadge.Hide then
		typingBadge:Hide()
	end
	self.typingBadge = typingBadge

	local pill = CreateFrame("Button", nil, bar)
	pill:SetHeight(20)
	pill:SetPoint("LEFT", bar, "LEFT", 6, 0)
	if pill.EnableMouse then
		pill:EnableMouse(true)
	end
	if pill.RegisterForClicks then
		pill:RegisterForClicks("LeftButtonUp")
	end
	if pill.CreateTexture then
		local pillHl = pill:CreateTexture(nil, "HIGHLIGHT")
		if pillHl then
			pillHl:SetAllPoints()
			pillHl:SetColorTexture(0.78, 0.65, 0.32, 0.16)
		end
	end
	pill:SetScript("OnClick", function()
		self:ToggleTargetDropdown()
	end)
	pill:SetScript("OnEnter", function(btn)
		local targets = addon and addon.GetSendTargetsForView and addon:GetSendTargetsForView(self.currentViewId)
		if type(targets) == "table" and #targets >= 2 and GameTooltip and GameTooltip.SetOwner then
			GameTooltip:SetOwner(btn, "ANCHOR_TOPLEFT")
			GameTooltip:AddLine("Switch Chat Channel", 1, 0.84, 0.35)
			GameTooltip:AddLine("Click to choose which channel to type into", 0.78, 0.86, 0.96, true)
			GameTooltip:Show()
		end
	end)
	pill:SetScript("OnLeave", function()
		if GameTooltip and GameTooltip.Hide then
			GameTooltip:Hide()
		end
	end)
	self.pill = pill

	local pillText = pill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	pillText:SetPoint("LEFT", pill, "LEFT", 0, 0)
	pillText:SetJustifyH("LEFT")
	self.pillText = pillText

	local editBox = CreateFrame("EditBox", "OysterChatInputBox", bar)
	editBox:SetAutoFocus(false)
	if editBox.ClearFocus then
		editBox:ClearFocus()
	end
	editBox:SetFontObject(ChatFontNormal)
	editBox:SetHistoryLines(32)
	editBox:SetMaxLetters(MAX_CHAT_LETTERS)
	if editBox.SetCountInvisibleLetters then
		editBox:SetCountInvisibleLetters(false)
	end
	editBox:SetAltArrowKeyMode(false)
	editBox:SetPoint("LEFT", pillText, "RIGHT", 6, 0)
	editBox:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
	editBox:SetHeight(20)
	self.editBox = editBox

	local function buildParserContext(text)
		local replyCtx = addon and addon.GetLastReply and addon:GetLastReply() or nil
		local candidates = nil
		if type(text) == "string" and string.sub(text, 1, 1) == "/" and addon and addon.GetWhisperCandidates then
			candidates = addon:GetWhisperCandidates()
		end
		local resolveChannelFn = nil
		if addon and addon.ResolveChannelNumber then
			resolveChannelFn = function(num)
				return addon:ResolveChannelNumber(num)
			end
		end
		return {
			lastReply = replyCtx,
			candidates = candidates,
			resolveChannel = resolveChannelFn,
		}
	end

	editBox:SetScript("OnTextChanged", function(box, userInput)
		self:UpdateTypingBadge()
		if not userInput then
			return
		end
		self.pendingCombatSlash = nil
		local text = box:GetText()
		if addon and addon.IsSecret and addon.IsSecret(text) then
			return
		end
		if type(text) ~= "string" then
			return
		end
		if addon and addon.slashParser then
			local parsed = addon.slashParser:Parse(text, buildParserContext(text))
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
		if not self.autoCompleteVisible or #self.autoCompleteMatches == 0 then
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
		if not self.autoCompleteVisible or #self.autoCompleteMatches == 0 then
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
		self:HideTargetDropdown()
		if IsControlKeyDown and IsControlKeyDown() then
			self:HideAutoComplete()
			self.pendingCombatSlash = nil
			local cur = box:GetText()
			if addon and addon.IsSecret and addon.IsSecret(cur) or type(cur) ~= "string" then
				cur = ""
			end
			box:SetText("")
			self:OpenNativeChat(cur)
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
			self.pendingCombatSlash = nil
			box:SetText("")
			box:ClearFocus()
			return
		end

		-- Forward non-overridden Blizzard/addon slash commands (/reload, /who, /oyster, /shf)
		if string.sub(text, 1, 1) == "/" then
			-- Handle target/view-switching slash commands entered without trailing space (works in and out of combat)
			if addon and addon.slashParser then
				local parsed = addon.slashParser:Parse(text .. " ", buildParserContext(text .. " "))
				if parsed and (parsed.remainder or "") == "" then
					if parsed.isReply and not parsed.target and not parsed.bnetID then
						box:SetText("")
						box:ClearFocus()
						return
					end
					self:HideAutoComplete()
					self:ApplyParsedTarget(parsed)
					box:SetText("")
					if parsed.isViewOnly then
						box:ClearFocus()
					elseif box.SetCursorPosition then
						box:SetCursorPosition(0)
					end
					return
				end
			end
			if self.inCombat or (InCombatLockdown and InCombatLockdown()) then
				local kind, handler, cmdRaw, args = resolveSlashCommand(text)
				if kind == "SAFE" and type(handler) == "function" then
					if self.pendingCombatSlash ~= text then
						self.pendingCombatSlash = text
						if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
							DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00[OysterChat]|r You're in combat - are you sure you want to run \"" .. text .. "\"? Press Enter again to proceed (Esc to cancel).")
						end
						if box.SetCursorPosition then
							box:SetCursorPosition(#text)
						end
						return
					end
					self.pendingCombatSlash = nil
					box:AddHistoryLine(text)
					box:SetText("")
					box:ClearFocus()
					self.executingSilentSlash = true
					pcall(handler, args or "", ChatFrame1EditBox)
					self.executingSilentSlash = false
					return
				end

				self.pendingCombatSlash = nil
				if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
					DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00[OysterChat]|r Hold Ctrl+Enter to open native chat - in combat, Blizzard slash commands like " .. (cmdRaw or text) .. " must be entered into the native chat.")
				end
				if box.SetCursorPosition then
					box:SetCursorPosition(#text)
				end
				return
			end
			self.pendingCombatSlash = nil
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

		self.pendingCombatSlash = nil
		local t = self.target
		if t.chatType == "BN_WHISPER" and t.bnetID then
			if addon and addon.RecordWhisperAttempt then
				addon:RecordWhisperAttempt("BN_WHISPER", t.target, t.bnetID)
			end
			if BNSendWhisper then
				pcall(BNSendWhisper, t.bnetID, text)
			end
		elseif t.chatType == "WHISPER" and t.target then
			if addon and addon.RecordWhisperAttempt then
				addon:RecordWhisperAttempt("WHISPER", t.target, nil)
			end
			pcall(sendChatCompat, text, "WHISPER", t.target)
		else
			pcall(sendChatCompat, text, t.chatType or "SAY", t.target)
		end

		if t.chatType == "EMOTE" then
			if self.currentViewId == "SAY_YELL" then
				self.target = { chatType = "SAY", target = nil, bnetID = nil, label = "Say" }
			else
				local social = self.lastSocialTarget
				if social then
					self.target = {
						chatType = social.chatType,
						target = nil,
						bnetID = nil,
						label = social.label,
					}
				end
			end
			self:UpdatePill()
		end

		box:AddHistoryLine(text)
		box:SetText("")
		box:ClearFocus()
	end)

	editBox:SetScript("OnEscapePressed", function(box)
		self.pendingCombatSlash = nil
		if self.targetDropdownVisible then
			self:HideTargetDropdown()
			return
		end
		if self.autoCompleteVisible then
			self:HideAutoComplete()
			return
		end
		box:SetText("")
		box:ClearFocus()
	end)

	editBox:SetScript("OnEditFocusGained", function()
		self.isFocused = true
		self:UpdatePill()
	end)

	editBox:SetScript("OnEditFocusLost", function()
		self.isFocused = false
		self:UpdatePill()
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

	if not self.linkHookInstalled and hooksecurefunc then
		self.linkHookInstalled = true
		if ChatFrameUtil and type(ChatFrameUtil.InsertLink) == "function" then
			hooksecurefunc(ChatFrameUtil, "InsertLink", function(link)
				self:InsertLink(link)
			end)
		end
		if type(ChatEdit_InsertLink) == "function" then
			hooksecurefunc("ChatEdit_InsertLink", function(link)
				self:InsertLink(link)
			end)
		end
		if type(HandleModifiedItemClick) == "function" then
			hooksecurefunc("HandleModifiedItemClick", function(link)
				if IsModifiedClick and IsModifiedClick("CHATLINK") then
					self:InsertLink(link)
				end
			end)
		end
		if StackSplitFrame and StackSplitFrame.HookScript then
			StackSplitFrame:HookScript("OnShow", function(sf)
				if self.lastLinkInsertTime ~= nil and GetTime and GetTime() == self.lastLinkInsertTime then
					if not (InCombatLockdown and InCombatLockdown()) then
						sf:Hide()
					end
					if self.editBox and self.editBox.SetFocus then
						self.editBox:SetFocus()
					end
				end
			end)
		end
	end

	if not self.tellHookInstalled and hooksecurefunc then
		self.tellHookInstalled = true
		local function recordBNetTell(target)
			if not (addon and addon.IsSecret and addon.IsSecret(target)) and type(target) == "string" and target ~= "" then
				self.pendingBNetTellTarget = target
				self.pendingBNetTellTime = GetTime and GetTime() or 0
				self.pendingWhisperTellTarget = nil
				self.pendingWhisperTellTime = nil
			end
		end
		local function recordWhisperTell(target)
			if not (addon and addon.IsSecret and addon.IsSecret(target)) and type(target) == "string" and target ~= "" then
				self.pendingWhisperTellTarget = target
				self.pendingWhisperTellTime = GetTime and GetTime() or 0
				self.pendingBNetTellTarget = nil
				self.pendingBNetTellTime = nil
			end
		end
		if ChatFrameUtil and type(ChatFrameUtil.SendBNetTell) == "function" then
			hooksecurefunc(ChatFrameUtil, "SendBNetTell", recordBNetTell)
		end
		if type(ChatFrame_SendBNetTell) == "function" then
			hooksecurefunc("ChatFrame_SendBNetTell", recordBNetTell)
		end
		if ChatFrameUtil and type(ChatFrameUtil.SendTell) == "function" then
			hooksecurefunc(ChatFrameUtil, "SendTell", recordWhisperTell)
		end
		if type(ChatFrame_SendTell) == "function" then
			hooksecurefunc("ChatFrame_SendTell", recordWhisperTell)
		end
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
			if self.allowNativeChatOnce then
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
				if self.allowNativeChatOnce then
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

				local safeType = nil
				local safeTarget = nil
				if nativeBox.GetAttribute then
					local attrType = nativeBox:GetAttribute("chatType")
					local tellTarget = nativeBox:GetAttribute("tellTarget")
					safeType = not (addon and addon.IsSecret and addon.IsSecret(attrType)) and attrType or nil
					safeTarget = not (addon and addon.IsSecret and addon.IsSecret(tellTarget)) and tellTarget or nil
				end

				local now = GetTime and GetTime() or 0
				local pendingBN = nil
				if self.pendingBNetTellTarget and (not GetTime or (now - (self.pendingBNetTellTime or 0)) <= 1.0) then
					pendingBN = self.pendingBNetTellTarget
				end
				local pendingW = nil
				if self.pendingWhisperTellTarget and (not GetTime or (now - (self.pendingWhisperTellTime or 0)) <= 1.0) then
					pendingW = self.pendingWhisperTellTarget
				end
				self.pendingBNetTellTarget = nil
				self.pendingBNetTellTime = nil
				self.pendingWhisperTellTarget = nil
				self.pendingWhisperTellTime = nil

				if safeType == "BN_WHISPER" or pendingBN ~= nil then
					local targetToken = (type(safeTarget) == "string" and safeTarget ~= "") and safeTarget or pendingBN
					local resolved = addon and addon.ResolveBNetTarget and addon:ResolveBNetTarget(targetToken) or nil
					if not resolved and targetToken == nil then
						local lastReply = addon and addon.GetLastReply and addon:GetLastReply() or nil
						if type(lastReply) == "table" and lastReply.chatType == "BN_WHISPER" and lastReply.bnetID then
							resolved = {
								bnetID = lastReply.bnetID,
								displayName = lastReply.target or tostring(lastReply.bnetID),
							}
						end
					end
					if resolved and resolved.bnetID ~= nil then
						self:ApplyParsedTarget({
							chatType = "BN_WHISPER",
							channelId = "BN:" .. tostring(resolved.bnetID),
							target = resolved.displayName,
							bnetID = resolved.bnetID,
							label = (resolved.displayName or tostring(resolved.bnetID)) .. " (BN)",
							isReply = false,
						})
					end
				elseif safeType == "WHISPER" or pendingW ~= nil then
					local whisperTarget = (type(safeTarget) == "string" and safeTarget ~= "") and safeTarget or pendingW
					if type(whisperTarget) == "string" and whisperTarget ~= "" then
						self:ApplyParsedTarget({
							chatType = "WHISPER",
							channelId = "WHISPER:" .. whisperTarget,
							target = whisperTarget,
							label = whisperTarget,
							isReply = false,
						})
					end
				end

				if ChatEdit_DeactivateChat then
					pcall(ChatEdit_DeactivateChat, nativeBox)
				elseif nativeBox.Deactivate then
					pcall(nativeBox.Deactivate, nativeBox)
				else
					nativeBox:SetText("")
					nativeBox:ClearFocus()
					nativeBox:Hide()
				end
				if nativeBox.ClearFocus then
					pcall(nativeBox.ClearFocus, nativeBox)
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

	self:ClearFocus()
	if self.inCombat then
		self:OnCombatStart()
	end
	return self
end

function InputBar:InsertLink(link)
	if not self.editBox then
		return false
	end
	if self.addon and self.addon.IsSecret and self.addon.IsSecret(link) then
		return false
	end
	if type(link) ~= "string" or link == "" then
		return false
	end
	local focused = self.isFocused == true
		or (self.editBox.HasFocus and self.editBox:HasFocus() == true)
	if not focused then
		return false
	end
	local now = GetTime and GetTime() or nil
	if now ~= nil and self.lastLinkInsertTime == now and self.lastLinkInsertText == link then
		return false
	end
	self.lastLinkInsertTime = now
	self.lastLinkInsertText = link
	if self.editBox.Insert then
		self.editBox:Insert(link)
	end
	self:UpdateTypingBadge()
	return true
end

function InputBar:IsNativeChatAllowed()
	if self.allowNativeChatOnce then
		return true
	end
	local mainVisible = self.addon and self.addon.mainFrame and self.addon.mainFrame.IsShown and self.addon.mainFrame:IsShown()
	if not mainVisible then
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
	self.pendingCombatSlash = nil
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
	if type(self.currentViewId) == "string" and string.sub(self.currentViewId, 1, 6) == "GROUP:" then
		self.lastGroupTargets = self.lastGroupTargets or {}
		self.lastGroupTargets[self.currentViewId] = {
			chatType = self.target.chatType,
			target = self.target.target,
			bnetID = self.target.bnetID,
			label = self.target.label,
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
	self.pendingCombatSlash = nil
	if parsed.isViewOnly then
		if self.addon and self.addon.OnSlashTargetApplied then
			self.addon:OnSlashTargetApplied(parsed)
		end
		self:UpdatePill()
		return
	end
	self.target = {
		chatType = parsed.chatType,
		target = parsed.target,
		bnetID = parsed.bnetID,
		label = parsed.label or parsed.chatType,
	}
	if parsed.chatType == "GUILD" or parsed.chatType == "OFFICER" or parsed.chatType == "PARTY" or parsed.chatType == "RAID"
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
	self:HideTargetDropdown()
	self.pendingCombatSlash = nil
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

	local t = self.target
	local inWorldDrawer = self.addon and self.addon.worldDrawerOpen == true
	local basePrefix
	if inWorldDrawer or t.chatType == "WHISPER" or t.chatType == "BN_WHISPER" then
		basePrefix = t.label or t.chatType or "Say"
	elseif self.currentViewId == "HOME" then
		basePrefix = "Home -> " .. (t.label or "Say")
	elseif type(self.currentViewId) == "string" and string.sub(self.currentViewId, 1, 6) == "GROUP:" then
		local grp = self.addon and self.addon.GetCustomGroup and self.addon:GetCustomGroup(self.currentViewId) or nil
		local grpName = (grp and grp.name) or "Group"
		basePrefix = grpName .. " -> " .. (t.label or "Say")
	else
		basePrefix = t.label or t.chatType or "Say"
	end

	local targetOffline = false
	if (t.chatType == "WHISPER" or t.chatType == "BN_WHISPER") and self.addon and self.addon.IsPlayerKnownOffline then
		targetOffline = self.addon:IsPlayerKnownOffline(t.target, t.chatType == "BN_WHISPER", t.bnetID) == true
	end
	if targetOffline then
		basePrefix = basePrefix .. " (Offline)"
	end

	if self.inCombat then
		self.pillText:SetText("[Combat -> " .. basePrefix .. "] >")
	else
		self.pillText:SetText("[" .. basePrefix .. "] >")
	end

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
	if targetOffline and not self.inCombat then
		r, g, b = r * 0.72, g * 0.65, b * 0.72
	end

	local focused = self.isFocused == true
		or (self.editBox and self.editBox.HasFocus and self.editBox:HasFocus() == true)

	self.lastChannelColor = { r, g, b }
	if self.inCombat then
		local cr, cg, cb = 0.92, 0.36, 0.30
		if focused then
			cr, cg, cb = 1.0, 0.38, 0.32
		end
		self.pillText:SetTextColor(cr, cg, cb)
		if self.editBox and self.editBox.SetTextColor then
			self.editBox:SetTextColor(cr, cg, cb)
		end
		if self.bar and self.bar.SetBackdropColor then
			if focused then
				self.bar:SetBackdropColor(0.18, 0.03, 0.03, 0.98)
			else
				self.bar:SetBackdropColor(0.10, 0.03, 0.03, 0.92)
			end
		end
		if self.bar and self.bar.SetBackdropBorderColor then
			if focused then
				self.bar:SetBackdropBorderColor(1.0, 0.25, 0.20, 0.95)
			else
				self.bar:SetBackdropBorderColor(0.65, 0.22, 0.18, 0.72)
			end
		end
		if self.focusOutline then
			if self.focusOutline.edges then
				for _, edge in ipairs(self.focusOutline.edges) do
					edge:SetColorTexture(1.0, 0.22, 0.18, 1.0)
				end
			end
			if focused then
				if self.focusOutline.Show then
					self.focusOutline:Show()
				end
				if self.focusOutline.pulseAnim and self.focusOutline.pulseAnim.IsPlaying and not self.focusOutline.pulseAnim:IsPlaying() then
					self.focusOutline.pulseAnim:Play()
				end
			else
				if self.focusOutline.pulseAnim and self.focusOutline.pulseAnim.IsPlaying and self.focusOutline.pulseAnim:IsPlaying() then
					self.focusOutline.pulseAnim:Stop()
				end
				if self.focusOutline.Hide then
					self.focusOutline:Hide()
				end
			end
		end
	else
		self.pillText:SetTextColor(r, g, b)
		if self.editBox and self.editBox.SetTextColor then
			self.editBox:SetTextColor(r, g, b)
		end
		if self.bar and self.bar.SetBackdropColor then
			if focused then
				self.bar:SetBackdropColor(0.04 + r * 0.07, 0.04 + g * 0.07, 0.05 + b * 0.07, 0.98)
			else
				self.bar:SetBackdropColor(0.03, 0.03, 0.05, 0.90)
			end
		end
		if self.bar and self.bar.SetBackdropBorderColor then
			self.bar:SetBackdropBorderColor(r, g, b, focused and 0.95 or 0.48)
		end
		if self.focusOutline then
			if self.focusOutline.pulseAnim and self.focusOutline.pulseAnim.IsPlaying and self.focusOutline.pulseAnim:IsPlaying() then
				self.focusOutline.pulseAnim:Stop()
			end
			if self.focusOutline.SetAlpha then
				self.focusOutline:SetAlpha(1.0)
			end
			if self.focusOutline.edges then
				for _, edge in ipairs(self.focusOutline.edges) do
					edge:SetColorTexture(r, g, b, 0.95)
				end
			end
			if focused then
				if self.focusOutline.Show then
					self.focusOutline:Show()
				end
			elseif self.focusOutline.Hide then
				self.focusOutline:Hide()
			end
		end
	end

	local badgeShown = self:UpdateTypingBadge(r, g, b)

	if self.editBox and self.editBox.ClearAllPoints and self.editBox.SetPoint and self.bar then
		self.editBox:ClearAllPoints()
		self.editBox:SetPoint("LEFT", self.pillText, "RIGHT", 6, 0)
		if badgeShown and self.typingBadge then
			self.editBox:SetPoint("RIGHT", self.typingBadge, "LEFT", -6, 0)
		else
			self.editBox:SetPoint("RIGHT", self.bar, "RIGHT", -6, 0)
		end
	end

	self.pill:SetWidth(math.max(36, self.pillText:GetStringWidth() or 70))
end

function InputBar:UpdateTypingBadge(r, g, b)
	if not self.typingBadge then
		return false
	end
	local focused = self.isFocused == true
		or (self.editBox and self.editBox.HasFocus and self.editBox:HasFocus() == true)
	if not focused then
		if self.typingBadge.Hide then
			self.typingBadge:Hide()
		end
		return false
	end

	local rawText = self.editBox and self.editBox.GetText and self.editBox:GetText() or ""
	local isSecret = self.addon and self.addon.IsSecret and self.addon.IsSecret(rawText)
	local count = (not isSecret and type(rawText) == "string") and #rawText or 0
	self.typingBadge:SetText("[ " .. tostring(count) .. " / " .. tostring(MAX_CHAT_LETTERS) .. " ]")

	if self.inCombat or count >= 250 then
		self.typingBadge:SetTextColor(1.0, 0.34, 0.28)
	elseif count >= 220 then
		self.typingBadge:SetTextColor(1.0, 0.78, 0.25)
	else
		local base = self.lastChannelColor
		local cr = r or (base and base[1]) or 1.0
		local cg = g or (base and base[2]) or 1.0
		local cb = b or (base and base[3]) or 1.0
		self.typingBadge:SetTextColor(cr, cg, cb)
	end

	if self.typingBadge.Show then
		self.typingBadge:Show()
	end
	return true
end

function InputBar:CreateAutoCompleteFrame()
	if self.autoCompleteFrame or not self.bar then
		return
	end
	local ac = CreateFrame("Frame", "OysterChatAutoCompleteFrame", self.bar, "BackdropTemplate")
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
	self:HideTargetDropdown()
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

function InputBar:EnsureTargetDropdown()
	if self.targetDropdown then
		return self.targetDropdown
	end
	local catcherParent = UIParent or self.bar
	local catcher = CreateFrame("Button", nil, catcherParent)
	catcher:SetAllPoints()
	if catcher.SetFrameStrata then
		catcher:SetFrameStrata("DIALOG")
	end
	if catcher.SetFrameLevel then
		catcher:SetFrameLevel(90)
	end
	if catcher.EnableMouse then
		catcher:EnableMouse(true)
	end
	if catcher.RegisterForClicks then
		catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	end
	catcher:Hide()
	catcher:SetScript("OnClick", function()
		self:HideTargetDropdown()
	end)
	self.targetDropdownCatcher = catcher

	local dd = CreateFrame("Frame", "OysterChatTargetDropdown", catcherParent, "BackdropTemplate")
	dd:SetSize(180, 40)
	dd:SetPoint("BOTTOMLEFT", self.bar, "TOPLEFT", 0, 4)
	if dd.SetFrameStrata then
		dd:SetFrameStrata("DIALOG")
	end
	if dd.SetFrameLevel then
		dd:SetFrameLevel(100)
	end
	if dd.SetClampedToScreen then
		dd:SetClampedToScreen(true)
	end
	if dd.EnableMouse then
		dd:EnableMouse(true)
	end
	if ns.UI and ns.UI.ApplyClassicBackdrop then
		ns.UI.ApplyClassicBackdrop(dd, 0.96, 0.95)
	elseif dd.SetBackdrop then
		dd:SetBackdrop({
			bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true,
			tileSize = 16,
			edgeSize = 14,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		dd:SetBackdropColor(0.05, 0.05, 0.07, 0.96)
		dd:SetBackdropBorderColor(0.78, 0.65, 0.32, 0.95)
	end

	if UISpecialFrames then
		table.insert(UISpecialFrames, "OysterChatTargetDropdown")
	end

	dd:SetScript("OnHide", function()
		self.targetDropdownVisible = false
		if self.targetDropdownCatcher and self.targetDropdownCatcher.Hide then
			self.targetDropdownCatcher:Hide()
		end
	end)

	dd:Hide()
	self.targetDropdown = dd
	return dd
end

function InputBar:HideTargetDropdown()
	self.targetDropdownVisible = false
	if self.targetDropdown and self.targetDropdown.Hide then
		self.targetDropdown:Hide()
	end
	if self.targetDropdownCatcher and self.targetDropdownCatcher.Hide then
		self.targetDropdownCatcher:Hide()
	end
end

function InputBar:ToggleTargetDropdown()
	if self.targetDropdownVisible then
		self:HideTargetDropdown()
		return
	end
	local targets = self.addon and self.addon.GetSendTargetsForView and self.addon:GetSendTargetsForView(self.currentViewId)
	if type(targets) ~= "table" or #targets < 2 then
		if self.editBox and self.editBox.SetFocus then
			self.editBox:SetFocus()
		end
		return
	end

	self:HideAutoComplete()
	local dd = self:EnsureTargetDropdown()
	for _, row in ipairs(self.targetDropdownRows) do
		row:Hide()
	end

	local cur = self.target or {}
	local maxWidth = 140
	local rowHeight = 20
	for i, opt in ipairs(targets) do
		local row = self.targetDropdownRows[i]
		if not row then
			row = CreateFrame("Button", nil, dd)
			row:SetHeight(rowHeight)
			if row.RegisterForClicks then
				row:RegisterForClicks("LeftButtonUp")
			end

			local bg = row:CreateTexture(nil, "BACKGROUND")
			bg:SetAllPoints()
			bg:SetColorTexture(0.78, 0.65, 0.32, 0)
			row.bg = bg

			local hl = row:CreateTexture(nil, "HIGHLIGHT")
			hl:SetAllPoints()
			hl:SetColorTexture(0.78, 0.65, 0.32, 0.22)
			row.hl = hl

			local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			label:SetPoint("LEFT", row, "LEFT", 6, 0)
			label:SetPoint("RIGHT", row, "RIGHT", -6, 0)
			label:SetJustifyH("LEFT")
			if label.SetWordWrap then
				label:SetWordWrap(false)
			end
			row.label = label

			row:SetScript("OnClick", function(b)
				if b.targetOpt then
					local chosen = b.targetOpt
					self:HideTargetDropdown()
					self:SetTarget(chosen.chatType, chosen.target, chosen.bnetID, chosen.label, true)
				end
			end)
			self.targetDropdownRows[i] = row
		end

		row.targetOpt = opt
		local isActive = (opt.chatType == cur.chatType) and (opt.chatType ~= "CHANNEL" or opt.target == cur.target)
		local displayText = (isActive and "> " or "  ") .. (opt.label or opt.chatType)
		row.label:SetText(displayText)

		local r, g, b
		if ChatTypeInfo then
			local info = nil
			if opt.chatType == "CHANNEL" and type(opt.target) == "number" then
				info = ChatTypeInfo["CHANNEL" .. tostring(opt.target)]
			elseif type(opt.chatType) == "string" then
				info = ChatTypeInfo[opt.chatType]
			end
			if info and type(info.r) == "number" and type(info.g) == "number" and type(info.b) == "number" then
				r, g, b = info.r, info.g, info.b
			end
		end
		if not r then
			local c = TARGET_COLORS[opt.chatType] or TARGET_COLORS.SAY
			r, g, b = c[1], c[2], c[3]
		end
		row.label:SetTextColor(r, g, b)
		row.bg:SetColorTexture(0.78, 0.65, 0.32, isActive and 0.22 or 0)

		local sw = (row.label.GetStringWidth and row.label:GetStringWidth()) or (#displayText * 6)
		if sw + 24 > maxWidth then
			maxWidth = math.min(280, sw + 24)
		end

		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", dd, "TOPLEFT", 6, -(6 + (i - 1) * rowHeight))
		row:SetPoint("TOPRIGHT", dd, "TOPRIGHT", -6, -(6 + (i - 1) * rowHeight))
		row:Show()
	end

	dd:SetSize(maxWidth, 12 + #targets * rowHeight)
	dd:ClearAllPoints()
	dd:SetPoint("BOTTOMLEFT", self.bar, "TOPLEFT", 0, 4)
	if self.targetDropdownCatcher and self.targetDropdownCatcher.Show then
		self.targetDropdownCatcher:Show()
	end
	dd:Show()
	self.targetDropdownVisible = true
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
	if self.addon and self.addon.OnSlashTargetApplied then
		local chanId = (self.target.chatType == "BN_WHISPER")
			and ("BN:" .. tostring(self.target.bnetID))
			or ("WHISPER:" .. tostring(self.target.target))
		self.addon:OnSlashTargetApplied({
			chatType = self.target.chatType,
			channelId = chanId,
			target = self.target.target,
			bnetID = self.target.bnetID,
			label = self.target.label,
		})
	end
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
		self.editBox:EnableMouse(true)
	end
	self.isFocused = false
	self:UpdatePill()
end

function InputBar:OnCombatEnd()
	self.inCombat = false
	self.pendingCombatSlash = nil
	if self.editBox then
		self.editBox:EnableMouse(true)
	end
	self:UpdatePill()
end

function InputBar:ClearFocus()
	self.isFocused = false
	self.pendingCombatSlash = nil
	self:HideAutoComplete()
	if self.editBox and self.editBox.ClearFocus then
		self.editBox:ClearFocus()
	end
	self:UpdatePill()
end

function InputBar:Focus(prefillText)
	if self.editBox then
		if not (self.addon and self.addon.IsSecret and self.addon.IsSecret(prefillText))
			and type(prefillText) == "string" and prefillText ~= ""
		then
			self.editBox:SetText(prefillText)
			if self.editBox.SetCursorPosition then
				self.editBox:SetCursorPosition(#prefillText)
			end
		elseif self.editBox.GetText and self.editBox.SetCursorPosition then
			local existing = self.editBox:GetText()
			if not (self.addon and self.addon.IsSecret and self.addon.IsSecret(existing)) and type(existing) == "string" then
				self.editBox:SetCursorPosition(#existing)
			end
		end
		self.editBox:SetFocus()
	end
end
