import { test } from 'node:test'
import assert from 'node:assert/strict'
import { LuaTable, toLua } from './lua.mjs'
import { GEAR, toBytes } from './map.mjs'
import { isRetail, realmBook, guildPath, characterPath, rosterName, retailProfessions, updateRetailProfessions, retailGear, retailGearValues, retailStats, currentGear, repairOffHand, compare } from './retail.mjs'

const realmOf = realmBook({ realms: [{ name: 'Blackhand', slug: 'blackhand' }, { name: "Mal'Ganis", slug: 'malganis' },
  { name: 'Der Mithrilorden', slug: 'der-mithrilorden' }, { name: 'Area 52', slug: 'area-52' }] })

test('the path tells the game', () => {
  assert.equal(isRetail('C:\\Spiele\\World of Warcraft\\_retail_\\WTF\\Guildy.lua'), true)
  assert.equal(isRetail('C:\\Spiele\\World of Warcraft\\_forever_\\WTF\\Guildy.lua'), false)
})

test('names and realms go both ways', () => {
  assert.deepEqual(guildPath('Murloc Mafia@Blackhand', realmOf), { realm: 'blackhand', guild: 'murloc-mafia' })
  assert.deepEqual(characterPath("trolldoc-mal'ganis", realmOf), { realm: 'malganis', name: 'trolldoc' })
  assert.deepEqual(characterPath(toBytes('ghøûl-dermithrilorden'), realmOf), { realm: 'der-mithrilorden', name: 'ghøûl' })
  assert.equal(characterPath('ohnerealm', realmOf), null)
  assert.deepEqual(rosterName({ name: 'Bigor', realm: { slug: 'area-52' } }, realmOf), { key: 'bigor-area52', name: 'Bigor-Area52' })
  assert.deepEqual(rosterName({ name: 'Trolldoc', realm: { slug: 'malganis' } }, realmOf), { key: "trolldoc-mal'ganis", name: "Trolldoc-Mal'Ganis" })
  assert.equal(rosterName({ name: 'Bigor', realm: { slug: 'unbekannt' } }, realmOf), null)
})

const tier = (id, skill, max) => ({ tier: { id }, skill_points: skill, max_skill_points: max })

test('the skill is that of the newest expansion the character has any in', () => {
  assert.deepEqual(retailProfessions({
    primaries: [{ profession: { id: 165 }, tiers: [tier(2532, 300, 300), tier(2525, 175, 175), tier(2880, 80, 100), tier(2915, 42, 100)] },
      { profession: { id: 393 }, tiers: [tier(2564, 300, 300), tier(2557, 20, 175), tier(2915, 0, 100)] }],
    secondaries: [{ profession: { id: 794 }, skill_points: 899, max_skill_points: 950 }, { profession: { id: 129 }, skill_points: 5, max_skill_points: 75 }],
  }), [{ skillLine: 165, rank: 42, max: 100 }, { skillLine: 393, rank: 20, max: 175 }, { skillLine: 794, rank: 899, max: 950 }])
  assert.deepEqual(retailProfessions(null), [])
})

test('the skill goes into guild list entries and books, never over something newer', () => {
  const member = toLua({ name: 'A', gameProfs: { 165: true, 333: true }, profs: {
    165: { ts: 5000, src: 'link', rank: 1, max: 75, recipes: [1, 2] }, 333: { ts: 1, src: 'note' }, 185: { ts: 5000, src: 'self', rank: 90, max: 100 } } })
  const list = [{ skillLine: 165, rank: 80, max: 100 }, { skillLine: 333, rank: 70, max: 100 },
    { skillLine: 185, rank: 10, max: 100 }, { skillLine: 171, rank: 60, max: 100 }]
  assert.equal(updateRetailProfessions(member, list, 4000), true)
  const get = (skill, field) => member.get('profs').get(skill)?.get(field)
  assert.deepEqual([get(165, 'rank'), get(165, 'ts'), get(165, 'src'), get(165, 'recipes').arr], [80, 5001, 'relay', [1, 2]])
  assert.deepEqual([get(333, 'rank'), get(333, 'ts')], [70, 4000])
  assert.equal(get(185, 'rank'), 90) // the member's own Guildy is newer
  assert.equal(member.get('profs').get(171), undefined) // no longer in the guild list
  assert.equal(updateRetailProfessions(member, list, 4000), false)
})

