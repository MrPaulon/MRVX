import { Hand, icons } from 'lucide-react'

/** Any icon of lucide.dev, by the name shown there: "shopping-cart". Heavy: import it lazily outside the prompt page. */
export default function Icon({ name = 'hand' }: { name?: string }) {
  const Found = icons[name.replace(/(^|-)(\w)/g, (_, __, c: string) => c.toUpperCase()) as keyof typeof icons] ?? Hand
  return <Found />
}
