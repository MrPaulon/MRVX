import { createRoot } from 'react-dom/client'
import { App } from './App'
import { Dashboard } from './dashboard/Dashboard'
import { Notifications } from './Notifications'
import './style.css'

createRoot(document.getElementById('root')!).render(
  <>
    <App />
    <Dashboard />
    <Notifications />
  </>,
)

// `pnpm dev` only: the build drops this import.
if (import.meta.env.DEV) import('./Debug')
