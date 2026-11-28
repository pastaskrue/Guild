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

### Changed

- The leaderboard and the Requests page now live in the new window.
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
