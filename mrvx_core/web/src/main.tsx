import { createRoot } from 'react-dom/client'
import { App } from './App'
import { Dashboard } from './dashboard/Dashboard'
import { Dialog } from './Dialog'
import { Hud } from './Hud'
import { Notifications } from './Notifications'
import { PlayerHud } from './PlayerHud'
import { Skin } from './skin/Skin'
import './style.css'

if (location.hash === '#prompt') {
  // Off-screen page opened by client/prompts.lua. Apart, because it carries every icon.
  import('./Prompt')
} else {
  createRoot(document.getElementById('root')!).render(
    <>
      <App />
      <Dashboard />
      <Skin />
      <Dialog />
      <Hud />
      <PlayerHud><Notifications /></PlayerHud>
    </>,
  )

  // `pnpm dev` only: the build drops this import.
  if (import.meta.env.DEV) import('./Debug')
}
