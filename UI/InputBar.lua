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
	REPLY = { 1.0, 0.50, 1.0 },
	BN_WHISPER = { 0.0, 0.80, 1.0 },
	CHANNEL = { 1.0, 0.75, 0.75 },
}

local LANGUAGE_SUPPORTED_CHAT_TYPES = {
	SAY = true,
	YELL = true,
}

local function sendChatCompat(msg, chatType, target, languageID)
	if C_ChatInfo and C_ChatInfo.SendChatMessage then
		C_ChatInfo.SendChatMessage(msg, chatType, languageID, target)
	elseif SendChatMessage then
		SendChatMessage(msg, chatType, languageID, target)
	end
end

local function collectNativeBorderRegions(nativeBox)
	local regions = {}
	local seen = {}
	local function add(r)
		if r and not seen[r] and r.SetAlpha then
			seen[r] = true
			table.insert(regions, r)
		end
	end
	local globalSuffixes = { "Left", "Mid", "Right", "FocusLeft", "FocusMid", "FocusRight" }
	local boxName = nativeBox and nativeBox.GetName and nativeBox:GetName()
	if _G and type(boxName) == "string" and boxName ~= "" then
		for _, suffix in ipairs(globalSuffixes) do
			add(_G[boxName .. suffix])
		end
	elseif _G then
		for _, suffix in ipairs(globalSuffixes) do
			add(_G["ChatFrame1EditBox" .. suffix])
		end
	end
	if type(nativeBox) == "table" then
		for _, field in ipairs({ "left", "mid", "right", "focusLeft", "focusMid", "focusRight" }) do
			add(nativeBox[field])
		end
	end
	return regions
end

local function getNativeSlashPrefix(target)
	if type(target) ~= "table" then
		return ""
	end
	local chatType = target.chatType
	if chatType == "GUILD" then
		return "/g "
	elseif chatType == "OFFICER" then
		return "/o "
	elseif chatType == "PARTY" then
		return "/p "
	elseif chatType == "RAID" then
		return "/ra "
	elseif chatType == "RAID_WARNING" then
		return "/rw "
	elseif chatType == "INSTANCE_CHAT" then
		return "/i "
	elseif chatType == "SAY" then
		return "/s "
	elseif chatType == "YELL" then
		return "/y "
	elseif chatType == "EMOTE" then
		return "/e "
	elseif chatType == "CHANNEL" and type(target.target) == "number" then
		return "/" .. tostring(target.target) .. " "
	elseif chatType == "WHISPER" and type(target.target) == "string" and target.target ~= "" then
		return "/w " .. target.target .. " "
	elseif chatType == "REPLY" then
		return "/r "
	end
	return ""
end

local function isTrimmedEmpty(text)
	return string.match(text, "^%s*$") ~= nil
end

local KNOWN_SECURE_CMDS = {
	["/TAR"] = true,
	["/TARGET"] = true,
	["/TARGETEXACT"] = true,
	["/TARGETENEMY"] = true,
	["/TARGETENEMYPLAYER"] = true,
	["/TARGETFRIEND"] = true,
	["/TARGETFRIENDPLAYER"] = true,
	["/TARGETLASTTARGET"] = true,
	["/TARGETLASTENEMY"] = true,
	["/TARGETLASTFRIEND"] = true,
	["/CLEARTARGET"] = true,
	["/ASSIST"] = true,
	["/FOCUS"] = true,
	["/CLEARFOCUS"] = true,
	["/CAST"] = true,
	["/CASTRANDOM"] = true,
	["/CASTSEQUENCE"] = true,
	["/USE"] = true,
	["/USERANDOM"] = true,
	["/STOPCASTING"] = true,
	["/STOPSPELLTARGET"] = true,
	["/STOPMACRO"] = true,
	["/STARTATTACK"] = true,
	["/STOPATTACK"] = true,
	["/EQUIP"] = true,
	["/EQUIPSLOT"] = true,
	["/EQUIPSET"] = true,
	["/CANCELAURA"] = true,
	["/CANCELFORM"] = true,
	["/CANCELQUEUEDSPELL"] = true,
	["/CLICK"] = true,
	["/SWAPACTIONBAR"] = true,
	["/CHANGEACTIONBAR"] = true,
	["/PETATTACK"] = true,
	["/PETFOLLOW"] = true,
	["/PETSTAY"] = true,
	["/PETMOVETO"] = true,
	["/PETPASSIVE"] = true,
	["/PETDEFENSIVE"] = true,
	["/PETASSIST"] = true,
	["/PETAGGRESSIVE"] = true,
	["/PETAUTOCASTON"] = true,
	["/PETAUTOCASTOFF"] = true,
	["/PETAUTOCASTTOGGLE"] = true,
	["/DISMOUNT"] = true,
	["/PING"] = true,
	["/WORLDMARKER"] = true,
	["/WM"] = true,
	["/CLEARWORLDMARKER"] = true,
	["/CWM"] = true,
}

local function resolveSlashCommand(text)
	if type(text) ~= "string" then
		return "BLIZZARD_NATIVE", nil, nil, ""
	end
	local cmdRaw, args = string.match(text, "^(/[^%s]+)%s*(.-)$")
	if not cmdRaw then
		return "BLIZZARD_NATIVE", nil, nil, ""
	end
	local cmdUpper = string.upper(cmdRaw)

	if KNOWN_SECURE_CMDS[cmdUpper] then
		return "PROTECTED", nil, cmdRaw, args
	end
	if type(IsSecureCmd) == "function" then
		local okSec, isSec = pcall(IsSecureCmd, cmdUpper)
		if okSec and isSec then
			return "PROTECTED", nil, cmdRaw, args
		end
	end
	if hash_SecureCmdList and hash_SecureCmdList[cmdUpper] then
		return "PROTECTED", nil, cmdRaw, args
	end
	if SecureCmdList and _G then
		for key, handler in pairs(SecureCmdList) do
			if type(key) == "string" and type(handler) == "function" then
				local idx = 1
				while true do
					local alias = _G["SLASH_" .. key .. idx]
					if type(alias) ~= "string" then
						break
					end
					if string.upper(alias) == cmdUpper then
						return "PROTECTED", nil, cmdRaw, args
					end
					idx = idx + 1
				end
			end
		end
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
		return "EMOTE", function(emoteArgs)
			DoEmote(emoteToken, (emoteArgs ~= "" and emoteArgs) or nil)
		end, cmdRaw, args
	end
	return "BLIZZARD_NATIVE", nil, cmdRaw, args
end

