// Test panel for `pnpm dev`: plays the game's part. Add a line to `scenarios` for each new UI.
import { useEffect, useState } from 'react'
import { createRoot } from 'react-dom/client'
import { answer } from './debugServer'
import type { Character, Notification, NuiMessage } from './nui'
import './debug.css'

const send = (message: NuiMessage) => window.postMessage(message)
const notify = (notification: Partial<Notification>) =>
  send({ type: 'notify', notification: { type: 'info', message: 'Message', duration: 5000, ...notification } })

const people: Character[] = [
  { id: 1, firstName: 'Élodie', lastName: 'Marchand', birthdate: '1990-02-28' },
  { id: 2, firstName: 'Marc', lastName: 'Leroy', birthdate: '1985-11-03' },
  { id: 3, firstName: 'Maximilien-Alexandre', lastName: 'De La Rochefoucauld-Montmorency', birthdate: '1972-07-14' },
]
const characters = (count: number, max = 3, message?: string) =>
  send({
    type: 'characters',
    list: Array.from({ length: count }, (_, i) => ({ ...people[i % people.length], id: i + 1 })),
    max,
    message,
  })

const scenarios: Record<string, Record<string, () => void>> = {
  Personnages: {
    'Aucun': () => characters(0),
    '2 sur 3': () => characters(2),
    'Complet': () => characters(3),
    'Liste longue': () => characters(12, 12),
    'Avec message': () => characters(2, 3, 'Ce personnage est déjà en jeu.'),
    'Erreur': () => send({ type: 'error', message: 'Date de naissance invalide (18 ans minimum).' }),
    'Fermer': () => send({ type: 'close' }),
  },
  Dashboard: {
    // Default access of each rank, see access.* in server/settings.lua
    'God': () => send({ type: 'dashboard', permissions: ['players', 'kick', 'characters', 'jobs', 'factions', 'settings', 'staff'] }),
    'Admin': () => send({ type: 'dashboard', permissions: ['players', 'kick', 'characters', 'jobs', 'factions'] }),
    'Modérateur': () => send({ type: 'dashboard', permissions: ['players', 'kick'] }),
    'Support': () => send({ type: 'dashboard', permissions: ['players'] }),
  },
  Notifications: {
    'Succès': () => notify({ type: 'success', title: 'Véhicule rangé', message: 'Sultan RS, garage de Legion Square' }),
    'Erreur': () => notify({ type: 'error', title: 'Paiement refusé', message: 'Il te manque 2 400 $' }),
    'Avertissement': () => notify({ type: 'warning', title: 'Moteur endommagé', message: 'Répare-le avant de repartir' }),
    'Info': () => notify({ title: 'Nouveau contrat', message: 'Passe voir le tableau du magasin' }),
    'Sans titre': () => notify({ message: 'Nouveau contrat au tableau' }),
    'Texte long': () => notify({ title: 'Texte long', message: 'Un message bien trop long pour tenir sur une ligne. '.repeat(4) }),
    'Rafale de 8': () => { for (let i = 1; i <= 8; i++) notify({ title: `Notification ${i}` }) },
  },
}

function Debug() {
  const [open, setOpen] = useState(true)
  const [daylight, setDaylight] = useState(false)
  const [calls, setCalls] = useState<string[]>([])

  useEffect(() => {
    function onPost(event: Event) {
      const { name, data, resolve } = (event as CustomEvent).detail
      setCalls((current) => [`${name} ${JSON.stringify(data)}`, ...current].slice(0, 5))
      resolve(name === 'request' ? answer(data) : {})
      // The server accepts everything here; use "Erreur" to see a refusal.
      if (name === 'select' || name === 'create') send({ type: 'close' })
    }
    window.addEventListener('nui-post', onPost)
    characters(2)
    return () => window.removeEventListener('nui-post', onPost)
  }, [])

  useEffect(() => {
    document.body.dataset.scene = daylight ? 'day' : 'night'
  }, [daylight])

  return (
    <aside className="debug">
      <button className="debug-toggle" aria-expanded={open} onClick={() => setOpen(!open)}>
        Debug {open ? '−' : '+'}
      </button>
      {open && (
        <>
          {Object.entries(scenarios).map(([group, actions]) => (
            <div key={group}>
              <h2>{group}</h2>
              <div className="debug-actions">
                {Object.entries(actions).map(([label, run]) => <button key={label} onClick={run}>{label}</button>)}
              </div>
            </div>
          ))}
          <label>
            <input type="checkbox" checked={daylight} onChange={() => setDaylight(!daylight)} /> Décor de jour
          </label>
          <div>
            <h2>Envoyé au jeu</h2>
            {calls.length > 0 ? calls.map((call, i) => <code key={i} title={call}>{call}</code>) : <code>rien</code>}
          </div>
        </>
      )}
    </aside>
  )
}

const root = document.createElement('div')
document.body.append(root)
createRoot(root).render(<Debug />)
