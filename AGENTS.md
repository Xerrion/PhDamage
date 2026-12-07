# PhDamage - Agent Guidelines

Project-specific rules for the PhDamage addon. See the parent `AGENTS.md` for general WoW addon development rules.

---

## Architecture

PhDamage uses a strict 4-layer architecture:

| Layer | Directory | Rule |
|-------|-----------|------|
| Runtime | `Runtime/` | Reads live combat data and manages the addon lifecycle |
| Engine | `Calculation/` | **Pure Lua only** - zero WoW API calls, zero WoW globals |
| Data | `ClientProfiles/` | Declarative tables only - no functions, no WoW API calls |
| Presentation | `Display/` | May call WoW APIs for display (chat output, tooltips) |

### Calculation Purity Rule

Files in `Calculation/` must NEVER reference WoW API functions (GetSpellBonusDamage, UnitLevel, CreateFrame, etc.) or WoW global variables (DEFAULT_CHAT_FRAME, Enum, etc.). They receive plain Lua tables and return plain Lua tables. This makes the engine testable outside of WoW.

### Client Profile Rule

Files in `ClientProfiles/` contain only declarative table definitions. No computation logic, no functions as values, no WoW API calls. All modifier effects use descriptor tables (type + value + filter), never callback functions.

---

## Namespace Convention

All files share the addon namespace via `local ADDON_NAME, ns = ...`

Sub-namespaces:
- `ns.Addon` - The AceAddon object
- `ns.GameProfile` - Active client data and combat rules, selected by the TOC
- `ns.SpellData` - Spell definitions (populated by ClientProfiles/TBCAnniversary/SpellData_*.lua)
- `ns.TalentMap` - Talent modifiers (populated by ClientProfiles/TBCAnniversary/TalentMap_*.lua)
- `ns.AuraMap` - Aura modifiers (populated by ClientProfiles/TBCAnniversary/AuraMap_*.lua)
- `ns.Calculation.SpellEvaluator` - Evaluates expected spell output from a player snapshot
- `ns.Calculation.BaseSpellValues` - Computes unmodified spell-rank values
- `ns.Calculation.SpellModifiers` - Modifier application
- `ns.Calculation.ExpectedSpellResult` - Applies crit, hit, armor, and timing
- `ns.PlayerStateReader` - WoW API → PlayerState bridge
- `ns.SpellRankLookup` - Reverse lookup from any rank/effect spell ID to base SpellData key + rank index
- `ns.PlayerStateEvents` - Event registration
- `ns.CalculationDiagnostics` - Slash command output
- `ns.SpellTooltip` - Tooltip hook and spell display
- `ns.ActionBarOverlay` - Action bar overlay management

---

## Data Sources

