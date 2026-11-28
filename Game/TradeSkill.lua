-- Profession data of the player's own characters and of others from profession links in chat.
-- Uses the client's own skills and known recipes, plus any trade books the player opens normally.
-- Writes into the guild's member records
-- and fires ns "PROFS"; own changes are handed to Sync.
local _, ns = ...
local P = ns.Professions

local TradeSkill = {}
ns.TradeSkill = TradeSkill

local nameToSkill   -- localized profession name (lowercase) -> skill line
local recipeNames = {}

-- Also recognize profession names in guild links and in clients with limited skill APIs.
local PROFESSION_ALIASES = {
  [171] = { "Alchemie", "Alchimie", "Alquimia", "Алхимия" },
  [164] = { "Schmiedekunst", "Forge", "Herrería", "Кузнечное дело", "Ferraria" },
  [333] = { "Verzauberkunst", "Enchantement", "Encantamiento", "Наложение чар", "Encantamento" },
  [202] = { "Ingenieurskunst", "Ingénierie", "Ingeniería", "Инженерное дело", "Engenharia" },
  [182] = { "Kräuterkunde", "Herboristerie", "Herboristería", "Травничество", "Herborismo" },
  [165] = { "Lederverarbeitung", "Travail du cuir", "Peletería", "Кожевничество", "Couraria" },
  [186] = { "Bergbau", "Minage", "Minería", "Горное дело", "Mineração" },
  [393] = { "Kürschnerei", "Dépeçage", "Desuello", "Снятие шкур", "Esfolamento" },
  [197] = { "Schneiderei", "Couture", "Sastrería", "Портняжное дело", "Alfaiataria" },
  [185] = { "Kochkunst", "Cuisine", "Cocina", "Кулинария", "Culinária" },
  [129] = { "Erste Hilfe", "Secourisme", "Primeros auxilios", "Первая помощь", "Primeiros Socorros" },
  [356] = { "Angeln", "Pêche", "Pesca", "Рыбная ловля" },
  [633] = { "Schlossknacken", "Crochetage", "Forzar cerraduras", "Взлом замков", "Arrombamento" },
  [40] = { "Gifte", "Poisons", "Venenos", "Яды" },
}

local function SpellName(id)
  if C_Spell and C_Spell.GetSpellName then return ns.Try(C_Spell.GetSpellName, id) end
  local getInfo = rawget(_G, "GetSpellInfo")
  return getInfo and (ns.Try(getInfo, id)) or nil
end

local function SkillByName(name)
  if type(name) ~= "string" then return nil end
  if not nameToSkill then
    nameToSkill = {}
    for skillLine in pairs(P.SKILL_LINES) do
      local display = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName
        and ns.Try(C_TradeSkillUI.GetTradeSkillDisplayName, skillLine)
      if display and display ~= "" then nameToSkill[ns.Names.Lower(display)] = skillLine end
    end
    for spell, skillLine in pairs(P.SPELL_TO_SKILL) do
      local display = SpellName(spell)
      if display and display ~= "" and not nameToSkill[ns.Names.Lower(display)] then
        nameToSkill[ns.Names.Lower(display)] = skillLine
      end
    end
    for skillLine, key in pairs(P.SKILL_LINES) do
      local english = ns.Names.Lower(ns.L["PROF_" .. key])
      nameToSkill[english] = nameToSkill[english] or skillLine
      for _, alias in ipairs(PROFESSION_ALIASES[skillLine] or {}) do
        local lowered = ns.Names.Lower(alias)
        nameToSkill[lowered] = nameToSkill[lowered] or skillLine
      end
    end
  end
  return nameToSkill[ns.Names.Lower(name)]
end
TradeSkill.SkillByName = SkillByName

-- Recipe (spell) name, cached; nil while unknown
function TradeSkill.RecipeName(spellID)
  local name = recipeNames[spellID]
  if name == nil then
    name = SpellName(spellID) or false
    if name then recipeNames[spellID] = name end
  end
  return name or nil
end

-- Icons of what recipes make, as the open recipe book shows them (the recipe spells themselves often only
-- have a stand-in icon). Kept per account in GuildyDB.recipeIcons, not shared: spellID -> icon
local function RememberIcon(spellID, icon)
  local db = ns.DB()
  if not (db and spellID) or ns.IsSecret(icon) then return end
  if type(icon) ~= "number" and type(icon) ~= "string" then return end
  db.recipeIcons = db.recipeIcons or {}
  db.recipeIcons[spellID] = icon
end

-- Icon of what a recipe makes: from a recipe book read earlier, else what the client knows about the
-- made item; nil when neither is known
function TradeSkill.RecipeIcon(spellID)
  local db = ns.DB()
  local known = db and db.recipeIcons and db.recipeIcons[spellID]
  if known then return known end
  local output = C_TradeSkillUI and rawget(C_TradeSkillUI, "GetRecipeOutputItemData")
  local data = output and ns.Try(output, spellID)
  local itemID = type(data) == "table" and data.itemID
  if not itemID then return nil end
  local getIcon = (C_Item and C_Item.GetItemIconByID) or rawget(_G, "GetItemIcon")
  local icon = getIcon and ns.Try(getIcon, itemID)
  if icon then RememberIcon(spellID, icon) end
  return icon
