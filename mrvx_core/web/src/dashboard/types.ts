export type Rank = 'sup' | 'mod' | 'admin' | 'god'
export const ranks: { value: Rank; label: string }[] = [
  { value: 'sup', label: 'Support' },
  { value: 'mod', label: 'Modérateur' },
  { value: 'admin', label: 'Administrateur' },
  { value: 'god', label: 'God' },
]
export const rankLabel = (rank: Rank) => ranks.find((r) => r.value === rank)!.label

export type Player = {
  license: string
  name: string
  lastSeen: number // Unix seconds
  id?: number // server id, only while online
  character?: string // name of the character in game
  staff?: Rank
}

export type AccountCharacter = {
  id: number
  firstName: string
  lastName: string
  birthdate: string
  cash: number
  bank: number
  job: string // '' without a job
  grade: number
  faction: string // '' without a faction
  factionGrade: number
  active: boolean
}

export type Grade = { id?: number; label: string; salary?: number } // no salary in factions
/** A job or a faction. */
export type Organization = { name: string; label: string; grades: Grade[] }

export type Position = { x: number; y: number; z: number; heading: number }
type SettingBase = { key: string; label: string; description: string }
export type Setting = SettingBase &
  (
    | { type: 'integer'; value: number; default: number; min: number; max: number; unit?: string }
    | { type: 'rank'; value: Rank; default: Rank }
    | { type: 'position'; value: Position; default: Position }
  )
export type SettingGroup = { label: string; settings: Setting[] }
