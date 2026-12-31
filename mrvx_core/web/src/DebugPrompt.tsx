// Plays client/prompts.lua for the test panel: the real prompt page, with E and the mouse wheel.
import { useEffect, useRef, useState } from 'react'
import type { PromptState } from './nui'

export type PromptScene = Pick<PromptState, 'options'> & { pad?: boolean }

export function DebugPrompt({ options, pad }: PromptScene) {
  const frame = useRef<HTMLIFrameElement>(null)
  const [index, setIndex] = useState(0)
  const [holding, setHolding] = useState(false)

  function send() {
    frame.current?.contentWindow?.postMessage({ options, index, key: pad ? undefined : 'E', holding } satisfies PromptState)
  }

  useEffect(() => {
    send()
    const timer = setInterval(send, 250) // like the game, so a page still loading catches up
    return () => clearInterval(timer)
  })

  useEffect(() => {
    if (!holding) return
    const timer = setTimeout(() => setHolding(false), options[index].hold ?? 0)
    return () => clearTimeout(timer)
  }, [holding])

  useEffect(() => {
    function onKey(event: KeyboardEvent) {
      if (event.key.toLowerCase() === 'e' && !event.repeat) setHolding(event.type === 'keydown')
    }
    function onWheel({ deltaY }: WheelEvent) {
      setHolding(false)
      setIndex((current) => Math.min(options.length - 1, Math.max(0, current + Math.sign(deltaY))))
    }
    window.addEventListener('keydown', onKey)
    window.addEventListener('keyup', onKey)
    window.addEventListener('wheel', onWheel)
    return () => {
      window.removeEventListener('keydown', onKey)
      window.removeEventListener('keyup', onKey)
      window.removeEventListener('wheel', onWheel)
    }
  }, [])

  return <iframe ref={frame} className="debug-prompt" title="Prompt 3D" src="#prompt" />
}
