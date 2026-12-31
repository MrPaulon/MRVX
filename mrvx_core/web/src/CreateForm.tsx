import type { FormEvent } from 'react'
import { Pills } from './dashboard/ui'

type Props = {
  sex: string
  onSexChange: (sex: string) => void // the scene shows the change at once
  onSubmit: (data: object) => void
  onCancel?: () => void
}

const sexes = [{ value: 'm', label: 'Homme' }, { value: 'f', label: 'Femme' }]

export function CreateForm({ sex, onSexChange, onSubmit, onCancel }: Props) {
  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const data = Object.fromEntries(new FormData(event.currentTarget)) as Record<string, string>
    onSubmit({ ...data, sex, birthdate: data.birthdate.split('/').reverse().join('-') })
  }

  return (
    <form className="dock" onSubmit={submit}>
      <label>
        Prénom
        <input name="firstName" required minLength={2} maxLength={32} placeholder="Élodie" autoComplete="off" autoFocus />
      </label>
      <label>
        Nom
        <input name="lastName" required minLength={2} maxLength={32} placeholder="Marchand" autoComplete="off" />
      </label>
      {/* Not type="date": the game's browser may show it in US order. */}
      <label>
        Naissance
        <input
          name="birthdate"
          required
          placeholder="JJ/MM/AAAA"
          pattern="\d{2}/\d{2}/\d{4}"
          title="JJ/MM/AAAA"
          maxLength={10}
          autoComplete="off"
        />
      </label>
      <Pills label="Sexe" options={sexes} value={sex} onChange={onSexChange} />
      {onCancel && <button type="button" className="button" onClick={onCancel}>Annuler</button>}
      <button className="button primary">Créer</button>
    </form>
  )
}
