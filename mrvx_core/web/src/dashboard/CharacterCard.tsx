import { useState } from 'react'
import { notify, request } from '../nui'
import type { AccountCharacter, Organization } from './types'
import { ConfirmButton, Pills, toNumber } from './ui'

type Props = {
  character: AccountCharacter
  jobs: Organization[]
  factions: Organization[]
  canEdit: boolean
  onChange: () => void
}

const accounts = [{ value: 'cash', label: 'Liquide' }, { value: 'bank', label: 'Banque' }]
const money = (amount: number) => `${amount.toLocaleString('fr-FR')} $`

export function CharacterCard({ character, jobs, factions, canEdit, onChange }: Props) {
  const { id } = character
  const birthdate = character.birthdate.split('-').reverse().join('/')
  const [identity, setIdentity] = useState({ firstName: character.firstName, lastName: character.lastName, birthdate })
  const [account, setAccount] = useState('cash')
  const [amount, setAmount] = useState('')

  const identityChanged =
    identity.firstName !== character.firstName || identity.lastName !== character.lastName || identity.birthdate !== birthdate

  async function act(action: string, done: string, data = {}) {
    if (!(await request(`characters.${action}`, { id, ...data }))) return
    notify('success', done)
    onChange()
  }

  function changeMoney(sign: number) {
    const value = toNumber(amount)
    act('money', 'Solde modifié', { account, amount: Number.isInteger(value) && value > 0 ? sign * value : '' })
  }

  const field = (key: keyof typeof identity, label: string) => (
    <label>
      {label}
      <input className="input" value={identity[key]} onChange={(e) => setIdentity({ ...identity, [key]: e.target.value })} />
    </label>
  )

  return (
    <div className="card">
      <div className="card-header">
        <h4>{character.firstName} {character.lastName}</h4>
        {character.active && <span className="badge">En jeu</span>}
        <span className="balance">Liquide <b>{money(character.cash)}</b></span>
        <span className="balance">Banque <b>{money(character.bank)}</b></span>
      </div>

      {canEdit && (
        <>
          <div className="grid">
            {field('firstName', 'Prénom')}
            {field('lastName', 'Nom')}
            {field('birthdate', 'Naissance')}
          </div>
          {identityChanged && (
            <div className="actions">
              <button
                className="button primary"
                onClick={() =>
                  act('identity', 'Identité modifiée', {
                    ...identity,
                    birthdate: identity.birthdate.split('/').reverse().join('-'),
                  })}
              >
                Enregistrer l'identité
              </button>
            </div>
          )}

          <h5>Argent</h5>
          <div className="actions">
            <Pills label="Compte" options={accounts} value={account} onChange={setAccount} />
            <input
              className="input amount"
              type="number"
              min={1}
              placeholder="Montant"
              aria-label="Montant"
              value={amount}
              onChange={(e) => setAmount(e.target.value)}
            />
            <button className="button" onClick={() => changeMoney(1)}>Ajouter</button>
            <button className="button" onClick={() => changeMoney(-1)}>Retirer</button>
          </div>

          <Membership
            title="Métier"
            none="Sans emploi"
            options={jobs}
            current={{ name: character.job, grade: character.grade }}
            onApply={(data) => act('job', 'Métier modifié', data)}
          />
          <Membership
            title="Faction"
            none="Aucune"
            options={factions}
            current={{ name: character.faction, grade: character.factionGrade }}
            onApply={(data) => act('faction', 'Faction modifiée', data)}
          />
          <div className="actions end">
            <ConfirmButton confirm="Supprimer définitivement" onConfirm={() => act('delete', 'Personnage supprimé')}>
              Supprimer
            </ConfirmButton>
          </div>
        </>
      )}
    </div>
  )
}

type MembershipProps = {
  title: string
  none: string
  options: Organization[]
  current: { name: string; grade: number }
  onApply: (data: { name: string; grade: number }) => void
}

function Membership({ title, none, options, current, onApply }: MembershipProps) {
  const [{ name, grade }, setChoice] = useState(current)
  const grades = options.find((option) => option.name === name)?.grades ?? []

  function pick(next: string) {
    // Back to the current grade for the current one, otherwise start at the lowest.
    setChoice(next === current.name
      ? current
      : { name: next, grade: options.find((option) => option.name === next)?.grades[0].id ?? 0 })
  }

  return (
    <div className="membership">
      <h5>{title}</h5>
      <Pills
        label={title}
        options={[{ value: '', label: none }, ...options.map((option) => ({ value: option.name, label: option.label }))]}
        value={name}
        onChange={pick}
      />
      {grades.length > 0 && (
        <div className="grade-choice">
          <span>Grade</span>
          <Pills
            label={`Grade, ${title.toLowerCase()}`}
            options={grades.map((g) => ({ value: g.id!, label: g.label }))}
            value={grade}
            onChange={(id) => setChoice({ name, grade: id })}
          />
        </div>
      )}
      {(name !== current.name || grade !== current.grade) && (
        <div className="actions">
          <button className="button primary" onClick={() => onApply({ name, grade })}>Appliquer</button>
        </div>
      )}
    </div>
  )
}
