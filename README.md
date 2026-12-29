# OysterChat

[![CurseForge](https://img.shields.io/badge/CurseForge-Download-f16436?style=for-the-badge&logo=curseforge&logoColor=white)](https://www.curseforge.com/wow/addons/oysterchat)
[![WoW Version](https://img.shields.io/badge/WoW%3A%20Forever-1.60.1-blue?style=for-the-badge)](https://www.curseforge.com/wow/addons/oysterchat)
[![Project ID](https://img.shields.io/badge/Project%20ID-1848432-grey?style=for-the-badge)](https://www.curseforge.com/wow/addons/oysterchat)

> **Discord-style chat overhaul for World of Warcraft: Forever** — unified Home feed, DM threads, silent message reactions, Trade/LFG keyword alerts, and persistent chat history.

![OysterChat Overview](docs/media/hero2.gif)

---

## Why OysterChat?

- **Calm by default** — Guild, Officer, Party, Raid, Say, Yell, and Blizzard Communities live together in one clean Home feed while Trade/General/LFG stay tucked in an on-demand swap drawer with live search and keyword alerts.
- **Never miss a message** — Chat history persists across `/reload` and relogs, missed Guild and Officer messages backfill automatically after being offline or in a Battleground, and unread/pinned DMs never auto-dismiss.
- **Actually social** — React to messages silently with Discord-style reactions, drop raid target and WoW-themed icons from the input-bar emote tray, and see class-colored names with live online/offline/AFK/DND status.
- **Built for real combat** — Seamless combat typing, Shift+click item linking in and out of combat, zero-taint Battleground native chat mode, Midnight 12.0+ `issecretvalue()` safety, and Edit-Mode-safe default chat suppression.

---

## Key Features

### Unified Home Feed & Quick-Strip Toggles
- Combines **Guild**, **Officer**, **Party**, **Raid**, **Say**, **Yell**, **Blizzard Communities**, and optional joined custom/private channels into one chronological feed without tab clutter.
- One-click **`[G]` `[P]` `[R]` `[S]`** quick-strip pills in the header let you temporarily mute or restore any channel from Home while keeping every channel's full history intact in the sidebar.
- Configurable global and per-channel right-click toggles for whether custom channels appear in Home.
- Jump straight back to Home anytime with **`/h`** or **`/home`**.

### Silent Message Reactions & Emote Tray
- **Discord-Style Message Reactions:** React to messages with 6 built-in reactions (**Thumbs Up**, **Thumbs Down**, **Stronk**, **Confused**, **Bomb**, **RIP**).
- **Zero Chat Spam:** Reactions sync silently over addon comms (`OYSTER_RX`) across **Guild**, **Officer**, **Party**, **Raid**, **Instance**, **Whispers**, and **Battle.net Whispers** — players without OysterChat never see noisy reaction text.
- **Input-Bar Emote Tray:** Insert all **8 Blizzard raid target icons** (`{star}`, `{circle}`, `{diamond}`, `{triangle}`, `{moon}`, `{square}`, `{cross}`, `{skull}`) plus **23 WoW-themed OysterChat icons** (`{oyster}`, `{pearl}`, `{murloc}`, `{tank}`, `{healer}`, `{dps}`, `{oom}`, `{wipe}`, `{hearth}`, `{loot}`, `{rez}`, `{cheers}`, and more).

### 3-State Collapsible Sidebar & Custom Channel Groupings
- **Expanded, Compact Icon Strip, and Collapsed** sidebar modes — left-click `<` / `>` to expand/collapse (shows an unread DM badge when collapsed), or right-click `<` for the compact icon strip with first-name DM chips and hover tooltips. Mode persists across logins.
- **Custom Channel Groupings:** Combine any mix of built-in channels, individual World/Trade channels, and custom private channels into your own grouped views (`+`), alphabetically sectioned in the sidebar.
- Right-click any channel or grouping to pick from **24 built-in custom icons** or hide/unhide it.
- **Middle-click** shortcuts to collapse/expand groupings or dismiss DMs instantly.

### Direct Messages & Battle.net Whisper Integration
- Dedicated **Direct Messages** section for both **Character Whispers** and **Battle.net Whispers**, with **class-colored names**, unread badges, and live **online / offline / AFK / DND** status indicators (plus whisper errors and AFK/DND auto-replies routed straight into the DM thread).
- **Unread & Pinned Protection:** Unread and pinned DMs are never auto-dismissed (even across relogs) until read or manually dismissed.
- Right-click any DM to **Mark as Read/Unread**, **Pin**, **Dismiss**, or **Ignore**.
- Right-clicking a friend in the Blizzard Friends list → **Whisper** automatically switches OysterChat to that friend's DM thread.
- Live Whisper & Battle.net autocomplete plus **`/inv`** and **`/ginv`** autocomplete — with full support for two-word WoW: Forever character names.
- Cycle swiftly between open DMs and channel groupings with **`Tab`** / **`Shift+Tab`**.

### World / Trade Swap Drawer & Keyword Watcher

![OysterChat World / Trade Drawer](docs/media/hero.gif)

- Click **World / Trade** in the header to swap the main pane in-place to **General**, **Trade**, **Services**, and **LFG**.
- Real-time **Filter** search bar lets you instantly narrow down active scrollback (e.g., `strat`, `enchant`, `wtb`).
- Configurable **Keyword Watcher** pulses the `World / Trade` button whenever a watched phrase hits while the drawer is closed.
- Floating, movable **Toast notifications** and optional mention sounds for incoming Whispers, Battle.net messages, and name/custom mentions — click any toast to jump right into that thread.

### Persistent History & Offline Guild Backfill
- Stores recent non-secret messages per channel and DM in `SavedVariables` so `/reload` and relogs never wipe active conversations.
- Automatically **backfills missed Guild and Officer chat** from while you were offline or inside a Battleground via `C_Club` (with duplicate protection).

### Combat-Safe Typing, Item Linking & Zero-Taint BG Mode
- **Channel-Colored Input Bar:** Text and border color match the active channel (Guild green, Party blue, Whisper purple, BNet cyan, etc.), with a crisp focus outline and live **`[ # / 255 ]`** character counter.
- **Combat Typing Mode:** Entering combat pauses focus, preserves your draft, and tints the bar red (`[Combat -> ...] >`). Press `Enter` to keep typing in OysterChat, or **`Ctrl+Enter`** to open Blizzard's native chat box anytime.
- **Shift+Click Item Linking:** Insert item links from bags, loot, or chat directly into OysterChat both in and out of combat.
- **Slash-Command View Switching:** Typing `/g`, `/guild`, `/o`, `/p`, `/ra`, `/s`, `/y`, `/r`, `/w <Name>`, `/1`–`/9`, or `/h` / `/home` automatically switches the active view.
- **Zero-Taint Battleground Mode & Secret-Value Safety:** Clean native chat handling in Battlegrounds, full Midnight 12.0+ `issecretvalue()` guarding across string inspection and persistence, and Edit-Mode-safe Blizzard `ChatFrame1` suppression (automatically restores during Edit Mode).

### Loot, System & Combat Log Utility Window
- Separate, translucent, independently movable and resizable utility window with combined or tabbed **Loot & System** + **Combat Log** views.
- Captures loot, XP, money, skill-ups, reputation, system notices (including Auction House notices and `/played`), and third-party slash-command output.
- One-click **`Copy`** opens a clean plain-text popup (stripping color/link escapes while preserving item names), plus **`Clear`**.
- Includes an **auto-channel organizer** (`/oyster fixchannels`) to keep default chat channels in canonical order.
- **Minimap Button & Addon Compartment:** Left-click opens Settings; right-click toggles windows. Works standalone and with minimap button collectors (`LibDBIcon-1.0` / OneForAll).

---

## Installation & Quick Start

### Via CurseForge App (Recommended)
1. Open the **CurseForge App** and search for **OysterChat** (or visit the [CurseForge page](https://www.curseforge.com/wow/addons/oysterchat)).
2. Click **Install** for **World of Warcraft: Forever** (`1.60.1`).
3. Launch the game or type **`/reload`**.
4. Type **`/oyster config`** (or left-click the minimap button) to customize keywords, mentions, channel groupings, and sidebar behavior.

### Manual Installation
1. Download the latest release zip from [CurseForge](https://www.curseforge.com/wow/addons/oysterchat/files).
2. Extract the `OysterChat` folder into your WoW: Forever `Interface/AddOns/` directory.
3. Restart the client or run **`/reload`**.

---

## Slash Commands

| Command | Description |
| --- | --- |
| `/oyster config` (or `options`) | Open the OysterChat Settings panel |
| `/oyster show` / `/oyster hide` | Show or hide OysterChat windows |
| `/oyster reset` | Reset window and toast anchor positions |
| `/oyster minimap` | Toggle the minimap button |
| `/oyster sidebar [compact\|expand\|collapse]` | Switch sidebar display mode |
| `/oyster keywords [on\|off\|toggle\|add <term>\|remove <term>]` | Manage World/Trade keyword watcher |
| `/oyster mentions [add <term>\|remove <term>]` | Manage custom mention alerts |
| `/oyster group` (or `groups`) | Create or manage custom channel groupings |
| `/oyster channels` | Open the Blizzard Channels window |
| `/oyster fixchannels` (or `sortchannels`) | Reorganize default chat channels into canonical order |
| `/oyster utilityalpha <0-100>` | Set Loot & System window background opacity |
| `/oyster toast [unlock]` | Preview or unlock/lock the Toast anchor |
| `/oyster defaultchat` | Toggle Blizzard default `ChatFrame1` suppression |
| `/h` or `/home` | Switch straight back to the unified Home feed |

---

## Development & Testing

OysterChat keeps core routing, history, slash parsing, keyword matching, autocomplete, channel organization, and reaction logic decoupled under `Core/` for offline verification.

Run the unit test suite with LuaJIT:

```bash
luajit tests/test_core.lua
```

---

## Feedback & Bug Reports

Found a bug or have a feature idea? Open an issue on [GitHub Issues](https://github.com/doodadrood/OysterChatting/issues) — feedback and guild wishlists are always welcome!

If OysterChat makes your WoW: Forever sessions calmer and easier to follow, please consider **favoriting it on [CurseForge](https://www.curseforge.com/wow/addons/oysterchat)**!
