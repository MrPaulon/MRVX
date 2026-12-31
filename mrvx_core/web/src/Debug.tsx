// Test panel for `pnpm dev`: plays the game's part. Add a line to `scenarios` for each new UI.
import { useEffect, useState } from 'react'
import { createRoot } from 'react-dom/client'
import { answer } from './debugServer'
import { DebugPrompt, type PromptScene } from './DebugPrompt'
import type { Character, DialogData, Notification, NuiMessage, PlayerState, SkinData } from './nui'
import { tabs } from './skin/tabs'
import './debug.css'

const send = (message: NuiMessage) => window.postMessage(message)
const notify = (notification: Partial<Notification>) =>
  send({ type: 'notify', notification: { type: 'info', message: 'Message', duration: 5000, ...notification } })

const people: Character[] = [
  { id: 1, firstName: 'Élodie', lastName: 'Marchand', birthdate: '1990-02-28', cash: 1240, bank: 58300, job: { label: 'Police', gradeLabel: 'Officier' }, playedAgo: 20 },
  { id: 2, firstName: 'Marc', lastName: 'Leroy', birthdate: '1985-11-03', cash: 80, bank: 5130, playedAgo: 4320 },
  { id: 3, firstName: 'Maximilien-Alexandre', lastName: 'De La Rochefoucauld-Montmorency', birthdate: '1972-07-14', cash: 1250000, bank: 98400300, job: { label: 'Mécanicien', gradeLabel: 'Patron' }, faction: { label: 'Ballas', gradeLabel: 'Lieutenant' } },
]
const characters = (count: number, max = 3, message?: string) =>
  send({
    type: 'characters',
    list: Array.from({ length: count }, (_, i) => ({ ...people[i % people.length], id: i + 1 })),
    max,
    message,
  })

let drive = 0
/** `speed` in m/s: drives back and forth. No map without it. */
function showHud(player: PlayerState, speed?: number) {
  clearInterval(drive)
  send({ type: 'close' })
  send({ type: 'player', player })
  if (speed === undefined) return send({ type: 'map' })
  send({ type: 'mapPoints', points: {
    blips: [{ x: 230, y: -790, color: '#6fb7ff', far: false }, { x: 120, y: -1010, color: '#ffd479', far: false }, { x: 1200, y: 400, color: '#ff6b6b', far: true }],
    route: [215, -880, 160, -830, 118, -812, 90, -900, 60, -985],
  } })
  let time = 0
  const move = () => {
    const turn = Math.sin(time / 4) * 40
    send({ type: 'map', map: { x: 195 + Math.sin(time / 10) * speed * 10, y: -934, view: 20 + turn, facing: 20 + turn * 1.4, range: speed ? 240 : 120 } })
    time += 0.1
  }
  move()
  if (speed) drive = window.setInterval(move, 100)
}

/** The loading screen in a frame, with the messages of the game. Closes itself. */
function showLoading() {
  const frame = document.createElement('iframe')
  frame.src = '/loading/index.html'
  frame.style.cssText = 'position: fixed; inset: 0; z-index: 9999; width: 100%; height: 100%; border: 0'
  document.body.append(frame)
  let step = 0
  const timer = setInterval(() => {
    const tell = (message: object) => frame.contentWindow?.postMessage(message, '*')
    if (step === 5) tell({ eventName: 'startInitFunction', type: 'INIT_BEFORE_MAP_LOADED' })
    if (step === 25) tell({ eventName: 'performMapLoadFunction', idx: 1 })
    if (step === 55) tell({ eventName: 'startInitFunction', type: 'INIT_AFTER_MAP_LOADED' })
    if (step === 80) tell({ eventName: 'startInitFunction', type: 'INIT_SESSION' })
    if (step <= 95) tell({ eventName: 'loadProgress', loadFraction: step / 100 })
    if (step === 110) tell({ eventName: 'mrvx:done' })
    if (++step > 119) {
      clearInterval(timer)
      frame.remove()
    }
  }, 80)
}

let dialogId = 0
let itemId = 0
/** Fills in what client/ui.lua would. */
const items = (list: Record<string, any>[]): object[] => list.map((item) => ({
  id: ++itemId,
  type: item.options ? 'submenu' : 'button',
  ...item,
  ...(item.options && { options: items(item.options) }),
}))
function openDialog(dialog: Record<string, any>) {
  send({ type: 'close' })
  send({ type: 'dialog', dialog: { id: ++dialogId, ...dialog, ...(dialog.kind === 'menu' && { options: items(dialog.options) }) } as DialogData })
}
let progressTimer = 0
function startProgress(label: string, duration: number, canCancel = false) {
  send({ type: 'close' })
  clearTimeout(progressTimer)
  send({ type: 'progress', progress: { label, duration, canCancel, cancelKey: 'X' } })
  progressTimer = window.setTimeout(() => send({ type: 'progress' }), duration)
}

