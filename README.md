# Liminal Web

**World of Warcraft: Forever** addon providing a clean, vanilla-styled world map for locating online Mages at inns and capitals to travel with **Scroll of Liminal Passage**.

## Features

- **Clean standalone World Map** (`MapCanvasFrameTemplate`) with zero quest, vendor, or flightmaster clutter—only Hearthstone pins for all 58 WoW: Forever rest hubs (visible on every layer except the World map).
- **Scrollable Player List** anchored beside any clicked Hearthstone pin, backed by a pluggable discovery architecture (`DiscoveryManager` + `WhoProvider`).
- **One-click Player Actions** (`Whisper`, `Preset Whisper`, `Invite`) via Blizzard's native `MenuUtil` context menu.
- **Smart Invite / Request Join** that proactively detects party membership for friends, guildmates, and visible units via `C_SocialQueue` / `UnitInAnyGroup`, and silently falls back to `RequestInviteFromUnit` if an ungrouped `/who` target is already in a party.
- **Preset message customization** with preset message customization (`{inn}`, `{zone}`, `{player}`)

Open in-game via `/lw`, `/liminalweb`, or by binding **Toggle Liminal Web** in the Settings drawer or WoW Keybindings menu.