const item = (slot, level, inv = slot) => ({ slot: { type: slot }, item: { id: 7 }, level: { value: level }, quality: { type: 'EPIC' }, inventory_type: { type: inv },
  stats: [{ type: { type: 'STAMINA' }, value: 5 }] })

test('equipment counts as on Retail', () => {
  const values = retailGearValues({ equipped_items: [item('HEAD', 100), item('MAIN_HAND', 400, 'TWOHWEAPON')] })
  assert.equal(values[GEAR.ILVL], 3000) // (100 + 400 + 400) / 3
  assert.equal(values[GEAR.EMPTY], 13) // 16 slots - 2 items - the off hand
  assert.equal(retailGearValues({ equipped_items: [item('MAIN_HAND', 100), item('OFF_HAND', 200)] })[GEAR.ILVL], 1500)
  assert.deepEqual(retailGearValues({ equipped_items: [] }), {})
  const record = retailGear({ equipped_items: [{ ...item('LEGS', 266), enchantments: [
    { enchantment_id: 5, enchantment_slot: { type: 'TEMPORARY' } }, { enchantment_id: 9, enchantment_slot: { type: 'PERMANENT' } }] }] }, {}, 10)
  assert.equal(record.items[7].e, 9)
  assert.equal(record.items[7].st, undefined)
  assert.equal(retailGear(null, {}, 10), null)
})

test('a bow takes both hands, a wand does not, and earlier readings are put right', () => {
  const bow = retailGearValues({ equipped_items: [item('MAIN_HAND', 300, 'RANGED')] })
  assert.deepEqual([bow[9900117], bow[GEAR.EMPTY], bow[GEAR.ILVL]], [7, 14, 3000])
  const wand = retailGearValues({ equipped_items: [{ ...item('MAIN_HAND', 300, 'RANGEDRIGHT'), item_subclass: { id: 19 } }] })
  assert.deepEqual([wand[9900117], wand[GEAR.EMPTY]], [undefined, 15])
  const old = { [GEAR.COUNT]: 1, [GEAR.EMPTY]: 15 }
  const member = toLua({ stats: { ts: 10, v: old, months: { '2026-12': { ts: 10, v: old } } } })
  assert.equal(repairOffHand(member, bow, 11), false)
  assert.equal(repairOffHand(member, bow, 10), true)
  for (const r of [member.get('stats'), member.get('stats').get('months').get('2026-12')]) {
    assert.deepEqual([r.get('v').get(9900117), r.get('v').get(GEAR.EMPTY)], [7, 14])
  }
  assert.equal(repairOffHand(member, bow, 10), false)
})

test('equipment from before the item levels were cut is left out', () => {
  const equipment = { equipped_items: [item('HEAD', 711)] }
  assert.equal(currentGear(equipment, Date.UTC(2025, 10, 15) / 1000), null)
  assert.equal(currentGear(equipment, Date.UTC(2026, 1, 1) / 1000), equipment)
})

test('only the statistics Guildy asks for, no gold, and the own values side by side', () => {
  const db = toLua({ statIds: [107, 328] })
  const response = { categories: [{ statistics: [{ id: 107, quantity: 5 }, { id: 328, quantity: 9 }, { id: 4000, quantity: 1 }] }] }
  assert.deepEqual(retailStats(response, db), { 107: 5 })
  assert.deepEqual(retailStats(response, new LuaTable()), {})
  const member = toLua({ profs: { 165: { rank: 100, max: 100 } }, stats: { v: { 107: 6, 328: 90000, 329: 4, [GEAR.COUNT]: 16 } } })
  assert.deepEqual(compare(member, { profs: [{ skillLine: 165, rank: 100, max: 100 }], values: { 107: 5 }, raw: { 107: 5, 328: 9 } }),
    [['Beruf 165', '100/100', '100/100'], ['Statistik 107', 6, 5], ['Gold 328', 90000, 9], ['Statistik 329', 4, 'liefert Battle.net nicht']])
})
