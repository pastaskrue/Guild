local _, ns = ...

-- Mechanics summarized from the linked WoWF Guides tutorial and checked against Blizzard's
-- December 18, 2026 Forever hotfixes.
ns.Guides.RegisterRaid({
  key = "onyxia",
  name = "Onyxia's Lair",
  icon = "INV_Misc_Head_Dragon_Black",
  bosses = {
    {
      key = "onyxia",
      name = "Onyxia",
      icon = "INV_Misc_Head_Dragon_Black",
      displayID = 8570,
      url = "https://wowfguides.com/onyxias-lair/",
      warnings = {
        "On the ground, tank with your back to the wall. Raid stack on Onyxia's left flank, clear of her head, tail and the egg caves.",
        "Healers, shield the tank as Flame Breath starts. The tank's wall position keeps Wing Buffet from moving the boss.",
        "She takes off at 65%. Off-tank, gather whelps from both side caves for AoE. Ranged, keep damage on Onyxia.",
        "Separate the two Lair Guards and face them away. Leave the 12-yard Blast Nova radius and take targeted Fireballs out of the group.",
        "When she moves for Deep Breath, clear the lane in front of her by moving to her side or behind her.",
        "At 40% she lands. Main tank, taunt and turn her to the wall. Ranged and healers, stay on her flank beyond 35 yards. Dodge lava cracks.",
        "Use Fear Ward, Berserker Rage and Tremor for Bellowing Roar. If the tank stays feared, the off-tank taunts from the same spot.",
      },
    },
  },
})
