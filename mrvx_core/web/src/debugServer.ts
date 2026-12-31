// In-memory stand-in for server/dashboard.lua, used by the debug panel.
import type { AccountCharacter, Organization, Player, SettingGroup } from './dashboard/types'

const now = Date.now() / 1000
const players: Player[] = [
  { license: 'license:8f1c02ab', name: 'Bramble', lastSeen: now, id: 12, character: 'Élodie Marchand', staff: 'god' },
  { license: 'license:22d0e97f', name: 'kestrel', lastSeen: now, id: 3, character: 'Marc Leroy', staff: 'mod' },
  { license: 'license:51aa7c30', name: 'nightowl', lastSeen: now, id: 7 },
  { license: 'license:c90b1e44', name: 'Lumen', lastSeen: now - 3 * 3600 },
  { license: 'license:07fe3d18', name: 'tofu_raider', lastSeen: now - 5 * 86400 },
]
const characters: Record<string, AccountCharacter[]> = {
  'license:8f1c02ab': [
    { id: 1, firstName: 'Élodie', lastName: 'Marchand', birthdate: '1990-02-28', cash: 1240, bank: 58300, job: 'police', grade: 2, faction: '', factionGrade: 0, active: true },
    { id: 2, firstName: 'Noa', lastName: 'Petit', birthdate: '2001-06-12', cash: 80, bank: 5000, job: '', grade: 0, faction: 'ballas', factionGrade: 1, active: false },
  ],
  'license:22d0e97f': [
    { id: 3, firstName: 'Marc', lastName: 'Leroy', birthdate: '1985-11-03', cash: 500, bank: 12750, job: 'mechanic', grade: 1, faction: 'ballas', factionGrade: 2, active: true },
  ],
}
const jobs: Organization[] = [
  { name: 'ambulance', label: 'Ambulance', grades: [{ id: 1, label: 'Stagiaire', salary: 150 }, { id: 2, label: 'Médecin', salary: 420 }] },
  { name: 'mechanic', label: 'Mécanicien', grades: [{ id: 1, label: 'Apprenti', salary: 120 }, { id: 2, label: 'Patron', salary: 380 }] },
  { name: 'police', label: 'Police', grades: [{ id: 1, label: 'Cadet', salary: 200 }, { id: 2, label: 'Officier', salary: 320 }, { id: 3, label: 'Commandant', salary: 600 }] },
]
const factions: Organization[] = [
  { name: 'ballas', label: 'Ballas', grades: [{ id: 1, label: 'Recrue' }, { id: 2, label: 'Boss' }] },
  { name: 'families', label: 'Families', grades: [{ id: 1, label: 'Recrue' }, { id: 2, label: 'Lieutenant' }, { id: 3, label: 'Boss' }] },
]
const spawn = { x: -1037.7, y: -2737.8, z: 20.17, heading: 327 }
const settings: SettingGroup[] = [
  { label: 'Staff', settings: [
    { key: 'access.players', label: 'Gérer les joueurs', description: 'Voir les joueurs et leurs personnages, aller vers eux, les amener. Commandes /goto et /bring.', type: 'rank', value: 'sup', default: 'sup' },
    { key: 'access.kick', label: 'Expulser', description: 'Expulser un joueur de grade inférieur. Commande /kick.', type: 'rank', value: 'mod', default: 'mod' },
    { key: 'access.characters', label: 'Modifier les personnages', description: 'Identité, argent, métier et suppression. Commandes /givemoney et /takemoney.', type: 'rank', value: 'admin', default: 'admin' },
  ] },
  { label: 'Personnages', settings: [
    { key: 'maxCharacters', label: 'Personnages par joueur', description: 'Les personnages déjà créés sont conservés si tu baisses cette limite.', type: 'integer', value: 3, default: 3, min: 1, max: 20 },
    { key: 'startCash', label: 'Liquide de départ', description: "Argent liquide d'un nouveau personnage.", type: 'integer', value: 750, default: 500, min: 0, max: 1e9, unit: '$' },
    { key: 'startBank', label: 'Banque de départ', description: "Solde bancaire d'un nouveau personnage.", type: 'integer', value: 5000, default: 5000, min: 0, max: 1e9, unit: '$' },
  ] },
  { label: 'Apparition', settings: [
    { key: 'spawn', label: "Point d'apparition", description: 'Première apparition des nouveaux personnages et réapparition après la mort.', type: 'position', value: spawn, default: spawn },
  ] },
  { label: 'Salaires', settings: [
    { key: 'payInterval', label: 'Fréquence des salaires', description: 'Versés en banque aux joueurs connectés. 0 pour ne plus en verser.', type: 'integer', value: 30, default: 30, min: 0, max: 1440, unit: 'minutes' },
  ] },
]