end

function TradeSkill.Name(skillLine)
  local key = P.SKILL_LINES[skillLine]
  return key and ns.L["PROF_" .. key] or tostring(skillLine)
end

local function OwnMember()
  local guild = ns.GuildData()
  if not guild then return nil end
  local db = ns.DB()
  local me = ns.PlayerName()
  db.ownChars = db.ownChars or {}
  local key = ns.Names.Key(me)
  db.ownChars[key] = db.ownChars[key] or true
  return ns.Store.Member(guild, me)
end

local function SameList(a, b)
  if (a == nil) ~= (b == nil) then return false end
  if not a then return true end
  if #a ~= #b then return false end
  for i = 1, #a do
    if a[i] ~= b[i] then return false end
  end
  return true
end

-- Whose profession window is open: nil = the player's own, else the roster member whose profession
-- link the player clicked (Blizzard opens their recipe book read-only)
local scanTarget
local pendingLink -- {guid, skillLine, at} of the last clicked profession link
-- A window opened by a clicked link shows the book that was open before until the answer for the new
-- one arrives (found 2026-11-12: members got the professions and recipes of whoever was read before
-- them, and as the newest data those pushed their real professions out). So what a link's window shows
-- only counts when it is the profession the link asked for (expectedSkill) and not, recipe for
-- recipe, the book just read from another member (lastBook).
local expectedSkill
local lastBook -- { key, skillLine, rank, recipes, at } of the last book read from another member
local rejected -- the scan in progress showed a book that is not the target's
local SAME_BOOK_MIN, SAME_BOOK_SECONDS = 6, 120

