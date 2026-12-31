import { X } from 'lucide-react'
import { useEffect, useState } from 'react'
import { post, type NuiMessage, type Permission } from '../nui'
import { Organizations } from './Organizations'
import { Players } from './Players'
import { Settings } from './Settings'
import './dashboard.css'

const tabs = [
  { section: 'players', label: 'Joueurs' },
  { section: 'jobs', label: 'Métiers' },
  { section: 'factions', label: 'Factions' },
  { section: 'settings', label: 'Paramètres' },
] as const

export function Dashboard() {
  const [permissions, setPermissions] = useState<Permission[] | null>(null)
  const [tab, setTab] = useState<Permission>('players')

  useEffect(() => {
    function onMessage({ data }: MessageEvent<NuiMessage>) {
      if (data.type === 'close') setPermissions(null)
      if (data.type !== 'dashboard') return
      setPermissions(data.permissions)
      setTab((current) =>
        data.permissions.includes(current) ? current : (tabs.find((t) => data.permissions.includes(t.section))?.section ?? current),
      )
    }
    window.addEventListener('message', onMessage)
    return () => window.removeEventListener('message', onMessage)
  }, [])

  useEffect(() => {
    if (!permissions) return
    function onKeyDown(event: KeyboardEvent) {
      if (event.key === 'Escape') close()
    }
    window.addEventListener('keydown', onKeyDown)
    return () => window.removeEventListener('keydown', onKeyDown)
  }, [permissions])

  function close() {
    setPermissions(null)
    post('closeDashboard')
  }

  if (!permissions) return null
  const visible = tabs.filter((t) => permissions.includes(t.section))

  return (
    <main className="dashboard-screen">
      <div className="dashboard">
        <header>
          <span className="brand">MRVX</span>
          <nav>
            {visible.map(({ section, label }) => (
              <button key={section} aria-current={tab === section ? 'page' : undefined} onClick={() => setTab(section)}>
                {label}
              </button>
            ))}
          </nav>
          <button className="close" aria-label="Fermer" onClick={close}><X /></button>
        </header>
        {/* Hidden, not removed: unsaved changes survive a visit to another tab. */}
        {visible.map(({ section }) => (
          <div key={section} className="section" hidden={tab !== section}>
            {section === 'players' && <Players permissions={permissions} />}
            {(section === 'jobs' || section === 'factions') && <Organizations kind={section} />}
            {section === 'settings' && <Settings />}
          </div>
        ))}
      </div>
    </main>
  )
}
