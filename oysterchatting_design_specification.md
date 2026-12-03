# OysterChatting — Addon Design Specification

## 1. Overview & Aesthetic
* **Addon Name:** `OysterChatting`
* **Target Client:** World of Warcraft: Forever (Retail 12.0+ / Midnight Lua API, `Interface: 120001`)
* **Theme & Icon:** Blizzard Classic aesthetic—dark translucent backdrop (`0.05, 0.05, 0.07, 0.85`), classic gold-trimmed tooltip/dialog borders (`Interface\Tooltips\UI-Tooltip-Border` via Retail `"BackdropTemplate"`), and standard Blizzard fonts (`ChatFontNormal`, `GameFontNormalSmall`). Uses the Classic clam/oyster icon (e.g., `Interface\Icons\INV_Misc_Shell_03` — verify exact Goblin Deviled Clams texture in-game) for the header badge, minimap button, and CurseForge icon.
* **Core Philosophy:** Keep high-signal social chat calm, persistent, and always readable; separate system/loot noise into its own window; tuck General/Trade into an on-demand swap view with keyword alerts—all while remaining 100% compliant with Midnight 12.0+ Secret Values and combat lockdown rules.

---

## 2. UI Layout & Windows

### A. Main Social Window (Always Readable, No Idle Fade)
A movable, resizable frame (using `"BackdropTemplate"`) split into a **Left Sidebar** and a **Right Message Pane**.

```text
┌────────────────────────────────────────────────────────────────┐
│ [🐚 OysterChatting]             [Focus: -G]   [ World / Trade ]│ ← Glows on keyword hit
├──────────────────┬─────────────────────────────────────────────┤
│ CHANNELS         │ # Home (Guild, Party, Raid, Say)            │
│  ★ Home          │ [12:04] [G] Tankbro: Anyone up for Strat?   │
│  # Guild     (2) │ [12:05] [P] Healer: Ready check in 1m       │
│  # Party / Raid  │                                             │
│  # Say / Yell    │                                             │
│                  │                                             │
│ DIRECT MESSAGES  │                                             │
│  ● Thrall   (1) ×│                                             │
│  ● Jaina (BN)   ×│                                             │
│                  ├─────────────────────────────────────────────┤
│                  │ [Home -> Guild] > Type message or /p, /w... │
└──────────────────┴─────────────────────────────────────────────┘
```

1. **Combined "Home" Feed (Default View):**
   * Aggregates **Guild, Party, Raid, Say, and Yell** by default (configurable in settings).
   * **Quick-Strip / Focus Toggle:** Compact filter pills (e.g., `[G] [P] [R] [S]`) in the header bar let you 1-click mute/strip a noisy channel (like Guild during a Raid) out of Home without losing focus. Stripped messages still accumulate in their individual sidebar channel with an unread indicator.
2. **Individual Sidebar Channels:**
   * Dedicated entries for **Guild**, **Party/Raid**, and **Say/Yell** so you can view any single stream cleanly.
3. **Direct Messages (DM) List:**
   * Automatically creates a per-person thread for incoming/outgoing **Whispers** (`CHAT_MSG_WHISPER`, `CHAT_MSG_WHISPER_INFORM`) and **Battle.net Whispers** (`CHAT_MSG_BN_WHISPER`, `CHAT_MSG_BN_WHISPER_INFORM`, resolved via `C_BattleNet.GetAccountInfoByID`).
   * Shows an unread badge count and subtle highlight on new messages.
   * **Manual Dismiss:** Hovering a DM entry reveals an `×` button to close it.
   * **Auto-Dismiss:** DMs with no activity for a configurable timeout (default: **5 minutes**) automatically clear from the sidebar (history remains saved if they whisper again).

