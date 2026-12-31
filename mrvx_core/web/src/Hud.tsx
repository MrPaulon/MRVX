// Progress bar and key hint of client/ui.lua, at the bottom of the screen. They never take the mouse.
import { useEffect, useState, type CSSProperties } from 'react'
import type { Hint, NuiMessage, Progress } from './nui'

export function Hud() {
  const [progress, setProgress] = useState<Progress & { id: number }>()
  const [hint, setHint] = useState<Hint>()

  useEffect(() => {
    function onMessage({ data }: MessageEvent<NuiMessage>) {
      if (data.type === 'progress') setProgress(data.progress && { ...data.progress, id: Date.now() })
      else if (data.type === 'hint') setHint(data.hint)
    }
    window.addEventListener('message', onMessage)
    return () => window.removeEventListener('message', onMessage)
  }, [])

  return (
    <div className="hud" role="status">
      {hint && (
        <div className="hint-box">
          {hint.key && <kbd>{hint.key}</kbd>}
          {hint.label}
        </div>
      )}
      {progress && (
        <div className="progress" key={progress.id} style={{ '--duration': `${progress.duration}ms` } as CSSProperties}>
          <p>
            <strong>{progress.label}</strong>
            {progress.canCancel && <span>{progress.cancelKey && <kbd>{progress.cancelKey}</kbd>}Annuler</span>}
          </p>
          <div className="track"><div /></div>
        </div>
      )}
    </div>
  )
}