/** Stand-in for client/skin.lua: made-up limits, and textures that depend on the garment. */
function openSkin(required: boolean, sex: 'm' | 'f') {
  const skin: SkinData = { required, sex, values: {}, limits: {}, palettes: { hair: [], makeup: [] } }
  const add = (key: string, min: number, max: number, value: number) => { skin.limits[key] = { min, max }; skin.values[key] = value }
  for (const { key, ends, texture, opacity, colors } of tabs.flatMap((tab) => tab.fields)) {
    const canBeNone = /^(overlay|prop)/.test(key)
    if (key.startsWith('feature')) add(key, -100, 100, 0)
    else add(key, canBeNone ? -1 : 0, ends ? 100 : texture ? 240 : 23, key === 'mother' ? 21 : ends ? 50 : canBeNone ? -1 : 0)
    if (texture) add(`${key}_texture`, 0, 5, 0)
    if (opacity) add(`${key}_opacity`, 0, 100, 100)
    for (const color of colors ?? []) add(color.key, 0, 63, 0)
  }
  skin.palettes.hair = Array.from({ length: 64 }, (_, i) => `hsl(${20 + i / 2}, ${20 + (i % 16) * 3}%, ${8 + i}%)`)
  skin.palettes.makeup = Array.from({ length: 64 }, (_, i) => `hsl(${(330 + i * 3) % 360}, 65%, ${25 + (i % 16) * 3}%)`)
  send({ type: 'close' })
  send({ type: 'skin', skin })
}
const skinLimits = (values: Record<string, number>) => Object.fromEntries(
  Object.entries(values).filter(([key]) => /^(component|prop)\d+$/.test(key)).map(([key, value]) => [`${key}_texture`, { min: 0, max: Math.max(0, value % 8) }]),
)

