# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html). Each release gets a `## <version> - <date>` heading; the release workflow publishes that section as the GitHub release notes.

## Unreleased

### Added

- A guild window of its own, opened with J, the guild button or `/gw` (a setting brings back Blizzard's window). It remembers its size, position and last tab, and shows the guild tabard.
- Chat tab: guild and officer chat with times, day lines and a "New since your last login" line, plus everyone online, sortable by level, name or zone, and a button to invite players.
- Members tab: search, class and group filters, online-only, no-note and no-officer-note filters with counts, collapsing alts, and sortable columns including last seen and who uses the addon. Right-click a member to whisper, invite, promote, demote, edit notes or remove them.
- Professions tab: every profession and secondary skill, plus the rogue's Lockpicking and Poisons, with how many guildmates have it and who is online. Pick one to see its members by skill, and a member to see their recipes. Under Lockpicking, a click whispers a rogue to open your lockbox.
- Poison recipes are shared like profession recipes.
- Skill levels are shared between guildmates with the addon; for everyone else the guild roster shows their two main professions.
- Hall of Fame tab with guild totals, record holders and a member table, for all time or this month:
  - General: kills, quests, deaths, flight paths, mounts and more, plus everyone's gear with average item level and quality.
  - Economy: gold earned and spent.
  - Dungeons: every dungeon and raid final boss as a grid per member.
  - Reputation: factions by standing.
  - PvP: honorable kills, duels with win rate, battlegrounds and the honorable kill / death ratio.
  - "All statistics" lists every statistic with its record holder.
- Numbers and gear of guildmates without the addon are read when you target them.
- Info & Log tab: message of the day and guild information (editable with the right permission), the guild's preferred language and location, and the guild log.
- Ranks tab: every rank with its members and permissions. The guild master can switch permissions on and off.
- Bank tab: the guild bank as last read at a banker by anyone with the addon. It shows the balance with deposits, withdrawals, repairs and items, gold over time with the biggest movements, the bank tabs, your remaining withdrawals and the ledger.
- Character page for every member: model or class emblem, notes and actions, their place in the guild, gear by slot with missing enchantments, family, professions and a button to their talents.
- `/gw stats` lists every statistic of the game client with its ID.

### Changed

- The leaderboard becomes the Hall of Fame's PvP page; the Requests page lives in the new window.
- One sync for all shared data. Guildmates who were offline catch up on recipes, requests, skills and scores of members who are offline now. Saved scores, recipe lists and craft requests carry over.
- The addon now uses the usual folder layout: `Guild.toc` at the top with `Core/`, `Game/`, `UI/` and `Textures/` folders.
- Pushes and pull requests run luacheck and unit tests; a release is only published when they pass, with this version's changelog section as its notes.

### Removed

- Syncing with Guild 1.0.0. Everyone in the guild needs the new version to share data.

## 1.0.0 - 2026-11-21

### Added

- Lifetime guild leaderboard with automatic score sync and player-only death totals.
- Recipe search with Online and All filters, a Hide my character option, and visible crafter status.
- Crafting requests that sync across guildmates, show who can help, and post linked announcements in the Requests channel. Requesters can re-announce a saved request.
- Recipe details and request hover cards show reagent counts and optional Auctionator crafting costs. Recipe details also show estimated profit.

### Fixed

- Crafting whispers preserve full character names and valid realm suffixes.
