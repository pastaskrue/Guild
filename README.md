# Guild

A guild window for World of Warcraft: Forever. Press **J** (or type `/gw`) for guild chat, the member list, professions (including the rogue's Lockpicking and Poisons), recipes and craft requests, and the PvP leaderboard. Guildmates who use the addon share what they know through hidden guild messages, so the window fills up the more of your guild has it.

## Installing for development

Clone or link this repository into your `Interface/AddOns` folder under the name `Guild`; the folder name must match `Guild.toc`.

## Layout

| Path | What it holds |
| --- | --- |
| `Guild.toc` | Load order and metadata |
| `Core/` | What doesn't need the game: helpers and events (`Util`), message encoding (`Codec`), saved data (`Store`), and the entry point `Init`, which the TOC loads last |
| `Game/` | Everything that talks to the game: the roster, addon messages (`Comm`) and sharing (`Sync`), statistics, skills, recipes, reagents and prices, craft requests |
| `UI/` | The window (`Main`), shared widgets (`Widgets`, `Table`, `SimpleList`) and one file per tab |
| `Textures/` | Icons the addon ships |
| `tests/` | Unit tests for `Core/`, run outside the game |

## Checks

Every push and pull request runs [luacheck](https://github.com/lunarmodules/luacheck) with `.luacheckrc` and the unit tests (`luajit tests/run.lua`). Pushing a tag runs both, packages the addon and publishes a release whose notes are that version's section of `CHANGELOG.md`. Run the same checks locally from the repository root:

```sh
luacheck .
luajit tests/run.lua
```

## Contributing

More information to come.

### Contributors

<a href="https://github.com/pastaskrue/addon/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=pastaskrue/addon"/>
</a>

## License

The software in this [repository](https://github.com/pastaskrue/addon) is licensed under the [MIT license](https://mit-license.org/).
