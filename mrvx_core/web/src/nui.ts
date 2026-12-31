export type Character = {
  id: number
  firstName: string
  lastName: string
  birthdate: string // YYYY-MM-DD
}

export type Notification = {
  type: 'success' | 'error' | 'warning' | 'info'
  title?: string
  message: string
  duration: number // ms
}

/** Same names as Staff.can on the server. */
export type Permission = 'players' | 'kick' | 'characters' | 'jobs' | 'factions' | 'settings' | 'staff'

// Sent by the client scripts with SendNUIMessage
export type NuiMessage =
  | { type: 'characters'; list: Character[]; max: number; message?: string }
  | { type: 'error'; message: string }
  | { type: 'close' }
  | { type: 'notify'; notification: Notification }
  | { type: 'dashboard'; permissions: Permission[] }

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
