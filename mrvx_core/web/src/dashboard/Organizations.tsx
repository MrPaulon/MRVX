import { ArrowDown, ArrowUp, Plus, Trash2 } from 'lucide-react'
import { useEffect, useState } from 'react'
import { notify, request } from '../nui'
import type { Grade, Organization } from './types'
import { ConfirmButton, SaveBar, SearchInput, toNumber } from './ui'

const NEW = '' // key of the item being created: no saved one has an empty name

const kinds = {
  jobs: {
    paid: true, search: 'Rechercher un métier', create: 'Nouveau métier', none: "Aucun métier pour l'instant.",
    choose: 'Choisis un métier ou crée le premier.', gradesTitle: 'Grades et salaires', example: 'police', firstGrade: 'Employé',
    remove: 'Supprimer le métier', confirm: 'Supprimer : ses membres seront sans emploi',
    saved: 'Métier enregistré', removed: 'Métier supprimé',
  },
  factions: {
    paid: false, search: 'Rechercher une faction', create: 'Nouvelle faction', none: "Aucune faction pour l'instant.",
    choose: 'Choisis une faction ou crée la première.', gradesTitle: 'Grades', example: 'ballas', firstGrade: 'Recrue',
    remove: 'Supprimer la faction', confirm: 'Supprimer : ses membres seront sans faction',
    saved: 'Faction enregistrée', removed: 'Faction supprimée',
  },
}

type DraftGrade = Omit<Grade, 'salary'> & { salary: string }
type Draft = { name: string; label: string; grades: DraftGrade[] }

const toDraft = (item: Organization): Draft => ({
  ...item,
  grades: item.grades.map((grade) => ({ ...grade, salary: String(grade.salary ?? '') })),
})