### B. World / Trade Drawer (Swap-in-Place)
* Toggled via a button in the top-right of the Main Window (or a keybind).
* **Swaps the right-hand message pane in-place** to show **General, Trade, Services, and LookingForGroup**.
* **Live Search / Filter Bar:** A text box at the top of the World view filters non-secret scrollback in real time (e.g., typing `Strat` or `enchant` shows only matching lines).
* **Keyword Watcher (Toggleable):** A small toggle icon enables/disables keyword monitoring. When enabled and a configured keyword appears in non-secret World/Trade chat while the drawer is closed, the World button pulses/glows subtly.

### C. Secondary Utility Window (Loot / XP / System)
* A separate, smaller, independently movable and resizable frame (using `"BackdropTemplate"`, positioned on the opposite side of the screen).
* Captures **Loot, XP, Money, Skill-ups, Reputation, and System messages** (`CHAT_MSG_LOOT`, `CHAT_MSG_COMBAT_XP_GAIN`, `CHAT_MSG_MONEY`, `CHAT_MSG_SKILL`, `CHAT_MSG_SYSTEM`).
* Keeps the main social window 100% free of system clutter while remaining glanceable.

### D. Floating Toast Notifications
* Triggered by **incoming Whispers (character or BNet)** and **configurable mentions** (e.g., your character name or custom nicknames) in Guild/Party/Raid.
* Appears at a movable anchor (default: top-center or upper-side of screen) and auto-dismisses after ~5 seconds.
* **Click Action:** Clicking the toast immediately selects that DM or channel in the Main Window and focuses the input box.
* **Combat Safety:** Listens to `PLAYER_REGEN_DISABLED` and `PLAYER_REGEN_ENABLED` to set `toastFrame:EnableMouse(false)` during combat (making toasts completely click-through) and re-enables mouse interaction out of combat.

---

## 3. Input Box, Slash Commands & Combat Fallback
* **Context-Locked Default (Out of Combat):** Pressing `Enter` always targets the currently selected channel or DM thread—eliminating accidental replies to the wrong person.
* **Home Feed Target:** When viewing `Home`, the input pill remembers your last-used social channel (e.g., Guild or Party) and clearly displays it (`[Guild] >`).
* **Slash Command Override:** Typing `/g `, `/p `, `/ra `, `/rw `, `/s `, `/y `, `/r `, or `/w Name ` immediately switches the input pill to that target, even if you are currently inside a DM thread.
* **Combat Fallback (12.0+ Requirement):** Because chat `EditBox` operations are protected in combat, on `PLAYER_REGEN_DISABLED` the custom `InputBar` pauses and seamlessly hands chat input back to Blizzard's native `ChatFrame1EditBox`. On `PLAYER_REGEN_ENABLED`, `OysterChatting` resumes control of the custom `InputBar`.
* **Native Link Insertion:** Hook `ChatEdit_InsertLink` out of combat so Shift-clicking items, quests, or achievements inserts links into the custom `InputBar`. Also provide a quick fallback hotkey (e.g., `Ctrl+Enter`) to open Blizzard's native `ChatFrame1EditBox` directly at any time.
* **Hardware Event Compliance:** Messages are dispatched inside `EditBox:OnEnterPressed` via `SendChatMessage()` / `BNSendWhisper()` so protected chat calls work reliably.

---

## 4. Persistence & SavedVariables Schema
Store the last **50 non-secret messages** per channel/DM in `OysterChattingDB` so `/reload` and relogs never wipe active conversations.

```lua
OysterChattingDB = {
  profile = {
    homeChannels = { GUILD = true, PARTY = true, RAID = true, SAY = true, YELL = true },
    dmAutoDismissSeconds = 300, -- 5 minutes
    maxHistoryPerChannel = 50,
    keywordWatchEnabled = true,
    keywords = { "strat", "scholo", "enchant" },
    mentions = { "Pulleda" }, -- auto-seeded with UnitName("player")
    toastDuration = 5,
    suppressDefaultChat = true,
    positions = { main = {}, utility = {}, toast = {} },
  },
  history = {
    -- keyed by channelId ("GUILD", "PARTY", "WHISPER:Thrall", "BN:12345", "WORLD", "UTILITY")
    -- array of { ts, author, text, event, color, bnetID }
    -- NOTE: Secret values are NEVER serialized into history.
  }
}
```

