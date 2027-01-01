local T = ...
local ns = T.pureNs()
local Family = ns.Family

local function M(key, name, level, note, officerNote)
  return { key = key, name = name, level = level, note = note, officerNote = officerNote }
end

local ROSTER = {
  M("ran fred", "Ran Fred", 32, "Main"),
  M("fredwild", "Fredwild", 27, "Twink von Ran Fred"),
  M("ran", "Ran", 10),
  M("ranfredo", "Ranfredo", 12),
  M("xii lightspark", "Xii Lightspark", 20, "Heal / Tank"),
  M("solo", "Solo", 15, nil, "alt of Xii Lightspark"),
}

T.describe("Family.NoteLinks", function()
  T.it("finds the members a twink note names, the longest name first", function()
    T.eq(Family.NoteLinks("Twink von Ran Fred", "fredwild", ROSTER), { "ran fred" })
    T.eq(Family.NoteLinks("Twinks: Fredwild, Ranfredo", "ran fred", ROSTER), { "fredwild", "ranfredo" })
  end)
  T.it("needs a twink word, whole names and never the owner", function()
    T.eq(Family.NoteLinks("Ran Fred ist cool", "fredwild", ROSTER), {})
    T.eq(Family.NoteLinks("Main: Ranfredox", "solo", ROSTER), {})
    T.eq(Family.NoteLinks("Twink von Ran Fred", "ran fred", ROSTER), {})
    T.eq(Family.NoteLinks(nil, "ran fred", ROSTER), {})
  end)
  T.it("reads Korean notes: 부캐/본캐 with their endings, a name with 의 or 님 after it", function()
    local roster = {
      M("홍길동", "홍길동", 60), M("길동", "길동", 20), M("임꺽정", "임꺽정", 30), M("ran fred", "Ran Fred", 32),
    }
    T.eq(Family.NoteLinks("홍길동 부캐", "임꺽정", roster), { "홍길동" })
    T.eq(Family.NoteLinks("본캐: 홍길동", "임꺽정", roster), { "홍길동" })
    T.eq(Family.NoteLinks("홍길동의 부캐릭터", "임꺽정", roster), { "홍길동" })
    T.eq(Family.NoteLinks("홍길동님 부캐임", "임꺽정", roster), { "홍길동" })
    T.eq(Family.NoteLinks("부캐 Ran Fred", "임꺽정", roster), { "ran fred" })
    -- a name inside a longer word is still no name, and 부캐 needs to start the word
    T.eq(Family.NoteLinks("홍길동이랑 부캐", "임꺽정", roster), {})
    T.eq(Family.NoteLinks("홍길동 대부캐", "임꺽정", roster), {})
  end)
end)

