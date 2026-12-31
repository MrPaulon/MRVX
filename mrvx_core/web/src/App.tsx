import { ChevronRight, CircleAlert, Plus, User, UserPlus, Users } from 'lucide-react'
import { useEffect, useState } from 'react'
import { CreateForm } from './CreateForm'
import { post, type Character, type NuiMessage } from './nui'

export function App() {
  const [selection, setSelection] = useState<{ list: Character[]; max: number } | null>(null)
  const [creating, setCreating] = useState(false)
  const [error, setError] = useState('')

  useEffect(() => {
    function onMessage({ data }: MessageEvent<NuiMessage>) {
      if (data.type === 'characters') {
        setSelection({ list: data.list, max: data.max })
        setCreating(data.list.length === 0)
        setError(data.message ?? '')
      } else if (data.type === 'error') {
        setError(data.message)
      } else if (data.type === 'close') {
        setSelection(null)
      }
    }
    window.addEventListener('message', onMessage)
    post('loaded')
    return () => window.removeEventListener('message', onMessage)
  }, [])

  if (!selection) return null
  const { list, max } = selection

  function send(name: string, data: object) {
    setError('')
    post(name, data)
  }

  function showForm(visible: boolean) {
    setError('')
    setCreating(visible)
  }

  return (
    <main className="screen">
      <section className="panel" key={String(creating)}>
        <header>
          <span className="tile solid">{creating ? <UserPlus /> : <Users />}</span>
          <div>
            <h1>{creating ? 'Nouveau personnage' : 'Personnages'}</h1>
            <p>{creating ? 'Son identité en ville' : 'Choisis qui tu veux jouer'}</p>
          </div>
          {!creating && <span className="count">{list.length} / {max}</span>}
        </header>

        <div role="alert">
          {error && <p className="error"><CircleAlert />{error}</p>}
        </div>

        {creating ? (
          <CreateForm
            onSubmit={(data) => send('create', data)}
            onCancel={list.length > 0 ? () => showForm(false) : undefined}
          />
        ) : (
          <ul className="menu">
            {list.map((character) => (
              <li key={character.id}>
                <button className="row" onClick={() => send('select', { id: character.id })}>
                  <span className="tile"><User /></span>
                  <span className="label">
                    {character.firstName} {character.lastName}
                    <small>{character.birthdate.split('-').reverse().join('/')}</small>
                  </span>
                  <ChevronRight className="chevron" />
                </button>
              </li>
            ))}
            {list.length < max && (
              <li>
                <button className="row dashed" onClick={() => showForm(true)}>
                  <span className="tile neutral"><Plus /></span>
                  <span className="label">Créer un personnage</span>
                </button>
              </li>
            )}
          </ul>
        )}
      </section>
    </main>
  )
}