-- Whether the player knows a spell. Clients differ in which of these they have and answer for passive
-- spells such as a specialization, so any of them saying yes counts (/guildpanel spec shows each one).
local function KnownFns()
  local book = rawget(_G, "C_SpellBook")
  local fns = {}
  for _, fn in ipairs({ book and rawget(book, "IsSpellKnown") or false, rawget(_G, "IsPlayerSpell") or false,
    rawget(_G, "IsSpellKnown") or false }) do
    if fn then fns[#fns + 1] = fn end
  end
  return fns
end
-- true, false, or nil when the client answered with a secret value and nothing said yes: it cannot tell
local function SpellKnown(id)
  local secret = false
  for _, fn in ipairs(KnownFns()) do
    local known = ns.Try(fn, id)
    if ns.IsSecret(known) then
      secret = true
    elseif known == true then
      return true
    end
  end
  if secret then return nil end
  return false
end
TradeSkill.SpellKnown = SpellKnown
TradeSkill.KnownFns = KnownFns

-- The specialization a book shows (Core/Specs.lua), merged into its record. Returns true when it changed.
local function InferSpec(rec, skillLine)
  if type(rec) ~= "table" or type(rec.recipes) ~= "table" or type(rec.ts) ~= "number" then return false end
  local id = ns.Specs.FromBook(skillLine, rec.recipes)
  return id ~= nil and ns.Specs.Merge(rec, { id = id, src = "book", ts = rec.ts })
end
TradeSkill.InferSpec = InferSpec

-- Every stored book of the guild through InferSpec (after login: books read before this version)
function TradeSkill.InferAll()
  local guild = not ns.Anon.on and ns.GuildData() or nil
  if not guild then return end
  local changed = false
  for _, member in pairs(guild.members) do
    for skillLine, rec in pairs(type(member) == "table" and member.profs or {}) do
      if InferSpec(rec, skillLine) then changed = true end
    end
  end
  if changed then ns.Fire("PROFS") end
end

-- The own character's specializations, from the game itself: only it and the script may replace or
-- revoke one (Core/Specs.lua). A changed specialization makes the record news for the others.
local confirmed = {} -- skill lines whose own specialization the game confirmed this session
local function NoteOwnSpecs(present)
  if #KnownFns() == 0 then return end -- a client that cannot tell must not say "none"
  local member = OwnMember()
  if not member then return end
  local now, changed = ns.Now(), false
  for skillLine, spells in pairs(present) do
    -- the profession's own spells first (what the professions window shows), the spell checks after
    local id = ns.Specs.FromSpells(skillLine, spells, SpellName) or ns.Specs.Detect(skillLine, SpellKnown)
    local rec = member.profs[skillLine]
    local have = rec and rec.spec
    if id and rec and type(have) == "table" and have.src == "known" and have.id == id then
      -- the same answer as before (every skill-up scans): no news for the guild. Its age is renewed
      -- once a session, quietly, so a later entry of the script does not outrank the game's own word.
      if not confirmed[skillLine] then have.ts = math.max(have.ts or 0, now) end
      confirmed[skillLine] = true
    elseif id and rec and ns.Specs.Merge(rec, { id = id, src = "known", ts = now }) then
      rec.ts = math.max(rec.ts or 0, now)
      confirmed[skillLine] = true
      changed = true
    end
  end
  if changed then
    ns.Fire("PROFS")
    if ns.Sync then ns.Sync.OwnChanged() end
  end
end

-- /guildpanel spec: what the client answers for each specialization spell
function TradeSkill.SpecDebug()
  local fns = KnownFns()
  ns.Print(("spec: %d of C_SpellBook.IsSpellKnown, IsPlayerSpell, IsSpellKnown exist"):format(#fns))
  for skillLine, spells in pairs(ns.Specs.ORDER) do
    for _, id in ipairs(spells) do
      local answers = {}
      for _, fn in ipairs(fns) do answers[#answers + 1] = tostring(ns.Try(fn, id)) end
      ns.Print(("spec %s %d %s: %s"):format(TradeSkill.Name(skillLine), id, tostring(SpellName(id)), table.concat(answers, "/")))
    end
  end
  local getProfessions, getInfo = rawget(_G, "GetProfessions"), rawget(_G, "GetProfessionInfo")
  if getProfessions and getInfo then
    -- GetProfessions returns fixed slots, with nil gaps before later learned skills.
    for _, index in pairs({ ns.Try(getProfessions) }) do
      local name, _, _, _, numSpells, spellOffset = ns.Try(getInfo, index)
      local list = {}
      for _, s in ipairs(TradeSkill.ProfessionSpells(spellOffset, numSpells) or {}) do
        list[#list + 1] = ("%s %s"):format(tostring(s.id), tostring(s.name))
      end
      ns.Print(("spec spells %s: %s"):format(tostring(name), #list > 0 and table.concat(list, ", ") or "none"))
    end
  end
  local member = OwnMember()
  for skillLine, rec in pairs(member and member.profs or {}) do
    if rec.spec then
      ns.Print(("spec stored %s: %d (%s)"):format(TradeSkill.Name(skillLine), rec.spec.id, tostring(rec.spec.src)))
    end
  end
end

local function IsOwnChar(m)
  local db = ns.DB()
  return m and db and db.ownChars and db.ownChars[m.key] or (m and ns.Names.Same(m.name, ns.PlayerName())) or false
end

-- Stores scanned data for a profession when something changed; recipes nil = unknown (keep old list)
local function StoreOwn(skillLine, rank, max, recipes, ownOnly)
  if not skillLine then return end
  local target = not ownOnly and scanTarget or nil
  local member
  if target then
    local guild = ns.GuildData()
    member = guild and ns.Store.Member(guild, target.name)
  else
    member = OwnMember()
  end
  if not member then return end
  if recipes then table.sort(recipes) end
  if target then
    -- the book that was open before, still showing in the window of the link just clicked
    if expectedSkill and skillLine ~= expectedSkill then
      rejected = true
      return
    end
    local last = lastBook
    if recipes and last and last.key ~= target.key and last.skillLine == skillLine and last.rank == rank
      and #recipes >= SAME_BOOK_MIN and GetTime() - last.at < SAME_BOOK_SECONDS and SameList(last.recipes, recipes) then
      rejected = true
      return
    end
    if recipes then lastBook = { key = target.key, skillLine = skillLine, rank = rank, recipes = recipes, at = GetTime() } end
  end
  local existing = member.profs[skillLine]
  if existing and existing.rank == rank and existing.max == max and (recipes == nil or SameList(existing.recipes, recipes)) then
    return
  end
  local src = target and "link" or "scan"
  local record = P.ValidateRecord({ ts = ns.Now(), src = src, rank = rank, max = max, recipes = recipes })
  if record and P.Merge(member, skillLine, record, { isOwnChar = not target }) then
    if target then InferSpec(member.profs[skillLine], skillLine) end
    ns.Fire("PROFS")
    if ns.Sync then
      if target then ns.Sync.Share(target.key) else ns.Sync.OwnChanged() end
    end
  end
end

-- SetItemRef post-hook: remember a clicked profession link, its window opens right after
function TradeSkill.OnLinkClicked(link)
  if ns.IsSecret(link) or type(link) ~= "string" or link:sub(1, 6) ~= "trade:" then return end
  local parsed = P.ParseTradeLinks("|H" .. link .. "|h")[1]
  if parsed and parsed.guid then pendingLink = { guid = parsed.guid, skillLine = parsed.skillLine, at = GetTime() } end
end

-- TRADE_SKILL_CLOSE: a later own window must not be taken for the linked one
function TradeSkill.OnClose()
  pendingLink = nil
end

-- Decides whose window is open. Returns false when it should not be scanned at all.
local function ResolveTarget()
  scanTarget, expectedSkill = nil, nil
  local isLinked, linkedName
  local linkedFn = (C_TradeSkillUI and rawget(C_TradeSkillUI, "IsTradeSkillLinked")) or rawget(_G, "IsTradeSkillLinked")
  if linkedFn then
    isLinked, linkedName = ns.Try(linkedFn)
  end
  local pending = pendingLink and GetTime() - pendingLink.at < 30 and pendingLink or nil
  if linkedFn and not isLinked then return true end -- own window (the client says so)
  if not linkedFn and not pending then return true end -- no way to tell: only a clicked link counts as foreign
  local clicked = pending and ns.Roster.FindByGuid(pending.guid) or nil
  local named = type(linkedName) == "string" and not ns.IsSecret(linkedName) and ns.Roster.Find(linkedName) or nil
  -- the window names someone else than the link that was clicked: it still shows the book before
  if clicked and named and clicked.key ~= named.key then return false end
  local m = clicked or named
  if not m then return false end -- someone outside the guild
  if not IsOwnChar(m) then
    scanTarget = m
    if clicked then expectedSkill = pending.skillLine end
  end
  return true
end

-- The spells the spell book lists under a profession, as the professions window shows them (the
-- profession itself, then its specialization): { { id, name }, ... }, nil when the client has no way
-- to tell
local function ProfessionSpells(offset, count)
  if type(offset) ~= "number" or type(count) ~= "number" or ns.IsSecret(offset) or ns.IsSecret(count) then return nil end
  local book = rawget(_G, "C_SpellBook")
  local getInfo = book and rawget(book, "GetSpellBookItemInfo")
  local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
  local legacyName, legacyInfo = rawget(_G, "GetSpellBookItemName"), rawget(_G, "GetSpellBookItemInfo")
  local spells = {}
  for slot = offset + 1, offset + math.min(count, 8) do
    local id, name
    if getInfo then
      local info = ns.Try(getInfo, slot, bank)
      if type(info) == "table" then id, name = info.spellID, info.name end
    elseif legacyInfo then
      local _, spellID = ns.Try(legacyInfo, slot, "spell")
      id = spellID
      if legacyName then name = ns.Try(legacyName, slot, "spell") end
    end
    if ns.IsSecret(id) then id = nil end
    if ns.IsSecret(name) then name = nil end
    if id or name then spells[#spells + 1] = { id = id, name = name } end
  end
  return #spells > 0 and spells or nil
end
TradeSkill.ProfessionSpells = ProfessionSpells

-- Professions the current character no longer has (unlearned) leave its record
local function PruneOwn(present)
  local member = OwnMember()
  if member and P.Prune(member, present) then
    ns.Fire("PROFS")
    if ns.Sync then ns.Sync.OwnChanged() end
  end
end

local function ReadSkillRank(skillLine)
  local skillInfo = rawget(_G, "C_SkillInfo")
  local byID = type(skillInfo) == "table" and rawget(skillInfo, "GetSkillLineInfoByID")
  local info = ns.Try(byID, skillLine)
  if not ns.IsSecret(info) and type(info) == "table" and not ns.AnySecret(info.rank, info.maxRank)
    and type(info.rank) == "number" and info.rank > 0 then
    return info.rank, type(info.maxRank) == "number" and info.maxRank or nil
  end
  local trade = rawget(_G, "C_TradeSkillUI")
  info = trade and ns.Try(trade.GetProfessionInfoBySkillLineID, skillLine)
  if not ns.IsSecret(info) and type(info) == "table" and not ns.AnySecret(info.skillLevel, info.maxSkillLevel)
    and type(info.skillLevel) == "number" and info.skillLevel > 0 then
    return info.skillLevel, type(info.maxSkillLevel) == "number" and info.maxSkillLevel or nil
  end
end

-- The skill-by-ID API covers Forever clients that expose no legacy skill list and works with folded headers.
local function ScanDirectSkills(present, ranks)
  for skillLine in pairs(P.CLASS_SKILLS) do
    present[skillLine] = true -- Class skills cannot be unlearned.
  end
  for skillLine in pairs(P.SKILL_LINES) do
    local rank, max = ReadSkillRank(skillLine)
    if rank then
      present[skillLine] = true
      ranks[skillLine] = true
      StoreOwn(skillLine, rank, max)
    end
  end
end

local function RecipeProfession(trade, id)
  local info = ns.Try(trade.GetProfessionInfoByRecipeID, id)
  if ns.IsSecret(info) or type(info) ~= "table" or ns.AnySecret(info.parentProfessionID, info.professionID) then return end
  if P.SKILL_LINES[info.parentProfessionID] then return info.parentProfessionID end
  if P.SKILL_LINES[info.professionID] then return info.professionID end
end

local function ReadRecipe(trade, id, known)
  if ns.IsSecret(id) or type(id) ~= "number" or id <= 0 or P.SPELL_TO_SKILL[id] then return end
  local recipe = ns.Try(trade.GetRecipeInfo, id)
  if ns.IsSecret(recipe) or type(recipe) ~= "table" or ns.AnySecret(recipe.learned, recipe.isDummyRecipe,
    recipe.isGatheringRecipe, recipe.isRecraft, recipe.isSalvageRecipe) then return end
  if (known or recipe.learned == true) and not (recipe.isDummyRecipe or recipe.isGatheringRecipe
    or recipe.isRecraft or recipe.isSalvageRecipe) then return recipe end
end

-- A window-free read can be partial. Add the recipes we can verify without clearing the complete book.
local function AddOwnRecipes(skillLine, learned)
  if not next(learned) then return end
  local member = OwnMember()
  if not member then return end
  local old = member.profs[skillLine]
  for _, id in ipairs(old and old.recipes or {}) do learned[id] = true end
  local recipes = {}
  for id in pairs(learned) do recipes[#recipes + 1] = id end
  local rank, max = old and old.rank, old and old.max
  if not rank then rank, max = ReadSkillRank(skillLine) end
  StoreOwn(skillLine, rank, max, recipes, true)
end

function TradeSkill.OnRecipeLearned(id)
  local trade = rawget(_G, "C_TradeSkillUI")
  local recipe = trade and ReadRecipe(trade, id)
  if not recipe then return end
  local skillLine = RecipeProfession(trade, id)
  if not skillLine then return end
  RememberIcon(id, recipe.icon)
  AddOwnRecipes(skillLine, { [id] = true })
end

local lastRecipePoll
local function ScanKnownRecipes(present)
  local trade = rawget(_G, "C_TradeSkillUI")
  if not trade or not trade.GetProfessionSpells or not trade.GetProfessionInfoByRecipeID then return end
  local now = GetTime()
  if lastRecipePoll and now - lastRecipePoll < 5 then return end
  lastRecipePoll = now
  for skillLine in pairs(present) do
    if not P.CLASS_SKILLS[skillLine] then
      local spells = ns.Try(trade.GetProfessionSpells, skillLine, skillLine)
      local learned = {}
      if not ns.IsSecret(spells) and type(spells) == "table" then
        for _, id in ipairs(spells) do
          local recipe = ReadRecipe(trade, id, true)
          if recipe and RecipeProfession(trade, id) == skillLine then
            learned[id] = true
            RememberIcon(id, recipe.icon)
          end
        end
      end
      AddOwnRecipes(skillLine, learned)
    end
  end
end

-- Skill levels of all professions of the current character. Professions it no longer has
-- are removed, but only when the client really handed out the skill list (it can be empty right after login).
local function ScanOwnSkills()
  local getProfessions, getInfo = rawget(_G, "GetProfessions"), rawget(_G, "GetProfessionInfo")
  local present, ranks, seen, complete = {}, {}, false, true
  ScanDirectSkills(present, ranks)
  if getProfessions and getInfo then
    for _, index in pairs({ ns.Try(getProfessions) }) do
      if not ns.IsSecret(index) and type(index) == "number" then
        local name, _, rank, max, numSpells, spellOffset, skillLine = ns.Try(getInfo, index)
        if ns.AnySecret(skillLine, name, rank, max) or (name == nil and skillLine == nil) then
          complete = false
        else
          skillLine = P.SKILL_LINES[skillLine] and skillLine or SkillByName(name)
          if skillLine then
            seen = true
            present[skillLine] = ProfessionSpells(spellOffset, numSpells) or true
            if not ranks[skillLine] then StoreOwn(skillLine, rank, max) end
          end
        end
      else
        complete = false
      end
    end
  end
  if seen then
    if not scanTarget then
      if complete then PruneOwn(present) end
      NoteOwnSpecs(present)
      ScanKnownRecipes(present)
    end
    return
  end
  local count = ns.Try(rawget(_G, "GetNumSkillLines")) or 0
  local getLine = rawget(_G, "GetSkillLineInfo")
  local lines, collapsed = 0, false
  for i = 1, count do
    local name, isHeader, isExpanded, rank, _, _, max = ns.Try(getLine, i)
    if name then lines = lines + 1 end
    if isHeader and not isExpanded then collapsed = true end
    if not isHeader then
      local skillLine = SkillByName(name)
      if skillLine then
        present[skillLine] = true
        if not ranks[skillLine] then StoreOwn(skillLine, rank, max) end
      end
    end
  end
  -- the skill list always has headers and languages: with no lines it isn't loaded yet; a collapsed
  -- header (the player folded it in the skill window) hides its professions
  if lines > 0 and not collapsed and not scanTarget then PruneOwn(present) end
  if not scanTarget then
    NoteOwnSpecs(present)
    ScanKnownRecipes(present)
  end
end

-- The skill list is always the own character's. The member whose linked book was read last stays
-- the scan target until the next window, and the skill-up scans in between stored the reader's own
-- levels on that member (seen in game 2026-11-22: a member listed with the reader's alchemy).
function TradeSkill.ScanSkills()
  local target = scanTarget
  scanTarget = nil
  local ok, err = pcall(ScanOwnSkills)
  scanTarget = target
  if not ok then error(err, 0) end
end

local function IdFromLink(link)
  if type(link) ~= "string" then return nil end
  return tonumber(link:match("enchant:(%d+)")) or tonumber(link:match("spell:(%d+)"))
end

-- Some clients expose only the filtered recipe list. It is usable as a book snapshot only with
-- learned recipes shown and no filters that would hide any of them.
local RECIPE_FILTERS = { "GetOnlyShowMakeableRecipes", "GetOnlyShowSkillUpRecipes", "GetOnlyShowFirstCraftRecipes",
  "AreAnyInventorySlotsFiltered", "AnyRecipeCategoriesFiltered" }
local function RecipeIDs(trade)
  if trade.GetAllRecipeIDs then return ns.Try(trade.GetAllRecipeIDs) end
  if not trade.GetFilteredRecipeIDs or not trade.GetRecipeItemNameFilter then return nil end
  local search = ns.Try(trade.GetRecipeItemNameFilter)
  local learned = ns.Try(trade.GetShowLearned)
  if ns.AnySecret(search, learned) or (search and search ~= "") or learned ~= true then return nil end
  for _, name in ipairs(RECIPE_FILTERS) do
    local filtered = ns.Try(trade[name])
    if ns.IsSecret(filtered) or filtered then return nil end
  end
  local sources = rawget(_G, "Professions")
  if sources and sources.AreAllSourcesUnfiltered then
    local unfiltered = ns.Try(sources.AreAllSourcesUnfiltered)
    if ns.IsSecret(unfiltered) or unfiltered ~= true then return nil end
  end
  return ns.Try(trade.GetFilteredRecipeIDs)
end

-- The open profession window (legacy trade skill frame, craft frame, or the C_TradeSkillUI one)
function TradeSkill.ScanOpen()
  TradeSkill.lastScan = { path = "none" }
  rejected = false
  if C_TradeSkillUI and C_TradeSkillUI.IsNPCCrafting and ns.Try(C_TradeSkillUI.IsNPCCrafting) then return end
  if ns.Try(rawget(_G, "IsTradeSkillGuild")) then return end
  if not ResolveTarget() then
    TradeSkill.lastScan = { path = "linked window of someone outside the guild" }
    return
  end

  -- crafts with a cooldown in the player's own window: spellID -> seconds left (Game/Cooldowns.lua)
  local ownCooldowns = {}
  local lineName, rank, max = ns.Try(rawget(_G, "GetTradeSkillLine"))
  if lineName and lineName ~= "UNKNOWN" then
    local recipes = {}
    for i = 1, ns.Try(rawget(_G, "GetNumTradeSkills")) or 0 do
      local _, kind = ns.Try(rawget(_G, "GetTradeSkillInfo"), i)
      if kind and kind ~= "header" and kind ~= "subheader" then
        local id = IdFromLink(ns.Try(rawget(_G, "GetTradeSkillRecipeLink"), i))
        if id then
          recipes[#recipes + 1] = id
          RememberIcon(id, ns.Try(rawget(_G, "GetTradeSkillIcon"), i))
          if ns.GameGear then ns.GameGear.LearnCraft(id, ns.Try(rawget(_G, "GetTradeSkillItemLink"), i)) end
          local left = ns.Try(rawget(_G, "GetTradeSkillCooldown"), i)
          if not scanTarget and not ns.IsSecret(left) and type(left) == "number" and left > 0 then ownCooldowns[id] = left end
        end
      end
    end
    if next(ownCooldowns) and ns.GameCooldowns then ns.GameCooldowns.FromWindow(SkillByName(lineName), ownCooldowns) end
    TradeSkill.lastScan = { path = "GetTradeSkillLine", name = lineName, skillLine = SkillByName(lineName), rank = rank,
      entries = ns.Try(rawget(_G, "GetNumTradeSkills")) or 0, recipes = #recipes,
      hasRecipeLink = rawget(_G, "GetTradeSkillRecipeLink") ~= nil, sample = ns.Try(rawget(_G, "GetTradeSkillRecipeLink"), 2) }
    if #recipes > 0 then StoreOwn(SkillByName(lineName), rank, max, recipes) end
  end

  local craftName, craftRank, craftMax = ns.Try(rawget(_G, "GetCraftDisplaySkillLine"))
  if craftName then
    local recipes = {}
    for i = 1, ns.Try(rawget(_G, "GetNumCrafts")) or 0 do
      local _, _, kind = ns.Try(rawget(_G, "GetCraftInfo"), i)
      if kind and kind ~= "header" then
        local id = IdFromLink(ns.Try(rawget(_G, "GetCraftRecipeLink"), i))
        if id then
          recipes[#recipes + 1] = id
          RememberIcon(id, ns.Try(rawget(_G, "GetCraftIcon"), i))
          if ns.GameGear then ns.GameGear.LearnCraft(id, ns.Try(rawget(_G, "GetCraftItemLink"), i)) end
        end
      end
    end
    TradeSkill.lastScan = { path = "GetCraftDisplaySkillLine", name = craftName, skillLine = SkillByName(craftName),
      rank = craftRank, entries = ns.Try(rawget(_G, "GetNumCrafts")) or 0, recipes = #recipes,
      hasRecipeLink = rawget(_G, "GetCraftRecipeLink") ~= nil, sample = ns.Try(rawget(_G, "GetCraftRecipeLink"), 1) }
    if #recipes > 0 then StoreOwn(SkillByName(craftName), craftRank, craftMax, recipes) end
  end

  local trade = rawget(_G, "C_TradeSkillUI")
  local info = trade and ns.Try(trade.GetBaseProfessionInfo)
  local ids = not ns.IsSecret(info) and type(info) == "table" and RecipeIDs(trade)
  if not ns.IsSecret(ids) and type(ids) == "table"
    and not ns.AnySecret(info.professionID, info.professionName, info.skillLevel, info.maxSkillLevel) and info.professionID then
    local skillLine = P.SKILL_LINES[info.professionID] and info.professionID or SkillByName(info.professionName)
    local recipes = {}
    for _, id in ipairs(ids) do
      local recipe = ns.Try(trade.GetRecipeInfo, id)
      if ns.IsSecret(recipe) or type(recipe) ~= "table" or ns.IsSecret(recipe.learned) or recipe.learned == nil then
        recipes = {} -- the game has not returned the full book yet
        break
      end
      if recipe.learned then
        recipes[#recipes + 1] = id
        RememberIcon(id, recipe.icon)
        local output = rawget(C_TradeSkillUI, "GetRecipeOutputItemData")
        local made = output and ns.Try(output, id)
        if ns.GameGear and type(made) == "table" then ns.GameGear.LearnCraft(id, made.itemID) end
        local left = ns.Try(rawget(C_TradeSkillUI, "GetRecipeCooldown"), id)
        if not scanTarget and not ns.IsSecret(left) and type(left) == "number" and left > 0 then ownCooldowns[id] = left end
      end
    end
    if next(ownCooldowns) and ns.GameCooldowns and skillLine then ns.GameCooldowns.FromWindow(skillLine, ownCooldowns) end
    TradeSkill.lastScan = { path = "C_TradeSkillUI", name = info.professionName, skillLine = skillLine,
      rank = info.skillLevel, recipes = #recipes }
    if skillLine and #recipes > 0 then StoreOwn(skillLine, info.skillLevel, info.maxSkillLevel, recipes) end
  end
  TradeSkill.lastScan.target = scanTarget and scanTarget.name or "own"
  TradeSkill.lastScan.stale = rejected or nil -- (not the target's book: no answer to whoever asked)
  TradeSkill.lastScan.at = GetTime()
end

-- Profession links in chat: "I can do this" for the linking member (or the guid in the link)
function TradeSkill.OnChatMessage(text, sender, guid)
  if ns.AnySecret(text, sender, guid) or type(text) ~= "string" or not text:find("|Htrade:", 1, true) then return end
  local guild = ns.GuildData()
  if not guild then return end
  local db = ns.DB()
  local changed = false
  for _, link in ipairs(P.ParseTradeLinks(text)) do
    local member = ns.Roster.FindByGuid(link.guid) or (not link.guid and ns.Roster.Find(sender))
      or (link.guid == guid and ns.Roster.Find(sender))
    if member and not (db.ownChars and db.ownChars[member.key]) then
      local record = P.ValidateRecord({ ts = ns.Now(), src = "link", rank = link.rank, max = link.max })
      if record and P.Merge(ns.Store.Member(guild, member.name), link.skillLine, record) then changed = true end
    end
  end
  if changed then ns.Fire("PROFS") end
end

-- Profession set of a roster member (for census and filters)
function TradeSkill.ProfsOf(m)
  local guild = ns.GuildData()
  local record = guild and guild.members[m.key]
  return P.SetOf(record)
end

function TradeSkill.Record(m)
  local guild = ns.GuildData()
  return guild and guild.members[m.key] or nil
end

-- All known recipes as search entries { {memberName, memberKey, skillLine, spellID, recipeName, online} }
function TradeSkill.RecipeEntries()
  local guild = ns.GuildData()
  local entries = {}
  if not guild then return entries end
  for key, record in pairs(guild.members) do
    local m = ns.Roster.Find(key)
    for skillLine, prof in pairs(record.profs or {}) do
      for _, spellID in ipairs(prof.recipes or {}) do
        local name = TradeSkill.RecipeName(spellID)
        if name then
          entries[#entries + 1] = { memberName = record.name, memberKey = key, skillLine = skillLine,
            spellID = spellID, recipeName = name, online = m and m.online or false }
        end
      end
    end
  end
  return entries
end

-- Spell a profession link carries where it isn't the lowest rank spell: mining's recipe book is Smelting
local LINK_SPELL = { [186] = 2656 }

-- First profession spell of a skill line (the spell a profession link carries)
local function ProfessionSpell(skillLine)
  if LINK_SPELL[skillLine] then return LINK_SPELL[skillLine] end
  local best
  for spell, line in pairs(P.SPELL_TO_SKILL) do
    if line == skillLine and (not best or spell < best) then best = spell end
  end
  return best
end

-- Builds the profession link of a roster member: "trade:<guid>:<spellID>:<skillLine>"
function TradeSkill.BuildLink(m, skillLine)
  local spell = ProfessionSpell(skillLine)
  if not (m and m.guid and spell) then return nil end
  return ("trade:%s:%d:%d"):format(m.guid, spell, skillLine)
end

-- Whether Blizzard may show this member's recipe book now: online (it opens only when they are on the
-- player's current server, which no data tells beforehand)
function TradeSkill.CanOpenBook(m)
  return m and m.online and m.guid and true or false
end

-- Opens a member's recipe book in Blizzard's window (it gets stored like a clicked link)
function TradeSkill.OpenBook(m, skillLine)
  local link = TradeSkill.BuildLink(m, skillLine)
  local setItemRef = rawget(_G, "SetItemRef")
  if not (link and setItemRef) then return false end
  return (pcall(setItemRef, link, "[" .. TradeSkill.Name(skillLine) .. "]", "LeftButton"))
end

-- /guildpanel probe <name> <profession>: opens a self-built profession link of a guild member. Experiment:
-- does Forever open recipe books that nobody posted, also of offline members?
function TradeSkill.Probe(args)
  local print = ns.Print
  local words = {}
  for word in (args or ""):gmatch("%S+") do words[#words + 1] = word end
  local profWord = table.remove(words)
  local m = ns.Roster.Find(table.concat(words, " "))
  local skillLine = profWord and SkillByName(profWord)
  if not m or not skillLine then
    print(("probe: usage %s probe <member name> <profession>, e.g. %s probe Makira Farron Alchemy"):format(
      ns.COMMAND, ns.COMMAND))
    return
  end
  local link = TradeSkill.BuildLink(m, skillLine)
  print(("probe: %s (%s), %s -> %s"):format(m.name, m.online and "online" or "offline", TradeSkill.Name(skillLine), tostring(link)))
  local setItemRef = rawget(_G, "SetItemRef")
  if link and setItemRef then
    local ok, err = pcall(setItemRef, link, "[" .. TradeSkill.Name(skillLine) .. "]", "LeftButton")
    if not ok then print("probe: SetItemRef failed: " .. tostring(err)) end
  end
  local enabled = C_TradeSkillUI and rawget(C_TradeSkillUI, "IsGuildTradeSkillsEnabled")
  print("probe: guild tradeskills enabled = " .. tostring(enabled and ns.Try(enabled)))
end

-- /guildpanel profdump: every profession info the client hands out right now (experiment: while another
-- member's recipe book is open, does it also tell their other professions, e.g. herbalism skill?)
function TradeSkill.ProfDump()
  local print = ns.Print
  local ui = C_TradeSkillUI or {}
  local linkedFn = rawget(ui, "IsTradeSkillLinked")
  print("profdump: linked = " .. tostring(linkedFn and select(1, ns.Try(linkedFn))) .. ", name = "
    .. tostring(linkedFn and select(2, ns.Try(linkedFn))))
  local base = ui.GetBaseProfessionInfo and ns.Try(ui.GetBaseProfessionInfo)
  if type(base) == "table" then
    print(("  base: %s id %s, %s/%s"):format(tostring(base.professionName), tostring(base.professionID),
      tostring(base.skillLevel), tostring(base.maxSkillLevel)))
  end
  for _, skillLine in ipairs(P.ORDER) do
    local info = ui.GetProfessionInfoBySkillLineID and ns.Try(ui.GetProfessionInfoBySkillLineID, skillLine)
    if type(info) == "table" then
      print(("  %s (%d): %s/%s, name %s"):format(TradeSkill.Name(skillLine), skillLine, tostring(info.skillLevel),
        tostring(info.maxSkillLevel), tostring(info.professionName)))
    else
      print(("  %s (%d): -"):format(TradeSkill.Name(skillLine), skillLine))
    end
  end
  local children = ui.GetChildProfessionInfos and ns.Try(ui.GetChildProfessionInfos)
  if type(children) == "table" then
    for _, info in ipairs(children) do
      print(("  child: %s id %s, %s/%s"):format(tostring(info.professionName), tostring(info.professionID),
        tostring(info.skillLevel), tostring(info.maxSkillLevel)))
    end
  end
end

-- /guildpanel debug: what Guild knows about the current character and how the last scan went
function TradeSkill.Debug()
  local print = ns.Print
  local guild = ns.GuildData()
  local me = ns.PlayerName()
  local record = guild and guild.members[ns.Names.Key(me)]
  print(("debug: %s, guild data %s"):format(me, guild and "yes" or "no"))
  for skillLine, prof in pairs(record and record.profs or {}) do
    print(("  %s (%d): %s/%s, recipes %s, %s, src %s"):format(TradeSkill.Name(skillLine), skillLine,
      tostring(prof.rank), tostring(prof.max), prof.recipes and #prof.recipes or "none", ns.UI.Age(prof.ts), prof.src))
  end
  local s = TradeSkill.lastScan
  if not s then
    print("  last scan: never since login/reload")
  else
    print(("  last scan (%s): path %s, name %s, skillLine %s, rank %s, entries %s, recipes %s, recipeLink %s"):format(
      tostring(s.target), tostring(s.path), tostring(s.name), tostring(s.skillLine), tostring(s.rank), tostring(s.entries),
      tostring(s.recipes), tostring(s.hasRecipeLink)))
    if s.sample then print("  sample link: " .. s.sample:gsub("|", "||")) end
  end
  print(("  trade skill events seen: %d, linked check function: %s"):format(TradeSkill.events or 0,
    tostring((C_TradeSkillUI and rawget(C_TradeSkillUI, "IsTradeSkillLinked")) ~= nil or rawget(_G, "IsTradeSkillLinked") ~= nil)))
end
