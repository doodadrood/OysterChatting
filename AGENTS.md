# OysterChatting Agent Guide

- **Local Git Repo**: `/home/T/Projects/OysterChatting` (`origin`: `https://github.com/doodadrood/OysterChatting.git`, default branch `main`, CurseForge ID `1848432`).
- **Target Engine**: World of Warcraft: Forever (`## Interface: 16001`, Midnight 12.x Lua 5.1 API).
- **Modern APIs & Guardrails**: Always guard string inspection and `SavedVariables` persistence with `issecretvalue()`. Pass `"BackdropTemplate"` to `CreateFrame` when using `SetBackdrop`. Use `Settings.RegisterCanvasLayoutCategory` / `Settings.RegisterAddOnCategory` and `C_BattleNet.GetAccountInfoByID`. Never mutate protected frames during `InCombatLockdown()`.
- **CurseForge Symlink Recovery**: WoW's `_forever_/Interface/AddOns/OysterChatting` symlink may be overwritten intentionally by CurseForge updates between sessions. Before editing code or asking the user to `/reload` in WoW, verify/restore the symlink via the `wow-addon-dev` global plugin helper (`ensure-addon-link.sh status|restore OysterChatting`, using `BypassSandbox: true` if outside paths aren't visible in sandbox). Never edit an untracked CurseForge copy in `AddOns/` — always restore the link first and work in `/home/T/Projects/OysterChatting`.
- **Testing**: Run `luajit tests/test_core.lua` (`lua` is not installed on `PATH`).
- **Releases**: When asked to cut a release or publish an update, follow `.agents/skills/cut-release/SKILL.md` (`luajit tests/test_core.lua`, Conventional Commits, bump `OysterChatting.toc`, commit, tag `v<version>`, `git push origin main --tags` with `BypassSandbox: true`).
