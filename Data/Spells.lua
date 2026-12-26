local ADDON_NAME, NS = ...

NS.Spells = {}

NS.DEBUFF_TYPES = {
    Magic   = { order = 1, r = 0.25, g = 0.62, b = 1.00, hex = "409EFF", badge = "M" },
    Curse   = { order = 2, r = 0.68, g = 0.38, b = 0.96, hex = "AD61F5", badge = "C" },
    Disease = { order = 3, r = 0.85, g = 0.58, b = 0.24, hex = "D9943D", badge = "D" },
    Poison  = { order = 4, r = 0.24, g = 0.82, b = 0.42, hex = "3DD16B", badge = "P" },
}

local function R(id, rank, learnedLvl)
    return {
        id = id,
        rank = rank,
        learnedLvl = learnedLvl,
        minTargetLvl = math.max(1, learnedLvl - 10),
    }
end

NS.CLASS_RESURRECTS = {
    PRIEST = {
        { key = "RESURRECTION",
          ranks = { R(2006, 1, 10), R(2010, 2, 22), R(10880, 3, 34), R(10881, 4, 46), R(20770, 5, 58) } },
    },
    PALADIN = {
        { key = "REDEMPTION",
          ranks = { R(7328, 1, 12), R(10322, 2, 24), R(10324, 3, 36), R(20772, 4, 48), R(20773, 5, 60) } },
    },
    SHAMAN = {
        { key = "ANCESTRAL_SPIRIT",
          ranks = { R(2008, 1, 12), R(20609, 2, 24), R(20610, 3, 36), R(20776, 4, 48), R(20777, 5, 60) } },
    },
    DRUID = {
        { key = "REVIVE",
          ranks = { R(437138, 1, 12), R(1237948, 2, 24), R(1237949, 3, 36), R(1237950, 4, 48), R(1237951, 5, 60) } },
    },
    HUNTER = {
        { key = "REVIVE_PET", isPetRes = true,
          ranks = { R(982, 1, 10) } },
    },
}

NS.NEVER_CLEANSE_SPELLS = {
    [28169] = true,
}

NS.TACTICAL_BLESSINGS = {
    [1022] = true, [5599] = true, [10278] = true, [442948] = true,
    [1044] = true,
    [6940] = true, [20729] = true,
}

NS.TANK_AURAS = {
    [71] = true,
    [5487] = true,
    [9634] = true,
    [25780] = true,
}

NS.WELL_FED_AURAS = {
    [19705] = true, [19706] = true, [19708] = true, [19709] = true, [19710] = true, [19711] = true,
    [24799] = true, [24870] = true, [25661] = true, [25694] = true, [25941] = true,
    [1225778] = true, [1225779] = true, [1225780] = true, [1225782] = true, [1248406] = true,
    [1248420] = true, [1248421] = true, [1248422] = true, [1248688] = true, [1249519] = true,
    [1249520] = true, [1249521] = true, [1249523] = true, [1249907] = true, [1249926] = true,
    [1249927] = true, [1283082] = true, [1294007] = true, [1302064] = true, [1319310] = true,
}
NS.FLASK_AURAS = {
    [17626] = true, [17627] = true, [17628] = true, [17629] = true,
    [1213886] = true, [1213892] = true, [1213897] = true, [1213901] = true,
    [1293740] = true, [1293741] = true, [1293742] = true, [1293743] = true,
}

NS.CLASS_DISPELS = {
    PRIEST = {
        { key = "DISPEL_MAGIC", cures = { Magic = true }, harmToo = true,
          ranks = { R(527, 1, 18), R(988, 2, 36) } },
        { key = "ABOLISH_DISEASE", cures = { Disease = true }, abolishAuraID = 552,
          ranks = { R(552, 1, 32) } },
        { key = "CURE_DISEASE", cures = { Disease = true },
          ranks = { R(528, 1, 14) } },
    },
    PALADIN = {
        { key = "CLEANSE", cures = { Magic = true, Poison = true, Disease = true },
          ranks = { R(4987, 1, 42) } },
        { key = "PURIFY", cures = { Poison = true, Disease = true },
          ranks = { R(1152, 1, 8) } },
    },
    DRUID = {
        { key = "ABOLISH_POISON", cures = { Poison = true }, abolishAuraID = 2893,
          ranks = { R(2893, 1, 26) } },
        { key = "CURE_POISON", cures = { Poison = true },
          ranks = { R(8946, 1, 14) } },
        { key = "REMOVE_CURSE", cures = { Curse = true },
          ranks = { R(2782, 1, 24) } },
    },
    MAGE = {
        { key = "REMOVE_LESSER_CURSE", cures = { Curse = true },
          ranks = { R(475, 1, 18) } },
    },
    SHAMAN = {
        { key = "CURE_POISON_SHAMAN", cures = { Poison = true },
          ranks = { R(526, 1, 16) } },
        { key = "CURE_DISEASE_SHAMAN", cures = { Disease = true },
          ranks = { R(2870, 1, 22) } },
    },
    WARLOCK = {
        { key = "DEVOUR_MAGIC", cures = { Magic = true }, isPetSpell = true, harmToo = true,
          ranks = { R(19505, 1, 30), R(19731, 2, 38), R(19734, 3, 46), R(19736, 4, 54) } },
    },
}

