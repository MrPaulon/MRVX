// Character selection. The character itself stands behind the page, see client/selection.lua.
import { CircleAlert, Plus, Trash2 } from 'lucide-react'
import { useEffect, useState } from 'react'
import { CreateForm } from './CreateForm'
import { post, type Character, type NuiMessage } from './nui'
import './selection.css'

function played(minutes: number) {
  if (minutes < 2) return 'Joué à l’instant'
  if (minutes < 60) return `Joué il y a ${minutes} minutes`
  const hours = Math.round(minutes / 60)
  if (hours < 24) return `Joué il y a ${hours} heure${hours > 1 ? 's' : ''}`
  const days = Math.round(hours / 24)
  return `Joué il y a ${days} jour${days > 1 ? 's' : ''}`
}

export function App() {
  const [selection, setSelection] = useState<{ list: Character[]; max: number } | null>(null)
  const [index, setIndex] = useState(0) // after the last character: a new one
  const [mode, setMode] = useState<'browse' | 'create' | 'delete'>('browse')
  const [sex, setSex] = useState('m') // of the new character
  const [error, setError] = useState('')

  useEffect(() => {
    function onMessage({ data }: MessageEvent<NuiMessage>) {
      if (data.type === 'characters') {
        setSelection({ list: data.list, max: data.max })
        setIndex((current) => Math.min(current, Math.max(0, data.list.length - 1)))
        setMode(data.list.length === 0 ? 'create' : 'browse')
        setError(data.message ?? '')
      } else if (data.type === 'error') {
        setError(data.message)
      } else if (data.type === 'close') {
        setSelection(null)
        setIndex(0)
      }
    }
    window.addEventListener('message', onMessage)
    post('loaded')
    return () => window.removeEventListener('message', onMessage)
  }, [])

  useEffect(() => {
    if (selection) post('preview', { index: index + 1, sex }) // Lua counts from 1
  }, [selection, index, sex])

  useEffect(() => {
    if (!selection) return
    window.addEventListener('keydown', onKeyDown)
    return () => window.removeEventListener('keydown', onKeyDown)
  })

  if (!selection) return null
  const { list, max } = selection
  const character = list[index] as Character | undefined
  const slots = list.length + (list.length < max ? 1 : 0)

  function show(next: typeof mode) {
    setError('')
    setMode(next)
  }
  function choose(next: number) {
    setIndex((next + slots) % slots)
    show('browse')
  }
  function send(name: string, data: object) {
    setError('')
    post(name, data)
  }
  function play() {
    if (character) send('select', { id: character.id })
    else show('create')
  }

  function onKeyDown(event: KeyboardEvent) {
    if (event.key === 'Escape' && list.length > 0) show('browse')
    if (mode !== 'browse') return
    if (event.key === 'ArrowLeft') choose(index - 1)
    else if (event.key === 'ArrowRight') choose(index + 1)
    else if (event.key === 'Delete' && character) show('delete')
    else if (event.key === 'Enter' && !event.repeat) {
      event.preventDefault() // the focused slot would be clicked too
      play()
    }
  }

  const details = character
    ? [character.job?.label ?? 'Sans emploi', character.faction?.label, character.playedAgo !== undefined && played(character.playedAgo)]
    : ['Son apparence se choisit juste après']

  return (
    <main className="selection">
      <h1 key={index}>{character ? `${character.firstName} ${character.lastName}` : 'Nouveau personnage'}</h1>
      <p>{details.filter(Boolean).join(' · ')}</p>
      <div role="alert">{error && <p className="error"><CircleAlert />{error}</p>}</div>

      {mode === 'create' && (
        <CreateForm
          sex={sex}
          onSexChange={setSex}
          onSubmit={(data) => send('create', data)}
          onCancel={list.length > 0 ? () => show('browse') : undefined}
        />
      )}

      {mode === 'delete' && character && (
        <div className="dock">
          <span className="dock-text">Supprimer définitivement ce personnage ?</span>
          {/* Enter must not delete */}
          <button className="button" autoFocus onClick={() => show('browse')}>Annuler</button>
          <button className="button danger" onClick={() => { show('browse'); send('delete', { id: character.id }) }}>Supprimer</button>
        </div>
      )}

      {mode === 'browse' && (
        <div className="dock">
          <ul>
            {Array.from({ length: slots }, (_, i) => (
              <li key={i} ref={i === index ? (slot) => { slot?.scrollIntoView({ block: 'nearest', inline: 'nearest' }) } : undefined}>
                <button className="slot" aria-pressed={i === index} aria-label={list[i] ? undefined : 'Nouveau personnage'} onClick={() => choose(i)}>
                  {list[i]?.firstName ?? <Plus />}
                </button>
              </li>
            ))}
          </ul>
          {character && <button className="slot" aria-label="Supprimer ce personnage" onClick={() => show('delete')}><Trash2 /></button>}
          <button className="button primary" onClick={play}>{character ? 'Jouer' : 'Créer'}</button>
        </div>
      )}
    </main>
  )
}
