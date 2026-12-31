// The menu of client/ui.lua. The mouse and the keyboard move the same highlight.
import { Check, ChevronLeft, ChevronRight } from 'lucide-react'
import { lazy, Suspense, useEffect, useRef, useState } from 'react'
import { post, type DialogData, type MenuItem } from './nui'

const Icon = lazy(() => import('./Icon'))

type Value = string | number | boolean
type Level = { title: string; description?: string; icon?: string; options: MenuItem[]; active: number }
type Props = Extract<DialogData, { kind: 'menu' }> & { answer: (result: object) => void }

const selectable = (item?: MenuItem) => item !== undefined && item.type !== 'separator' && !item.disabled
const isAdjustable = (item?: MenuItem) => item?.type === 'carousel' || item?.type === 'slider'
const openLevel = ({ title, description, icon, options }: Omit<Level, 'active'>): Level =>
  ({ title, description, icon, options, active: options.findIndex(selectable) })
const allItems = (options: MenuItem[]): MenuItem[] => options.flatMap((item) => [item, ...allItems(item.options ?? [])])

export function Menu({ id, answer, ...root }: Props) {
  const [levels, setLevels] = useState([openLevel(root)]) // the submenus open, last on screen
  const [values, setValues] = useState<Record<number, Value>>(() =>
    Object.fromEntries(allItems(root.options).flatMap((item) => (item.default === undefined ? [] : [[item.id, item.default]]))))
  const activeRow = useRef<HTMLLIElement>(null)

  const level = levels[levels.length - 1]
  const { options, active } = level
  const current: MenuItem | undefined = options[active]

  useEffect(() => {
    activeRow.current?.scrollIntoView({ block: 'nearest' }) // returns a promise in recent browsers: keep the braces
  }, [level])

  function setActive(index: number) {
    if (index !== active) setLevels([...levels.slice(0, -1), { ...level, active: index }])
  }

  function finish(item?: number) {
    const named = allItems(root.options).filter(({ name }) => name).map((i) => [i.name, values[i.id]])
    answer({ item, values: Object.fromEntries(named) })
  }

  function back() {
    if (levels.length > 1) setLevels(levels.slice(0, -1))
    else finish()
  }

  function change(item: MenuItem, value: Value) {
    if (value === values[item.id]) return
    setValues({ ...values, [item.id]: value })
    post('menuEvent', { id, item: item.id, value })
  }

  function adjust(item: MenuItem, step: number) {
    if (item.type === 'slider') {
      const next = (values[item.id] as number) + step * item.step!
      change(item, Math.min(item.max!, Math.max(item.min!, Math.round(next * 1e6) / 1e6))) // no 0.30000000000000004
    } else {
      const choices = item.choices!
      const index = choices.findIndex(({ value }) => value === values[item.id])
      change(item, choices[(index + step + choices.length) % choices.length].value)
    }
  }

  function use(item: MenuItem) {
    if (!selectable(item)) return
    if (item.type === 'submenu') setLevels([...levels, openLevel({ title: item.label, ...item, options: item.options! })])
    else if (item.type === 'checkbox') change(item, !values[item.id])
    else if (item.type === 'carousel') adjust(item, 1)
    else if (item.type === 'button' && item.stays) post('menuEvent', { id, item: item.id })
    else if (item.type === 'button') finish(item.id)
  }

  useEffect(() => {
    function onKeyDown(event: KeyboardEvent) {
      const { key } = event
      if (key === 'Escape' || key === 'Backspace') back()
      else if (!current) return
      else if (key === 'ArrowDown' || key === 'ArrowUp') {
        const step = key === 'ArrowDown' ? 1 : -1
        let next = active
        do next = (next + step + options.length) % options.length
        while (!selectable(options[next]))
        setActive(next)
      } else if (key === 'ArrowLeft' || key === 'ArrowRight') {
        if (isAdjustable(current)) adjust(current, key === 'ArrowRight' ? 1 : -1)
        else if (key === 'ArrowRight' && current.type === 'submenu') use(current)
      } else if (key === 'Enter') {
        if (!event.repeat) use(current)
      } else return
      event.preventDefault()
    }
    window.addEventListener('keydown', onKeyDown)
    return () => window.removeEventListener('keydown', onKeyDown)
  })

  return (
    <>
      <header>
        {levels.length > 1 ? (
          <button className="tile back" aria-label="Retour" onClick={back}><ChevronLeft /></button>
        ) : level.icon && (
          <span className="tile solid"><Suspense><Icon name={level.icon} /></Suspense></span>
        )}
        <div>
          <h1>{level.title}</h1>
          {level.description && <p>{level.description}</p>}
        </div>
      </header>
      <ul className="choices" role="menu" aria-label={level.title} key={levels.map((l) => l.title).join('/')}>
        {options.map((item, i) => item.type === 'separator' ? (
          <li key={item.id} className="separator" role="separator">{item.label}</li>
        ) : (
          <li
            key={item.id}
            ref={i === active ? activeRow : undefined}
            className={i === active ? 'choice active' : 'choice'}
            role={item.type === 'checkbox' ? 'menuitemcheckbox' : 'menuitem'}
            aria-checked={item.type === 'checkbox' ? values[item.id] === true : undefined}
            aria-disabled={item.disabled}
            onMouseMove={() => { if (selectable(item)) setActive(i) }}
            onClick={() => use(item)}
          >
            {item.icon && <span className="tile"><Suspense><Icon name={item.icon} /></Suspense></span>}
            <span className="label">
              {item.label}
              {item.description && <small>{item.description}</small>}
            </span>
            {item.right && <span className="right">{item.right}</span>}
            <Control item={item} value={values[item.id]} onAdjust={(step) => adjust(item, step)} onChange={(value) => change(item, value)} />
          </li>
        ))}
      </ul>
      <div className="keys">
        <span><kbd>↑</kbd><kbd>↓</kbd>Naviguer</span>
        {isAdjustable(current)
          ? <span><kbd>←</kbd><kbd>→</kbd>Changer</span>
          : <span><kbd>↵</kbd>{current?.type === 'checkbox' ? 'Cocher' : current?.type === 'submenu' ? 'Ouvrir' : 'Choisir'}</span>}
        <span><kbd>Échap</kbd>{levels.length > 1 ? 'Retour' : 'Fermer'}</span>
      </div>
    </>
  )
}

