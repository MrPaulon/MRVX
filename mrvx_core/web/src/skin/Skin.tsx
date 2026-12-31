// Appearance editor, opened by client/skin.lua. The character itself is the preview.
import { ChevronLeft, ChevronRight, RotateCcw, RotateCw } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'
import { post, type NuiMessage, type SkinData } from '../nui'
import { Select } from '../Select'
import { parents, tabs, type Field, type View } from './tabs'
import './skin.css'

export function Skin() {
  const [skin, setSkin] = useState<SkinData>()

  useEffect(() => {
    function onMessage({ data }: MessageEvent<NuiMessage>) {
      if (data.type === 'skin') setSkin(data.skin)
    }
    window.addEventListener('message', onMessage)
    return () => window.removeEventListener('message', onMessage)
  }, [])

  return skin ? <Editor {...skin} /> : null
}

const turn = (degrees: number) => post('skinMove', { turn: degrees, zoom: 0 })

function Editor({ required, sex, values: initial, limits: initialLimits, palettes }: SkinData) {
  const [values, setValues] = useState(initial)
  const [limits, setLimits] = useState(initialLimits)
  const [tab, setTab] = useState(tabs[0])
  const [leaving, setLeaving] = useState(false) // asked once before losing changes
  const view = useRef<View>('head')

  function look(next: View) {
    if (next === view.current) return // the player may have zoomed
    view.current = next
    post('skinView', { view: next })
  }

  async function change(field: Field, changed: Record<string, number>) {
    setLeaving(false)
    setValues((current) => ({ ...current, ...changed }))
    look(field.view ?? tab.view)
    const { limits: next } = (await post('skinSet', { values: changed })) as { limits?: SkinData['limits'] }
    if (next) setLimits((current) => ({ ...current, ...next }))
  }

  function cancel() {
    if (required) return
    const dirty = Object.keys(values).some((key) => values[key] !== initial[key])
    if (dirty && !leaving) setLeaving(true)
    else post('skinCancel')
  }

  useEffect(() => {
    function onKeyDown(event: KeyboardEvent) {
      if (event.key === 'Escape') cancel()
    }
    window.addEventListener('keydown', onKeyDown)
    return () => window.removeEventListener('keydown', onKeyDown)
  })

  return (
    <div className="skin">
      <div
        className="skin-scene"
        onPointerDown={(event) => event.currentTarget.setPointerCapture(event.pointerId)}
        onPointerMove={(event) => { if (event.buttons & 1 && event.movementX) turn(event.movementX * 0.5) }}
        onWheel={(event) => post('skinMove', { turn: 0, zoom: Math.sign(event.deltaY) * 0.1 })}
      />
      <p className="skin-help">
        <button aria-label="Tourner à gauche" onClick={() => turn(-45)}><RotateCcw /></button>
        Glisse pour tourner, molette pour zoomer
        <button aria-label="Tourner à droite" onClick={() => turn(45)}><RotateCw /></button>
      </p>

      <section className="panel" role="dialog" aria-label="Apparence">
        <nav aria-label="Catégories">
          {tabs.map((item) => (
            <button key={item.label} aria-pressed={item === tab} onClick={() => { setTab(item); look(item.view) }}>
              <item.icon />
              {item.label}
            </button>
          ))}
        </nav>
        <div className="skin-content">
          <header><h1>{tab.label}</h1></header>
          <div className="skin-fields" key={tab.label}>
            {tab.fields.filter((field) => !field.sex || field.sex === sex).map((field) => (
              <FieldCard key={field.key} field={field} values={values} limits={limits} palettes={palettes} onChange={(changed) => change(field, changed)} />
            ))}
          </div>
          <footer>
            {!required && <button className={`button ${leaving ? 'danger' : ''}`} onClick={cancel}>{leaving ? 'Tout perdre ?' : 'Annuler'}</button>}
            <button className="button primary" onClick={() => post('skinSave')}>Enregistrer</button>
          </footer>
        </div>
      </section>
    </div>
  )
}

type CardProps = Pick<SkinData, 'values' | 'limits' | 'palettes'> & { field: Field; onChange: (changed: Record<string, number>) => void }

function FieldCard({ field, values, limits, palettes, onChange }: CardProps) {
  const { key, label, ends } = field
  const value = values[key]
  const texture = `${key}_texture`
  const opacity = `${key}_opacity`

  if (field.parents) {
    return (
      <div className="skin-field">
        <span className="skin-label">{label}</span>
        <Select label={label} options={parents[field.parents]} value={value} onChange={(next) => onChange({ [key]: Number(next) })} />
      </div>
    )
  }
  return (
    <div className="skin-field">
      <Range
        label={label}
        value={value}
        {...limits[key]}
        ends={ends}
        // Another garment has other textures
        onChange={(next) => onChange({ [key]: next, ...(field.texture && { [texture]: 0 }) })}
      />
      {value >= 0 && (
        <>
          {field.texture && limits[texture].max > 0 && (
            <Range label="Variante" value={values[texture]} {...limits[texture]} onChange={(next) => onChange({ [texture]: next })} />
          )}
          {field.opacity && (
            <Range label="Intensité" value={values[opacity]} {...limits[opacity]} unit=" %" onChange={(next) => onChange({ [opacity]: next })} />
          )}
          {field.colors?.map((color) => (
            <div key={color.key} className="swatches" role="group" aria-label={`${label}, ${color.label}`}>
              <span className="skin-label">{color.label}</span>
              {palettes[color.palette].map((rgb, i) => (
                <button
                  key={i}
                  aria-label={`${color.label} ${i + 1}`}
                  aria-pressed={values[color.key] === i}
                  style={{ background: rgb }}
                  onClick={() => onChange({ [color.key]: i })}
                />
              ))}
            </div>
          ))}
        </>
      )}
    </div>
  )
}

type RangeProps = {
  label: string
  value: number
  min: number
  max: number
  ends?: [string, string]
  unit?: string
  onChange: (value: number) => void
}

function Range({ label, value, min, max, ends, unit, onChange }: RangeProps) {
  const slider = <input type="range" aria-label={label} value={value} min={min} max={max} onChange={(e) => onChange(Number(e.target.value))} />
  if (ends) {
    return (
      <div>
        <div className="skin-label">{label}</div>
        {slider}
        <div className="skin-ends"><span>{ends[0]}</span><span>{ends[1]}</span></div>
      </div>
    )
  }
  if (unit) {
    return (
      <div>
        <div className="skin-label">{label}<output>{value}{unit}</output></div>
        {slider}
      </div>
    )
  }
  // One by one, back to the start after the last
  const count = max - min + 1
  const step = (by: number) => onChange(min + ((value - min + by + count) % count))
  return (
    <div>
      <div className="skin-label">{label}<output>{value < 0 ? 'Aucun' : `${value} / ${max}`}</output></div>
      <div className="skin-steps">
        <button aria-label={`${label} : précédent`} disabled={count < 2} onClick={() => step(-1)}><ChevronLeft /></button>
        {slider}
        <button aria-label={`${label} : suivant`} disabled={count < 2} onClick={() => step(1)}><ChevronRight /></button>
      </div>
    </div>
  )
}
