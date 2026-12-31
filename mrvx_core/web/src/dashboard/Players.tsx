import { useEffect, useState } from 'react'
import { notify, request, type Permission } from '../nui'
import { CharacterCard } from './CharacterCard'
import { rankLabel, ranks, type AccountCharacter, type Organization, type Player } from './types'
import { ConfirmButton, Pills, SearchInput } from './ui'

function lastSeen(player: Player) {
  const minutes = Math.max(0, Math.round((Date.now() / 1000 - player.lastSeen) / 60))
  if (minutes < 60) return `Vu il y a ${minutes} min`
  if (minutes < 60 * 24) return `Vu il y a ${Math.round(minutes / 60)} h`
  return `Vu il y a ${Math.round(minutes / 60 / 24)} j`
}

const subtitle = (player: Player) =>
  player.id ? `#${player.id} · ${player.character ?? 'Choisit son personnage'}` : lastSeen(player)

export function Avatar({ name, online }: { name: string; online: boolean }) {
  return <span className={`avatar ${online ? 'online' : ''}`} aria-hidden="true">{[...name].slice(0, 2).join('').toUpperCase()}</span>
}

const filters = [{ value: 'all', label: 'Tous' }, { value: 'online', label: 'En ligne' }, { value: 'staff', label: 'Staff' }]

export function Players({ permissions }: { permissions: Permission[] }) {
  const [search, setSearch] = useState('')
  const [filter, setFilter] = useState('all')
  const [players, setPlayers] = useState<Player[]>([])
  const [license, setLicense] = useState('')
  const [version, setVersion] = useState(0) // bumped to reload the list
  const selected = players.find((player) => player.license === license)

  useEffect(() => {
    let current = true
    const timer = setTimeout(async () => {
      const list = await request<Player[]>('players.list', { search, filter })
      if (current && list) setPlayers(list)
    }, 200)
    return () => { current = false; clearTimeout(timer) }
  }, [search, filter, version])

  return (
    <>
      <aside>
        <SearchInput label="Nom, licence ou personnage" value={search} onChange={setSearch} />
        <Pills label="Filtre" options={filters} value={filter} onChange={setFilter} />
        <ul>
          {players.map((player) => (
            <li key={player.license}>
              <button className="item" aria-pressed={player.license === license} onClick={() => setLicense(player.license)}>
                <Avatar name={player.name} online={Boolean(player.id)} />
                <span className="label">{player.name}<small>{subtitle(player)}</small></span>
                {player.staff && <span className="badge staff">{rankLabel(player.staff)}</span>}
              </button>
            </li>
          ))}
        </ul>
        {players.length === 0 && <p className="hint">Aucun joueur trouvé.</p>}
      </aside>
      {selected ? (
        <PlayerDetail key={license} player={selected} permissions={permissions} onChange={() => setVersion(version + 1)} />
      ) : (
        <p className="empty-detail">Choisis un joueur dans la liste.</p>
      )}
    </>
  )
}

type DetailProps = { player: Player; permissions: Permission[]; onChange: () => void }

function PlayerDetail({ player, permissions, onChange }: DetailProps) {
  const { license } = player
  const canEdit = permissions.includes('characters')
  const [rank, setRank] = useState<string>(player.staff ?? '')
  const [characters, setCharacters] = useState<AccountCharacter[]>()
  const [jobs, setJobs] = useState<Organization[]>([])
  const [factions, setFactions] = useState<Organization[]>([])
  const [reason, setReason] = useState('')

  async function reload() {
    setCharacters(await request<AccountCharacter[]>('players.characters', { license }))
  }
  useEffect(() => {
    reload()
    if (!canEdit) return
    request<Organization[]>('jobs.list').then((list) => list && setJobs(list))
    request<Organization[]>('factions.list').then((list) => list && setFactions(list))
  }, [])

  async function act(action: string, done: string, data = {}) {
    if (await request(action, { license, ...data })) notify('success', done)
    onChange()
  }

  return (
    <article>
      <div className="identity">
        <Avatar name={player.name} online={Boolean(player.id)} />
        <div>
          <h2>{player.name}{player.staff && <span className="badge staff">{rankLabel(player.staff)}</span>}</h2>
          <p>{subtitle(player)}</p>
          <p className="license">{license}</p>
        </div>
      </div>

      {player.id && (
        <section>
          <h3>Actions</h3>
          <div className="actions">
            <button className="button" onClick={() => act('players.goto', 'Téléporté vers le joueur')}>Aller vers</button>
            <button className="button" onClick={() => act('players.bring', 'Joueur amené ici')}>Amener ici</button>
            {canEdit && <button className="button" onClick={() => act('players.skin', "Éditeur d'apparence ouvert")}>Modifier l'apparence</button>}
          </div>
          {permissions.includes('kick') && <div className="actions">
            <input
              className="input grow"
              placeholder="Raison de l'expulsion (facultatif)"
              aria-label="Raison de l'expulsion"
              maxLength={200}
              value={reason}
              onChange={(e) => setReason(e.target.value)}
            />
            <ConfirmButton confirm="Confirmer l'expulsion" onConfirm={() => act('players.kick', 'Joueur expulsé', { reason })}>
              Expulser
            </ConfirmButton>
          </div>}
        </section>
      )}

      {permissions.includes('staff') && (
        <section>
          <h3>Grade staff</h3>
          <div className="actions">
            <Pills label="Grade staff" options={[{ value: '', label: 'Aucun' }, ...ranks]} value={rank} onChange={setRank} />
            {rank !== (player.staff ?? '') && (
              <button className="button primary" onClick={() => act('staff.set', 'Grade modifié', { rank })}>Appliquer le grade</button>
            )}
          </div>
        </section>
      )}

      <section>
        <h3>Personnages</h3>
        {characters?.length === 0 && <p className="hint">Ce joueur n'a pas encore de personnage.</p>}
        {characters?.map((character) => (
          <CharacterCard
            // Remounted when its data changes, so the form always starts from the server's values.
            key={JSON.stringify(character)}
            character={character}
            jobs={jobs}
            factions={factions}
            canEdit={canEdit}
            onChange={() => { reload(); onChange() }}
          />
        ))}
      </section>
    </article>
  )
}
