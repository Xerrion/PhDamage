local bootstrap = require("tests.bootstrap")
local ns = bootstrap.ns
local spellEvaluator = ns.Calculation.SpellEvaluator

describe("Client data profiles", function()
    it("exposes the TBC data loaded by the current TOC as the default profile", function()
        local tbc = ns.GameProfile
        assert.equal("tbc", tbc.id)
        assert.equal(ns.SpellData, tbc.spells)
        assert.equal(ns.TalentMap, tbc.talents)
        assert.equal(ns.AuraMap, tbc.auras)

        local state = bootstrap.makePlayerState()
        assert.same(spellEvaluator.Evaluate(686, state, 1, tbc), spellEvaluator.Evaluate(686, state, 1))
    end)

    it("can calculate a distinct profile without leaking its spells, modifiers or rules into TBC", function()
        local tbc = ns.GameProfile
        local combat = {}
        for key, value in pairs(tbc.combat) do combat[key] = value end
        combat.globalCooldown = 2
        combat.spellMissRate = 0.30
        combat.maxSpellHit = 1

        -- Deliberately synthetic: this is not data for another WoW client.
        local profile = {
            combat = combat,
            spells = {
                [1] = {
                    name = "Test spell", school = ns.SCHOOL_FIRE, spellType = "direct",
                    castTime = 0, canCrit = false,
                    ranks = { [1] = { spellID = 1, level = 1, minDmg = 100, maxDmg = 100 } },
                },
            },
            talents = {
                ["WARLOCK:1:1"] = { effects = { { type = ns.MOD.DAMAGE_MULTIPLIER, value = 0.1 } } },
            },
            auras = {
                [1] = { target = "player", effects = { { type = ns.MOD.DAMAGE_MULTIPLIER, value = 0.2 } } },
            },
        }

        local state = bootstrap.makePlayerState()
        state.stats.spellHit = 0
        local live = spellEvaluator.Evaluate(686, state)
        state.talents["1:1"] = 1
        state.auras.player[1] = 1
        local result = spellEvaluator.Evaluate(1, state, nil, profile)
        assert.is_near(0.7, result.hitProbability, 0.00001)
        assert.equal(2, result.castTime)
        assert.is_near(46.2, result.dps, 0.00001)
        assert.same(result, spellEvaluator.EvaluateByName("TEST SPELL", state, profile))
        assert.same({ result }, spellEvaluator.EvaluateAll(state, profile))
        assert.is_nil(spellEvaluator.Evaluate(1, state))
        assert.is_nil(spellEvaluator.Evaluate(686, state, nil, profile))
        assert.same(live, spellEvaluator.Evaluate(686, state))
    end)
end)