const scenarios: Record<string, Record<string, () => void>> = {
  Chargement: {
    'Voir (10 s)': showLoading,
  },
  Personnages: {
    'Aucun': () => characters(0),
    '2 sur 3': () => characters(2),
    'Complet': () => characters(3),
    'Liste longue': () => characters(12, 12),
    'Avec message': () => characters(2, 3, 'Ce personnage est déjà en jeu.'),
    'Erreur': () => send({ type: 'error', message: 'Date de naissance invalide (18 ans minimum).' }),
    'Fermer': () => send({ type: 'close' }),
  },
  Dashboard: {
    // Default access of each rank, see access.* in server/settings.lua
    'God': () => send({ type: 'dashboard', permissions: ['players', 'kick', 'characters', 'jobs', 'factions', 'settings', 'staff'] }),
    'Admin': () => send({ type: 'dashboard', permissions: ['players', 'kick', 'characters', 'jobs', 'factions'] }),
    'Modérateur': () => send({ type: 'dashboard', permissions: ['players', 'kick'] }),
    'Support': () => send({ type: 'dashboard', permissions: ['players'] }),
  },
  Apparence: {
    'Nouveau (H)': () => openSkin(true, 'm'),
    'Modifier (F)': () => openSkin(false, 'f'),
    'Fermer': () => send({ type: 'skin' }),
  },
  HUD: {
    'À pied': () => showHud({}),
    'Rappel': () => showHud({ health: 100, money: { cash: 1240, bank: 58300 } }, 0),
    'Blessé': () => showHud({ health: 22, stamina: 60 }),
    'Fusillade': () => showHud({ health: 68, armour: 45, ammo: { clip: 12, reserve: 84 } }),
    'Paiement': () => showHud({ money: { cash: 1190, bank: 58300, change: { account: 'cash', amount: -50 } } }),
    'Salaire': () => showHud({ money: { cash: 1240, bank: 58620, change: { account: 'bank', amount: 320 } } }),
    'Véhicule': () => showHud({ speed: 98, unit: 'km/h' }, 27),
    'Sous l’eau': () => showHud({ stamina: 80, oxygen: 35 }),
    'Tout': () => showHud({
      health: 68, armour: 45, stamina: 60, oxygen: 90, ammo: { clip: 12, reserve: 84 },
      money: { cash: 1250000, bank: 98400300, change: { account: 'bank', amount: 320 } }, speed: 128, unit: 'km/h',
    }, 27),
    'Masqué': () => { clearInterval(drive); send({ type: 'player' }); send({ type: 'map' }) },
  },
  Notifications: {
    'Succès': () => notify({ type: 'success', title: 'Véhicule rangé', message: 'Sultan RS, garage de Legion Square' }),
    'Erreur': () => notify({ type: 'error', title: 'Paiement refusé', message: 'Il te manque 2 400 $' }),
    'Avertissement': () => notify({ type: 'warning', title: 'Moteur endommagé', message: 'Répare-le avant de repartir' }),
    'Info': () => notify({ title: 'Nouveau contrat', message: 'Passe voir le tableau du magasin' }),
    'Sans titre': () => notify({ message: 'Nouveau contrat au tableau' }),
    'Texte long': () => notify({ title: 'Texte long', message: 'Un message bien trop long pour tenir sur une ligne. '.repeat(4) }),
    'Rafale de 8': () => { for (let i = 1; i <= 8; i++) notify({ title: `Notification ${i}` }) },
  },
  'Bibliothèque UI': {
    'Menu': () => openDialog({
      kind: 'menu', title: 'Épicerie', icon: 'store', description: 'Ouvert 24h/24', options: [
        { label: 'Bouteille d’eau', description: 'Rend 30 % de soif', right: '5 $', icon: 'glass-water' },
        { label: 'Sandwich', description: 'Rend 40 % de faim', right: '12 $', icon: 'sandwich' },
        { label: 'Téléphone', description: 'Rupture de stock', icon: 'smartphone', disabled: true },
        { label: 'Parler au vendeur', icon: 'message-circle' },
      ],
    }),
    'Menu long': () => openDialog({
      kind: 'menu', title: 'Garage', options: Array.from({ length: 20 }, (_, i) => ({ label: `Véhicule ${i + 1}`, right: i % 3 ? 'Rentré' : 'Sorti', icon: 'car' })),
    }),
    'Menu complet': () => openDialog({
      kind: 'menu', title: 'Personnalisation', description: 'Sultan RS', icon: 'car', options: [
        { label: 'Couleur', type: 'carousel', name: 'color', icon: 'palette', default: 'black', choices: [
          { value: 'black', label: 'Noir' }, { value: 'red', label: 'Rouge' }, { value: 'blue', label: 'Bleu électrique nacré' },
        ] },
        { label: 'Néons', type: 'checkbox', name: 'neon', icon: 'lightbulb', default: true },
        { label: 'Teinte', description: 'Vitres arrière', type: 'slider', name: 'tint', icon: 'blend', min: 0, max: 100, step: 5, default: 35, unit: '%' },
        { label: 'Mécanique', type: 'separator' },
        { label: 'Moteur', description: 'Niveau, turbo', icon: 'cog', right: '3', options: [
          { label: 'Niveau', type: 'slider', name: 'engine', min: 0, max: 4, step: 1, default: 2 },
          { label: 'Turbo', type: 'checkbox', name: 'turbo', default: false },
          { label: 'Essayer', stays: true },
          { label: 'Freins', options: [{ label: 'Course' }] },
        ] },
        { label: 'Valider', icon: 'check', right: '2 400 $' },
        { label: 'Suspension', type: 'checkbox', default: false, disabled: true, icon: 'arrow-down-up' },
      ],
    }),
    'Menu simple': () => openDialog({
      kind: 'menu', title: 'Vestiaire', options: [{ label: 'Tenue civile' }, { label: 'Tenue de service' }, { label: 'Un libellé bien trop long pour tenir sur une seule ligne du menu', right: 'Équipée' }],
    }),
    'Formulaire': () => openDialog({
      kind: 'form', title: 'Virement', description: 'Depuis ton compte bancaire', submit: 'Envoyer', fields: [
        { name: 'iban', label: 'Compte du destinataire', required: true, placeholder: 'LS-000000' },
        { name: 'amount', label: 'Montant', type: 'number', required: true, min: 1, max: 100000 },
        { name: 'kind', label: 'Type', type: 'choice', options: [{ value: 'gift', label: 'Cadeau' }, { value: 'bill', label: 'Facture' }] },
        { name: 'account', label: 'Entreprise', type: 'select', required: true, placeholder: 'Choisir une entreprise', options: [
          'Los Santos Customs', 'Maze Bank', 'Pillbox Hospital', 'Burger Shot', 'Vanilla Unicorn', 'Bahama Mamas', 'Weazel News', 'Premium Deluxe', 'LSPD', 'Downtown Cab',
        ].map((company, i) => ({ value: i + 1, label: company })) },
        { name: 'receipt', label: 'Recevoir un reçu', type: 'checkbox', default: true },
      ],
    }),
    'Confirmation': () => openDialog({ kind: 'confirm', title: 'Acheter la Sultan RS ?', message: '24 000 $ seront prélevés sur ton compte.' }),
    'Danger': () => openDialog({
      kind: 'confirm', title: 'Vendre la maison ?', message: 'Tout ce qui se trouve à l’intérieur sera perdu.', confirm: 'Vendre', danger: true,
    }),
    'Progression': () => startProgress('Réparation du moteur', 5000),
    'Annulable': () => startProgress('Crochetage de la serrure', 8000, true),
    'Touche': () => { send({ type: 'close' }); send({ type: 'hint', hint: { key: 'E', label: 'Ranger le véhicule' } }) },
    'Fermer': () => { send({ type: 'dialog' }); send({ type: 'progress' }); send({ type: 'hint' }) },
  },
}

