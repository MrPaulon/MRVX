import { Search } from 'lucide-react'
import { useState, type ReactNode } from 'react'

export function SearchInput({ value, onChange, label }: { value: string; onChange: (v: string) => void; label: string }) {
  return (
    <div className="search">
      <Search />
      <input className="input" value={value} placeholder={label} aria-label={label} onChange={(e) => onChange(e.target.value)} />
    </div>
  )
}

type PillsProps<T> = { label: string; options: { value: T; label: string }[]; value: T; onChange: (value: T) => void }

/** Single choice. Not a <select>: its popup is unreliable in the game's browser. */
export function Pills<T extends string | number | boolean>({ label, options, value, onChange }: PillsProps<T>) {
  return (
    <div className="pills" role="group" aria-label={label}>
      {options.map((option) => (
        <button
          key={String(option.value)}
          type="button"
          className="pill"
          aria-pressed={option.value === value}
          onClick={() => onChange(option.value)}
        >
          {option.label}
        </button>
      ))}
    </div>
  )
}

/** Asks for a second click; leaving the button cancels. */
export function ConfirmButton({ children, confirm, onConfirm }: { children: ReactNode; confirm: string; onConfirm: () => void }) {
  const [asking, setAsking] = useState(false)
  return (
    <button
      type="button"
      className={`button danger ${asking ? 'asking' : ''}`}
      onBlur={() => setAsking(false)}
      onMouseLeave={() => setAsking(false)}
      onClick={() => {
        if (asking) onConfirm()
        setAsking(!asking)
      }}
    >
      {asking ? confirm : children}
    </button>
  )
}

export function SaveBar({ message, onDiscard, onSave }: { message: string; onDiscard: () => void; onSave: () => void }) {
  return (
    <div className="save-bar">
      <span>{message}</span>
      <button type="button" className="button" onClick={onDiscard}>Annuler</button>
      <button type="button" className="button primary" onClick={onSave}>Enregistrer</button>
    </div>
  )
}

/** Sends '' as is, so the server refuses an empty field instead of reading 0. */
export const toNumber = (text: string) => (text.trim() === '' ? ('' as unknown as number) : Number(text))