---

## 5. Recommended Modular File Layout
```text
OysterChatting/
├── OysterChatting.toc          # Interface: 120001, SavedVariables: OysterChattingDB
├── Core/
│   ├── History.lua             # Pure Lua 50-message ring buffer & secret-safe guards
│   ├── Router.lua              # Pure Lua event-to-channel routing & Home aggregation
│   ├── SlashParser.lua         # Pure Lua slash-command override parser (/g, /p, /w, etc.)
│   └── KeywordMatcher.lua      # Pure Lua secret-safe, case-insensitive keyword & mention matcher
├── Init.lua                    # WoW event bus, DB init, wiring Core to UI, Edit Mode-safe suppression
├── UI/
│   ├── MainFrame.lua           # BackdropTemplate main window, header, quick-strip toggles
│   ├── Sidebar.lua             # Channel list, DM list, unread badges, auto-dismiss ticker
│   ├── MessagePane.lua         # ScrollingMessageFrame, hyperlink handling, World swap + search bar
│   ├── InputBar.lua            # Context-locked EditBox, ChatEdit_InsertLink hook, combat fallback
│   ├── UtilityFrame.lua        # Separate movable Loot/XP/System window
│   └── Toast.lua               # Floating toast alerts + combat click-through handling
├── Config.lua                  # Slash command (/oyster) & modern Settings API panel
└── tests/
    └── test_core.lua           # Offline Lua unit test suite (including issecretvalue mock)
```

---

## 6. Key Technical Guardrails (Retail 12.0+ / Forever)
1. **Midnight 12.0+ Secret Values:** Always guard string inspection (`string.lower`, `string.find`, pattern matching) and `SavedVariables` serialization with `issecretvalue(val)`. If `text` or `author` is a secret value, pass it straight through to `ScrollingMessageFrame:AddMessage` for display and skip keyword/mention matching, search filtering, and history persistence.
2. **Retail `BackdropTemplate` & Modern APIs:**
   * Pass `"BackdropTemplate"` to `CreateFrame` for every frame using `SetBackdrop`.
   * Use `Settings.RegisterCanvasLayoutCategory` and `Settings.RegisterAddOnCategory` (never legacy `InterfaceOptions_AddCategory`).
   * Use `C_BattleNet.GetAccountInfoByID` (never legacy `BNGetFriendInfoByID`) and `C_ChatInfo` where applicable.
3. **Edit Mode-Safe Default Chat Suppression:** Never forcefully `Hide()` or reparent `ChatFrame1` in a way that taints Retail Edit Mode layouts or breaks Blizzard slash commands (`/reload`, `/who`, `/invite`, `/roll`). Suppress `ChatFrame1` non-destructively (e.g., alpha `0`, mouse disabled out of combat) while leaving `ChatFrame1EditBox` intact for the combat fallback.
4. **Hyperlinks:** Enable `SetHyperlinksEnabled(true)` on all `ScrollingMessageFrame`s and forward `OnHyperlinkClick` to `SetItemRef(link, text, button, self)` so item links, quest links, and Shift-click player names work natively.
5. **Combat Lockdown:** Never call protected frame-anchoring or secure actions during `InCombatLockdown()`. Strictly toggle `EnableMouse(false)` on toasts and fall back to `ChatFrame1EditBox` on `PLAYER_REGEN_DISABLED`, restoring normal behavior on `PLAYER_REGEN_ENABLED`.
6. **Offline Unit Tests:** Keep `Core/` modules completely decoupled from WoW frame globals and inject/mock `issecretvalue()` in `tests/test_core.lua` to verify secret values pass through safely without errors.