local ns, t = ...

local GUID = "Player-1234-0ABCDEF0"

t.test("1.0.0 data moves into the new member records", function()
  local db = {
    guilds = { ["77"] = { [GUID] = { kills = 10, worldKills = 4, deaths = 2, updated = 1700000000 } } },
    professions = {
      ["77"] = {
        [GUID] = {
          [171] = { base = 171, revision = 1700000100, ids = { 2329, 2330 } },
          [164] = { base = 164, revision = 1700000050, ids = {} },
        },
      },
    },
    craftRequests = { ["77"] = { [GUID] = { revision = 1700000200, ids = { 2330 } } } },
  }
  ns.Store.MigrateFromV1(db)

  local member = db.guilds["77"].members[GUID]
  t.equal(member.stats, { rev = 1700000000, by = GUID, data = { [588] = 10, [381] = 4, [1501] = 2 } }, "stats")
  t.equal(member.recipes, { rev = 1700000100, by = GUID, data = { [171] = { base = 171, ids = { 2329, 2330 } } } }, "recipes")
  t.equal(member.requests, { rev = 1700000200, by = GUID, data = { 2330 } }, "requests")
  t.equal(db.professions, nil, "old professions table")
  t.equal(db.craftRequests, nil, "old craft request table")
end)

t.test("a fresh install migrates to an empty store", function()
  local db = {}
  ns.Store.MigrateFromV1(db)
  t.equal(db, { guilds = {} })
end)

t.test("scores without a time are left out", function()
  local db = { guilds = { ["1"] = { [GUID] = { kills = 3 } } } }
  ns.Store.MigrateFromV1(db)
  t.equal(db.guilds, {})
end)