type ControlProps = { item: MenuItem; value: Value; onAdjust: (step: number) => void; onChange: (value: Value) => void }

/** What sits on the right of a row. */
function Control({ item, value, onAdjust, onChange }: ControlProps) {
  if (item.type === 'submenu') return <ChevronRight className="chevron" />
  if (item.type === 'checkbox') return <span className="box">{value && <Check />}</span>
  if (item.type === 'carousel') {
    return (
      // The arrows handle their own clicks; anywhere else on the row goes to the next choice
      <span className="carousel">
        <button tabIndex={-1} disabled={item.disabled} aria-label="Précédent" onClick={(e) => { e.stopPropagation(); onAdjust(-1) }}><ChevronLeft /></button>
        <span>{item.choices!.find((choice) => choice.value === value)?.label}</span>
        <button tabIndex={-1} disabled={item.disabled} aria-label="Suivant" onClick={(e) => { e.stopPropagation(); onAdjust(1) }}><ChevronRight /></button>
      </span>
    )
  }
  if (item.type === 'slider') {
    return (
      <span className="slider">
        <input
          type="range"
          tabIndex={-1}
          aria-label={item.label}
          disabled={item.disabled}
          min={item.min}
          max={item.max}
          step={item.step}
          value={value as number}
          onChange={(event) => onChange(Number(event.target.value))}
        />
        <output>{(value as number).toLocaleString('fr-FR')}{item.unit && ` ${item.unit}`}</output>
      </span>
    )
  }
  return null
}
