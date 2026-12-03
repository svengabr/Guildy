-- The guild standard of the Hall of Fame (Core/FameStandard.lua): what an officer publishes for the whole guild
local T = ...
local ns = T.pureNs()
local F = ns.FameStandard

local NOW = 1800000000
local OFFICERS = { ["alva abendrot"] = true, ["pell quellgrund"] = true }
local function IsOfficer(name) return OFFICERS[ns.Names.Key(name)] == true end

local function General()
  return { l = { { k = "tiles", x = 0, y = 0, w = 12, h = 2 }, { k = "cards", x = 0, y = 2, w = 12, h = 3 } },
    t = { 107, "bosses", 328 }, c = { "SLAYER", "GOLD" } }
end

T.describe("Hall of Fame guild standard", function()
  T.it("builds a record of the pages it is given", function()
    local rec = F.Build("Alva Abendrot", NOW, { general = General() })
    T.eq(rec.ts, NOW)
    T.eq(rec.by, "Alva Abendrot")
    T.eq(rec.p.general.t, { 107, "bosses", 328 })
    T.eq(F.Active(rec), true)
    T.eq(F.Active(F.Build("Alva Abendrot", NOW, nil)), false)
  end)

  T.it("validates what comes from other players", function()
    T.eq(F.Validate(nil, NOW), nil)
    T.eq(F.Validate({ ts = "x", by = "Alva Abendrot", p = {} }, NOW), nil)
    T.eq(F.Validate({ ts = NOW, p = {} }, NOW), nil, "no publisher")
    T.eq(F.Validate({ ts = NOW + 7200, by = "Alva Abendrot", p = {} }, NOW), nil, "far in the future")
    local clean = F.Validate({ ts = NOW, by = "Alva Abendrot", p = {
      general = { l = { { k = "tiles", x = 0, y = 0, w = 12, h = 2, o = { big = true } }, { k = 5 }, "junk" },
        t = { 107, {}, "bosses", 1, 2, 3, 4, 5, 6, 7 }, c = { "SLAYER", 12, "GOLD" } },
      nowhere = General(),
      economy = "junk",
    } }, NOW)
    T.truthy(clean, "valid")
    T.eq(clean.p.nowhere, nil, "unknown page")
    T.eq(clean.p.economy, nil)
    T.eq(clean.p.general.l, { { k = "tiles", x = 0, y = 0, w = 12, h = 2, o = { big = true } } })
    T.eq(#clean.p.general.t, ns.Stats.MAX_TILES)
    T.eq(clean.p.general.t[2], "bosses")
    T.eq(clean.p.general.c, { "SLAYER", "GOLD" })
  end)

  T.it("takes a newer record from an officer only", function()
    local guild = {}
    T.eq(F.Apply(guild, F.Build("Au Tsch", NOW, { general = General() }), NOW, IsOfficer), false, "no officer")
    T.eq(guild.fameStandard, nil)
    T.eq(F.Apply(guild, F.Build("Alva Abendrot", NOW, { general = General() }), NOW, IsOfficer), true)
    T.eq(F.Digest(guild), NOW)
    T.eq(F.Apply(guild, F.Build("Pell Quellgrund", NOW - 10, { pvp = General() }), NOW, IsOfficer), false, "older")
    T.eq(F.Apply(guild, F.Build("Alva Abendrot", NOW, { general = General() }), NOW, IsOfficer), false, "the same")
    -- the same time from someone else: the larger name wins on every client
    T.eq(F.Apply(guild, F.Build("Pell Quellgrund", NOW, { pvp = General() }), NOW, IsOfficer), true)
    T.eq(guild.fameStandard.by, "Pell Quellgrund")
    T.eq(F.Apply(guild, F.Build("Alva Abendrot", NOW, { general = General() }), NOW, IsOfficer), false)
  end)

  T.it("keeps a removal so an older copy can't come back", function()
    local guild = {}
    F.Apply(guild, F.Build("Alva Abendrot", NOW, { general = General() }), NOW, IsOfficer)
    T.eq(F.Apply(guild, F.Build("Alva Abendrot", NOW + 5, nil), NOW + 5, IsOfficer), true)
    T.eq(F.Active(guild.fameStandard), false)
    T.eq(F.Part(guild, "general", "t"), nil)
    T.eq(F.Apply(guild, F.Build("Alva Abendrot", NOW, { general = General() }), NOW + 5, IsOfficer), false)
    T.eq(F.Digest(guild), NOW + 5)
  end)

  T.it("gives the part of a page", function()
    local guild = {}
    T.eq(F.Digest(guild), 0)
    T.eq(F.Part(guild, "general", "t"), nil)
    F.Apply(guild, F.Build("Alva Abendrot", NOW, { general = General() }), NOW, IsOfficer)
    T.eq(F.Part(guild, "general", "c"), { "SLAYER", "GOLD" })
    T.eq(F.Part(guild, "pvp", "c"), nil)
    T.eq(F.Part(guild, "general", "x"), nil)
  end)

  T.it("asks members with own parts on its pages whether to adopt it", function()
    local guild, settings = {}, {}
    F.Apply(guild, F.Build("Alva Abendrot", NOW, { general = General() }), NOW, IsOfficer)
    T.eq(F.Pending(guild, settings), false, "nothing own: the standard simply shows")
    settings.fameCards = { pvp = { "DUELIST" } }
    T.eq(F.Pending(guild, settings), false, "own on another page only")
    settings.fameTiles = { general = { 98 } }
    T.eq(F.Pending(guild, settings), true)
    F.Dismiss(guild)
    T.eq(F.Pending(guild, settings), false, "dismissed")
    F.Apply(guild, F.Build("Alva Abendrot", NOW + 60, { general = General() }), NOW + 60, IsOfficer)
    T.eq(F.Pending(guild, settings), true, "a newer one asks again")
    F.Adopt(guild, settings)
    T.eq(settings.fameTiles, nil)
    T.eq(settings.fameCards, { pvp = { "DUELIST" } }, "pages it does not cover stay")
    T.eq(F.Pending(guild, settings), false)
  end)

  T.it("counts a standard as seen when the player has nothing of their own against it", function()
    local guild, settings = {}, {}
    F.Apply(guild, F.Build("Alva Abendrot", NOW, { general = General() }), NOW, IsOfficer)
    F.Settle(guild, settings)
    T.eq(guild.fameSeen, NOW)
    -- what they change afterwards is no reason to ask about the standard they already had
    settings.fameTiles = { general = { 98 } }
    T.eq(F.Pending(guild, settings), false)
    F.Apply(guild, F.Build("Alva Abendrot", NOW + 60, { general = General() }), NOW + 60, IsOfficer)
    F.Settle(guild, settings)
    T.eq(guild.fameSeen, NOW, "own tiles against the new one: it asks")
    T.eq(F.Pending(guild, settings), true)
  end)
end)
