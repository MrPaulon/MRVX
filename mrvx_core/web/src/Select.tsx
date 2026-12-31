// Drop-down list. Not a <select>: its popup is unreliable in the game's browser.
import { Check, ChevronDown } from 'lucide-react'
import { useEffect, useRef, useState, type CSSProperties, type KeyboardEvent } from 'react'

type Value = string | number
type Props = {
  label: string
  options: { value: Value; label: string }[]
  value?: Value
  placeholder?: string
  required?: boolean
  autoFocus?: boolean
  onChange: (value: Value) => void
}

export function Select({ label, options, value, placeholder = 'Choisir…', required, autoFocus, onChange }: Props) {
  const [position, setPosition] = useState<CSSProperties>() // set while open
  const [active, setActive] = useState(0)
  const button = useRef<HTMLButtonElement>(null)
  const activeRow = useRef<HTMLLIElement>(null)
  const selected = options.findIndex((option) => option.value === value)

  useEffect(() => {
    activeRow.current?.scrollIntoView({ block: 'nearest' })
  }, [active, position])

  useEffect(() => {
    if (!position) return
    // The list is placed on the screen, not in the form: it would stay behind if the form scrolled
    const onScroll = (event: Event) => { if ((event.target as Element).contains(button.current)) setPosition(undefined) }
    window.addEventListener('scroll', onScroll, true)
    return () => window.removeEventListener('scroll', onScroll, true)
  }, [position])

  function open() {
    const { left, width, top, bottom } = button.current!.getBoundingClientRect()
    const below = innerHeight - bottom
    const upwards = below < innerHeight * 0.3 && top > below
    setPosition({ left, width, ...(upwards ? { bottom: innerHeight - top + 6 } : { top: bottom + 6 }) })
    setActive(Math.max(0, selected))
  }

  function choose(index: number) {
    onChange(options[index].value)
    setPosition(undefined)
  }

  function onKeyDown(event: KeyboardEvent) {
    const step = { ArrowDown: 1, ArrowUp: -1 }[event.key]
    if (!position) {
      if (!step) return // Enter and Space click the button
      open()
    } else if (step) setActive((active + step + options.length) % options.length)
    else if (event.key === 'Enter' || event.key === ' ') choose(active)
    else if (event.key === 'Escape') setPosition(undefined)
    else return
    event.preventDefault()
    event.stopPropagation() // Escape must not close the form too
  }

  return (
    <div className="select">
      {/* Under the button: gives "required" the browser's own message */}
      <input tabIndex={-1} aria-hidden required={required} value={selected < 0 ? '' : 'x'} onChange={() => {}} />
      <button
        ref={button}
        type="button"
        className="input"
        role="combobox"
        aria-label={label}
        aria-expanded={position !== undefined}
        autoFocus={autoFocus}
        onClick={() => (position ? setPosition(undefined) : open())}
        onBlur={() => setPosition(undefined)}
        onKeyDown={onKeyDown}
      >
        <span className={selected < 0 ? 'placeholder' : undefined}>{options[selected]?.label ?? placeholder}</span>
        <ChevronDown />
      </button>
      {position && (
        // Keeps the focus on the button, whose blur closes the list
        <ul role="listbox" aria-label={label} style={position} onMouseDown={(event) => event.preventDefault()}>
          {options.map((option, i) => (
            <li
              key={option.value}
              ref={i === active ? activeRow : undefined}
              role="option"
              aria-selected={i === selected}
              className={i === active ? 'active' : undefined}
              onMouseMove={() => setActive(i)}
              onClick={() => choose(i)}
            >
              {option.label}
              {i === selected && <Check />}
            </li>
          ))}
        </ul>
      )}
    </div>
  )
}
