// What is different for Retail (profile-eu): names with a realm, a profession skill per expansion, no
// ranged slot and no talent trees. Same rules as the addon with ns.Client.retail (Core/Names.lua,
// Core/Professions.lua, Core/Stats.lua). Everything else is shared with Forever (map.mjs).
import { LuaTable } from './lua.mjs'
import { GEAR, GEAR_BASE, SLOT_TWO_HANDED, OFF_HAND, gearRecord, gearValues, statValues, nameKey, toBytes, fromBytes } from './map.mjs'

// The game folder tells which game a Guildy.lua belongs to
export const isRetail = path => /[\\/]_(retail|ptr|xptr|beta)_[\\/]/i.test(String(path))

// --- names -------------------------------------------------------------------------------------------
// A realm in a form in which the game's spelling ("DerMithrilorden", "Mal'Ganis"), its name ("Der
// Mithrilorden") and the API's slug ("der-mithrilorden", "malganis") are the same
export const plainRealm = realm => String(realm).toLowerCase().normalize('NFC').replace(/[\s'’\-()]/g, '')

// The realms from /data/wow/realm/index: slug and name (as the game writes it into names: no spaces, no
// dashes) for any spelling
export function realmBook(index) {
  const book = new Map()
  for (const { name, slug } of index?.realms ?? []) {
    if (typeof name !== 'string' || typeof slug !== 'string') continue
    const entry = { slug, name: name.replace(/[\s-]/g, '') }
    book.set(plainRealm(name), entry)
    book.set(plainRealm(slug), entry)
  }
  return realm => book.get(plainRealm(realm)) ?? null
}

// A guild key from the file ("Evasion@Blackhand") as the API's { realm, guild } slugs
export function guildPath(guildKey, realmOf) {
  const [guild, realm = ''] = fromBytes(guildKey).split('@')
  return { realm: realmOf(realm)?.slug ?? plainRealm(realm), guild: guild.trim().replace(/\s+/g, '-').toLowerCase() }
}

// A member key from the file ("trolldoc-mal'ganis") as the API's { realm, name }, null without a realm
export function characterPath(key, realmOf) {
  const [, name, realm] = fromBytes(key).match(/^([^-]+)-(.+)$/) ?? []
  if (!name) return null
  return { realm: realmOf(realm)?.slug ?? plainRealm(realm), name: name.trim().toLowerCase() }
}

// A roster entry's character as Guildy's { key, name }, null when its realm is unknown
export function rosterName(character, realmOf) {
  const realm = realmOf(character?.realm?.slug ?? '')
  if (!character?.name || !realm) return null
  const name = `${character.name}-${realm.name}`
  return { key: nameKey(name), name: toBytes(name) }
}

// --- professions ---------------------------------------------------------------------------------------
const SKILL_LINES = new Set([171, 164, 333, 202, 773, 755, 165, 197, 182, 186, 393, 185, 356, 794])
const PRIMARY = new Set([171, 164, 333, 202, 773, 755, 165, 197, 182, 186, 393])
const MAX_SKILL = 2000

// The place of an expansion's skill line in time. Up to Kul Tiras the IDs were given in one go from the
// newest to the oldest (leatherworking: 2525 Kul Tiras .. 2532 Classic); since Shadowlands each new one is
// higher than the last (2758, 2830, 2880, 2915).
const FIRST_NEW_TIER = 2700
const age = id => id >= FIRST_NEW_TIER ? id : -id

// /professions response to [{ skillLine, rank, max }]: the skill of the newest expansion the character
// has any in, as Blizzard's window opens with and Guildy reads it. Archaeology has one skill and no tiers.
export function retailProfessions(response) {
  const list = []
  for (const p of [...(response?.primaries ?? []), ...(response?.secondaries ?? [])]) {
    const skillLine = p?.profession?.id
    if (!SKILL_LINES.has(skillLine)) continue
    const tiers = Array.isArray(p.tiers) && p.tiers.length ? p.tiers : [p]
    const known = tiers.filter(t => t.skill_points > 0 && t.max_skill_points > 0)
      .sort((a, b) => age(b.tier?.id ?? 0) - age(a.tier?.id ?? 0))[0]
    if (!known) continue
    const clamp = x => Math.min(MAX_SKILL, Math.floor(x))
    list.push({ skillLine, rank: clamp(known.skill_points), max: clamp(known.max_skill_points) })
  }
  return list
}

// Writes the skills. The recipe books are the game's (Guildy reads them there, also of offline members);
// they come without a skill, so it is added to them even when they were read after the login. A skill
// from another source that is newer stays. Returns true when anything changed.
export function updateRetailProfessions(member, list, ts) {
  const profs = member.table('profs')
  const game = member.get('gameProfs')
  let changed = false
  for (const { skillLine, rank, max } of list) {
    // the guild list in the game knows today's two professions, the API those of the last login
    if (PRIMARY.has(skillLine) && game instanceof LuaTable && !game.get(skillLine)) continue
    let rec = profs.get(skillLine)
    const at = rec instanceof LuaTable && typeof rec.get('ts') === 'number' ? rec.get('ts') : 0
    // (a "link" record's skill is Classic's: the game shows no other in a foreign book)
    const bare = rec instanceof LuaTable && (rec.get('rank') === undefined || rec.get('src') === 'link')
    if (at >= ts && !bare) continue
    if (rec instanceof LuaTable && rec.get('rank') === rank && rec.get('max') === max) continue
    if (!(rec instanceof LuaTable)) {
      rec = new LuaTable()
      profs.set(skillLine, rec)
    }
    rec.set('rank', rank)
    rec.set('max', max)
    rec.set('src', 'relay')
    rec.set('ts', at >= ts ? at + 1 : ts) // (others take a record only when it is newer than theirs)
    changed = true
  }
  return changed
}

// --- equipment and statistics --------------------------------------------------------------------------
// Midnight cut all item levels in January 2026. The API answers for a character that has not logged in since
// with the old ones (seen 2026-12-31: 474 to 711 for logins of 2025, at most 336 for all later ones), which
// would top every ranking: such equipment is left out. The day is set late on purpose; it only costs a few
// characters away for a year their equipment.
export const ITEM_LEVELS_CUT = Date.UTC(2026, 0, 22) / 1000
export const currentGear = (equipment, ts) => ts >= ITEM_LEVELS_CUT ? equipment : null

// gearRecord without the stats (Guildy's upgrades, which count them, are Forever's), and with the lasting
// enchantment when an item also has a temporary one (oils, runes)
export function retailGear(equipment, profile, ts) {
  if (!Array.isArray(equipment?.equipped_items)) return null
  const lasting = e => e?.enchantment_slot?.type === 'PERMANENT'
  return gearRecord({ equipped_items: equipment.equipped_items.map(item => ({ ...item, stats: undefined,
    enchantments: [...(item?.enchantments ?? [])].sort((a, b) => lasting(b) - lasting(a)) })) }, profile, ts)
}

// gearValues as Stats.ReadGear counts on Retail: no ranged slot, a main hand next to an empty off hand twice
export function retailGearValues(equipment) {
  const values = gearValues(equipment)
  if (!values[GEAR.COUNT]) return values
  if (values[GEAR.EMPTY] > 1) values[GEAR.EMPTY]--
  else delete values[GEAR.EMPTY]
  const items = (equipment.equipped_items ?? []).filter(i => !['SHIRT', 'TABARD'].includes(i?.slot?.type))
  const level = i => i?.level?.value ?? 0
  const levels = items.map(level).filter(l => l > 0)
  const weapon = items.find(i => i?.slot?.type === 'MAIN_HAND')
  if (weapon && !items.some(i => i?.slot?.type === 'OFF_HAND')) {
    if (level(weapon) > 0) levels.push(level(weapon))
    // bows, guns and crossbows lie in the main hand and take both; a wand (subclass 19) does not
    if (/^RANGED(RIGHT)?$/.test(weapon.inventory_type?.type ?? '') && weapon.item_subclass?.id !== 19) {
      values[OFF_HAND] = SLOT_TWO_HANDED
      if (values[GEAR.EMPTY] > 1) values[GEAR.EMPTY]--
      else delete values[GEAR.EMPTY]
    }
  }
  if (levels.length) values[GEAR.ILVL] = Math.floor(levels.reduce((a, b) => a + b, 0) / levels.length * 10 + 0.5)
  return values
}

// Earlier runs took a bow for a weapon with an empty off hand: put right in the records of the same login
export function repairOffHand(member, gear, ts) {
  const rec = member.get('stats')
  if (gear[OFF_HAND] !== SLOT_TWO_HANDED || !(rec instanceof LuaTable) || rec.get('ts') !== ts) return false
  const months = rec.get('months')
  const snaps = months instanceof LuaTable ? months.keys().map(k => months.get(k)).filter(s => s?.get?.('ts') === ts) : []
  let changed = false
  for (const v of [rec, ...snaps].map(r => r.get('v'))) {
    if (!(v instanceof LuaTable) || v.get(OFF_HAND) !== undefined || v.get(GEAR.COUNT) !== gear[GEAR.COUNT]) continue
    v.set(OFF_HAND, SLOT_TWO_HANDED)
    v.set(GEAR.EMPTY, gear[GEAR.EMPTY])
    changed = true
  }
  return changed
}

// Money (Stats.MONEY): the API leaves it out, like the auctions created and won (329, 330), checked with the
// own character on 2026-12-31. Should it ever send some, its unit has to be checked first.
export const MONEY = new Set([328, 333, 326, 919, 921, 334, 1146, 1147, 1148, 1150, 331, 332])

// The statistics Guildy itself asks for on Retail (GuildyDB.statIds, written by the game): there are
// thousands, and a record holds 500. {} before the first login with Guildy.
export function retailStats(response, db) {
  const ids = db.get('statIds')
  const wanted = new Set(ids instanceof LuaTable ? ids.arr : [])
  return Object.fromEntries(Object.entries(statValues(response))
    .filter(([id]) => wanted.has(Number(id)) && !MONEY.has(Number(id))))
}

// --- check ----------------------------------------------------------------------------------------------
// The own character's values as Guildy read them in the game next to the API's: [[what, game, api]].
// Statistics grow and the API lags behind, so only the differences are worth a look.
// raw: every statistic of the API, for those the script does not write (gold) or the API leaves out.
export function compare(member, { profs, values, raw = {} }) {
  const rows = []
  for (const { skillLine, rank, max } of profs) {
    const rec = member.get('profs')?.get?.(skillLine)
    const game = rec instanceof LuaTable ? `${rec.get('rank')}/${rec.get('max')}` : '-'
    rows.push([`Beruf ${skillLine}`, game, `${rank}/${max}`])
  }
  const own = member.get('stats')?.get?.('v')
  for (const [id, value] of Object.entries(values)) {
    if (Number(id) > GEAR_BASE && Number(id) !== GEAR.ILVL) continue
    rows.push([Number(id) === GEAR.ILVL ? 'Itemlevel x10' : `Statistik ${id}`, own?.get?.(Number(id)) ?? '-', value])
  }
  const LOCAL = 9800000 // Guildy's own values lie above
  for (const id of own instanceof LuaTable ? own.keys() : []) {
    if (typeof id !== 'number' || id > LOCAL || id in values) continue
    rows.push([MONEY.has(id) ? `Gold ${id}` : `Statistik ${id}`, own.get(id), raw[id] ?? 'liefert Battle.net nicht'])
  }
  return rows
}
