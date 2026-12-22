-- Events pasted from Raid-Helper (Core/RaidHelper.lua). The pages are made up after the field list in
-- Raid-Helper's API documentation (GET /api/v4/events/EVENTID).
local T = ...
local ns = T.pureNs()
local R = ns.RaidHelper

local function Page(fields)
  local event = { id = "1", title = "Molten Core", description = "Bring FR", startTime = 1766520000, endTime = 1766530800,
    closingTime = 1766520000, date = "23-12-2026", time = "20:00", signUps = { { name = "Ran", className = "Mage" } },
    advancedSettings = { duration = 180 } }
  for k, v in pairs(fields or {}) do event[k] = v end
  return ns.json.encode(event)
end

T.describe("RaidHelper.Parse", function()
  T.it("reads title, start and description of an event page", function()
    T.eq(R.Parse(Page()), { title = "Molten Core", start = 1766520000, description = "Bring FR" })
    T.eq(R.Parse("  \n" .. Page({ startTime = "1766520000" }) .. "\n").start, 1766520000)
  end)

  T.it("turns Discord's markdown, mentions and emotes into plain text", function()
    T.eq(R.Plain("**Raid** <@&123> __now__ <:tank:456> [softres](https://softres.it/x)\n\n\n~~old~~ `x`"), "Raid now softres\nold x")
    T.eq(R.Parse(Page({ title = "**MC**\n<t:1766520000:F> Run" })).title, "MC Run")
    T.eq(R.Plain("|cffff0000red|r"):find("|", 1, true), nil)
  end)

  T.it("cuts a long description after 255 letters, not bytes", function()
    T.eq(R.Parse(Page({ description = ("ä"):rep(300) })).description, ("ä"):rep(255))
  end)

  T.it("takes nothing else", function()
    for _, text in ipairs({ "", "hello", "{", '{"reason":"unknown event","status":"failed"}', "{} {}", "https://raid-helper.xyz/event/1",
      Page({ title = "" }), Page({ startTime = 0 }), Page({ startTime = "soon" }), "[1,2]" }) do
      T.eq(R.Parse(text), nil, text)
    end
    T.eq(R.Parse(nil), nil)
  end)
end)