function InputBar:Create(parent, addon)
	self.addon = addon
	self.parent = parent
	self.inCombat = InCombatLockdown and InCombatLockdown() or false
	self.inChatLockdown = self:IsChatMessagingLockdown()
	self.isFocused = false
	self.currentViewId = "HOME"
	self.allowNativeChatOnce = false
	self.executingSilentSlash = false
	self.pendingCombatSlash = nil
	self.redirectPending = false
	self.updatingNativeAlpha = false
	self.nativeDocked = false
	self.nativeDockedFocused = false
	self.pendingNativeDockSync = false
	self.savedNativeLayout = nil
	self.savedNativeBorderAlphas = {}
	self.openingNativeChat = false
	self.syncingFromNative = false
	self.lastLinkInsertTime = nil
	self.lastLinkInsertText = nil
	self.lastUserText = ""
	self.lastUserCursor = 0
	self.internalSetText = false
	self.lastExternalTextChangeTime = nil
	self.pendingBNetTellTarget = nil
	self.pendingBNetTellTime = nil
	self.pendingReplyTellTime = nil
	self.pendingWhisperTellTarget = nil
	self.pendingWhisperTellTime = nil
	self.autoCompleteMatches = {}
	self.autoCompleteIndex = 1
	self.autoCompleteVisible = false
	self.autoCompleteRows = {}
	self.targetDropdownVisible = false
	self.targetDropdownMode = nil
	self.targetDropdownRows = {}
	self.selectedLanguageId = nil
	self.selectedLanguageName = nil
	self.emoteTrayVisible = false
	self.blizzardEmoteButtons = {}
	self.oysterEmoteButtons = {}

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

	local emoteBtn = CreateFrame("Button", nil, bar, "BackdropTemplate")
	emoteBtn:SetSize(20, 20)
	emoteBtn:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
	if emoteBtn.EnableMouse then
		emoteBtn:EnableMouse(true)
	end
	if emoteBtn.RegisterForClicks then
		emoteBtn:RegisterForClicks("LeftButtonUp")
	end
	if emoteBtn.SetBackdrop then
		emoteBtn:SetBackdrop({
			bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true,
			tileSize = 8,
			edgeSize = 8,
			insets = { left = 2, right = 2, top = 2, bottom = 2 },
		})
		emoteBtn:SetBackdropColor(0.10, 0.10, 0.14, 0.85)
		emoteBtn:SetBackdropBorderColor(0.55, 0.45, 0.22, 0.75)
	end
	local emoteIcon = emoteBtn.CreateTexture and emoteBtn:CreateTexture(nil, "ARTWORK") or nil
	if emoteIcon then
		if emoteIcon.SetSize then
			emoteIcon:SetSize(14, 14)
		end
		if emoteIcon.SetPoint then
			emoteIcon:SetPoint("CENTER", 0, 0)
		end
		if emoteIcon.SetTexture then
			emoteIcon:SetTexture(237555)
		end
		if emoteIcon.SetTexCoord then
			emoteIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		end
	end
	emoteBtn.icon = emoteIcon
	emoteBtn:SetScript("OnClick", function()
		self:ToggleEmoteTray()
	end)
	emoteBtn:SetScript("OnEnter", function(btn)
		if btn.SetBackdropColor then
			btn:SetBackdropColor(0.18, 0.18, 0.24, 0.95)
		end
		if btn.SetBackdropBorderColor then
			btn:SetBackdropBorderColor(0.95, 0.78, 0.30, 0.95)
		end
		if GameTooltip then
			GameTooltip:SetOwner(btn, "ANCHOR_TOP")
			GameTooltip:AddLine("Insert Emote", 1, 0.85, 0.25)
			GameTooltip:AddLine("Click to insert a Blizzard or OysterChat icon.", 0.78, 0.82, 0.88, true)
			GameTooltip:Show()
		end
	end)
	emoteBtn:SetScript("OnLeave", function(btn)
		if btn.SetBackdropColor then
			btn:SetBackdropColor(0.10, 0.10, 0.14, 0.85)
		end
		if btn.SetBackdropBorderColor then
			btn:SetBackdropBorderColor(0.55, 0.45, 0.22, 0.75)
		end
		if GameTooltip then
			GameTooltip:Hide()
		end
	end)
	self.emoteBtn = emoteBtn

	local typingBadge = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	typingBadge:SetPoint("RIGHT", emoteBtn, "LEFT", -5, 0)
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
		pill:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	end
	if pill.CreateTexture then
		local pillHl = pill:CreateTexture(nil, "HIGHLIGHT")
		if pillHl then
			pillHl:SetAllPoints()
			pillHl:SetColorTexture(0.78, 0.65, 0.32, 0.16)
		end
	end
	pill:SetScript("OnClick", function(_, button)
		if button == "RightButton" then
			self:ToggleLanguageDropdown()
		else
			self:ToggleTargetDropdown()
		end
	end)
	pill:SetScript("OnEnter", function(btn)
		local targets = addon and addon.GetSendTargetsForView and addon:GetSendTargetsForView(self.currentViewId)
		local hasTargets = self:HasSelectableTargets(targets)
		local canSelectLang = self:CanSelectLanguage()
		if (hasTargets or canSelectLang or self.inChatLockdown) and GameTooltip and GameTooltip.SetOwner then
			GameTooltip:SetOwner(btn, "ANCHOR_TOPLEFT")
			if hasTargets then
				GameTooltip:AddLine("Switch Chat Channel", 1, 0.84, 0.35)
				GameTooltip:AddLine("Click to choose which channel to type into", 0.78, 0.86, 0.96, true)
			elseif not self.inChatLockdown then
				GameTooltip:AddLine("Spoken Language", 1, 0.84, 0.35)
			else
				GameTooltip:AddLine("Native Chat Handoff", 1, 0.84, 0.35)
			end
			if canSelectLang then
				GameTooltip:AddLine("Right-click to change spoken language", 0.78, 0.86, 0.96, true)
			end
			if self.inChatLockdown then
				GameTooltip:AddLine("WoW locks addon chat sending in Battlegrounds and active instances. Pressing Enter or clicking the input box opens native chat pre-filled for this channel.", 0.95, 0.78, 0.42, true)
			end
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
	editBox:SetPoint("RIGHT", emoteBtn, "LEFT", -4, 0)
	editBox:SetHeight(20)
	self.editBox = editBox

	local lockdownHint = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	lockdownHint:SetPoint("LEFT", editBox, "LEFT", 2, 0)
	lockdownHint:SetPoint("RIGHT", editBox, "RIGHT", -2, 0)
	lockdownHint:SetJustifyH("LEFT")
	if lockdownHint.SetWordWrap then
		lockdownHint:SetWordWrap(false)
	end
	lockdownHint:SetText("Click or press Enter for native chat")
	lockdownHint:SetTextColor(0.76, 0.68, 0.42)
	if lockdownHint.Hide then
		lockdownHint:Hide()
	end
	self.lockdownHint = lockdownHint

	local resolveChannelFn = nil
	if addon and addon.ResolveChannelNumber then
		resolveChannelFn = function(num)
			return addon:ResolveChannelNumber(num)
		end
	end

	local function buildParserContext(text)
		local replyCtx = addon and addon.GetLastReply and addon:GetLastReply() or nil
		local candidates = nil
		if type(text) == "string" and string.match(text, "^/[wWtT]%a*%s+%S+%s") ~= nil then
			candidates = self:GetCachedWhisperCandidates()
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
			if not self.internalSetText then
				self.lastExternalTextChangeTime = GetTime and GetTime() or 0
			end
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
		if self.slashKeyOpenedAt ~= nil then
			local openedAt = self.slashKeyOpenedAt
			self.slashKeyOpenedAt = nil
			local elapsed = (GetTime and (GetTime() - openedAt)) or 0
			if text == "//" and elapsed >= 0 and elapsed <= 0.05 then
				self:SetEditBoxText("/", 1)
				return
			end
		end
		if self.replyKeyOpenedAt ~= nil then
			local openedAt = self.replyKeyOpenedAt
			local baseText = self.replyKeyBaseText or ""
			self.replyKeyOpenedAt = nil
			self.replyKeyBaseText = nil
			local elapsed = (GetTime and (GetTime() - openedAt)) or 0
			if elapsed >= 0 and elapsed <= 0.05 and #text == #baseText + 1 and string.sub(text, 1, #baseText) == baseText then
				local added = string.upper(string.sub(text, #text, #text))
				local isReplyKey = (added == "R")
				if not isReplyKey and type(GetBindingKey) == "function" then
					for _, binding in ipairs({ "REPLY", "REPLY2" }) do
						local okKeys, k1, k2 = pcall(GetBindingKey, binding)
						if okKeys and (k1 == added or k2 == added) then
							isReplyKey = true
							break
						end
					end
				end
				if isReplyKey then
					self:SetEditBoxText(baseText, #baseText)
					return
				end
			end
		end
		self.lastUserText = text
		self.lastUserCursor = (box.GetCursorPosition and box:GetCursorPosition()) or #text
		if string.byte(text, 1) ~= 47 then
			if self.autoCompleteVisible then
				self:HideAutoComplete()
			end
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
				self:SetEditBoxText(remainder, #remainder)
				return
			end
		end
		self:UpdateAutoComplete(text)
	end)

	editBox:SetScript("OnCursorChanged", function(box)
		if self.isFocused and not self.internalSetText and box.GetCursorPosition then
			local pos = box:GetCursorPosition()
			if type(pos) == "number" then
				self.lastUserCursor = pos
			end
		end
	end)

	editBox:SetScript("OnTabPressed", function()
		if self.autoCompleteVisible and #self.autoCompleteMatches > 0 then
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
			return
		end
		local reverse = IsShiftKeyDown and IsShiftKeyDown() and true or false
		self:CycleTarget(reverse)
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
		self.cachedWhisperCandidates = nil
		self:HideTargetDropdown()
		if IsControlKeyDown and IsControlKeyDown() then
			self:HideAutoComplete()
			self.pendingCombatSlash = nil
			local cur = box:GetText()
			if addon and addon.IsSecret and addon.IsSecret(cur) or type(cur) ~= "string" then
				cur = ""
			end
			self:SetEditBoxText("", 0)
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
			self:SetEditBoxText("", 0)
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
						self:SetEditBoxText("", 0)
						box:ClearFocus()
						return
					end
					self:HideAutoComplete()
					self:ApplyParsedTarget(parsed)
					self:SetEditBoxText("", 0)
					if parsed.isViewOnly then
						box:ClearFocus()
					end
					return
				end
			end
			if self.inCombat or (InCombatLockdown and InCombatLockdown()) then
				local kind, handler, cmdRaw, args = resolveSlashCommand(text)
				if (kind == "EMOTE" or kind == "SAFE") and type(handler) == "function" then
					if kind == "SAFE" and self.pendingCombatSlash ~= text then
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
					self:SetEditBoxText("", 0)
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
			if addon and addon.ArmSystemMirrorWindow then
				local cmdLower = string.lower(text)
				if string.find(cmdLower, "^/who") or string.find(cmdLower, "^/played")
					or string.find(cmdLower, "^/roll") or string.find(cmdLower, "^/random")
				then
					addon:ArmSystemMirrorWindow(4)
				end
			end
			box:AddHistoryLine(text)
			self:SetEditBoxText("", 0)
			box:ClearFocus()
			local rawSlashCmd, rawSlashArgs = string.match(text, "^(/[^%s]+)%s*(.-)$")
			local upperSlashCmd = rawSlashCmd and string.upper(rawSlashCmd) or nil
			if upperSlashCmd == "/GINV" or upperSlashCmd == "/GINVITE" or upperSlashCmd == "/GUILDINVITE" then
				local targetName = rawSlashArgs and string.match(rawSlashArgs, "^%s*(.-)%s*$") or ""
				if targetName == "" and type(UnitName) == "function" and type(UnitIsPlayer) == "function" and UnitIsPlayer("target") then
					local tName, tRealm = UnitName("target")
					if not (isSecret and (isSecret(tName) or isSecret(tRealm))) and type(tName) == "string" and tName ~= "" then
						targetName = (type(tRealm) == "string" and tRealm ~= "") and (tName .. "-" .. tRealm) or tName
					end
				end
				local copyCmd = (targetName ~= "") and ("/ginvite " .. targetName) or "/ginvite "
				self:ShowGuildInviteCopyPrompt(copyCmd)
				return
			end
			local slashKind = resolveSlashCommand(text)
			if slashKind == "PROTECTED" then
				self:ArmSecureSlashPrompt(text)
				return
			end
			if ChatFrame1EditBox and self:HasNativeBoxSecrets(ChatFrame1EditBox) then
				-- Post-BG: Blizzard's box still holds secret values, so don't drive it from addon code.
				-- Run addon/safe slash handlers directly; otherwise ask for native chat.
				local kind, handler, cmdRaw, args = resolveSlashCommand(text)
				if (kind == "SAFE" or kind == "EMOTE") and type(handler) == "function" then
					self.executingSilentSlash = true
					pcall(handler, args or "", ChatFrame1EditBox)
					self.executingSilentSlash = false
				elseif DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
					DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00[OysterChat]|r Blizzard's chat box still holds BG secret state - use Ctrl+Enter to run " .. (cmdRaw or text) .. " in native chat.")
				end
				return
			end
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
		elseif self:IsChatMessagingLockdown() or t.chatType == "REPLY" then
			box:AddHistoryLine(text)
			self:SetEditBoxText("", 0)
			box:ClearFocus()
			self:OpenNativeChatForTarget(t, text)
			return
		elseif t.chatType == "WHISPER" and t.target then
			if addon and addon.RecordWhisperAttempt then
				addon:RecordWhisperAttempt("WHISPER", t.target, nil)
			end
			pcall(sendChatCompat, text, "WHISPER", t.target)
		else
			local chatType = t.chatType or "SAY"
			local langID = nil
			if LANGUAGE_SUPPORTED_CHAT_TYPES[chatType] then
				langID = self:GetActiveSpokenLanguage()
			end
			pcall(sendChatCompat, text, chatType, t.target, langID)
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
		self:SetEditBoxText("", 0)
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
		self:SetEditBoxText("", 0)
		box:ClearFocus()
	end)

	editBox:SetScript("OnEditFocusGained", function(box)
		self.cachedWhisperCandidates = nil
		if self.secureSlashActive then
			self:DismissSecureSlashPrompt()
		end
		if self:IsChatMessagingLockdown() and self.target and self.target.chatType ~= "BN_WHISPER" and ChatFrame1EditBox then
			if self:HasNativeBoxSecrets(ChatFrame1EditBox) then
				if box and box.ClearFocus then
					box:ClearFocus()
				end
				self.isFocused = false
				self:UpdatePill()
				return
			end
			local canOpenNative = (ChatFrameUtil and type(ChatFrameUtil.OpenChat) == "function")
				or (type(ChatFrame_OpenChat) == "function")
				or (self.target.chatType == "WHISPER"
					and ((ChatFrameUtil and type(ChatFrameUtil.SendTell) == "function") or type(ChatFrame_SendTell) == "function"))
				or (self.target.chatType == "REPLY"
					and ((ChatFrameUtil and type(ChatFrameUtil.ReplyTell) == "function") or type(ChatFrame_ReplyTell) == "function"))
			if canOpenNative then
				local draft = ""
				if box and box.GetText then
					local raw = box:GetText()
					if not (addon and addon.IsSecret and addon.IsSecret(raw)) and type(raw) == "string" then
						draft = raw
					end
				end
				if box and box.SetText then
					self:SetEditBoxText("", 0)
				end
				if self:OpenNativeChatForTarget(self.target, draft) then
					self.isFocused = false
					self:UpdatePill()
					return
				end
			end
		end
		self.isFocused = true
		self:UpdatePill()
	end)

	editBox:SetScript("OnEditFocusLost", function()
		self.cachedWhisperCandidates = nil
		self.slashKeyOpenedAt = nil
		self.replyKeyOpenedAt = nil
		self.replyKeyBaseText = nil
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
		local function recordReplyTell()
			self.pendingReplyTellTime = GetTime and GetTime() or 0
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
		if ChatFrameUtil and type(ChatFrameUtil.ReplyTell) == "function" then
			hooksecurefunc(ChatFrameUtil, "ReplyTell", recordReplyTell)
		end
		if type(ChatFrame_ReplyTell) == "function" then
			hooksecurefunc("ChatFrame_ReplyTell", recordReplyTell)
		end
		if ChatFrameUtil and type(ChatFrameUtil.ReplyTell2) == "function" then
			hooksecurefunc(ChatFrameUtil, "ReplyTell2", recordReplyTell)
		end
		if type(ChatFrame_ReplyTell2) == "function" then
			hooksecurefunc("ChatFrame_ReplyTell2", recordReplyTell)
		end
	end

local function hasNativeBoxSecrets(nativeBox, isSecretFn)
	if not nativeBox then
		return false
	end
	local function isSecret(val)
		if type(isSecretFn) == "function" then
			local ok, res = pcall(isSecretFn, val)
			if ok and res then
				return true
			end
		end
		if _G and type(_G.issecretvalue) == "function" then
			local ok, res = pcall(_G.issecretvalue, val)
			if ok and res then
				return true
			end
		end
		return false
	end
	local function hasSecretRectOrText(obj, checkText)
		if not obj then
			return false
		end
		if checkText and type(obj.GetText) == "function" then
			local okT, t = pcall(obj.GetText, obj)
			if okT and isSecret(t) then
				return true
			end
		end
		for _, method in ipairs({ "GetWidth", "GetRight", "GetLeft", "GetStringWidth" }) do
			if type(obj[method]) == "function" then
				local okV, v = pcall(obj[method], obj)
				if okV and isSecret(v) then
					return true
				end
			end
		end
		return false
	end

	if type(nativeBox.GetAttribute) == "function" then
		for _, attr in ipairs({ "tellTarget", "channelTarget", "chatType", "stickyType" }) do
			local okA, v = pcall(nativeBox.GetAttribute, nativeBox, attr)
			if okA and isSecret(v) then
				return true
			end
		end
	end
	if hasSecretRectOrText(nativeBox, true) then
		return true
	end

	local checked = {}
	local function inspectFontString(fs)
		if not fs or checked[fs] then
			return false
		end
		checked[fs] = true
		return hasSecretRectOrText(fs, true)
	end

	local candidates = {
		nativeBox.header,
		nativeBox.headerSuffix,
		nativeBox.prompt,
		nativeBox.newTarget,
		nativeBox.languageHeader,
		_G and _G.ChatFrame1EditBoxHeader or nil,
		_G and _G.ChatFrame1EditBoxHeaderSuffix or nil,
		_G and _G.ChatFrame1EditBoxPrompt or nil,
		_G and _G.ChatFrame1EditBoxNewTarget or nil,
		_G and _G.ChatFrame1EditBoxLanguage or nil,
	}
	for i = 1, 10 do
		if inspectFontString(candidates[i]) then
			return true
		end
	end
	if type(nativeBox.GetRegions) == "function" then
		local okR, r1, r2, r3, r4, r5, r6, r7, r8, r9, r10, r11, r12 = pcall(nativeBox.GetRegions, nativeBox)
		if okR then
			local regions = { r1, r2, r3, r4, r5, r6, r7, r8, r9, r10, r11, r12 }
			for i = 1, 12 do
				local reg = regions[i]
				if reg and type(reg.GetObjectType) == "function" then
					local okType, objType = pcall(reg.GetObjectType, reg)
					if okType and objType == "FontString" and inspectFontString(reg) then
						return true
					end
				end
			end
		end
	end
	return false
end

function InputBar:HasNativeBoxSecrets(nativeBox)
	local box = nativeBox or ChatFrame1EditBox
	if not box then
		return false
	end
	return hasNativeBoxSecrets(box, self.addon and self.addon.IsSecret)
end

function InputBar:SanitizeNativeBoxSecrets()
	-- Intentionally read-only under Option 1 zero-taint policy: never mutate ChatFrame1EditBox attributes or text.
	return false
end

	if not self.nativeBoxHooked and ChatFrame1EditBox and ChatFrame1EditBox.HookScript then
		self.nativeBoxHooked = true
		local function activateNativeBox(nativeBox)
			self.nativeBoxActive = true
			if nativeBox.SetIgnoreParentAlpha then
				nativeBox:SetIgnoreParentAlpha(true)
			end
			self:SetNativeBoxAlpha(nativeBox, 1)
			if self.nativeDocked then
				self:SetDockedNativeFocusVisual(true)
				if InCombatLockdown and InCombatLockdown() then
					self.pendingNativeDockSync = true
				elseif nativeBox.EnableMouse then
					nativeBox:EnableMouse(true)
				end
			end
		end

		ChatFrame1EditBox:HookScript("OnEditFocusLost", function(nativeBox)
			self.allowNativeChatOnce = false
			self.nativeBoxActive = false
			self:SetDockedNativeFocusVisual(false)
			if self.nativeDocked then
				if InCombatLockdown and InCombatLockdown() then
					self.pendingNativeDockSync = true
				elseif nativeBox.EnableMouse then
					nativeBox:EnableMouse(false)
				end
			end
			local shouldSuppress = addon and addon.IsSuppressDefaultChat and addon:IsSuppressDefaultChat()
			local inEditMode = EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive and EditModeManagerFrame:IsEditModeActive()
			if shouldSuppress and not inEditMode then
				self:SetNativeBoxAlpha(nativeBox, 0)
			end
		end)
		ChatFrame1EditBox:HookScript("OnHide", function(nativeBox)
			self.allowNativeChatOnce = false
			self.nativeBoxActive = false
			if self.nativeDockedFocused then
				self:SetDockedNativeFocusVisual(false)
			end
			if self.nativeDocked then
				if InCombatLockdown and InCombatLockdown() then
					self.pendingNativeDockSync = true
				elseif nativeBox.EnableMouse then
					nativeBox:EnableMouse(false)
				end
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
				activateNativeBox(nativeBox)
				return
			end
			if IsControlKeyDown and IsControlKeyDown() then
				self.allowNativeChatOnce = true
				activateNativeBox(nativeBox)
				return
			end
			if self:IsChatMessagingLockdown() then
				local nativeType = nil
				if nativeBox.GetAttribute then
					local attrType = nativeBox:GetAttribute("chatType")
					if not (addon and addon.IsSecret and addon.IsSecret(attrType)) and type(attrType) == "string" then
						nativeType = attrType
					end
				end
				self.allowNativeChatOnce = true
				activateNativeBox(nativeBox)
				if nativeType == "WHISPER" or nativeType == "BN_WHISPER" then
					self:SyncTargetFromNativeBox(nativeBox)
				end
				return
			end
			local mainVisible = addon and addon.mainFrame and addon.mainFrame.IsShown and addon.mainFrame:IsShown()
			if not mainVisible then
				self:SetNativeBoxAlpha(nativeBox, 1)
				return
			end

			if self:HasNativeBoxSecrets(nativeBox) then
				self.allowNativeChatOnce = true
				activateNativeBox(nativeBox)
				if not self.shownNativeSecretNotice then
					self.shownNativeSecretNotice = true
					if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
						DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00[OysterChat]|r Blizzard's chat box still holds BG secret state, so this opened native chat. Click OysterChat's bar (or press Enter while OysterChat is shown) to keep typing there - no /reload needed.")
					end
				end
				return
			end
			self.shownNativeSecretNotice = false

			self:SetNativeBoxAlpha(nativeBox, 0)

			local function performRedirect()
				if self.allowNativeChatOnce then
					self.redirectPending = false
					activateNativeBox(nativeBox)
					return
				end
				if self:HasNativeBoxSecrets(nativeBox) then
					self.redirectPending = false
					self.allowNativeChatOnce = true
					activateNativeBox(nativeBox)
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
				local pendingReply = (self.pendingReplyTellTime ~= nil) and (not GetTime or (now - self.pendingReplyTellTime) <= 1.0)
				self.pendingBNetTellTarget = nil
				self.pendingBNetTellTime = nil
				self.pendingWhisperTellTarget = nil
				self.pendingWhisperTellTime = nil
				self.pendingReplyTellTime = nil

				if pendingBN ~= nil or (pendingReply and safeType == "BN_WHISPER") then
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
				elseif pendingW ~= nil or (pendingReply and safeType == "WHISPER") then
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

				if nativeBox.SetText then
					pcall(nativeBox.SetText, nativeBox, "")
				end
				if nativeBox.ClearFocus then
					pcall(nativeBox.ClearFocus, nativeBox)
				end
				if nativeBox.Hide then
					pcall(nativeBox.Hide, nativeBox)
				end

				local shouldSuppress = addon and addon.IsSuppressDefaultChat and addon:IsSuppressDefaultChat()
				local inEditMode = EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive and EditModeManagerFrame:IsEditModeActive()
				self:SetNativeBoxAlpha(nativeBox, (shouldSuppress and not inEditMode) and 0 or 1)
				self.redirectPending = false
				if prefill ~= "" then
					local nowRedirect = GetTime and GetTime() or nil
					if self.lastLinkInsertText == prefill and self.lastLinkInsertTime ~= nil
						and (nowRedirect == nil or (nowRedirect - self.lastLinkInsertTime) <= 0.1)
					then
						prefill = ""
					elseif string.find(prefill, "|H", 1, true) and self.editBox and self.editBox.GetText then
						local existingRaw = self.editBox:GetText()
						if not (addon and addon.IsSecret and addon.IsSecret(existingRaw))
							and type(existingRaw) == "string" and existingRaw ~= ""
						then
							if string.find(existingRaw, prefill, 1, true) then
								prefill = ""
							else
								prefill = existingRaw .. prefill
							end
						end
					end
				end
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
	if not self.nativeHeaderHooked and hooksecurefunc then
		self.nativeHeaderHooked = true
		if type(_G and _G.ChatEdit_UpdateHeader) == "function" then
			hooksecurefunc("ChatEdit_UpdateHeader", function(eb)
				self:SyncTargetFromNativeBox(eb)
			end)
		end
		if ChatFrame1EditBox and type(ChatFrame1EditBox.UpdateHeader) == "function" then
			hooksecurefunc(ChatFrame1EditBox, "UpdateHeader", function(eb)
				self:SyncTargetFromNativeBox(eb)
			end)
		end
		local function handleNativeParseText(eb)
			if eb and eb.GetText and addon and addon.ArmSystemMirrorWindow then
				local raw = eb:GetText()
				if not (addon.IsSecret and addon.IsSecret(raw)) and type(raw) == "string" then
					local cmdLower = string.lower(raw)
					if string.find(cmdLower, "^/who") or string.find(cmdLower, "^/played")
						or string.find(cmdLower, "^/roll") or string.find(cmdLower, "^/random")
					then
						addon:ArmSystemMirrorWindow(4)
					end
				end
			end
			self:SyncTargetFromNativeBox(eb)
		end
		if type(_G and _G.ChatEdit_ParseText) == "function" then
			hooksecurefunc("ChatEdit_ParseText", handleNativeParseText)
		end
		if ChatFrame1EditBox and type(ChatFrame1EditBox.ParseText) == "function" then
			hooksecurefunc(ChatFrame1EditBox, "ParseText", handleNativeParseText)
		end
	end
	self:SyncNativeEditBoxDock()
	return self
end

function InputBar:SetEditBoxText(text, cursorPos)
	local box = self.editBox
	if not box then
		return
	end
	local safeText = (type(text) == "string") and text or ""
	local pos = (type(cursorPos) == "number") and cursorPos or #safeText
	if pos < 0 then
		pos = 0
	elseif pos > #safeText then
		pos = #safeText
	end
	self.internalSetText = true
	if box.SetText then
		box:SetText(safeText)
	end
	if box.SetCursorPosition then
		box:SetCursorPosition(pos)
	end
	self.internalSetText = false
	self.lastUserText = safeText
	self.lastUserCursor = pos
end

function InputBar:InsertLink(link, allowUnfocused)
	if not self.editBox then
		return false
	end
	if self.addon and self.addon.IsSecret and self.addon.IsSecret(link) then
		return false
	end
	if type(link) ~= "string" or link == "" then
		return false
	end
	local cur = ""
	if self.editBox.GetText then
		local rawCur = self.editBox:GetText()
		if not (self.addon and self.addon.IsSecret and self.addon.IsSecret(rawCur)) and type(rawCur) == "string" then
			cur = rawCur
		end
	end
	local focused = self.isFocused == true
		or (self.editBox.HasFocus and self.editBox:HasFocus() == true)
	local hasDraft = cur ~= ""
	if not focused and not hasDraft and not allowUnfocused then
		return false
	end
	local now = GetTime and GetTime() or nil
	if now ~= nil and self.lastLinkInsertTime == now and self.lastLinkInsertText == link then
		return false
	end
	self.lastLinkInsertTime = now
	self.lastLinkInsertText = link

	local lastText = type(self.lastUserText) == "string" and self.lastUserText or ""

	if lastText ~= "" and #cur == (#lastText + #link) and string.find(cur, link, 1, true) then
		self.lastUserText = cur
		self.lastUserCursor = (self.editBox.GetCursorPosition and self.editBox:GetCursorPosition()) or #cur
		if not focused and self.editBox.SetFocus then
			self.editBox:SetFocus()
		end
		self:UpdateTypingBadge()
		return true
	end

	local plainName = string.match(link, "|h%[(.-)%]|h")
	local baseText = cur
	local insertPos = focused
		and ((self.editBox.GetCursorPosition and self.editBox:GetCursorPosition()) or #baseText)
		or #baseText
	if lastText ~= "" and cur ~= lastText and (
		cur == ""
		or cur == link
		or (plainName and cur == plainName)
		or (now ~= nil and self.lastExternalTextChangeTime == now)
	) then
		baseText = lastText
		insertPos = focused
			and ((type(self.lastUserCursor) == "number") and self.lastUserCursor or #baseText)
			or #baseText
	end

	if type(insertPos) ~= "number" or insertPos < 0 then
		insertPos = 0
	elseif insertPos > #baseText then
		insertPos = #baseText
	end

	if self.editBox.HighlightText then
		self.editBox:HighlightText(0, 0)
	end

	local before = string.sub(baseText, 1, insertPos)
	local after = string.sub(baseText, insertPos + 1)
	local updated = before .. link .. after
	self:SetEditBoxText(updated, #before + #link)
	if not focused and self.editBox.SetFocus then
		self.editBox:SetFocus()
	end
	self:UpdateTypingBadge()
	return true
end

function InputBar:IsNativeChatAllowed()
	if self.allowNativeChatOnce or self.nativeDockedFocused or self.nativeBoxActive then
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

function InputBar:SetNativeBorderChromeHidden(nativeBox, hide)
	if not nativeBox then
		return
	end
	self.savedNativeBorderAlphas = self.savedNativeBorderAlphas or {}
	for _, region in ipairs(collectNativeBorderRegions(nativeBox)) do
		if hide then
			if self.savedNativeBorderAlphas[region] == nil and region.GetAlpha then
				self.savedNativeBorderAlphas[region] = region:GetAlpha()
			end
			region:SetAlpha(0)
		else
			local orig = self.savedNativeBorderAlphas[region]
			if orig ~= nil then
				region:SetAlpha(orig)
			end
		end
	end
end

function InputBar:SetDockedNativeFocusVisual(isFocused)
	self.nativeDockedFocused = (isFocused == true) and (self.nativeDocked == true)
	if self.nativeDockedFocused then
		if self.pill and self.pill.Hide then
			self.pill:Hide()
		end
		if self.editBox and self.editBox.Hide then
			self.editBox:Hide()
		end
		if self.lockdownHint and self.lockdownHint.Hide then
			self.lockdownHint:Hide()
		end
		if self.typingBadge and self.typingBadge.Hide then
			self.typingBadge:Hide()
		end
		if self.inCombat then
			if self.bar and self.bar.SetBackdropColor then
				self.bar:SetBackdropColor(0.18, 0.03, 0.03, 0.98)
			end
			if self.bar and self.bar.SetBackdropBorderColor then
				self.bar:SetBackdropBorderColor(1.0, 0.25, 0.20, 0.95)
			end
			if self.focusOutline then
				if self.focusOutline.edges then
					for _, edge in ipairs(self.focusOutline.edges) do
						edge:SetColorTexture(1.0, 0.22, 0.18, 1.0)
					end
				end
				if self.focusOutline.Show then
					self.focusOutline:Show()
				end
				if self.focusOutline.pulseAnim and self.focusOutline.pulseAnim.IsPlaying and not self.focusOutline.pulseAnim:IsPlaying() then
					self.focusOutline.pulseAnim:Play()
				end
			end
		else
			if self.bar and self.bar.SetBackdropColor then
				self.bar:SetBackdropColor(0.06, 0.05, 0.04, 0.98)
			end
			if self.bar and self.bar.SetBackdropBorderColor then
				self.bar:SetBackdropBorderColor(0.95, 0.78, 0.35, 0.95)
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
						edge:SetColorTexture(0.95, 0.78, 0.35, 0.95)
					end
				end
				if self.focusOutline.Show then
					self.focusOutline:Show()
				end
			end
		end
	else
		if self.pill and self.pill.Show then
			self.pill:Show()
		end
		if self.editBox and self.editBox.Show then
			self.editBox:Show()
		end
		self:UpdatePill()
	end
end

function InputBar:ShouldDockNativeEditBox()
	-- Zero-taint policy: never re-anchor or mutate ChatFrame1EditBox layout/geometry,
	-- so Blizzard's UpdateHeader (header:GetRight() - editBox:GetLeft()) never receives
	-- OysterChat layout taint alongside WoW 12.x BG secret values.
	return false
end

--- Should Enter / "/" open OysterChat's own box directly (never touching ChatFrame1EditBox)?
--- Only outside BG/chat lockdown (addons cannot send there) and while OysterChat is shown.
function InputBar:ShouldOverrideOpenChatKeys()
	if self:IsChatMessagingLockdown() then
		return false
	end
	local addon = self.addon
	local mainFrame = addon and addon.mainFrame
	if not (mainFrame and mainFrame.IsShown and mainFrame:IsShown()) then
		return false
	end
	return true
end

--- Route the OPENCHAT / OPENCHATSLASH keybinds straight to OysterChat's edit box via override
--- bindings. Because Blizzard's ChatFrame1EditBox never opens, any secret state it kept from a
--- BG (secret reply target/header) can no longer block Enter afterwards - no /reload needed.
--- Override bindings are protected in combat, so changes are deferred until combat ends.
function InputBar:UpdateOpenChatKeyOverrides(force)
	if type(SetOverrideBindingClick) ~= "function" or type(ClearOverrideBindings) ~= "function" or type(GetBindingKey) ~= "function" then
		return false
	end
	if InCombatLockdown and InCombatLockdown() then
		self.pendingNativeDockSync = true
		return false
	end
	local want = self:ShouldOverrideOpenChatKeys()
	if not force and want == self.openChatKeysOverridden then
		return want
	end
	if not self.openChatKeyOwner then
		local owner = CreateFrame("Frame", "OysterChatKeyOverrideOwner", UIParent)
		local openBtn = CreateFrame("Button", "OysterChatOpenChatButton", UIParent)
		local slashBtn = CreateFrame("Button", "OysterChatOpenSlashButton", UIParent)
		local replyBtn = CreateFrame("Button", "OysterChatReplyButton", UIParent)
		if openBtn.Hide then openBtn:Hide() end
		if slashBtn.Hide then slashBtn:Hide() end
		if replyBtn.Hide then replyBtn:Hide() end
		if openBtn.RegisterForClicks then openBtn:RegisterForClicks("AnyDown") end
		if slashBtn.RegisterForClicks then slashBtn:RegisterForClicks("AnyDown") end
		if replyBtn.RegisterForClicks then replyBtn:RegisterForClicks("AnyDown") end
		openBtn:SetScript("OnClick", function(_, _, down)
			if down == false then return end
			self:OpenFromKeybind(nil)
		end)
		slashBtn:SetScript("OnClick", function(_, _, down)
			if down == false then return end
			self:OpenFromKeybind("/")
		end)
		replyBtn:SetScript("OnClick", function(_, _, down)
			if down == false then return end
			self:OpenReplyFromKeybind()
		end)
		self.openChatKeyOwner = owner
		self.openChatButton = openBtn
		self.openSlashButton = slashBtn
		self.openReplyButton = replyBtn
	end
	pcall(ClearOverrideBindings, self.openChatKeyOwner)
	if want then
		local bindingMap = {
			OPENCHAT = "OysterChatOpenChatButton",
			OPENCHATSLASH = "OysterChatOpenSlashButton",
			REPLY = "OysterChatReplyButton",
			REPLY2 = "OysterChatReplyButton",
		}
		for binding, buttonName in pairs(bindingMap) do
			local okKeys, k1, k2 = pcall(GetBindingKey, binding)
			if okKeys then
				for _, key in ipairs({ k1, k2 }) do
					if type(key) == "string" and key ~= "" then
						pcall(SetOverrideBindingClick, self.openChatKeyOwner, false, key, buttonName, "LeftButton")
					end
				end
			end
		end
	end
	self.openChatKeysOverridden = want
	return want
end

function InputBar:OpenReplyFromKeybind()
	local lastReply = self.addon and self.addon.GetLastReply and self.addon:GetLastReply() or nil
	if type(lastReply) ~= "table" then
		return false
	end
	local curText = (self.editBox and self.editBox.GetText and self.editBox:GetText()) or ""
	if self.addon and self.addon.IsSecret and self.addon.IsSecret(curText) then
		curText = ""
	elseif type(curText) ~= "string" then
		curText = ""
	end
	if lastReply.chatType == "BN_WHISPER" and lastReply.bnetID ~= nil then
		local name = (type(lastReply.target) == "string" and lastReply.target ~= "") and lastReply.target or tostring(lastReply.bnetID)
		self:ApplyParsedTarget({
			chatType = "BN_WHISPER",
			channelId = "BN:" .. tostring(lastReply.bnetID),
			target = name,
			bnetID = lastReply.bnetID,
			label = name .. " (BN)",
			isReply = true,
		})
		self.replyKeyOpenedAt = GetTime and GetTime() or 0
		self.replyKeyBaseText = curText
		self:Focus()
		return true
	elseif lastReply.chatType == "WHISPER" and type(lastReply.target) == "string" and lastReply.target ~= "" then
		self:ApplyParsedTarget({
			chatType = "WHISPER",
			channelId = "WHISPER:" .. lastReply.target,
			target = lastReply.target,
			label = lastReply.target,
			isReply = true,
		})
		self.replyKeyOpenedAt = GetTime and GetTime() or 0
		self.replyKeyBaseText = curText
		self:Focus()
		return true
	end
	return false
end

function InputBar:OpenFromKeybind(prefill)
	if IsControlKeyDown and IsControlKeyDown() then
		self.allowNativeChatOnce = true
		local openFn = (ChatFrameUtil and type(ChatFrameUtil.OpenChat) == "function" and ChatFrameUtil.OpenChat)
			or (type(ChatFrame_OpenChat) == "function" and ChatFrame_OpenChat)
			or nil
		if openFn then
			pcall(openFn, prefill or "")
		end
		return
	end
	-- If lockdown began before overrides could be cleared (e.g. in combat), the edit box's own
	-- OnEditFocusGained handler hands off to native chat as usual.
	self.shownNativeSecretNotice = false
	self.slashKeyOpenedAt = (prefill == "/") and (GetTime and GetTime() or 0) or nil
	self:Focus(prefill)
end

function InputBar:SyncNativeEditBoxDock()
	self:UpdateOpenChatKeyOverrides()
	if InCombatLockdown and InCombatLockdown() then
		self.pendingNativeDockSync = true
		return
	end
	self.pendingNativeDockSync = false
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
		self.openingNativeChat = true
		pcall(openFn, prefill or "")
		self.openingNativeChat = false
	end
end

local NATIVE_CHAT_TYPE_MAP = {
	GUILD = { channelId = "GUILD", label = "Guild", isSocial = true },
	OFFICER = { channelId = "GUILD", label = "Officer", isSocial = true },
	PARTY = { channelId = "PARTY", label = "Party", isSocial = true },
	RAID = { channelId = "RAID", label = "Raid", isSocial = true },
	RAID_WARNING = { channelId = "RAID", label = "Raid Warning", isSocial = true },
	INSTANCE_CHAT = { channelId = "RAID", label = "Instance / BG", isSocial = true },
	SAY = { channelId = "SAY", label = "Say", isSocial = true },
	YELL = { channelId = "YELL", label = "Yell", isSocial = true },
	EMOTE = { channelId = "SAY", label = "Emote", isSocial = false },
}

function InputBar:SyncTargetFromNativeBox(nativeBox)
	if not nativeBox or nativeBox ~= ChatFrame1EditBox or self.executingSilentSlash or self.openingNativeChat or self.syncingFromNative or self.redirectPending then
		return
	end
	local nativeActive = self.allowNativeChatOnce or self.nativeDockedFocused
	if not nativeActive or not nativeBox.GetAttribute then
		return
	end

	local isSecretFn = self.addon and self.addon.IsSecret or nil
	local rawType = nativeBox:GetAttribute("chatType")
	local rawChannel = nativeBox:GetAttribute("channelTarget")
	local rawTell = nativeBox:GetAttribute("tellTarget")

	local chatType = (not (isSecretFn and isSecretFn(rawType)) and type(rawType) == "string" and rawType ~= "") and rawType or nil
	if not chatType then
		return
	end
	local channelTarget = (not (isSecretFn and isSecretFn(rawChannel)) and type(rawChannel) == "number") and rawChannel or nil
	local tellTarget = (not (isSecretFn and isSecretFn(rawTell)) and type(rawTell) == "string" and rawTell ~= "") and rawTell or nil

	local parsed = nil
	local mapped = NATIVE_CHAT_TYPE_MAP[chatType]
	if mapped then
		parsed = {
			chatType = chatType,
			channelId = mapped.channelId,
			target = nil,
			bnetID = nil,
			label = mapped.label,
			isReply = false,
		}
	elseif chatType == "CHANNEL" and channelTarget and channelTarget > 0 then
		local resolved = self.addon and self.addon.ResolveChannelNumber and self.addon:ResolveChannelNumber(channelTarget) or nil
		local shortName = resolved and (resolved.shortName or resolved.name) or nil
		local label = shortName
			and ("Channel " .. tostring(channelTarget) .. " (" .. shortName .. ")")
			or ("Channel " .. tostring(channelTarget))
		local channelId = (resolved and resolved.channelId) or "WORLD"
		local isWorldChannel = (resolved and resolved.isWorld ~= nil) and (resolved.isWorld == true) or true
		local worldChannelId = resolved and resolved.worldChannelId or nil
		parsed = {
			chatType = "CHANNEL",
			channelId = channelId,
			target = channelTarget,
			bnetID = nil,
			label = label,
			isWorldChannel = isWorldChannel,
			worldChannelId = worldChannelId,
			isReply = false,
		}
	elseif chatType == "WHISPER" then
		if self:IsChatMessagingLockdown() or not tellTarget then
			parsed = {
				chatType = "REPLY",
				channelId = "WHISPER:SECRET",
				target = nil,
				bnetID = nil,
				label = "Reply (/r)",
				isReply = true,
			}
		else
			parsed = {
				chatType = "WHISPER",
				channelId = "WHISPER:" .. tellTarget,
				target = tellTarget,
				bnetID = nil,
				label = tellTarget,
				isReply = false,
			}
		end
	elseif chatType == "BN_WHISPER" and not tellTarget and self:IsChatMessagingLockdown() then
		-- Native BNet reply to a hidden (secret) BG sender: show the consolidated BNet (BG) DM.
		parsed = {
			chatType = "REPLY",
			channelId = "BN:SECRET",
			target = nil,
			bnetID = nil,
			label = "Reply (/r)",
			isReply = true,
		}
	elseif chatType == "BN_WHISPER" and tellTarget then
		local resolved = self.addon and self.addon.ResolveBNetTarget and self.addon:ResolveBNetTarget(tellTarget) or nil
		if not resolved or resolved.bnetID == nil then
			return
		end
		parsed = {
			chatType = "BN_WHISPER",
			channelId = "BN:" .. tostring(resolved.bnetID),
			target = resolved.displayName,
			bnetID = resolved.bnetID,
			label = (resolved.displayName or tostring(resolved.bnetID)) .. " (BN)",
			isReply = false,
		}
	else
		return
	end

	local cur = self.target or {}
	if cur.chatType == parsed.chatType and cur.target == parsed.target and cur.bnetID == parsed.bnetID
		and not (parsed.chatType == "REPLY" and parsed.channelId and self.currentViewId ~= parsed.channelId)
	then
		return
	end

	self.syncingFromNative = true
	self.target = {
		chatType = parsed.chatType,
		target = parsed.target,
		bnetID = parsed.bnetID,
		label = parsed.label or parsed.chatType,
	}
	if mapped and mapped.isSocial then
		self.lastSocialTarget = {
			chatType = parsed.chatType,
			label = parsed.label or parsed.chatType,
		}
	end
	if not (self.addon and self.addon.worldDrawerOpen) and type(self.currentViewId) == "string" and string.sub(self.currentViewId, 1, 6) == "GROUP:" then
		self.lastGroupTargets = self.lastGroupTargets or {}
		self.lastGroupTargets[self.currentViewId] = {
			chatType = self.target.chatType,
			target = self.target.target,
			bnetID = self.target.bnetID,
			label = self.target.label,
		}
	end
	if self.addon and self.addon.OnSlashTargetApplied then
		self.addon:OnSlashTargetApplied(parsed)
	end
	self:UpdatePill()
	self.syncingFromNative = false
end

function InputBar:IsChatMessagingLockdown()
	if self.addon and type(self.addon.IsChatMessagingLockdown) == "function" then
		return self.addon:IsChatMessagingLockdown() == true
	end
	if C_ChatInfo and type(C_ChatInfo.InChatMessagingLockdown) == "function" then
		local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
		if ok and not (self.addon and self.addon.IsSecret and self.addon.IsSecret(locked)) and locked == true then
			return true
		end
	end
	return false
end

function InputBar:UpdateLockdownState()
	self.inChatLockdown = self:IsChatMessagingLockdown()
	self:UpdatePill()
end

function InputBar:OpenNativeChatForTarget(target, bodyText)
	self.allowNativeChatOnce = true
	self.pendingWhisperTellTarget = nil
	self.pendingWhisperTellTime = nil
	self.pendingBNetTellTarget = nil
	self.pendingBNetTellTime = nil
	self.pendingReplyTellTime = nil
	if self.editBox and self.editBox.ClearFocus then
		self.editBox:ClearFocus()
	end
	if ChatFrame1EditBox then
		if ChatFrame1EditBox.SetIgnoreParentAlpha then
			ChatFrame1EditBox:SetIgnoreParentAlpha(true)
		end
		self:SetNativeBoxAlpha(ChatFrame1EditBox, 1)
	end

	local body = (type(bodyText) == "string") and bodyText or ""
	if type(target) == "table" and target.chatType == "REPLY" then
		local replyFn = (ChatFrameUtil and type(ChatFrameUtil.ReplyTell) == "function" and ChatFrameUtil.ReplyTell)
			or (type(ChatFrame_ReplyTell) == "function" and ChatFrame_ReplyTell)
			or nil
		if replyFn then
			self.openingNativeChat = true
			pcall(replyFn)
			self.openingNativeChat = false
			if body ~= "" and ChatFrame1EditBox and ChatFrame1EditBox.SetText then
				ChatFrame1EditBox:SetText(body)
				if ChatFrame1EditBox.SetCursorPosition then
					ChatFrame1EditBox:SetCursorPosition(#body)
				end
			end
			return true
		end
	end
	if type(target) == "table" and target.chatType == "WHISPER" and type(target.target) == "string" and target.target ~= "" then
		local tellFn = (ChatFrameUtil and type(ChatFrameUtil.SendTell) == "function" and ChatFrameUtil.SendTell)
			or (type(ChatFrame_SendTell) == "function" and ChatFrame_SendTell)
			or nil
		if tellFn then
			self.openingNativeChat = true
			pcall(tellFn, target.target)
			self.openingNativeChat = false
			self.pendingWhisperTellTarget = nil
			self.pendingWhisperTellTime = nil
			if body ~= "" and ChatFrame1EditBox and ChatFrame1EditBox.SetText then
				ChatFrame1EditBox:SetText(body)
				if ChatFrame1EditBox.SetCursorPosition then
					ChatFrame1EditBox:SetCursorPosition(#body)
				end
			end
			return true
		end
	end

	local prefix = getNativeSlashPrefix(target)
	local openFn = (ChatFrameUtil and type(ChatFrameUtil.OpenChat) == "function" and ChatFrameUtil.OpenChat)
		or (type(ChatFrame_OpenChat) == "function" and ChatFrame_OpenChat)
		or nil
	if openFn then
		self.openingNativeChat = true
		pcall(openFn, prefix .. body)
		self.openingNativeChat = false
		return true
	end
	return false
end

function InputBar:ShowGuildInviteCopyPrompt(cmdText)
	if type(cmdText) ~= "string" or cmdText == "" then
		return false
	end
	if self.editBox and self.editBox.ClearFocus then
		self.editBox:ClearFocus()
	end
	if not self.guildInviteCopyFrame then
		local f = CreateFrame("Frame", "OysterChatGuildInviteCopyFrame", UIParent, "BackdropTemplate")
		f:SetFrameStrata("DIALOG")
		f:SetSize(340, 74)
		f:SetPoint("CENTER", UIParent, "CENTER", 0, -90)
		if f.SetBackdrop then
			f:SetBackdrop({
				bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
				edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
				tile = true,
				tileSize = 12,
				edgeSize = 10,
				insets = { left = 3, right = 3, top = 3, bottom = 3 },
			})
			f:SetBackdropColor(0.08, 0.08, 0.12, 0.96)
			f:SetBackdropBorderColor(0.88, 0.72, 0.24, 0.95)
		end

		local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		title:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -8)
		title:SetText("Guild Invite (Blizzard blocks addon invites)")
		title:SetTextColor(1, 0.84, 0.35)
		f.title = title

		local closeBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
		closeBtn:SetSize(18, 16)
		closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
		local closeTxt = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		closeTxt:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
		closeTxt:SetText("x")
		closeBtn:SetScript("OnClick", function()
			f:Hide()
		end)

		local eb = CreateFrame("EditBox", "OysterChatGuildInviteCopyEditBox", f, "BackdropTemplate")
		eb:SetSize(320, 22)
		eb:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -26)
		eb:SetFontObject(ChatFontNormal)
		eb:SetAutoFocus(false)
		if eb.SetBackdrop then
			eb:SetBackdrop({
				bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
				edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
				tile = true,
				tileSize = 8,
				edgeSize = 8,
				insets = { left = 2, right = 2, top = 2, bottom = 2 },
			})
			eb:SetBackdropColor(0.04, 0.04, 0.06, 0.95)
			eb:SetBackdropBorderColor(0.45, 0.45, 0.55, 0.9)
		end
		eb:SetScript("OnEscapePressed", function()
			f:Hide()
		end)
		eb:SetScript("OnEnterPressed", function()
			f:Hide()
		end)
		f.editBox = eb

		local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		hint:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 7)
		hint:SetText("|cff999999Ctrl+C to copy, then Ctrl+Enter -> Ctrl+V -> Enter|r")
		f.hint = hint

		self.guildInviteCopyFrame = f
	end

	local f = self.guildInviteCopyFrame
	local bar = self.bar
	local isSecret = self.addon and self.addon.IsSecret
	local left = bar and bar.GetLeft and bar:GetLeft() or nil
	local top = bar and bar.GetTop and bar:GetTop() or nil
	if not (isSecret and (isSecret(left) or isSecret(top)))
		and type(left) == "number" and type(top) == "number"
	then
		f:ClearAllPoints()
		f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, top + 6)
	end
	f:Show()
	f.editBox:SetText(cmdText)
	if f.editBox.SetFocus then
		f.editBox:SetFocus()
	end
	if f.editBox.HighlightText then
		f.editBox:HighlightText()
	end
	return true
end

function InputBar:SyncNativeBoxTargetForLockdown(target)
	-- Zero-taint policy: never write chatType/stickyType/tellTarget attributes on ChatFrame1EditBox,
	-- so Blizzard's ReplyTell and UpdateHeader remain untainted during and after BGs.
	return false
end

function InputBar:CycleTarget(reverse)
	self:HideTargetDropdown()
	local cur = self.target
	if not cur then
		return false
	end

	local isSecret = self.addon and self.addon.IsSecret
	local function safeEqStrCI(a, b)
		if isSecret and (isSecret(a) or isSecret(b)) then
			return false
		end
		if type(a) ~= "string" or type(b) ~= "string" then
			return false
		end
		return string.lower(a) == string.lower(b)
	end

	if cur.chatType == "WHISPER" or cur.chatType == "BN_WHISPER" then
		local opts = self.addon and self.addon.GetTabCycleDMTargets and self.addon:GetTabCycleDMTargets() or {}
		if #opts == 0 then
			return false
		end
		local curIdx = nil
		for i, opt in ipairs(opts) do
			if opt.chatType == cur.chatType then
				if opt.chatType == "BN_WHISPER" then
					if (opt.bnetID ~= nil and cur.bnetID ~= nil and opt.bnetID == cur.bnetID)
						or safeEqStrCI(opt.label, cur.label)
					then
						curIdx = i
						break
					end
				elseif safeEqStrCI(opt.target, cur.target) then
					curIdx = i
					break
				end
			end
		end
		if #opts == 1 and curIdx == 1 then
			return false
		end
		local nextIdx
		if not curIdx then
			nextIdx = reverse and #opts or 1
		elseif reverse then
			nextIdx = curIdx - 1
			if nextIdx < 1 then
				nextIdx = #opts
			end
		else
			nextIdx = curIdx + 1
			if nextIdx > #opts then
				nextIdx = 1
			end
		end
		local nextOpt = opts[nextIdx]
		self:SetTarget(nextOpt.chatType, nextOpt.target, nextOpt.bnetID, nextOpt.label, false)
		if nextOpt.channelId and self.addon and self.addon.SwitchViewOnly then
			self.addon:SwitchViewOnly(nextOpt.channelId)
			self:UpdatePill()
		end
		return true
	end

	if cur.chatType == "REPLY" then
		return false
	end

	local opts = self.addon and self.addon.GetTabCycleTargets and self.addon:GetTabCycleTargets(self.currentViewId) or {}
	if #opts == 0 then
		return false
	end
	local curIdx = nil
	for i, opt in ipairs(opts) do
		if opt.chatType == cur.chatType then
			if opt.chatType == "CHANNEL" then
				if opt.target == cur.target then
					curIdx = i
					break
				end
			else
				curIdx = i
				break
			end
		end
	end
	if #opts == 1 and curIdx == 1 then
		return false
	end
	local nextIdx
	if not curIdx then
		nextIdx = reverse and #opts or 1
	elseif reverse then
		nextIdx = curIdx - 1
		if nextIdx < 1 then
			nextIdx = #opts
		end
	else
		nextIdx = curIdx + 1
		if nextIdx > #opts then
			nextIdx = 1
		end
	end
	local nextOpt = opts[nextIdx]
	self:SetTarget(nextOpt.chatType, nextOpt.target, nextOpt.bnetID, nextOpt.label, false)
	return true
end

function InputBar:SetTarget(chatType, target, bnetID, label, focusNow)
	if not chatType then
		return
	end
	if chatType == "WHISPER" and type(target) == "string" and target ~= ""
		and self.addon and self.addon.ResolveCanonicalWhisperName
		and not (self.addon.IsSecret and self.addon.IsSecret(target))
	then
		local origTarget = target
		local canonical = self.addon:ResolveCanonicalWhisperName(target)
		if type(canonical) == "string" and canonical ~= "" then
			target = canonical
			if label == nil or label == origTarget then
				label = canonical
			end
		end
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
	if not (self.addon and self.addon.worldDrawerOpen) and type(self.currentViewId) == "string" and string.sub(self.currentViewId, 1, 6) == "GROUP:" then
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
	self:SyncNativeBoxTargetForLockdown(self.target)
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
		or parsed.chatType == "RAID_WARNING" or parsed.chatType == "INSTANCE_CHAT" or parsed.chatType == "SAY" or parsed.chatType == "YELL"
	then
		self.lastSocialTarget = {
			chatType = parsed.chatType,
			label = parsed.label or parsed.chatType,
		}
	end
	if not (self.addon and self.addon.worldDrawerOpen) and type(self.currentViewId) == "string" and string.sub(self.currentViewId, 1, 6) == "GROUP:" then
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
	if self.currentViewId == "HOME" or self.currentViewId == "UTILITY" then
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
		local inInst = (self.addon and self.addon.IsInInstanceGroup and self.addon:IsInInstanceGroup())
			or (IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE))
		if inInst then
			self.target = { chatType = "INSTANCE_CHAT", label = "Instance / BG" }
			self.lastSocialTarget = { chatType = "INSTANCE_CHAT", label = "Instance / BG" }
		else
			local inRaid = IsInRaid and IsInRaid()
			local chatType = inRaid and "RAID" or "PARTY"
			local label = inRaid and "Raid" or "Party"
			self.target = { chatType = chatType, label = label }
			self.lastSocialTarget = { chatType = chatType, label = label }
		end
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
	elseif string.sub(self.currentViewId, 1, 6) == "WORLD:" then
		local info = self.addon and self.addon.GetWorldChannelInfo and self.addon:GetWorldChannelInfo(self.currentViewId) or nil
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
	elseif self.currentViewId == "WHISPER:SECRET" or self.currentViewId == "BN:SECRET" then
		self.target = {
			chatType = "REPLY",
			target = nil,
			bnetID = nil,
			label = "Reply (/r)",
		}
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
	self:SyncNativeBoxTargetForLockdown(self.target)
end

function InputBar:UpdatePill()
	if not self.pillText or not self.pill then
		return
	end
	if self.nativeDockedFocused then
		self:SetDockedNativeFocusVisual(true)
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

	self.inChatLockdown = self:IsChatMessagingLockdown()
	if LANGUAGE_SUPPORTED_CHAT_TYPES[t.chatType] and not self.inChatLockdown then
		local _, activeLangName = self:GetActiveSpokenLanguage()
		if activeLangName then
			basePrefix = basePrefix .. " (" .. activeLangName .. ")"
		end
	end

	if self.inCombat then
		self.pillText:SetText("[Combat -> " .. basePrefix .. "] >")
	elseif self.inChatLockdown and t.chatType ~= "BN_WHISPER" then
		self.pillText:SetText("[Native -> " .. basePrefix .. "] >")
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

	if self.lockdownHint then
		local rawBoxText = self.editBox and self.editBox.GetText and self.editBox:GetText() or ""
		local boxEmpty = (not (self.addon and self.addon.IsSecret and self.addon.IsSecret(rawBoxText)))
			and (type(rawBoxText) ~= "string" or rawBoxText == "")
		if self.inChatLockdown and not focused and t.chatType ~= "BN_WHISPER" and boxEmpty then
			if self.lockdownHint.Show then
				self.lockdownHint:Show()
			end
		elseif self.lockdownHint.Hide then
			self.lockdownHint:Hide()
		end
	end

	if self.editBox and self.editBox.ClearAllPoints and self.editBox.SetPoint and self.bar then
		self.editBox:ClearAllPoints()
		self.editBox:SetPoint("LEFT", self.pillText, "RIGHT", 6, 0)
		if badgeShown and self.typingBadge then
			self.editBox:SetPoint("RIGHT", self.typingBadge, "LEFT", -6, 0)
		elseif self.emoteBtn then
			self.editBox:SetPoint("RIGHT", self.emoteBtn, "LEFT", -4, 0)
		else
			self.editBox:SetPoint("RIGHT", self.bar, "RIGHT", -6, 0)
		end
	end

	self.pill:SetWidth(math.max(36, self.pillText:GetStringWidth() or 70))
end

local function countVisibleChars(str)
	if type(str) ~= "string" or str == "" then
		return 0
	end
	local s = str
	s = string.gsub(s, "|H[^|]*|h(.-)|h", "%1")
	s = string.gsub(s, "|c%x%x%x%x%x%x%x%x", "")
	s = string.gsub(s, "|r", "")
	s = string.gsub(s, "|T[^|]*|t", "")
	s = string.gsub(s, "|A[^|]*|a", "")
	return #s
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
	local rawBytes = (not isSecret and type(rawText) == "string") and #rawText or 0
	local visibleCount = (not isSecret and type(rawText) == "string") and countVisibleChars(rawText) or 0
	local warnCount = math.max(visibleCount, rawBytes)
	self.typingBadge:SetText("[ " .. tostring(visibleCount) .. " / " .. tostring(MAX_CHAT_LETTERS) .. " ]")

	if self.inCombat or warnCount >= 250 then
		self.typingBadge:SetTextColor(1.0, 0.34, 0.28)
	elseif warnCount >= 220 then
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
	local ac = CreateFrame("Frame", "OysterChatAutoCompleteFrame", UIParent or self.bar, "BackdropTemplate")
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
	if self.autoCompleteFrame.SetFrameStrata then
		self.autoCompleteFrame:SetFrameStrata("DIALOG")
	end
	if self.autoCompleteFrame.Raise then
		self.autoCompleteFrame:Raise()
	end
	self.autoCompleteFrame:Show()
	self:RefreshAutoCompleteHighlight()
end

function InputBar:HideAutoComplete()
	self.autoCompleteVisible = false
	self.autoCompleteMatches = {}
	self.autoCompleteIndex = 1
	self.autoCompleteKind = "WHISPER"
	self.autoCompleteCommand = nil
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
		self.targetDropdownMode = nil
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
	self.targetDropdownMode = nil
	if self.targetDropdown and self.targetDropdown.Hide then
		self.targetDropdown:Hide()
	end
	if self.targetDropdownCatcher and self.targetDropdownCatcher.Hide then
		self.targetDropdownCatcher:Hide()
	end
end

function InputBar:GetAvailableLanguages()
	local isSecret = self.addon and self.addon.IsSecret or function() return false end
	local defaultName, defaultId = nil, nil
	if type(GetDefaultLanguage) == "function" then
		local okDef, dName, dId = pcall(GetDefaultLanguage, "player")
		if okDef then
			if not isSecret(dName) and type(dName) == "string" and dName ~= "" then
				defaultName = dName
			end
			if not isSecret(dId) and type(dId) == "number" and dId > 0 then
				defaultId = dId
			end
		end
	end

	local langs = {}
	local seenIds = {}
	local seenNames = {}
	local hasDefault = false
	local lowerDefault = defaultName and string.lower(defaultName) or nil

	if type(GetNumLanguages) == "function" and type(GetLanguageByIndex) == "function" then
		local okNum, num = pcall(GetNumLanguages)
		if okNum and not isSecret(num) and type(num) == "number" and num > 0 then
			for i = 1, num do
				local okLang, kName, kId = pcall(GetLanguageByIndex, i)
				if okLang and not isSecret(kName) and type(kName) == "string" and kName ~= "" then
					local safeId = (not isSecret(kId) and type(kId) == "number" and kId > 0) and kId or nil
					local lowerName = string.lower(kName)
					local dup = (safeId and seenIds[safeId]) or seenNames[lowerName]
					if not dup then
						if safeId then
							seenIds[safeId] = true
						end
						seenNames[lowerName] = true
						local isDefault = (defaultId and safeId and safeId == defaultId)
							or (lowerDefault and lowerName == lowerDefault)
							or false
						if isDefault then
							hasDefault = true
						end
						table.insert(langs, {
							id = safeId,
							name = kName,
							isDefault = isDefault,
						})
					end
				end
			end
		end
	end

	if not hasDefault and #langs >= 1 then
		langs[1].isDefault = true
	end
	return langs
end

function InputBar:GetActiveSpokenLanguage()
	if self.selectedLanguageId == nil and self.selectedLanguageName == nil then
		return nil, nil
	end
	local lowerSelected = (type(self.selectedLanguageName) == "string") and string.lower(self.selectedLanguageName) or nil
	local langs = self:GetAvailableLanguages()
	for _, lang in ipairs(langs) do
		local idMatch = (self.selectedLanguageId ~= nil and lang.id ~= nil and lang.id == self.selectedLanguageId)
		local nameMatch = (lowerSelected ~= nil and string.lower(lang.name) == lowerSelected)
		if idMatch or nameMatch then
			if lang.isDefault then
				self.selectedLanguageId = nil
				self.selectedLanguageName = nil
				return nil, nil
			end
			return lang.id, lang.name
		end
	end
	self.selectedLanguageId = nil
	self.selectedLanguageName = nil
	return nil, nil
end

function InputBar:SetSelectedLanguage(langId, langName, isDefault)
	if isDefault or (langId == nil and langName == nil) then
		self.selectedLanguageId = nil
		self.selectedLanguageName = nil
	else
		self.selectedLanguageId = langId
		self.selectedLanguageName = langName
	end
	self:UpdatePill()
end

function InputBar:CanSelectLanguage()
	if self:IsChatMessagingLockdown() then
		return false
	end
	local chatType = self.target and self.target.chatType
	if not LANGUAGE_SUPPORTED_CHAT_TYPES[chatType] then
		return false
	end
	return #self:GetAvailableLanguages() >= 2
end

function InputBar:GetOrCreateDropdownRow(dd, index, rowHeight)
	local row = self.targetDropdownRows[index]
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
			if b.langOpt then
				local chosen = b.langOpt
				self:HideTargetDropdown()
				self:SetSelectedLanguage(chosen.id, chosen.name, chosen.isDefault)
			elseif b.targetOpt then
				local chosen = b.targetOpt
				self:HideTargetDropdown()
				self:SetTarget(chosen.chatType, chosen.target, chosen.bnetID, chosen.label, true)
			end
		end)
		self.targetDropdownRows[index] = row
	end
	return row
end

function InputBar:HasSelectableTargets(targets)
	if type(targets) ~= "table" or #targets == 0 then
		return false
	end
	if #targets >= 2 then
		return true
	end
	local opt = targets[1]
	local cur = self.target or {}
	local isSame = (opt.chatType == cur.chatType) and (opt.chatType ~= "CHANNEL" or opt.target == cur.target)
	return not isSame
end

function InputBar:ToggleTargetDropdown()
	if self.targetDropdownVisible and self.targetDropdownMode == "TARGET" then
		self:HideTargetDropdown()
		return
	end
	local targets = self.addon and self.addon.GetSendTargetsForView and self.addon:GetSendTargetsForView(self.currentViewId)
	if not self:HasSelectableTargets(targets) then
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
		local row = self:GetOrCreateDropdownRow(dd, i, rowHeight)
		row.langOpt = nil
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
	self.targetDropdownMode = "TARGET"
	self.targetDropdownVisible = true
end

function InputBar:ToggleLanguageDropdown()
	if self.targetDropdownVisible and self.targetDropdownMode == "LANGUAGE" then
		self:HideTargetDropdown()
		return
	end
	if not self:CanSelectLanguage() then
		self:HideTargetDropdown()
		return
	end

	self:HideAutoComplete()
	local dd = self:EnsureTargetDropdown()
	for _, row in ipairs(self.targetDropdownRows) do
		row:Hide()
	end

	local langs = self:GetAvailableLanguages()
	local activeId, activeName = self:GetActiveSpokenLanguage()
	local maxWidth = 140
	local rowHeight = 20
	for i, lang in ipairs(langs) do
		local row = self:GetOrCreateDropdownRow(dd, i, rowHeight)
		row.targetOpt = nil
		row.langOpt = lang
		local isActive = (activeId == nil and activeName == nil and lang.isDefault)
			or (activeId ~= nil and lang.id == activeId)
			or (activeName ~= nil and string.lower(lang.name) == string.lower(activeName))
		local displayText = (isActive and "> " or "  ") .. lang.name .. (lang.isDefault and " (Default)" or "")
		row.label:SetText(displayText)
		if isActive then
			row.label:SetTextColor(1.0, 0.88, 0.45)
		else
			row.label:SetTextColor(0.88, 0.88, 0.92)
		end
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

	dd:SetSize(maxWidth, 12 + #langs * rowHeight)
	dd:ClearAllPoints()
	dd:SetPoint("BOTTOMLEFT", self.bar, "TOPLEFT", 0, 4)
	if self.targetDropdownCatcher and self.targetDropdownCatcher.Show then
		self.targetDropdownCatcher:Show()
	end
	dd:Show()
	self.targetDropdownMode = "LANGUAGE"
	self.targetDropdownVisible = true
end

function InputBar:CommitAutoCompleteCandidate(candidate)
	if not candidate then
		return
	end
	if self.autoCompleteKind == "INVITE" then
		local targetName = candidate.name or candidate.displayName or ""
		local cmd = self.autoCompleteCommand or "/inv"
		local filled = cmd .. " " .. targetName
		self:HideAutoComplete()
		if self.editBox then
			self:SetEditBoxText(filled, #filled)
			self.editBox:SetFocus()
		end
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
		self:UpdatePill()
	end
	if self.editBox then
		self:SetEditBoxText("", 0)
		self.editBox:SetFocus()
	end
end

function InputBar:GetCachedWhisperCandidates()
	if self.cachedWhisperCandidates == nil then
		self.cachedWhisperCandidates = self.addon and self.addon.GetWhisperCandidates and self.addon:GetWhisperCandidates() or {}
	end
	return self.cachedWhisperCandidates
end

function InputBar:UpdateAutoComplete(text)
	local acMod = (ns and ns.AutoComplete) or (self.addon and self.addon.AutoComplete)
	if not acMod or not acMod.FilterCandidates then
		self:HideAutoComplete()
		return
	end
	local isSecretFn = self.addon and self.addon.IsSecret or nil
	local wq = nil
	if acMod.ExtractSlashNameQuery then
		wq = acMod.ExtractSlashNameQuery(text, isSecretFn)
	elseif acMod.ExtractWhisperQuery then
		wq = acMod.ExtractWhisperQuery(text, isSecretFn)
		if wq then
			wq.kind = "WHISPER"
		end
	end
	if not wq then
		self:HideAutoComplete()
		return
	end
	local candidates = self:GetCachedWhisperCandidates()
	local matches = acMod.FilterCandidates(candidates, wq.query, {
		maxResults = MAX_AUTOCOMPLETE_ROWS,
		excludeBNet = (wq.kind == "INVITE"),
	}, isSecretFn)
	if #matches > 0 then
		self.autoCompleteKind = wq.kind or "WHISPER"
		self.autoCompleteCommand = wq.command
		self:ShowAutoComplete(matches)
	else
		self:HideAutoComplete()
	end
end

function InputBar:EnsureSecureSlashPrompt()
	if self.secureSlashButton then
		return self.secureSlashButton
	end
	if InCombatLockdown and InCombatLockdown() then
		return nil
	end
	local owner = CreateFrame("Frame", "OysterChatSecureSlashOwner", UIParent)
	local btn = CreateFrame("Button", "OysterChatSecureSlashButton", UIParent, "SecureActionButtonTemplate,BackdropTemplate")
	btn:SetFrameStrata("DIALOG")
	btn:SetSize(320, 24)
	btn:SetPoint("CENTER", UIParent, "CENTER", 0, -120)
	if btn.SetBackdrop then
		btn:SetBackdrop({
			bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true,
			tileSize = 12,
			edgeSize = 10,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		btn:SetBackdropColor(0.08, 0.08, 0.12, 0.96)
		btn:SetBackdropBorderColor(0.88, 0.72, 0.24, 0.95)
	end
	if btn.RegisterForClicks then
		btn:RegisterForClicks("AnyDown")
	end
	if btn.SetAttribute then
		btn:SetAttribute("type", "macro")
		btn:SetAttribute("macrotext", "")
		btn:SetAttribute("useOnKeyDown", true)
	end

	local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	label:SetPoint("LEFT", btn, "LEFT", 8, 0)
	label:SetPoint("RIGHT", btn, "RIGHT", -84, 0)
	if label.SetJustifyH then
		label:SetJustifyH("LEFT")
	end
	if label.SetWordWrap then
		label:SetWordWrap(false)
	end
	btn.label = label

	local hint = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	hint:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
	hint:SetText("|cff999999Esc to cancel|r")
	btn.hint = hint

	btn:SetScript("PostClick", function(_, _, down)
		if down == false then
			return
		end
		self:DismissSecureSlashPrompt()
	end)
	if btn.Hide then
		btn:Hide()
	end

	local cancelBtn = CreateFrame("Button", "OysterChatSecureSlashCancelButton", UIParent)
	if cancelBtn.Hide then
		cancelBtn:Hide()
	end
	if cancelBtn.RegisterForClicks then
		cancelBtn:RegisterForClicks("AnyDown")
	end
	cancelBtn:SetScript("OnClick", function(_, _, down)
		if down == false then
			return
		end
		self:DismissSecureSlashPrompt()
	end)

	self.secureSlashOwner = owner
	self.secureSlashButton = btn
	self.secureSlashCancelButton = cancelBtn
	return btn
end

function InputBar:DismissSecureSlashPrompt()
	self.secureSlashToken = (self.secureSlashToken or 0) + 1
	self.secureSlashActive = false
	if InCombatLockdown and InCombatLockdown() then
		self.pendingSecureSlashCleanup = true
		if self.secureSlashButton and self.secureSlashButton.SetAlpha then
			self.secureSlashButton:SetAlpha(0)
		end
		return false
	end
	self.pendingSecureSlashCleanup = false
	if self.secureSlashOwner and type(ClearOverrideBindings) == "function" then
		pcall(ClearOverrideBindings, self.secureSlashOwner)
	end
	if self.secureSlashButton then
		if self.secureSlashButton.SetAttribute then
			pcall(self.secureSlashButton.SetAttribute, self.secureSlashButton, "macrotext", "")
		end
		if self.secureSlashButton.SetAlpha then
			self.secureSlashButton:SetAlpha(1)
		end
		if self.secureSlashButton.Hide then
			self.secureSlashButton:Hide()
		end
	end
	return true
end

function InputBar:PositionSecureSlashPrompt()
	local btn = self.secureSlashButton
	if not btn or (InCombatLockdown and InCombatLockdown()) then
		return
	end
	local bar = self.bar
	local isSecret = self.addon and self.addon.IsSecret
	local left = bar and bar.GetLeft and bar:GetLeft() or nil
	local top = bar and bar.GetTop and bar:GetTop() or nil
	local width = bar and bar.GetWidth and bar:GetWidth() or nil
	if (isSecret and (isSecret(left) or isSecret(top) or isSecret(width)))
		or type(left) ~= "number" or type(top) ~= "number" or type(width) ~= "number" or width <= 0
	then
		btn:ClearAllPoints()
		btn:SetSize(320, 24)
		btn:SetPoint("CENTER", UIParent, "CENTER", 0, -120)
		return
	end
	local barScale = (bar.GetEffectiveScale and bar:GetEffectiveScale()) or 1
	local uiScale = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
	if (isSecret and (isSecret(barScale) or isSecret(uiScale)))
		or type(barScale) ~= "number" or type(uiScale) ~= "number" or uiScale <= 0
	then
		barScale = 1
		uiScale = 1
	end
	local ratio = barScale / uiScale
	btn:ClearAllPoints()
	btn:SetWidth(width * ratio)
	btn:SetHeight(24)
	btn:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * ratio, (top * ratio) + 4)
end

function InputBar:ArmSecureSlashPrompt(text)
	if InCombatLockdown and InCombatLockdown() then
		if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
			DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00[OysterChat]|r Cannot run protected command " .. tostring(text) .. " during combat.")
		end
		return false
	end
	local btn = self:EnsureSecureSlashPrompt()
	if not btn then
		return false
	end
	self:PositionSecureSlashPrompt()
	self.secureSlashToken = (self.secureSlashToken or 0) + 1
	local token = self.secureSlashToken
	self.secureSlashActive = true
	self.pendingSecureSlashCleanup = false

	if btn.SetAttribute then
		btn:SetAttribute("type", "macro")
		btn:SetAttribute("macrotext", text)
		btn:SetAttribute("useOnKeyDown", true)
	end
	if btn.label and btn.label.SetText then
		local display = text
		if #display > 56 then
			display = string.sub(display, 1, 53) .. "..."
		end
		btn.label:SetText("|cffffd100[Enter / Click]|r " .. display)
	end
	if btn.SetAlpha then
		btn:SetAlpha(1)
	end
	if btn.Show then
		btn:Show()
	end

	if self.secureSlashOwner and type(SetOverrideBindingClick) == "function" then
		if type(ClearOverrideBindings) == "function" then
			pcall(ClearOverrideBindings, self.secureSlashOwner)
		end
		local bound = {}
		local function bindEnterKey(k)
			if type(k) == "string" and k ~= "" and not bound[k] then
				bound[k] = true
				pcall(SetOverrideBindingClick, self.secureSlashOwner, true, k, "OysterChatSecureSlashButton", "LeftButton")
			end
		end
		bindEnterKey("ENTER")
		bindEnterKey("NUMPADENTER")
		if type(GetBindingKey) == "function" then
			local okKeys, k1, k2 = pcall(GetBindingKey, "OPENCHAT")
			if okKeys then
				bindEnterKey(k1)
				bindEnterKey(k2)
			end
		end
		pcall(SetOverrideBindingClick, self.secureSlashOwner, true, "ESCAPE", "OysterChatSecureSlashCancelButton", "LeftButton")
	end

	if C_Timer and C_Timer.After then
		C_Timer.After(10, function()
			if self.secureSlashToken == token and self.secureSlashActive then
				self:DismissSecureSlashPrompt()
			end
		end)
	end
	return true
end

function InputBar:EnsureEmoteTray()
	if self.emoteTray then
		return self.emoteTray
	end
	if not CreateFrame then
		return nil
	end

	local COLS = 8
	local BTN_SIZE = 26
	local BTN_GAP = 3
	local PAD_X = 8
	local PAD_Y = 8
	local HEADER_H = 16
	local gridW = (COLS * BTN_SIZE) + ((COLS - 1) * BTN_GAP)
	local trayW = gridW + (PAD_X * 2) + 8
	local scrollViewH = (3 * BTN_SIZE) + (2 * BTN_GAP)
	local trayH = PAD_Y + HEADER_H + 3 + BTN_SIZE + 8 + 1 + 6 + HEADER_H + 3 + scrollViewH + PAD_Y

	local tray = CreateFrame("Frame", "OysterChatEmoteTray", UIParent or self.bar, "BackdropTemplate")
	tray:SetSize(trayW, trayH)
	tray:SetFrameStrata("DIALOG")
	tray:SetFrameLevel(100)
	if tray.SetClampedToScreen then
		tray:SetClampedToScreen(true)
	end
	if tray.EnableMouse then
		tray:EnableMouse(true)
	end
	if tray.SetBackdrop then
		tray:SetBackdrop({
			bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true,
			tileSize = 12,
			edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		tray:SetBackdropColor(0.06, 0.06, 0.09, 0.96)
		tray:SetBackdropBorderColor(0.78, 0.64, 0.28, 0.95)
	end
	tray:Hide()

	if type(UISpecialFrames) == "table" then
		local exists = false
		for i = 1, #UISpecialFrames do
			if UISpecialFrames[i] == "OysterChatEmoteTray" then
				exists = true
				break
			end
		end
		if not exists then
			table.insert(UISpecialFrames, "OysterChatEmoteTray")
		end
	end

	local function createEmoteIconButton(parent, item, cropIcon)
		local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
		btn:SetSize(BTN_SIZE, BTN_SIZE)
		if btn.RegisterForClicks then
			btn:RegisterForClicks("LeftButtonUp")
		end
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
			btn:SetBackdropBorderColor(0.35, 0.35, 0.42, 0.65)
		end
		local tex = btn:CreateTexture(nil, "ARTWORK")
		tex:SetSize(20, 20)
		tex:SetPoint("CENTER", 0, 0)
		tex:SetTexture(item.icon)
		if cropIcon and tex.SetTexCoord then
			tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		end
		btn.icon = tex
		btn.emoteTag = item.tag
		btn.emoteLabel = item.label

		btn:SetScript("OnClick", function(b)
			self:HideEmoteTray()
			self:InsertEmoteTag(b.emoteTag)
		end)
		btn:SetScript("OnEnter", function(b)
			if b.SetBackdropColor then
				b:SetBackdropColor(0.22, 0.20, 0.12, 0.98)
			end
			if b.SetBackdropBorderColor then
				b:SetBackdropBorderColor(0.95, 0.78, 0.32, 1.0)
			end
			if GameTooltip then
				GameTooltip:SetOwner(b, "ANCHOR_TOP")
				GameTooltip:AddLine(b.emoteLabel or b.emoteTag, 1, 0.85, 0.25)
				GameTooltip:AddLine("{" .. b.emoteTag .. "}", 0.72, 0.76, 0.84)
				GameTooltip:Show()
			end
		end)
		btn:SetScript("OnLeave", function(b)
			if b.SetBackdropColor then
				b:SetBackdropColor(0.12, 0.12, 0.16, 0.90)
			end
			if b.SetBackdropBorderColor then
				b:SetBackdropBorderColor(0.35, 0.35, 0.42, 0.65)
			end
			if GameTooltip then
				GameTooltip:Hide()
			end
		end)
		return btn
	end

	-- Section 1: Default Blizzard Emotes
	local blizzHeader = tray:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	blizzHeader:SetPoint("TOPLEFT", tray, "TOPLEFT", PAD_X, -PAD_Y)
	blizzHeader:SetText("Default Blizzard Emotes")
	blizzHeader:SetTextColor(0.95, 0.84, 0.50)

	local blizzY = -(PAD_Y + HEADER_H + 3)
	local blizzList = (ns.Reactions and ns.Reactions.BLIZZARD_EMOTES) or {}
	self.blizzardEmoteButtons = {}
	for i = 1, #blizzList do
		local btn = createEmoteIconButton(tray, blizzList[i], false)
		btn:SetPoint("TOPLEFT", tray, "TOPLEFT", PAD_X + (i - 1) * (BTN_SIZE + BTN_GAP), blizzY)
		self.blizzardEmoteButtons[i] = btn
	end

	-- Divider
	local dividerY = blizzY - BTN_SIZE - 8
	local divider = tray:CreateTexture(nil, "ARTWORK")
	divider:SetHeight(1)
	divider:SetPoint("TOPLEFT", tray, "TOPLEFT", PAD_X, dividerY)
	divider:SetPoint("TOPRIGHT", tray, "TOPRIGHT", -PAD_X, dividerY)
	divider:SetColorTexture(0.55, 0.45, 0.22, 0.55)

	-- Section 2: OysterChat Emotes (scrollable grid)
	local oysterHeaderY = dividerY - 7
	local oysterHeader = tray:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	oysterHeader:SetPoint("TOPLEFT", tray, "TOPLEFT", PAD_X, oysterHeaderY)
	oysterHeader:SetText("OysterChat Emotes")
	oysterHeader:SetTextColor(0.95, 0.84, 0.50)

	local scrollTopY = oysterHeaderY - HEADER_H - 3
	local scrollFrame = CreateFrame("ScrollFrame", nil, tray)
	scrollFrame:SetPoint("TOPLEFT", tray, "TOPLEFT", PAD_X, scrollTopY)
	scrollFrame:SetSize(gridW + 4, scrollViewH)
	if scrollFrame.EnableMouseWheel then
		scrollFrame:EnableMouseWheel(true)
	end

	local oysterList = (ns.Reactions and ns.Reactions.OYSTER_EMOTES) or {}
	local totalRows = math.max(1, math.ceil(#oysterList / COLS))
	local contentH = (totalRows * BTN_SIZE) + (math.max(0, totalRows - 1) * BTN_GAP)

	local content = CreateFrame("Frame", nil, scrollFrame)
	content:SetSize(gridW, contentH)
	if scrollFrame.SetScrollChild then
		scrollFrame:SetScrollChild(content)
	end

	self.oysterEmoteButtons = {}
	for i = 1, #oysterList do
		local idx = i - 1
		local col = idx % COLS
		local row = math.floor(idx / COLS)
		local btn = createEmoteIconButton(content, oysterList[i], true)
		btn:SetPoint("TOPLEFT", content, "TOPLEFT", col * (BTN_SIZE + BTN_GAP), -(row * (BTN_SIZE + BTN_GAP)))
		self.oysterEmoteButtons[i] = btn
	end

	local maxScroll = math.max(0, contentH - scrollViewH)
	if scrollFrame.SetScript then
		scrollFrame:SetScript("OnMouseWheel", function(sf, delta)
			local cur = (sf.GetVerticalScroll and sf:GetVerticalScroll()) or 0
			local step = BTN_SIZE + BTN_GAP
			local nextVal = cur - (delta * step)
			if nextVal < 0 then
				nextVal = 0
			elseif nextVal > maxScroll then
				nextVal = maxScroll
			end
			if sf.SetVerticalScroll then
				sf:SetVerticalScroll(nextVal)
			end
		end)
	end
	self.emoteScrollFrame = scrollFrame
	self.emoteScrollMax = maxScroll

	if tray.RegisterEvent and tray.SetScript then
		tray:SetScript("OnShow", function(f)
			self.emoteTrayVisible = true
			pcall(f.RegisterEvent, f, "GLOBAL_MOUSE_DOWN")
		end)
		tray:SetScript("OnHide", function(f)
			self.emoteTrayVisible = false
			pcall(f.UnregisterEvent, f, "GLOBAL_MOUSE_DOWN")
			if GameTooltip and GameTooltip.Hide then
				GameTooltip:Hide()
			end
		end)
		tray:SetScript("OnEvent", function(f, event)
			if event == "GLOBAL_MOUSE_DOWN" and f:IsShown() then
				local overTray = f.IsMouseOver and f:IsMouseOver()
				local overBtn = self.emoteBtn and self.emoteBtn.IsMouseOver and self.emoteBtn:IsMouseOver()
				if not overTray and not overBtn then
					self:HideEmoteTray()
				end
			end
		end)
	end

	self.emoteTray = tray
	return tray
end

function InputBar:HideEmoteTray()
	self.emoteTrayVisible = false
	if self.emoteTray then
		self.emoteTray:Hide()
	end
end

function InputBar:ToggleEmoteTray()
	if self.emoteTrayVisible then
		self:HideEmoteTray()
		return false
	end
	self:HideTargetDropdown()
	self:HideAutoComplete()
	local tray = self:EnsureEmoteTray()
	if not tray then
		return false
	end
	if self.emoteScrollFrame and self.emoteScrollFrame.SetVerticalScroll then
		self.emoteScrollFrame:SetVerticalScroll(0)
	end
	if self.emoteBtn and tray.ClearAllPoints and tray.SetPoint then
		tray:ClearAllPoints()
		tray:SetPoint("BOTTOMRIGHT", self.emoteBtn, "TOPRIGHT", 0, 4)
	end
	tray:Show()
	self.emoteTrayVisible = true
	return true
end

function InputBar:InsertEmoteTag(tag)
	if not self.editBox or (self.addon and self.addon.IsSecret and self.addon.IsSecret(tag)) then
		return false
	end
	if type(tag) ~= "string" or tag == "" then
		return false
	end
	local token = "{" .. tag .. "} "
	local rawText = self.editBox.GetText and self.editBox:GetText() or ""
	if self.addon and self.addon.IsSecret and self.addon.IsSecret(rawText) then
		return false
	end
	local currentText = (type(rawText) == "string") and rawText or ""
	local cursor = (self.editBox.GetCursorPosition and self.editBox:GetCursorPosition()) or #currentText
	if type(cursor) ~= "number" or cursor < 0 then
		cursor = #currentText
	elseif cursor > #currentText then
		cursor = #currentText
	end
	local prefix = string.sub(currentText, 1, cursor)
	local suffix = string.sub(currentText, cursor + 1)
	local newText = prefix .. token .. suffix
	local newCursor = #prefix + #token
	self:SetEditBoxText(newText, newCursor)
	self.lastUserText = newText
	self.lastUserCursor = newCursor
	if self.editBox.SetFocus then
		self.editBox:SetFocus()
	end
	if self.editBox.SetCursorPosition then
		self.editBox:SetCursorPosition(newCursor)
	end
	return true
end

function InputBar:OnCombatStart()
	self.inCombat = true
	if self.secureSlashActive then
		self:DismissSecureSlashPrompt()
	end
	if not self.nativeDockedFocused and not self.nativeBoxActive then
		self.allowNativeChatOnce = false
	end
	local shouldClose = self.addon and self.addon.IsAutoCloseInputOnCombat
		and self.addon:IsAutoCloseInputOnCombat() == true
	if shouldClose then
		self:HideAutoComplete()
		if self.editBox then
			self.editBox:ClearFocus()
			self.editBox:EnableMouse(true)
		end
		self.isFocused = false
	elseif self.editBox and self.editBox.EnableMouse then
		self.editBox:EnableMouse(true)
	end
	self:UpdatePill()
end

function InputBar:OnCombatEnd()
	self.inCombat = false
	self.pendingCombatSlash = nil
	if self.pendingSecureSlashCleanup then
		self:DismissSecureSlashPrompt()
	end
	if self.editBox then
		self.editBox:EnableMouse(true)
	end
	if self.pendingNativeDockSync then
		self:SyncNativeEditBoxDock()
	end
	self:UpdatePill()
end

function InputBar:ClearFocus()
	self.cachedWhisperCandidates = nil
	self.slashKeyOpenedAt = nil
	self.replyKeyOpenedAt = nil
	self.replyKeyBaseText = nil
	self.isFocused = false
	self.pendingCombatSlash = nil
	self:HideAutoComplete()
	if self.editBox and self.editBox.ClearFocus then
		self.editBox:ClearFocus()
	end
	self:UpdatePill()
end

function InputBar:Focus(prefillText)
	if self.secureSlashActive then
		self:DismissSecureSlashPrompt()
	end
	if self.editBox then
		if not (self.addon and self.addon.IsSecret and self.addon.IsSecret(prefillText))
			and type(prefillText) == "string" and prefillText ~= ""
		then
			self:SetEditBoxText(prefillText, #prefillText)
		else
			local existing = (self.editBox.GetText and self.editBox:GetText()) or ""
			if not (self.addon and self.addon.IsSecret and self.addon.IsSecret(existing)) and type(existing) == "string" then
				self.lastUserText = existing
				self.lastUserCursor = #existing
				if self.editBox.SetCursorPosition then
					self.editBox:SetCursorPosition(#existing)
				end
			end
		end
		self.editBox:SetFocus()
	end
end