T.describe("Family.Groups", function()
  T.it("joins shared lists, own characters and notes", function()
    local families = { ["ran fred"] = { ts = 1, chars = { "Ran Fred", "Ranfredo", "Not In Guild" } } }
    local of = Family.Of("ran fred", ROSTER, families, {})
    T.eq(#of, 2)
    T.eq(of[1].name, "Fredwild") -- highest level first
    T.eq(of[2].name, "Ranfredo")
    T.eq(#Family.Of("solo", ROSTER, {}, {}), 1) -- officer note
    T.eq(#Family.Of("ran", ROSTER, {}, { ran = true, solo = true }), 2) -- own characters, plus Solo's note
    T.eq(#Family.Of("ran", ROSTER, {}, {}), 0)
  end)
end)

T.describe("Family records", function()
  T.it("validates, merges newer records and digests", function()
    T.eq(Family.Validate({ ts = 5, c = { "Ran-Fred", "ran fred", 3, "Fredwild" } }).chars, { "Ran Fred", "Fredwild" })
    T.eq(Family.Validate({ ts = 5, c = {} }), nil)
    T.eq(Family.Validate({ c = { "A" } }), nil)
    local guild = {}
    T.truthy(Family.Merge(guild, "Ran Fred", { ts = 5, chars = { "Ran Fred" } }))
    T.eq(Family.Merge(guild, "Ran Fred", { ts = 4, chars = { "Ran Fred" } }), false)
    T.eq(Family.Digest(guild), { ["ran fred"] = 5 })
  end)
  T.it("keeps the own record while the characters stay the same", function()
    local members = { ["ran fred"] = true, fredwild = true }
    local names = { ["ran fred"] = "Ran Fred", fredwild = "Fredwild" }
    local changed = Family.OwnRecords({ ["ran fred"] = true, fredwild = true, other = true }, members, names, {},
      "ran fred", 100)
    T.eq(changed, { ["ran fred"] = { ts = 100, chars = { "Fredwild", "Ran Fred" } } })
    local families = { ["ran fred"] = changed["ran fred"] }
    T.eq(Family.OwnRecords({ ["ran fred"] = true, fredwild = true }, members, names, families, "ran fred", 200), {})
    T.eq(Family.OwnRecords({ ["ran fred"] = true }, members, names, {}, "ran fred", 200), {})
  end)
  T.it("builds one record per player of a shared account and replaces the merged ones", function()
    local members = { ["bob stone"] = true, ["rob stone"] = true, ["jane stone"] = true, ["mary stone"] = true }
    local names = { ["bob stone"] = "Bob Stone", ["rob stone"] = "Rob Stone", ["jane stone"] = "Jane Stone",
      ["mary stone"] = "Mary Stone" }
    local all = { "Bob Stone", "Jane Stone", "Mary Stone", "Rob Stone" }
    -- Bob and Jane each logged in before the split: two merged records in the guild
    local families = { ["bob stone"] = { ts = 50, chars = all }, ["jane stone"] = { ts = 60, chars = all },
      ["someone"] = { ts = 10, chars = { "Someone", "Else" } } }
    local own = { ["bob stone"] = true, ["rob stone"] = true, ["jane stone"] = 2, ["mary stone"] = 2 }
    local changed = Family.OwnRecords(own, members, names, families, "bob stone", 100)
    T.eq(changed, {
      ["bob stone"] = { ts = 100, chars = { "Bob Stone", "Rob Stone" } },
      ["jane stone"] = { ts = 100, chars = { "Jane Stone", "Mary Stone" } },
    })
    -- a player left with one character still replaces the merged record, with that one name
    own["rob stone"] = 3
    families["rob stone"] = { ts = 70, chars = all }
    changed = Family.OwnRecords(own, members, names, families, "bob stone", 100)
    T.eq(changed["bob stone"], { ts = 100, chars = { "Bob Stone" } })
    T.eq(changed["rob stone"], { ts = 100, chars = { "Rob Stone" } })
  end)
end)

T.describe("Family.Disown", function()
  T.it("takes a character copied in with a WTF folder out of the account and replaces its merged record", function()
    local all = { "Bob Stone", "Fred Wild", "Rob Stone" }
    local own = { ["bob stone"] = true, ["rob stone"] = true, ["fred wild"] = true }
    local families = { ["fred wild"] = { ts = 50, chars = all } }
    T.eq(Family.Disown(own, families, "fred wild", "Fred Wild", 100), { ts = 100, chars = { "Fred Wild" } })
    T.eq(own, { ["bob stone"] = true, ["rob stone"] = true })
    T.eq(Family.Mains({ M("bob stone", "Bob Stone", 60), M("fred wild", "Fred Wild", 60) },
      { ["fred wild"] = { ts = 100, chars = { "Fred Wild" } } }, own)["fred wild"], nil)
  end)
  T.it("keeps a record the character's own player sent", function()
    local own = { ["bob stone"] = true, ["fred wild"] = 2 }
    local families = { ["fred wild"] = { ts = 80, chars = { "Fred Wild", "Fredalt" } } }
    T.eq(Family.Disown(own, families, "fred wild", "Fred Wild", 100), nil)
    T.eq(own, { ["bob stone"] = true })
    T.eq(Family.Disown(own, families, "fred wild", "Fred Wild", 100), nil)
    T.eq(Family.Disown(own, {}, "bob stone", "Bob Stone", 100), nil)
    T.eq(own, {})
  end)
end)

T.describe("Family players", function()
  T.it("joins the characters of a shared account only within one player", function()
    local roster = {
      M("bob stone", "Bob Stone", 60), M("rob stone", "Rob Stone", 30),
      M("jane stone", "Jane Stone", 60), M("mary stone", "Mary Stone", 30),
    }
    local own = { ["bob stone"] = true, ["rob stone"] = true, ["jane stone"] = 2, ["mary stone"] = 2 }
    local mains = Family.Mains(roster, {}, own)
    T.eq(mains["rob stone"], "bob stone")
    T.eq(mains["mary stone"], "jane stone")
    T.eq(#Family.Of("bob stone", roster, {}, own), 1)
    T.eq(Family.Player(own, "jane stone"), 2)
    T.eq(Family.Player(own, "bob stone"), 1)
    T.eq(Family.Player(own, "nobody"), nil)
  end)
end)

T.describe("Family notes", function()
  T.it("reads any group name after Main and the main after Alt", function()
    T.eq({ Family.ParseNote("Main, Semi Progress Raid") }, { "main", "Semi Progress Raid" })
    T.eq({ Family.ParseNote("main: Friends ") }, { "main", "Friends" })
    T.eq({ Family.ParseNote("Alt, Ran Fred") }, { "alt", "Ran Fred" })
    T.eq({ Family.ParseNote("Main") }, { "main" })
    T.eq(Family.ParseNote("Heal / Tank"), nil)
    T.eq({ Family.ParseNote("본캐, 길드 레이드") }, { "main", "길드 레이드" })
    T.eq({ Family.ParseNote("부캐: 홍길동") }, { "alt", "홍길동" })
    T.eq({ Family.ParseNote("부캐릭터 홍길동") }, { "alt", "홍길동" })
    T.eq({ Family.ParseNote("본캐") }, { "main" })
    T.eq(Family.ParseNote("대부캐 홍길동"), nil)
  end)
  T.it("finds the main of each family", function()
    local roster = {
      M("ran fred", "Ran Fred", 32, "Main, Murloc Raid"),
      M("fredwild", "Fredwild", 40, "Alt, Ran Fred"),
      M("ranfredo", "Ranfredo", 12, "Alt, Ran Fred"),
      M("solo", "Solo", 15),
    }
    local mains = Family.Mains(roster, {}, {})
    T.eq(mains["fredwild"], "ran fred") -- the Main note wins over the higher level
    T.eq(mains["ranfredo"], "ran fred")
    T.eq(mains["ran fred"], "ran fred")
    T.eq(mains["solo"], nil)
  end)
end)

T.describe("Family set by hand", function()
  T.it("keeps links in GuildyDB.myMains: an alt's main, no family, or nothing", function()
    local db = {}
    T.eq(Family.Manual(db), {})
    T.eq(Family.SetManual(db, "ran", "ran fred"), true)
    T.eq(Family.SetManual(db, "ran", "ran fred"), false, "unchanged")
    T.eq(Family.SetManual(db, "solo", false), true)
    T.eq(Family.SetManual(db, "ran", "ran"), false, "never its own main")
    T.eq(Family.SetManual(db, "", "ran"), false)
    T.eq(Family.Manual(db), { ran = "ran fred", solo = false })
    T.eq(Family.SetManual(db, "x", "ran"), true)
    T.eq(Family.Manual(db).ran, nil, "a main set by hand is no alt any more")
    T.eq(Family.SetManual(db, "solo", nil), true)
    T.eq(Family.Manual(db).solo, nil)
  end)

  T.it("joins an alt to its main, which is the main of its family", function()
    local manual = { ran = "ranfredo" }
    local mains = Family.Mains(ROSTER, {}, {}, manual)
    T.eq(mains["ran"], "ranfredo")
    T.eq(mains["ranfredo"], "ranfredo", "the level 12 beats the level 10 only by hand")
    T.eq(mains["fredwild"], "ran fred", "the others stay as the notes say")
    local groups = Family.Groups(ROSTER, {}, {}, { fredwild = "xii lightspark" })
    T.eq(groups["fredwild"], groups["xii lightspark"])
    T.truthy(groups["fredwild"] ~= groups["ran fred"], "its note's link is left alone")
    T.eq(Family.Mains(ROSTER, {}, {}, { fredwild = "xii lightspark" })["solo"], "xii lightspark")
  end)

  T.it("leaves a character set to no family out of every other link", function()
    local manual = { solo = false }
    local groups = Family.Groups(ROSTER, {}, { solo = true, ["xii lightspark"] = true }, manual)
    T.truthy(groups["solo"] ~= groups["xii lightspark"], "not by the officer note, not as an own character")
    T.eq(Family.Mains(ROSTER, {}, {}, manual)["solo"], nil)
    local families = { ["ran fred"] = { ts = 1, chars = { "Ran Fred", "Solo" } } }
    T.eq(Family.Of("ran fred", ROSTER, families, {}, manual)[1].key, "fredwild")
    T.eq(#Family.Of("ran fred", ROSTER, families, {}, manual), 1, "not by a shared list either")
  end)

  T.it("takes the alts a note names along when their main becomes an alt", function()
    local function M(key, name, note) return { key = key, name = name, level = 10, note = note } end
    local roster = { M("ran fred", "Ran Fred", "Main"), M("fred wild", "Fred Wild"), M("xii light", "Xii Light", "Alt, Ran Fred"),
      M("solo man", "Solo Man", "Twinks: Ran Fred") }
    T.eq(Family.Mains(roster, {}, {}, { ["ran fred"] = "fred wild" }),
      { ["ran fred"] = "fred wild", ["fred wild"] = "fred wild", ["xii light"] = "fred wild" },
      "not who claims Ran Fred as their alt")
    T.eq(Family.Mains(roster, {}, {}, { ["ran fred"] = false }), {})
  end)

  T.it("makes a main set by hand win over a note that says Main", function()
    local mains = Family.Mains(ROSTER, {}, {}, { ["ran fred"] = "fredwild" })
    T.eq(mains["ran fred"], "fredwild")
    T.eq(mains["fredwild"], "fredwild")
  end)
end)