- **Spell base values, coefficients, talent effects**: Wowhead TBC Classic (https://www.wowhead.com/tbc/)
- **Aura spellIDs**: Verify in-game with `/dump GetPlayerAuraBySpellID(id)`
- **Talent tree indices**: Verify in-game with `/dump GetTalentInfo(tab, index)`

---

## Adding a New Class

1. Create `ClientProfiles/TBCAnniversary/SpellData_<Class>.lua` - spell definitions keyed by base spellID
2. Create `ClientProfiles/TBCAnniversary/TalentMap_<Class>.lua` - talent modifiers keyed by "tab:index"
3. Create `ClientProfiles/TBCAnniversary/AuraMap_<Class>.lua` - buff/debuff modifiers keyed by spellID
4. Add all three files to `ClientProfiles/TBCAnniversary/embeds.xml`
5. The engine (SpellEvaluator, BaseSpellValues, SpellModifiers, ExpectedSpellResult) requires no changes - it's class-agnostic

---

## Adding a New Modifier Type

1. Add the constant to `ns.MOD` in `Calculation/SpellDefinitions.lua`
2. Add handling in `Calculation/SpellModifiers.lua` → `ApplyEffect()` function
3. Use the new type in TalentMap or AuraMap descriptors

---

## Modifier Descriptor Format

```lua
{
    type = ns.MOD.DAMAGE_MULTIPLIER,  -- required: modifier type constant
    value = 0.02,                      -- required: modifier value (delta, NOT full multiplier)
    perRank = true,                    -- optional: multiply value by talent rank
    filter = {                         -- optional: restrict which spells this affects
        school = ns.SCHOOL_SHADOW,     -- exact school match
        schools = { SCHOOL_FIRE, ... },-- any school in list
        spellType = "dot",             -- spell type match
        spellNames = { "Shadow Bolt" },-- spell name in list
        spellID = 686,                 -- exact spellID match
    },
}
```

**IMPORTANT**: DAMAGE_MULTIPLIER values are DELTAS (e.g., 0.15 for +15%), not full multipliers (NOT 1.15). The engine computes `finalMult = baseMult * (1 + delta)`.

---

## Wowhead Research

Use the `wowhead-researcher` agent (defined in the project-level `opencode.json`) for all Wowhead data lookups. This agent has its own persistent Playwright browser with cookies stored between sessions.

### Invocation

```
task(subagent_type="wowhead-researcher", prompt="Look up all ranks of Fireball for Mage on Wowhead TBC Classic...")
```

### Key URL Patterns

| Purpose | URL Pattern |
|---------|------------|
| Class spell list | `https://www.wowhead.com/tbc/class={classID}/{classname}#spells;type:7;{offset}+1-3+10` |
| Individual spell | `https://www.wowhead.com/tbc/spell={spellID}` |
| Spell tooltip JSON | `https://www.wowhead.com/tbc/tooltip/spell/{spellID}` |

### Class IDs

1=Warrior, 2=Paladin, 3=Hunter, 4=Rogue, 5=Priest, 7=Shaman, 8=Mage, 9=Warlock, 11=Druid

### Verification Checklist (New Class)

1. Open class spell list page, paginate through all offsets (0, 50, 100, ...)
2. Filter to damage-dealing abilities only (type:7)
3. For each spell, open individual spell page to get all rank IDs and damage values
4. Cross-reference rank count against in-game talent calculator
5. Confirm base spellID = Rank 1 spellID

---

## CI / CD

| Workflow | Trigger | What it does |
|----------|---------|--------------|
| `lint.yml` | `pull_request` to `master` | Runs Luacheck and busted tests |
| `release.yml` | Push to `master` | release-please creates/updates a Release PR; dispatches `packager.yml` on release |
| `packager.yml` | `workflow_dispatch` (from release.yml) | Builds and publishes via BigWigsMods packager |

---

## AI Code of Conduct

Applies to every AI agent working in this repo. Human-facing version: `CONTRIBUTING.md` (AI-Assisted Contributions).

1. **Human review.** Never submit unreviewed output. A human must review, understand, and be able to explain every line.
2. **Verify.** Run `luacheck .` and the busted suite (`lua tests/RunBusted.lua --verbose`) before submitting, and test in-game. Never claim a check passed without running it.
3. **Do not fabricate.** Never invent WoW API behaviour. Verify against [warcraft.wiki.gg](https://warcraft.wiki.gg) and Blizzard's FrameXML source. Data values follow **Data Sources** above.
4. **No spam.** No bulk or drive-by AI-generated issues or PRs. One scoped change per PR, linked to an issue.
5. **Licensing.** Do not paste code of unknown origin. The contributor is responsible for licensing.
6. **Agent conduct.**
   - Follow this file.
   - Never push to `master`.
   - Never merge release-please PRs (`chore(master): release X.Y.Z`). The owner merges those.
   - Do not touch secrets or workflow permissions without explicit approval.

PR titles must be conventional commits (`feat:`, `fix(scope):`, `chore:` ...) and reference the issue number. Squash merges use the PR title as the commit message, and release-please derives versions from it. Branches are named `type/<issue>-short-desc`.

Maintainers may close unreviewed AI-assisted PRs without review. This policy is separate from [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).

---

## Common Pitfalls
- Missing APIs for a target version -- check `docs/` for the exact client build
- Deprecated globals like `COMBATLOGENABLED` and `COMBATLOGDISABLED` (removed in Cata;
  always provide `or` fallbacks)
- Race conditions on `PLAYER_ENTERING_WORLD` -- use a short `C_Timer.After` delay
- Timer leaks -- cancel `C_Timer` or `AceTimer` handles before reusing