const prompts: Record<string, PromptScene | undefined> = {
  'Simple': { options: [{ label: 'Ouvrir la porte', icon: 'door-open' }] },
  '3 options': {
    options: [
      { label: 'Prendre le pistolet', icon: 'hand' },
      { label: 'Inspecter', description: 'Numéro de série, munitions et accessoires', icon: 'search' },
      { label: 'Saisir le pistolet', icon: 'shield', hold: 1500 },
    ],
  },
  'Maintenir': { options: [{ label: 'Forcer le coffre', icon: 'lock-open', hold: 3000 }] },
  'Manette': { options: [{ label: 'Parler au vendeur', icon: 'message-circle' }], pad: true },
  'Texte long': {
    options: [{ label: 'Un libellé bien trop long pour tenir dans la page du prompt', description: 'Une description trop longue elle aussi. '.repeat(4), hold: 1000 }],
  },
  'Fermer': undefined,
}

function Debug() {
  const [open, setOpen] = useState(true)
  const [daylight, setDaylight] = useState(false)
  const [prompt, setPrompt] = useState('Fermer')
  const [calls, setCalls] = useState<string[]>([])

  useEffect(() => {
    function onPost(event: Event) {
      const { name, data, resolve } = (event as CustomEvent).detail
      setCalls((current) => [`${name} ${JSON.stringify(data)}`, ...current].slice(0, 5))
      resolve(name === 'request' ? answer(data) : name === 'skinSet' ? { limits: skinLimits(data.values) } : {})
      if (name === 'delete') characters(1)
      if (name === 'skinSave' || name === 'skinCancel') send({ type: 'skin' })
      // The server accepts everything here; use "Erreur" to see a refusal.
      if (name === 'dialogResult') send({ type: 'dialog' })
      if (name === 'select' || name === 'create') send({ type: 'close' })
    }
    window.addEventListener('nui-post', onPost)
    characters(2)
    return () => window.removeEventListener('nui-post', onPost)
  }, [])

  useEffect(() => {
    document.body.dataset.scene = daylight ? 'day' : 'night'
  }, [daylight])

  return (
    <>
    {prompts[prompt] && <DebugPrompt key={prompt} {...prompts[prompt]} />}
    <aside className="debug">
      <button className="debug-toggle" aria-expanded={open} onClick={() => setOpen(!open)}>
        Debug {open ? '−' : '+'}
      </button>
      {open && (
        <>
          {Object.entries(scenarios).map(([group, actions]) => (
            <div key={group}>
              <h2>{group}</h2>
              <div className="debug-actions">
                {Object.entries(actions).map(([label, run]) => <button key={label} onClick={run}>{label}</button>)}
              </div>
            </div>
          ))}
          <div>
            <h2>Prompts 3D (E et molette)</h2>
            <div className="debug-actions">
              {Object.keys(prompts).map((name) => (
                <button key={name} onClick={() => { send({ type: 'close' }); setPrompt(name) }}>{name}</button>
              ))}
            </div>
          </div>
          <label>
            <input type="checkbox" checked={daylight} onChange={() => setDaylight(!daylight)} /> Décor de jour
          </label>
          <div>
            <h2>Envoyé au jeu</h2>
            {calls.length > 0 ? calls.map((call, i) => <code key={i} title={call}>{call}</code>) : <code>rien</code>}
          </div>
        </>
      )}
    </aside>
    </>
  )
}

const root = document.createElement('div')
document.body.append(root)
createRoot(root).render(<Debug />)
