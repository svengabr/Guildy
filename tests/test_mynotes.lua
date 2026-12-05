local T = ...
local ns = T.pureNs()
local MyNotes = ns.MyNotes

T.describe("MyNotes", function()
  T.it("keeps a note per member and gives it back", function()
    local db = {}
    T.eq(MyNotes.Get(db, "anna"), nil)
    T.eq(MyNotes.Set(db, "anna", "  met in Stratholme  "), "met in Stratholme")
    T.eq(MyNotes.Get(db, "anna"), "met in Stratholme")
    T.eq(db.myNotes, { anna = "met in Stratholme" })
  end)

  T.it("removes the note when the text is empty", function()
    local db = { myNotes = { anna = "x" } }
    T.eq(MyNotes.Set(db, "anna", "   "), nil)
    T.eq(MyNotes.Get(db, "anna"), nil)
    T.eq(db.myNotes.anna, nil)
  end)

  T.it("makes one line of it", function()
    T.eq(MyNotes.Clean("from\nDiscord\r\n\tfriend of Bo"), "from Discord friend of Bo")
  end)

  T.it("cuts a long note without breaking a letter or an escaped bar", function()
    local long = string.rep("a", MyNotes.MAX + 20)
    T.eq(#MyNotes.Clean(long), MyNotes.MAX)
    local umlauts = string.rep("a", MyNotes.MAX - 1) .. "ää"
    T.eq(MyNotes.Clean(umlauts), string.rep("a", MyNotes.MAX - 1))
    local bars = string.rep("a", MyNotes.MAX - 1) .. "||b"
    T.eq(MyNotes.Clean(bars), string.rep("a", MyNotes.MAX - 1))
  end)

  T.it("ignores what is no note and no key", function()
    T.eq(MyNotes.Clean(nil), nil)
    T.eq(MyNotes.Clean(5), nil)
    T.eq(MyNotes.Set({}, nil, "x"), nil)
    T.eq(MyNotes.Set(nil, "anna", "x"), nil)
    T.eq(MyNotes.Get({ myNotes = "broken" }, "anna"), nil)
    T.eq(MyNotes.Get({ myNotes = { anna = 7 } }, "anna"), nil)
  end)
end)
