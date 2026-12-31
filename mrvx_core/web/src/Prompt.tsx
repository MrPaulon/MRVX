// The page client/prompts.lua paints in the world, alone at index.html#prompt.
import { useEffect, useState } from 'react'
import { createRoot } from 'react-dom/client'
import Icon from './Icon'
import type { PromptState } from './nui'
import './style.css'
import './prompt.css'

function Prompt() {
  const [state, setState] = useState<PromptState>()

  useEffect(() => {
    const onMessage = ({ data }: MessageEvent<PromptState>) => data.options && setState(data)
    window.addEventListener('message', onMessage)
    return () => window.removeEventListener('message', onMessage)
  }, [])

  if (!state) return null
  const { options, index, key, holding } = state
  const current = options[index]

  return (
    <div className="prompt">
      {options.map((option, i) => {
        const distance = Math.abs(i - index)
        return (
          <span
            key={i}
            className={distance === 0 ? 'prompt-tile current' : 'prompt-tile'}
            style={{ '--offset': i - index, opacity: distance > 1 ? 0 : 1 } as React.CSSProperties}
          >
            <Icon name={option.icon} />
          </span>
        )
      })}
      <svg className="prompt-hold" viewBox="0 0 68 68">
        {/* From the top centre, clockwise */}
        <path
          pathLength={1}
          d="M34 2H47A19 19 0 0 1 66 21V47A19 19 0 0 1 47 66H21A19 19 0 0 1 2 47V21A19 19 0 0 1 21 2Z"
          style={holding && current.hold ? { strokeDashoffset: 0, transition: `stroke-dashoffset ${current.hold}ms linear` } : undefined}
        />
      </svg>
      <div className="prompt-text" key={`${index} ${current.label}`}>
        <p>
          <strong>{current.label}</strong>
          {current.hold && <span>Maintenir</span>}
          {key ? <kbd>{key}</kbd> : <DpadRight />}
        </p>
        {current.description && <small>{current.description}</small>}
      </div>
    </div>
  )
}

const DpadRight = () => (
  <svg className="prompt-pad" viewBox="0 0 24 24">
    <path d="M9 2h6v7h7v6h-7v7H9v-7H2V9h7z" />
    <path className="pressed" d="M15 9h7v6h-7z" />
  </svg>
)

createRoot(document.getElementById('root')!).render(<Prompt />)
