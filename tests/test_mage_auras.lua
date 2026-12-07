-------------------------------------------------------------------------------
-- test_mage_auras
-- Tests for Mage aura (buff/debuff) modifiers
-------------------------------------------------------------------------------
local bootstrap = require("tests.bootstrap")
local ns = bootstrap.ns
local makeMageState = bootstrap.makeMageState
local SpellEvaluator = ns.Calculation.SpellEvaluator

describe("Mage Auras", function()

    describe("Arcane Power", function()
        it("should add 30% damage to Fire spells", function()
            local state = makeMageState()
            state.auras.player[12042] = true
            local r = SpellEvaluator.Evaluate(2136, state)  -- Fire Blast R9
            assert.is_near(1093 * 1.30, r.minDmg, 1)
            assert.is_near(1215 * 1.30, r.maxDmg, 1)
        end)

        it("should add 30% damage to Frost spells", function()
            local state = makeMageState()
            state.auras.player[12042] = true
            local r = SpellEvaluator.Evaluate(116, state)  -- Frostbolt R14
            assert.is_near(1444 * 1.30, r.minDmg, 1)
            assert.is_near(1494 * 1.30, r.maxDmg, 1)
        end)

        it("should add 30% damage to Arcane spells", function()
            local state = makeMageState()
            state.auras.player[12042] = true
            local r = SpellEvaluator.Evaluate(30451, state)  -- Arcane Blast
            assert.is_near(1382 * 1.30, r.minDmg, 1)
            assert.is_near(1486 * 1.30, r.maxDmg, 1)
        end)

        it("should stack with talent damage bonuses", function()
            local state = makeMageState()
            state.auras.player[12042] = true
            state.talents["2:13"] = 5  -- Fire Power +10% additive
            local r = SpellEvaluator.Evaluate(2136, state)  -- Fire Blast R9
            -- Talent additive: 1.10, Arcane Power multiplicative: *1.30
            -- Total: 1093 * 1.10 * 1.30
            assert.is_near(1093 * 1.10 * 1.30, r.minDmg, 1)
        end)

        it("should add 30% damage to channel spells", function()
            local state = makeMageState()
            state.auras.player[12042] = true
            local r = SpellEvaluator.Evaluate(5143, state)  -- Arcane Missiles R11
            -- Base totalDmg 2860 (1430 + 1000*1.43) * 1.30 = 3718
            assert.is_near(2860 * 1.30, r.totalDmg, 1)
        end)

        it("should add 30% damage to hybrid spell direct portion", function()
            local state = makeMageState()
            state.auras.player[12042] = true
            local r = SpellEvaluator.Evaluate(133, state)  -- Fireball R14
            assert.is_near(1717 * 1.30, r.directMin, 1)
            assert.is_near(1913 * 1.30, r.directMax, 1)
        end)
    end)

    describe("Molten Armor", function()
        it("should add 3% crit to all spells", function()
            local state = makeMageState()
            state.auras.player[30482] = true
            local r = SpellEvaluator.Evaluate(116, state)  -- Frostbolt R14
            assert.is_near(0.10 + 0.03, r.critChance, 0.001)
        end)

        it("should add 3% crit to Fire spells", function()
            local state = makeMageState()
            state.auras.player[30482] = true
            local r = SpellEvaluator.Evaluate(2136, state)  -- Fire Blast
            assert.is_near(0.10 + 0.03, r.critChance, 0.001)
        end)

        it("should stack with talent crit bonuses", function()
            -- Critical Mass (2:11) was removed from TalentMap (plan 44, Bug A);
            -- substitute Improved Flamestrike (2:9, +5%/rank) on Flamestrike to
            -- exercise aura + talent crit stacking on a Fire spell.
            local state = makeMageState()
            state.auras.player[30482] = true
            state.talents["2:9"] = 3  -- Improved Flamestrike +15% crit on Flamestrike
            local r = SpellEvaluator.Evaluate(2120, state)  -- Flamestrike R7
            assert.is_near(0.10 + 0.03 + 0.15, r.critChance, 0.001)
        end)
    end)

    -- TODO: Icy Veins (12472) — haste handled by WoW API, no damage modifier
end)