export function Organizations({ kind }: { kind: keyof typeof kinds }) {
  const text = kinds[kind]
  const [items, setItems] = useState<Organization[]>([])
  const [drafts, setDrafts] = useState<Record<string, Draft>>({}) // unsaved changes, by name
  const [selected, setSelected] = useState<string>()
  const [search, setSearch] = useState('')

  useEffect(() => {
    request<Organization[]>(`${kind}.list`).then((list) => list && setItems(list))
  }, [])

  const saved = items.find((item) => item.name === selected)
  const draft = selected === undefined ? undefined : (drafts[selected] ?? (saved && toDraft(saved)))
  const shown = items.filter((item) => item.label.toLowerCase().includes(search.toLowerCase()))

  function change(next: Draft) {
    setDrafts({ ...drafts, [selected!]: next })
  }
  function setGrades(grades: DraftGrade[]) {
    change({ ...draft!, grades })
  }
  function setGrade(index: number, patch: Partial<DraftGrade>) {
    setGrades(draft!.grades.map((grade, i) => (i === index ? { ...grade, ...patch } : grade)))
  }
  function move(index: number, offset: number) {
    const grades = [...draft!.grades]
    const [grade] = grades.splice(index, 1)
    grades.splice(index + offset, 0, grade)
    setGrades(grades)
  }
  function discard(key: string) {
    setDrafts(({ [key]: _, ...others }) => others)
  }

  function create() {
    setDrafts({ [NEW]: { name: '', label: '', grades: [{ label: text.firstGrade, salary: '0' }] }, ...drafts })
    setSelected(NEW)
  }

  async function save() {
    const key = selected!
    const item = await request<Organization>(`${kind}.save`, {
      name: draft!.name,
      label: draft!.label,
      grades: draft!.grades.map((grade) => ({ ...grade, salary: text.paid ? toNumber(grade.salary) : undefined })),
      create: key === NEW,
    })
    if (!item) return
    setItems((current) =>
      [...current.filter((i) => i.name !== item.name), item].sort((a, b) => a.label.localeCompare(b.label)))
    discard(key)
    setSelected(item.name)
    notify('success', text.saved)
  }

  async function remove() {
    if (!(await request(`${kind}.delete`, { name: selected }))) return
    setItems((current) => current.filter((item) => item.name !== selected))
    discard(selected!)
    setSelected(undefined)
    notify('success', text.removed)
  }

  return (
    <>
      <aside>
        <SearchInput label={text.search} value={search} onChange={setSearch} />
        <button className="button add" onClick={create}><Plus />{text.create}</button>
        <ul>
          {drafts[NEW] && (
            <li>
              <button className="item" aria-pressed={selected === NEW} onClick={() => setSelected(NEW)}>
                <span className="label">{drafts[NEW].label || text.create}<small>Pas encore enregistré</small></span>
              </button>
            </li>
          )}
          {shown.map((item) => (
            <li key={item.name}>
              <button className="item" aria-pressed={selected === item.name} onClick={() => setSelected(item.name)}>
                <span className="label">
                  {item.label}
                  <small>{item.grades.length} {item.grades.length > 1 ? 'grades' : 'grade'}</small>
                </span>
                {drafts[item.name] && <span className="badge warning">Modifié</span>}
              </button>
            </li>
          ))}
        </ul>
        {items.length === 0 && !drafts[NEW] && <p className="hint">{text.none}</p>}
      </aside>

      {!draft ? (
        <p className="empty-detail">{text.choose}</p>
      ) : (
        <article>
          <h2>{draft.label || text.create}</h2>
          <div className="grid two">
            <label>
              Nom affiché
              <input className="input" maxLength={50} value={draft.label} onChange={(e) => change({ ...draft, label: e.target.value })} />
            </label>
            <label>
              Identifiant pour les scripts
              <input
                className="input"
                maxLength={32}
                placeholder={text.example}
                disabled={selected !== NEW}
                value={draft.name}
                onChange={(e) => change({ ...draft, name: e.target.value })}
              />
            </label>
          </div>

          <section>
            <h3>{text.gradesTitle}</h3>
            <p className="hint">Du plus bas au plus haut. Les membres d'un grade supprimé passent au premier grade.</p>
            <ol className="grades">
              {draft.grades.map((grade, i) => (
                <li key={i}>
                  <span className="rank">{i + 1}</span>
                  <input
                    className="input grow"
                    aria-label={`Nom du grade ${i + 1}`}
                    maxLength={50}
                    value={grade.label}
                    onChange={(e) => setGrade(i, { label: e.target.value })}
                  />
                  {text.paid && (
                    <span className="with-unit">
                      <input
                        className="input amount"
                        type="number"
                        min={0}
                        aria-label={`Salaire du grade ${i + 1}`}
                        value={grade.salary}
                        onChange={(e) => setGrade(i, { salary: e.target.value })}
                      />
                      $
                    </span>
                  )}
                  <button className="icon" aria-label="Monter" disabled={i === 0} onClick={() => move(i, -1)}><ArrowUp /></button>
                  <button className="icon" aria-label="Descendre" disabled={i === draft.grades.length - 1} onClick={() => move(i, 1)}><ArrowDown /></button>
                  <button
                    className="icon"
                    aria-label="Supprimer le grade"
                    disabled={draft.grades.length === 1}
                    onClick={() => setGrades(draft.grades.filter((_, j) => j !== i))}
                  >
                    <Trash2 />
                  </button>
                </li>
              ))}
            </ol>
            <button className="button add" onClick={() => setGrades([...draft.grades, { label: '', salary: '0' }])}>
              <Plus />Ajouter un grade
            </button>
          </section>

          {selected !== NEW && (
            <div className="actions end">
              <ConfirmButton confirm={text.confirm} onConfirm={remove}>{text.remove}</ConfirmButton>
            </div>
          )}
          {drafts[selected!] && (
            <SaveBar
              message={selected === NEW ? text.create : 'Modifications non enregistrées'}
              onDiscard={() => { discard(selected!); if (selected === NEW) setSelected(undefined) }}
              onSave={save}
            />
          )}
        </article>
      )}
    </>
  )
}
