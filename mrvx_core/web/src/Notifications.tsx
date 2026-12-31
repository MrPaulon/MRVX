import { CircleAlert, CircleCheck, Info, TriangleAlert } from 'lucide-react'
import { useEffect, useState, type CSSProperties } from 'react'
import type { Notification, NuiMessage } from './nui'

const icons = { success: CircleCheck, error: CircleAlert, warning: TriangleAlert, info: Info }
const MAX_VISIBLE = 5

let nextId = 0

export function Notifications() {
  const [items, setItems] = useState<(Notification & { id: number })[]>([])

  useEffect(() => {
    function onMessage({ data }: MessageEvent<NuiMessage>) {
      if (data.type !== 'notify') return
      const item = { ...data.notification, id: nextId++ }
      setItems((current) => [...current, item].slice(-MAX_VISIBLE))
      setTimeout(() => setItems((current) => current.filter(({ id }) => id !== item.id)), item.duration)
    }
    window.addEventListener('message', onMessage)
    return () => window.removeEventListener('message', onMessage)
  }, [])

  return (
    <div className="notifications" role="status">
      {items.map(({ id, type, title, message, duration }) => {
        // Other resources choose the type: an unknown one must not break the page.
        const kind = type in icons ? type : 'info'
        const Icon = icons[kind]
        return (
          <div key={id} className={`notification ${kind}`} style={{ '--duration': `${duration}ms` } as CSSProperties}>
            <span className="tile"><Icon /></span>
            <div className="label">
              {title}
              <small>{message}</small>
            </div>
          </div>
        )
      })}
    </div>
  )
}