NS.CLASS_BUFFS = {
    DRUID = {
        {
            key = "MARK_OF_THE_WILD", defaultSlot = 1, duration = 3600,
            ranks = { R(1126, 1, 1), R(5232, 2, 10), R(6756, 3, 20), R(5234, 4, 30), R(8907, 5, 40),
                      R(9884, 6, 50), R(9885, 7, 60) },
            groupRanks = { R(21849, 1, 50), R(21850, 2, 60) },
        },
        {
            key = "THORNS", defaultSlot = 2, tankPriority = true, duration = 600,
            ranks = { R(467, 1, 6), R(782, 2, 14), R(1075, 3, 24), R(8914, 4, 34), R(9756, 5, 44), R(9910, 6, 54) },
        },
        {
            key = "NATURES_GRASP", defaultSlot = 2, isSelfOnly = true, isOptionalBuff = true, duration = 45,
            ranks = { R(16689, 1, 10), R(16810, 2, 18), R(16811, 3, 28), R(16812, 4, 38), R(16813, 5, 48), R(17329, 6, 58) },
        },
    },

    PRIEST = {
        {
            key = "FORTITUDE", defaultSlot = 1, duration = 3600,
            ranks = { R(1243, 1, 1), R(1244, 2, 12), R(1245, 3, 24), R(2791, 4, 36), R(10937, 5, 48), R(10938, 6, 60) },
            groupRanks = { R(21562, 1, 48), R(21564, 2, 60) },
        },
        {
            key = "INNER_FIRE", defaultSlot = 2, isSelfOnly = true, duration = 600,
            ranks = { R(588, 1, 12), R(7128, 2, 20), R(602, 3, 30), R(1006, 4, 40), R(10951, 5, 50), R(10952, 6, 60) },
        },
        {
            key = "SPIRIT", defaultSlot = 2, manaUsersOnly = true, duration = 3600,
            ranks = { R(14752, 1, 30), R(14818, 2, 40), R(14819, 3, 50), R(27841, 4, 60) },
            groupRanks = { R(27681, 1, 60) },
        },
        {
            key = "SHADOW_PROT", defaultSlot = 2, duration = 600,
            ranks = { R(976, 1, 30), R(10957, 2, 42), R(10958, 3, 56) },
            groupRanks = { R(27683, 1, 56) },
        },
        {
            key = "FEAR_WARD", defaultSlot = 2, isOptionalBuff = true, duration = 180,
            ranks = { R(6346, 1, 20) },
        },
        {
            key = "SHADOWFORM", defaultSlot = 2, isSelfOnly = true, isOptionalBuff = true,
            ranks = { R(15473, 1, 40) },
        },
        {
            key = "SHADOWGUARD", defaultSlot = 2, isSelfOnly = true, isOptionalBuff = true, duration = 600, minCharges = 1,
            ranks = { R(18137, 1, 20), R(19308, 2, 28), R(19309, 3, 36), R(19310, 4, 44), R(19311, 5, 52), R(19312, 6, 60) },
        },
    },

    MAGE = {
        {
            key = "ARCANE_INTELLECT", defaultSlot = 1, manaUsersOnly = true, duration = 3600,
            ranks = { R(1459, 1, 1), R(1460, 2, 14), R(1461, 3, 28), R(10156, 4, 42), R(10157, 5, 56) },
            groupRanks = { R(23028, 1, 56) },
        },
        {

            key = "ICE_ARMOR", defaultSlot = 2, isSelfOnly = true, duration = 1800,
            ranks = { R(168, 1, 1), R(7300, 2, 10), R(7301, 3, 20), R(7302, 1, 30), R(7320, 2, 40),
                      R(10219, 3, 50), R(10220, 4, 60) },
            alsoSatisfiedBy = { 6117, 22782, 22783 },
        },
        {
            key = "MAGE_ARMOR", defaultSlot = 2, isSelfOnly = true, duration = 1800,
            ranks = { R(6117, 1, 34), R(22782, 2, 46), R(22783, 3, 58) },
            alsoSatisfiedBy = { 168, 7300, 7301, 7302, 7320, 10219, 10220 },
        },
        {
            key = "DAMPEN_MAGIC", defaultSlot = 2, isOptionalBuff = true, duration = 600,
            ranks = { R(604, 1, 12), R(8450, 2, 24), R(8451, 3, 36), R(10173, 4, 48), R(10174, 5, 60) },
        },
        {
            key = "AMPLIFY_MAGIC", defaultSlot = 2, isOptionalBuff = true, duration = 600,
            ranks = { R(1008, 1, 18), R(8455, 2, 30), R(10169, 3, 42), R(10170, 4, 54) },
        },
    },

    PALADIN = {
        {
            key = "BLESS_MIGHT", defaultSlot = 1, isMainBlessing = true, duration = 3600,
            ranks = { R(19740, 1, 4), R(19834, 2, 12), R(19835, 3, 22), R(19836, 4, 32), R(19837, 5, 42),
                      R(19838, 6, 52), R(25291, 7, 60) },
            groupRanks = { R(25782, 1, 52), R(25916, 2, 60) },
        },
        {
            key = "BLESS_WISDOM", defaultSlot = 1, isMainBlessing = true, manaUsersOnly = true, duration = 3600,
            ranks = { R(19742, 1, 14), R(19850, 2, 24), R(19852, 3, 34), R(19853, 4, 44), R(19854, 5, 54),
                      R(25290, 6, 60) },
            groupRanks = { R(25894, 1, 54), R(25918, 2, 60) },
        },
        {
            key = "BLESS_KINGS", defaultSlot = 1, isMainBlessing = true, duration = 3600,
            ranks = { R(20217, 1, 20) },
            groupRanks = { R(25898, 1, 60) },
        },
        {
            key = "DEVOTION_AURA", defaultSlot = 2, isSelfOnly = true,
            ranks = { R(465, 1, 1), R(10290, 2, 10), R(643, 3, 20), R(10291, 4, 30), R(1032, 5, 40),
                      R(10292, 6, 50), R(10293, 7, 60) },
            alsoSatisfiedBy = {
                7294, 10298, 10299, 10300, 10301,
                19746,
                19876, 19895, 19896,
                19888, 19897, 19898,
                19891, 19899, 19900,
                20218,
            },
        },
        {
            key = "OATH_OF_LIGHT", defaultSlot = 2, isOptionalBuff = true, duration = 1800,
            ranks = { R(1328548, 1, 40) },
        },
        {
            key = "RIGHTEOUS_FURY", defaultSlot = 2, isOptionalBuff = true, isSelfOnly = true, duration = 1800,
            ranks = { R(25780, 1, 16) },
        },
    },

    SHAMAN = {
        {
            key = "LIGHTNING_SHIELD", defaultSlot = 1, isSelfOnly = true, duration = 600, minCharges = 1,
            ranks = { R(324, 1, 8), R(325, 2, 16), R(905, 3, 24), R(945, 4, 32), R(8134, 5, 40),
                      R(10431, 6, 48), R(10432, 7, 56) },
            alsoSatisfiedBy = { 408510 },
        },
        {
            key = "WATER_SHIELD", defaultSlot = 1, isSelfOnly = true, duration = 600, minCharges = 1,
            ranks = { R(408510, 1, 20) },
            alsoSatisfiedBy = { 324, 325, 905, 945, 8134, 10431, 10432 },
        },
        {
            key = "WINDFURY_WEAPON", defaultSlot = 2, isSelfOnly = true, isWeaponImbue = true, duration = 300,
            ranks = { R(8232, 1, 30), R(8235, 2, 40), R(10486, 3, 50), R(16362, 4, 60) },
        },
        {
            key = "ROCKBITER_WEAPON", defaultSlot = 2, isSelfOnly = true, isWeaponImbue = true, isOptionalBuff = true, duration = 300,
            ranks = { R(8017, 1, 1), R(8018, 2, 8), R(8019, 3, 16), R(10399, 4, 24), R(16314, 5, 34), R(16315, 6, 44), R(16316, 7, 54) },
        },
        {
            key = "FLAMETONGUE_WEAPON", defaultSlot = 2, isSelfOnly = true, isWeaponImbue = true, isOptionalBuff = true, duration = 300,
            ranks = { R(8024, 1, 10), R(8027, 2, 18), R(8030, 3, 26), R(16339, 4, 36), R(16341, 5, 46), R(16342, 6, 56) },
        },
        {
            key = "FROSTBRAND_WEAPON", defaultSlot = 2, isSelfOnly = true, isWeaponImbue = true, isOptionalBuff = true, duration = 300,
            ranks = { R(8033, 1, 20), R(8038, 2, 28), R(10456, 3, 38), R(16355, 4, 48), R(16356, 5, 58) },
        },
        {
            key = "WATER_BREATHING", defaultSlot = 2, isOptionalBuff = true, duration = 600,
            ranks = { R(131, 1, 22) },
        },
        {
            key = "WATER_WALKING", defaultSlot = 2, isOptionalBuff = true, duration = 600,
            ranks = { R(546, 1, 28) },
        },
    },

    WARLOCK = {
        {

            key = "DEMON_ARMOR", defaultSlot = 1, isSelfOnly = true, duration = 1800,
            ranks = { R(687, 1, 1), R(696, 2, 10), R(706, 1, 20), R(1086, 2, 30), R(11733, 3, 40),
                      R(11734, 4, 50), R(11735, 5, 60) },
        },
        {
            key = "SOUL_LINK", defaultSlot = 2, isSelfOnly = true, requiresPet = true,
            ranks = { R(19028, 1, 40) },
            alsoSatisfiedBy = { 25228 },
        },
        {
            key = "UNENDING_BREATH", defaultSlot = 2, isOptionalBuff = true, duration = 600,
            ranks = { R(5697, 1, 16) },
        },
        {
            key = "DETECT_INVIS", defaultSlot = 2, isOptionalBuff = true, duration = 600,
            ranks = { R(132, 1, 26), R(2970, 2, 38), R(11743, 3, 50) },
        },
    },

    WARRIOR = {
        {
            key = "BATTLE_SHOUT", defaultSlot = 1, isSelfOnly = true, duration = 120,
            ranks = { R(6673, 1, 1), R(5242, 2, 12), R(6192, 3, 22), R(11549, 4, 32), R(11550, 5, 42),
                      R(11551, 6, 52), R(25289, 7, 60) },
        },
    },

    HUNTER = {
        {
            key = "ASPECT_HAWK", defaultSlot = 1, isSelfOnly = true,
            ranks = { R(13165, 1, 10), R(14318, 2, 18), R(14319, 3, 28), R(14320, 4, 38), R(14321, 5, 48),
                      R(14322, 6, 58), R(25296, 7, 60) },
            alsoSatisfiedBy = { 13163, 5118, 13159, 20043, 20190, 13161, 1299445, 1299446, 1299447 },
        },
        {
            key = "TRUESHOT_AURA", defaultSlot = 2, isSelfOnly = true,
            ranks = { R(1299346, 1, 25), R(1299348, 2, 32), R(19506, 1, 40), R(20905, 2, 50), R(20906, 3, 60) },
        },
        {
            key = "ASPECT_WILD", defaultSlot = 2, isSelfOnly = true, isOptionalBuff = true,
            ranks = { R(20043, 1, 46), R(20190, 2, 56) },
        },
        {
            key = "ASPECT_BEAST", defaultSlot = 2, isSelfOnly = true, isOptionalBuff = true,
            ranks = { R(13161, 1, 30), R(1299445, 2, 40), R(1299446, 3, 50), R(1299447, 4, 60) },
        },
    },
}

NS.GROUP_REAGENTS = {
    [21849] = 17021, [21850] = 17026,
    [21562] = 17028, [21564] = 17029,
    [27681] = 17029,
    [27683] = 17029,
    [23028] = 17020,
    [25782] = 21177, [25916] = 21177, [25894] = 21177,
    [25918] = 21177, [25898] = 21177,
}

NS.REAGENT_ECONOMY_SPELL = 1225503
NS.VENDOR_REAGENTS = { [17020] = true, [17021] = true, [17026] = true, [17028] = true, [17029] = true, [21177] = true }

NS.NON_MANA_CLASSES = { WARRIOR = true, ROGUE = true }

NS.PHYSICAL_CLASSES = { WARRIOR = true, ROGUE = true, HUNTER = true }
