import { useEffect, useState } from 'react'
import { notify, request } from '../nui'
import { rankLabel, ranks, type Position, type Rank, type Setting, type SettingGroup } from './types'
import { Pills, SaveBar, SearchInput, toNumber } from './ui'

// Numbers stay text while being typed.
type Draft = string | Position

const round = (n: number) => Math.round(n * 100) / 100
function describe(setting: Setting, value: Draft | number) {
  if (setting.type === 'integer') return `${Number(value).toLocaleString('fr-FR')} ${setting.unit ?? ''}`.trim()
  if (setting.type === 'rank') return rankLabel(value as Rank)
  const { x, y, z } = value as Position
  return `${round(x)}, ${round(y)}, ${round(z)}`
}

export function Settings() {
  const [groups, setGroups] = useState<SettingGroup[]>([])
  const [selected, setSelected] = useState(0)
  const [drafts, setDrafts] = useState<Record<string, Draft>>({})
  const [search, setSearch] = useState('')

  async function load() {
    const list = await request<SettingGroup[]>('settings.list')
    if (list) setGroups(list)
  }
  useEffect(() => { load() }, [])

  const count = Object.keys(drafts).length
  const query = search.trim().toLowerCase()
  const shown = query
    ? groups.flatMap((g) => g.settings).filter((s) => `${s.label} ${s.description}`.toLowerCase().includes(query))
    : (groups[selected]?.settings ?? [])

  function change(setting: Setting, value: Draft) {
    const { [setting.key]: _, ...others } = drafts
    const same = typeof value === 'string' ? value === String(setting.value) : JSON.stringify(value) === JSON.stringify(setting.value)
    setDrafts(same ? others : { ...others, [setting.key]: value })
  }

  async function save() {
    const integers = new Set(groups.flatMap((g) => g.settings).filter((s) => s.type === 'integer').map((s) => s.key))
    const values = Object.fromEntries(
      Object.entries(drafts).map(([key, value]) => [key, integers.has(key) ? toNumber(value as string) : value]))
    if (!(await request('settings.save', { values }))) return
    await load()
    setDrafts({})
    notify('success', 'Paramètres appliqués')
  }

  return (
    <>
      <aside>
        <SearchInput label="Rechercher un paramètre" value={search} onChange={setSearch} />
        <ul>
          {groups.map((group, i) => (
            <li key={group.label}>
              <button className="item" aria-pressed={!query && selected === i} onClick={() => { setSearch(''); setSelected(i) }}>
                <span className="label">
                  {group.label}
                  <small>{group.settings.length} {group.settings.length > 1 ? 'paramètres' : 'paramètre'}</small>
                </span>
                {group.settings.some((s) => s.key in drafts) && <span className="badge warning">Modifié</span>}
              </button>
            </li>
          ))}
        </ul>
      </aside>
      <article>
        <h2>{query ? 'Résultats' : groups[selected]?.label}</h2>
        {query && shown.length === 0 && <p className="hint">Aucun paramètre ne correspond.</p>}
        {shown.map((setting) => {
          const value = drafts[setting.key] ?? setting.value
          return (
            <div key={setting.key} className={`setting ${setting.key in drafts ? 'changed' : ''}`}>
              <h3>{setting.label}</h3>
              <p className="hint">{setting.description}</p>
              <div className="actions">
                {setting.type === 'rank' ? (
                  <Pills
                    label={setting.label}
                    options={ranks.map(({ value, label }) => ({ value, label: value === 'god' ? 'God uniquement' : `Dès ${label}` }))}
                    value={value as Rank}
                    onChange={(rank) => change(setting, rank)}
                  />
                ) : setting.type === 'integer' ? (
                  <span className="with-unit">
                    <input
                      className="input amount"
                      type="number"
                      required
                      min={setting.min}
                      max={setting.max}
                      aria-label={setting.label}
                      value={String(value)}
                      onChange={(e) => change(setting, e.target.value)}
                    />
                    {setting.unit}
                  </span>
                ) : (
                  <>
                    <code>{describe(setting, value)}</code>
                    <button
                      className="button"
                      onClick={async () => {
                        const position = await request<Position>('settings.position')
                        if (position) change(setting, position)
                      }}
                    >
                      Utiliser ma position
                    </button>
                  </>
                )}
                <span className="hint">Par défaut : {describe(setting, setting.default)}</span>
                {describe(setting, value) !== describe(setting, setting.default) && (
                  <button
                    className="link"
                    onClick={() => change(setting, setting.type === 'integer' ? String(setting.default) : setting.default)}
                  >
                    Rétablir
                  </button>
                )}
              </div>
            </div>
          )
        })}
        {count > 0 && (
          <SaveBar
            message={count > 1 ? `${count} modifications non enregistrées` : '1 modification non enregistrée'}
            onDiscard={() => setDrafts({})}
            onSave={save}
          />
        )}
      </article>
    </>
  )
}
