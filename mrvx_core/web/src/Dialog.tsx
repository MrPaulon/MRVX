// Menu, form and confirmation opened by client/ui.lua. One at a time.
import { useEffect, useState, type FormEvent } from 'react'
import { Pills } from './dashboard/ui'
import { Menu } from './Menu'
import { post, type DialogData, type FormField, type NuiMessage } from './nui'
import { Select } from './Select'
import './ui.css'

type Of<K extends DialogData['kind']> = Extract<DialogData, { kind: K }>
type Answer = (result?: unknown) => void

export function Dialog() {
  const [dialog, setDialog] = useState<DialogData>()

  useEffect(() => {
    function onMessage({ data }: MessageEvent<NuiMessage>) {
      if (data.type === 'dialog') setDialog(data.dialog)
    }
    window.addEventListener('message', onMessage)
    return () => window.removeEventListener('message', onMessage)
  }, [])

  useEffect(() => {
    if (!dialog || dialog.kind === 'menu') return // the menu goes back one level first
    function onKeyDown(event: KeyboardEvent) {
      if (event.key === 'Escape') answer()
    }
    window.addEventListener('keydown', onKeyDown)
    return () => window.removeEventListener('keydown', onKeyDown)
  }, [dialog])

  if (!dialog) return null

  // The game closes it, so a script can chain two menus without losing the mouse.
  const answer: Answer = (result) => { post('dialogResult', { id: dialog.id, result }) }

  return (
    <div className={dialog.kind === 'menu' ? 'dialog-screen side' : 'dialog-screen'}>
      <section className="panel" key={dialog.id} role="dialog" aria-label={dialog.title}>
        {dialog.kind !== 'menu' && (
          <header>
            <div>
              <h1>{dialog.title}</h1>
              {dialog.kind === 'form' && dialog.description && <p>{dialog.description}</p>}
            </div>
          </header>
        )}
        {dialog.kind === 'menu' && <Menu {...dialog} answer={answer} />}
        {dialog.kind === 'form' && <Form {...dialog} answer={answer} />}
        {dialog.kind === 'confirm' && <Confirm {...dialog} answer={answer} />}
      </section>
    </div>
  )
}

const initialValue = ({ type, default: value, options }: FormField) =>
  type === 'checkbox' ? value === true
    : type === 'select' ? value // nothing chosen yet without a default
    : type === 'choice' ? (value ?? options![0].value)
    : String(value ?? '')

function Form({ fields, submit, answer }: Of<'form'> & { answer: Answer }) {
  const [values, setValues] = useState(() => Object.fromEntries(fields.map((field) => [field.name, initialValue(field)])))

  function onSubmit(event: FormEvent) {
    event.preventDefault()
    answer(Object.fromEntries(fields.map(({ name, type }) => {
      const value = values[name]
      return [name, type === 'number' ? (value === '' ? undefined : Number(value)) : value]
    })))
  }

  return (
    <form onSubmit={onSubmit}>
      <div className="form-fields">
        {fields.map(({ name, label, type = 'text', required, placeholder, min, max, options }, i) => {
          const value = values[name]
          const set = (next: string | number | boolean) => setValues((current) => ({ ...current, [name]: next }))
          if (type === 'checkbox') {
            return (
              <label key={name} className="check">
                <input type="checkbox" checked={value as boolean} onChange={(e) => set(e.target.checked)} />
                {label}
              </label>
            )
          }
          if (type === 'select') {
            return (
              <div key={name}>
                <span>{label}</span>
                <Select
                  label={label}
                  options={options!}
                  value={value as string | number | undefined}
                  placeholder={placeholder}
                  required={required}
                  autoFocus={i === 0}
                  onChange={set}
                />
              </div>
            )
          }
          if (type === 'choice') {
            return (
              <div key={name}>
                <span>{label}</span>
                <Pills label={label} options={options!} value={value!} onChange={set} />
              </div>
            )
          }
          const limits = type === 'number' ? { min, max, step: 'any' } : { minLength: min, maxLength: max }
          return (
            <label key={name}>
              <span>{label}</span>
              <input
                className="input"
                type={type}
                value={value as string}
                required={required}
                placeholder={placeholder}
                autoComplete="off"
                autoFocus={i === 0}
                onChange={(e) => set(e.target.value)}
                {...limits}
              />
            </label>
          )
        })}
      </div>
      <footer>
        <button type="button" className="button" onClick={() => answer()}>Annuler</button>
        <button className="button primary">{submit ?? 'Valider'}</button>
      </footer>
    </form>
  )
}

function Confirm({ message, confirm, cancel, danger, answer }: Of<'confirm'> & { answer: Answer }) {
  return (
    <>
      {message && <p className="message">{message}</p>}
      <footer>
        {/* Enter must not trigger a dangerous action */}
        <button className="button" autoFocus={danger} onClick={() => answer(false)}>{cancel ?? 'Annuler'}</button>
        <button className={`button ${danger ? 'danger' : 'primary'}`} autoFocus={!danger} onClick={() => answer(true)}>
          {confirm ?? 'Confirmer'}
        </button>
      </footer>
    </>
  )
}