const find = (id: number) => Object.values(characters).flat().find((c) => c.id === id)!

const organizationActions = (kind: string, items: Organization[]): Record<string, (data: any) => unknown> => ({
  [`${kind}.list`]: () => items,
  [`${kind}.save`]: ({ create, ...item }) => {
    const index = items.findIndex((i) => i.name === item.name)
    if (!/^[a-z][a-z0-9_]*$/.test(item.name)) throw 'Identifiant invalide : minuscules, chiffres et _ (32 maximum).'
    if (create && index >= 0) throw 'Cet identifiant est déjà utilisé.'
    let nextId = Math.max(0, ...item.grades.map((g: { id?: number }) => g.id ?? 0)) + 1
    item.grades = item.grades.map((g: { id?: number }) => ({ ...g, id: g.id ?? nextId++ }))
    items.splice(index >= 0 ? index : items.length, 1, item)
    return item
  },
  [`${kind}.delete`]: ({ name }) => {
    items.splice(items.findIndex((i) => i.name === name), 1)
    return true
  },
})

// Throwing a string refuses the request, as the server does.
const actions: Record<string, (data: any) => unknown> = {
  'players.list': ({ search, filter }) =>
    players.filter((p) => (filter === 'all' || (filter === 'online' ? p.id : p.staff)) && `${p.name} ${p.license} ${p.character}`.toLowerCase().includes(search.toLowerCase())),
  'players.characters': ({ license }) => characters[license] ?? [],
  'players.goto': () => true,
  'players.bring': () => true,
  'players.skin': () => true,
  'players.kick': ({ license }) => {
    const player = players.find((p) => p.license === license)!
    delete player.id
    return true
  },
  'staff.set': ({ license, rank }) => {
    players.find((p) => p.license === license)!.staff = rank || undefined
    return true
  },
  'characters.money': ({ id, account, amount }: { id: number; account: 'cash' | 'bank'; amount: number }) => {
    if (typeof amount !== 'number') throw 'Montant invalide.'
    if (find(id)[account] + amount < 0) throw 'Montant refusé : solde insuffisant ou personnage introuvable.'
    find(id)[account] += amount
    return true
  },
  'characters.job': ({ id, name, grade }) => Object.assign(find(id), { job: name, grade }),
  'characters.faction': ({ id, name, grade }) => Object.assign(find(id), { faction: name, factionGrade: grade }),
  'characters.identity': ({ id, ...identity }) => Object.assign(find(id), identity),
  'characters.delete': ({ id }) => {
    if (find(id).active) throw 'Ce personnage est en jeu : expulse le joueur avant de le supprimer.'
    for (const license in characters) characters[license] = characters[license].filter((c) => c.id !== id)
    return true
  },
  ...organizationActions('jobs', jobs),
  ...organizationActions('factions', factions),
  'settings.list': () => settings,
  'settings.save': ({ values }) => {
    const all = settings.flatMap((g) => g.settings)
    for (const setting of all) {
      const value = values[setting.key]
      if (setting.type === 'integer' && value !== undefined && !(Number.isInteger(value) && value >= setting.min && value <= setting.max)) {
        throw `${setting.label} : nombre entier entre ${setting.min} et ${setting.max}.`
      }
    }
    for (const setting of all) if (setting.key in values) setting.value = values[setting.key]
    return true
  },
  'settings.position': () => ({ x: 215.76, y: -810.12, z: 30.73, heading: 160 }),
}

export function answer({ action, data }: { action: string; data: object }) {
  try {
    return { ok: true, result: structuredClone(actions[action](data)) }
  } catch (error) {
    if (typeof error !== 'string') throw error
    return { ok: false, result: error }
  }
}
