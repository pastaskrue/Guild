# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Unreleased

## [2.6.1] - 2027-01-02

### Changed

- Edit, add, remove, and reorder raid warnings directly in **Guides** cards. Changes save per encounter.

## [2.6.0] - 2027-01-02

### Changed

- **Guides** now shows encounter artwork and an ordered raid-warning queue with live progress, a separate guide link card, and an edit mode.

### Fixed

- Avoid Lua errors when WoW hides guild-window positions in instances.

## [2.5.0] - 2026-12-30

### Added

- **Guides** includes 23 raid briefings with links to WoWF Guides, editable warnings, and a local test mode. Raid leaders and assistants can send timed or manual briefings before combat.

### Fixed

- Track Ragefire Chasm clears from Bazzalan and improve the final-boss fallback for Stormwind Stockade.

## [2.4.0] - 2026-12-28

### Changed

- Expanded **Overview → Fun stats** to 32 ranking cards, filling the dashboard with more emotes, travel, consumables, and mishaps.

## [2.3.0] - 2026-12-27

### Added

- **Overview → Fun stats** shows guild totals and rankings for fishing, critters, emotes, and unusual deaths.

### Removed

- Removed profession sale tracking from **Overview → Economy**.

### Fixed

- Skip the character statistics scan during logout to avoid a reported client crash.

## [2.2.0] - 2026-12-24

### Added

- **Overview → Economy** records paid Auction House sales when you collect the gold. Assign receipts to professions to share proceeds by member and profession. Enter material costs for profit totals.
- **Overview → Dungeons** tracks future Stockade clears when Bazil Thredd is defeated.

### Fixed

- Use both boss victory events without double-counting a clear. Refresh Blizzard's dungeon and raid statistics after kills so guild totals update sooner.
- Load community members when a community opens, wait for the channel subscription before requesting chat history, and update the member list without redrawing the whole tab.
- Keep the Members summary clear of the filters when the window is resized.
- Show weighted stat gains for craftable Armory upgrades, including upgrades with a lower item level.

## [2.1.1] - 2026-12-14

### Fixed

- Prevent "No player named …" chat errors when a guildmate logs off during sync. Automatic profile sync and replies use the guild addon channel.

## [2.1.0] - 2026-12-11

### Added

- **Overview → Dungeons** tracks future clears for Excavation Site, The Drowned City, Krol'dok Stronghold, and Blackmaw Hold. Defeating the final boss updates your count and shares it with the guild.

### Fixed

- Request character profiles only from active Guild users to prevent chat errors about guildmates without the addon. Retry interrupted transfers and skip duplicate sends.
- Hide member previews while the right-click menu is open. Character pages use Blizzard's group invite button.
- Limit repeated roster and guild log requests, keep guild information readable during combat, and show event deletion when Blizzard allows it.
- Show unlimited bank gold allowances correctly and prevent nearby chart labels from overlapping.
- Keep hidden Blizzard controls from intercepting clicks around the guild window.
- Fit Armory previews to the member's race and sex, clear the previous model, and wait briefly for gear to load before showing the preview.

## [2.0.2] - 2026-11-28

### Changed

- Removed the Options window and its customization controls. The sync indicator sits beside the close button.
- Replaced the manual profession scan with a disabled **Crafting requests** button.

### Fixed

- Read known profession skills and recipes in the background and retry missing character profiles with online guildmates.
- Give duel win-rate bars the same full width for every player with recorded duels.

## [2.0.1] - 2026-11-28

### Added

- Show time since the last guild sync beside the options button.

### Fixed

- Start guild sync as soon as the roster is ready and retry missing data. Players who join after a guildmate has already shared data can now receive that data automatically.
- Share newly read statistics and professions on login. Treat manual recipe book reads as a fallback for players whose addon has not answered.
- Split large bank snapshots and blacklist batches into messages that fit the guild addon channel.

## [2.0.0] - 2026-11-28

### Added

- Guild and officer chat history, a searchable roster, and a Communities tab.
- Overview pages for General, Economy, Dungeons, and Raids, with an All statistics browser.
- Character pages with gear, talents, professions, shared alt links, and craftable upgrades.
- Guild calendar events with role-grouped signups, local times, and reminders.
- Shared bank snapshots with gold and item movements, searchable contents, and member contributions.
- A shared blacklist with reasons and categories, plus a picker for players seen or marked in Spy Forever.

### Changed

- Open the guild window with J or `/guildpanel`. The title shows the current guild name.
- The Leaderboard focuses on PvP rankings. Professions show recipes, specialists, and tracked cooldowns.
- The archive uses the `Guild/` addon folder and the WoW Forever release suffix.

### Removed

- The standalone crafting requests module from the earlier implementation.
- The layout editor, Reputation page, and in-window version badge.

## [1.0.0] - 2026-11-21

### Added

- Lifetime guild leaderboard with automatic score sync and player-only death totals.
- Recipe search with Online and All filters, a Hide my character option, and visible crafter status.
- Crafting requests that sync across guildmates, show who can help, and post linked announcements in the Requests channel. Requesters can re-announce a saved request.
- Recipe details and request hover cards show reagent counts and optional Auctionator crafting costs. Recipe details also show estimated profit.

### Fixed

- Crafting whispers preserve full character names and valid realm suffixes.
