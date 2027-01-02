local _, ns = ...

-- Mechanics checked against the individual WoWF Guides walkthroughs and Blizzard's December 18, 2026 hotfix list.
-- https://news.blizzard.com/en-us/article/24315281/wow-forever-hotfixes-december-18-2026
local base = "https://wowfguides.com/barrow-deeps/"

ns.Guides.RegisterRaid({
  key = "barrow", name = "The Barrow Deeps",
  icon = "Spell_Frost_FrostNova",
  bosses = {
    {
      key = "chillhowl", name = "Chillhowl", url = base .. "chillhowl/",
      icon = "Spell_Frost_FrostBolt02",
      displayID = 141938,
      warnings = {
        "Tank faces Chillhowl away. Melee fan out behind him and everyone spreads 5 yd for Stalagmite Upheaval.",
        "Step away from the targeted spot before Snowlder Toss lands.",
        "Run outward against Frigid Squall, tanks included. Get beyond 20 yd before Furious Smash.",
        "After the Smash, move Chillhowl farther along the wall and regroup clear of the Snowdrift.",
        "With two tanks, swap at about 10 Bitter Cold stacks. A solo tank should save a defensive for high stacks.",
      },
    },
    {
      key = "tangleclaw", name = "Elder Tangleclaw", url = base .. "tangleclaw/",
      icon = "Spell_Nature_ChainLightning",
      displayID = 145087,
      warnings = {
        "One tank holds Tangleclaw. Ranged and healers spread at least 5 yd for Chain Lightning.",
        "Focus one totem at a time. Kill Fire first, then Water, Wind, and Earth. Fire's pulses get stronger while it lives.",
        "Ranged break Crushing Waters bubbles. Blessing of Protection frees the target. The bubble survives the Water Totem.",
        "Gather Rumblers on the tank and kill the Earth Totem to clear them. Use a tank defensive while the Wind Totem is up.",
        "Push the boss near 30%. All four totems return together, so use cooldowns and repeat the usual kill order.",
      },
    },
    {
      key = "amethrax", name = "Amethrax", url = base .. "amethrax/",
      icon = "INV_Misc_Gem_Amethyst_01",
      displayID = 144670,
      warnings = {
        "Tank Amethrax with your back to the wall. The raid stays behind him and keeps clear of his frontal.",
        "Tank swap after each Crystal Breaker. Shield or use a defensive before the hit.",
        "Heal the raid through both Geode Pulses in each cycle.",
        "Move the boss farther along the wall whenever a crystal forms. Follow and avoid every old crystal.",
      },
    },
    {
      key = "khalith", name = "Khalith the Dreadspinner", url = base .. "khalith/",
      icon = "Spell_Nature_Web",
      displayID = 144154,
      warnings = {
        "Tank Broodweaver Arrax in place. Melee stay on Arrax and ranged and healers spread out to the south.",
        "If Khalith fixates you, kite her past Arrax for cleave. Keep Khalith slowed.",
        "If a player gets trapped in a web, break it immediately.",
        "Cover Dreadful Pierce on the tank. Cleanse Ruinous Blight quickly or use anti-venom.",
        "Focus Arrax and cleave Khalith as she passes. Finish both spiders within a few seconds.",
      },
    },
    {
      key = "well", name = "Well of Sorrow", url = base .. "well/",
      icon = "Spell_Frost_SummonWaterElemental",
      displayID = 144287,
      warnings = {
        "Spread at least 5 yd. Ranged and healers stay west of the Well. Keep the tank in line of sight.",
        "Power Overwhelming carriers stay away from others, especially the tank. Keep the buff only while healers can handle it.",
        "Tank the Corrupted Tears and kill them apart. Each leftover fel puddle clears Power for one player.",
        "Top off the raid for Merciless Flood and the tank for Hydraulic Press.",
        "During the last 20%, warriors may keep Power for Execute if healing can support it. Finish before enrage.",
      },
    },
    {
      key = "dellynar", name = "Del'lynar Songwood", url = base .. "dellynar/",
      icon = "Spell_Arcane_ArcaneTorrent",
      displayID = 142070,
      warnings = {
        "Split into two groups of at least three, with melee on one side and ranged and healers on the other.",
        "Arcane Orb targets the tank. Run through your assigned group so three players intercept it, then have the other tank taunt.",
        "Move more than 8 yd from Arcane Images when they arrive. Regroup for the next Orb once clear.",
        "Heal through Runic Tempest and stay in position for Orb soaks.",
        "When Del'lynar teleports to a wall, head to the opposite wall before Inexorable Advance.",
        "At 9%, wait out Time Stop. The encounter ends when Del'lynar escapes through his portal.",
      },
    },
    {
      key = "ravus", name = "Ravus and Darlissa", url = base .. "ravus/",
      icon = "Spell_Shadow_Charm",
      displayID = 105317,
      warnings = {
        "Pull the bosses onto opposite platforms at least 40 yd apart. They share health. Keep both tanks topped for Ravish.",
        "Assign physical damage to one boss and casters to the other. Healers stand to the side between both tanks, clear of the novas.",
        "Take Out With a Bang to the edge of the room and cluster the pools there.",
        "Stop charmed players with crowd control and burst them below half health before they reach a boss. Avoid damage over time.",
      },
    },
    {
      key = "sonya", name = "Sonya Darkhallow", url = base .. "sonya/",
      icon = "Ability_Rogue_FanofKnives",
      displayID = 142071,
      warnings = {
        "Both tanks keep your backs to the wall. Swap after Shadow Strike unless a fresh Grounding Totem absorbs it.",
        "Keep all but two assigned ranged players in melee. Those two stay well away from others to bait Fan of Knives.",
        "Stack on the tank during Enveloping Shadows at 75%, 50%, and 25%. Move together around traps when Shadow Barrage starts.",
        "Kite the Guardian Effigy's beam away from the raid and return to the stack when Enveloping Shadows starts.",
        "After the last Shadows, keep damaging Sonya until the Avatar. Off-tank grab the Avatar, then taunt Sonya at her next Shadow Strike.",
        "Stun and burn the Avatar. As soon as it dies, use the opening to finish Sonya.",
      },
    },
    {
      key = "umbrinoth", name = "Umbrinoth", url = base .. "umbrinoth/",
      icon = "Spell_Shadow_SummonInfernal",
      displayID = 144614,
      warnings = {
        "Tank facing the north wall below the portal. Spread 5 yd and turn him to the raid to split each Infernal Slash. Heal through Rain of Chaos.",
        "Cleanse Doom promptly. Run Mark of Chaos to the wall before dispelling it. Tank, lay the fire trail away from the raid.",
        "At 80%, group the imps and lower their health evenly. Chain a stun and a silence before bursting them together.",
        "Move to the center just after a Slash near 65%. Kite the Felguard through melee, then stun and kill it without letting it swing.",
        "At 40%, wait for the Felhunters' healing links, then stun all four. Tank them and keep damage on the boss.",
        "At 20%, break the new links and tank imps and Felhunters. Kite the Felguard, stun it during Cave In, and burn Umbrinoth.",
      },
    },
  },
})
