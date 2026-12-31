export type Character = {
  id: number
  firstName: string
  lastName: string
  birthdate: string // YYYY-MM-DD
  cash: number
  bank: number
  job?: { label: string; gradeLabel: string }
  faction?: { label: string; gradeLabel: string }
  playedAgo?: number // minutes, absent when never saved
}

export type Notification = {
  type: 'success' | 'error' | 'warning' | 'info'
  title?: string
  message: string
  duration: number // ms
}

/** Same names as Staff.can on the server. */
export type Permission = 'players' | 'kick' | 'characters' | 'jobs' | 'factions' | 'settings' | 'staff'

// Documented in client/ui.lua
export type FormField = {
  name: string
  label: string
  type?: 'text' | 'number' | 'select' | 'choice' | 'checkbox'
  default?: string | number | boolean
  required?: boolean
  placeholder?: string
  min?: number
  max?: number
  options?: { value: string | number; label: string }[]
}
export type MenuItem = {
  id: number
  type: 'button' | 'submenu' | 'carousel' | 'checkbox' | 'slider' | 'separator'
  label: string
  description?: string
  right?: string
  icon?: string
  disabled?: boolean
  name?: string
  stays?: boolean // button: tells the game without closing the menu
  options?: MenuItem[] // submenu
  default?: string | number | boolean // always set on carousel, checkbox and slider
  choices?: { value: string | number; label: string }[] // carousel
  min?: number // slider, like the next ones
  max?: number
  step?: number
  unit?: string
}
export type DialogData = { id: number; title: string } & (
  | { kind: 'menu'; description?: string; icon?: string; options: MenuItem[] }
  | { kind: 'form'; description?: string; submit?: string; fields: FormField[] }
  | { kind: 'confirm'; message?: string; confirm?: string; cancel?: string; danger?: boolean }
)
export type Progress = { label: string; duration: number; canCancel?: boolean; cancelKey?: string }
export type Hint = { label: string; key?: string }

/** What client/hud.lua shows right now; percentages for the four bars. */
export type PlayerState = {
  health?: number
  armour?: number
  stamina?: number
  oxygen?: number
  ammo?: { clip: number; reserve: number }
  money?: { cash: number; bank: number; change?: { account: 'cash' | 'bank'; amount: number } }
  speed?: number
  unit?: string
}

/** Metres and degrees; `view` is the camera's direction, `facing` the player's, `range` the radius shown. */
export type MapState = { x: number; y: number; view: number; facing: number; range: number }
/** `far` blips stay on the edge when out of range; the route is x, y, x, y... */
export type MapPoints = { blips: { x: number; y: number; color: string; far: boolean }[]; route: number[] }

/** Keys: see lib/appearance.lua and skin/tabs.ts */
export type SkinData = {
  required: boolean // new character: no way out without saving
  sex: 'm' | 'f'
  values: Record<string, number>
  limits: Record<string, { min: number; max: number }>
  palettes: { hair: string[]; makeup: string[] } // CSS colours
}

// Sent by the client scripts with SendNUIMessage
export type NuiMessage =
  | { type: 'characters'; list: Character[]; max: number; message?: string }
  | { type: 'error'; message: string }
  | { type: 'close' }
  | { type: 'notify'; notification: Notification }
  | { type: 'dashboard'; permissions: Permission[] }
  // Without content: hide it
  | { type: 'dialog'; dialog?: DialogData }
  | { type: 'progress'; progress?: Progress }
  | { type: 'hint'; hint?: Hint }
  | { type: 'skin'; skin?: SkinData }
  | { type: 'player'; player?: PlayerState }
  | { type: 'map'; map?: MapState }
  | { type: 'mapPoints'; points: MapPoints }

/** Sent to the prompt page by client/prompts.lua */
export type PromptState = {
  options: { label: string; description?: string; icon?: string; hold?: number }[]
  index: number
  key?: string // none on a controller
  holding: boolean
}

declare function GetParentResourceName(): string

/** Calls a RegisterNUICallback handler of the client scripts. */
export async function post(name: string, data: object = {}): Promise<unknown> {
  if (import.meta.env.DEV) {
    return new Promise((resolve) => {
      window.dispatchEvent(new CustomEvent('nui-post', { detail: { name, data, resolve } })) // answered by Debug.tsx
    })
  }
  const response = await fetch(`https://${GetParentResourceName()}/${name}`, {
    method: 'POST',
    body: JSON.stringify(data),
  })
  return response.json()
}

export function notify(type: Notification['type'], message: string) {
  window.postMessage({ type: 'notify', notification: { type, message, duration: 4000 } } satisfies NuiMessage)
}

/** Runs a dashboard action on the server. A refusal is shown to the admin and gives undefined. */
export async function request<T = true>(action: string, data: object = {}): Promise<T | undefined> {
  const { ok, result } = (await post('request', { action, data })) as { ok: boolean; result: unknown }
  if (ok) return result as T
  notify('error', String(result))
}
