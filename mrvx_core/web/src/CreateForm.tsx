import type { FormEvent } from 'react'

type Props = {
  onSubmit: (data: object) => void
  onCancel?: () => void
}

export function CreateForm({ onSubmit, onCancel }: Props) {
  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const data = Object.fromEntries(new FormData(event.currentTarget)) as Record<string, string>
    onSubmit({ ...data, birthdate: data.birthdate.split('/').reverse().join('-') })
  }

  return (
    <form onSubmit={submit}>
      <div className="fields">
        <label>
          Prénom
          <input name="firstName" required minLength={2} maxLength={32} autoComplete="off" autoFocus />
        </label>
        <label>
          Nom
          <input name="lastName" required minLength={2} maxLength={32} autoComplete="off" />
        </label>
        {/* Not type="date": the game's browser may show it in US order. */}
        <label>
          Date de naissance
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
        <fieldset>
          <legend>Sexe</legend>
          <label><input type="radio" name="sex" value="m" defaultChecked /><span>Homme</span></label>
          <label><input type="radio" name="sex" value="f" /><span>Femme</span></label>
        </fieldset>
      </div>
      <footer>
        {onCancel && <button type="button" className="button" onClick={onCancel}>Annuler</button>}
        <button className="button primary">Créer et jouer</button>
      </footer>
    </form>
  )
}
