// Round map which turns with the camera. Data sent by client/hud.lua.
import { useEffect, useRef, useState } from 'react'
import type { MapPoints, MapState, NuiMessage } from '../nui'

// Tiles made by tools/minimap.py, and where the game's coordinates are on them
const TILE = 512
const TILES = 16
const SCALE_X = 0.65935, ORIGIN_X = 3756.4, SCALE_Y = 0.65867, ORIGIN_Y = 5523.3
const radians = (degrees: number) => (degrees * Math.PI) / 180

const tiles = new Map<string, HTMLImageElement>()
function tile(x: number, y: number, onLoad: () => void) {
  const id = `${x}-${y}`
  let image = tiles.get(id)
  if (!image) {
    image = new Image()
    image.src = `./map/${id}.webp`
    tiles.set(id, image)
  }
  if (image.complete) return image.naturalWidth ? image : undefined
  image.addEventListener('load', onLoad, { once: true })
}

export function Minimap() {
  const [map, setMap] = useState<MapState>()
  const [points, setPoints] = useState<MapPoints>({ blips: [], route: [] })

  useEffect(() => {
    function onMessage({ data }: MessageEvent<NuiMessage>) {
      if (data.type === 'map') setMap(data.map)
      else if (data.type === 'mapPoints') setPoints(data.points)
    }
    window.addEventListener('message', onMessage)
    return () => window.removeEventListener('message', onMessage)
  }, [])

  return map ? <MapCanvas map={map} points={points} /> : null
}

function MapCanvas({ map, points }: { map: MapState; points: MapPoints }) {
  const canvas = useRef<HTMLCanvasElement>(null)
  const [loaded, setLoaded] = useState(0)
  const shown = useRef(map) // follows `map` smoothly, the game sends it ten times a second
  const time = useRef(0)

  useEffect(() => {
    let frame = requestAnimationFrame(function step(now) {
      const settled = follow(shown.current, map, Math.min(100, now - time.current))
      time.current = now
      draw(canvas.current!, shown.current, points, () => setLoaded((count) => count + 1))
      if (!settled) frame = requestAnimationFrame(step)
    })
    return () => cancelAnimationFrame(frame)
  }, [map, points, loaded])

  return <canvas ref={canvas} className="minimap" role="img" aria-label="Minicarte" />
}

/** Moves `current` towards `target`. */
function follow(current: MapState, target: MapState, elapsed: number) {
  const ratio = Math.hypot(target.x - current.x, target.y - current.y) > 150 ? 1 : 1 - Math.exp(-elapsed / 90)
  let left = 0
  for (const key of ['x', 'y', 'range', 'view', 'facing'] as const) {
    let gap = target[key] - current[key]
    if (key === 'view' || key === 'facing') gap = ((gap % 360) + 540) % 360 - 180 // the short way round
    current[key] += gap * ratio
    left = Math.max(left, Math.abs(gap))
  }
  return left < 0.05
}

function draw(canvas: HTMLCanvasElement, map: MapState, { blips, route }: MapPoints, onLoad: () => void) {
  const size = Math.round(canvas.clientWidth * devicePixelRatio)
  if (canvas.width !== size) canvas.width = canvas.height = size
  const context = canvas.getContext('2d')!
  const middle = size / 2
  const playerY = size * 0.62 // more room ahead than behind
  const scale = middle / map.range
  const view = radians(map.view)
  const unit = size / 100

  context.setTransform(1, 0, 0, 1, 0, 0)
  context.clearRect(0, 0, size, size)
  context.lineCap = context.lineJoin = 'round'

  context.imageSmoothingQuality = 'high'

  // In pixels of the map, north up
  const x = map.x * SCALE_X + ORIGIN_X, y = ORIGIN_Y - map.y * SCALE_Y
  context.translate(middle, playerY)
  context.rotate(view)
  context.scale(scale / SCALE_X, scale / SCALE_Y)
  context.translate(-x, -y)
  const reach = map.range * 1.3 * SCALE_X
  const inside = (index: number) => Math.max(0, Math.min(TILES - 1, Math.floor(index / TILE)))
  for (let column = inside(x - reach); column <= inside(x + reach); column++) {
    for (let row = inside(y - reach); row <= inside(y + reach); row++) {
      const image = tile(column, row, onLoad)
      if (image) context.drawImage(image, column * TILE, row * TILE, TILE + 0.5, TILE + 0.5) // no seam between tiles
    }
  }
  if (route.length > 2) {
    context.beginPath()
    context.moveTo(x, y)
    for (let i = 0; i < route.length; i += 2) context.lineTo(route[i] * SCALE_X + ORIGIN_X, ORIGIN_Y - route[i + 1] * SCALE_Y)
    for (const [color, width] of [['#1a1630', 5], ['#8f7cff', 3.2]] as const) {
      context.strokeStyle = color
      context.lineWidth = (width * unit * SCALE_X) / scale
      context.stroke()
    }
  }

  // In pixels, upright
  context.setTransform(1, 0, 0, 1, 0, 0)
  function place(dx: number, dy: number, stays: boolean) {
    let atX = middle + (dx * Math.cos(view) + dy * Math.sin(view)) * scale
    let atY = playerY - (dy * Math.cos(view) - dx * Math.sin(view)) * scale
    const distance = Math.hypot(atX - middle, atY - middle), edge = middle - 5 * unit
    if (distance > edge) {
      if (!stays) return
      atX = middle + ((atX - middle) * edge) / distance
      atY = middle + ((atY - middle) * edge) / distance
    }
    return [atX, atY] as const
  }
  for (const blip of blips) {
    const at = place(blip.x - map.x, blip.y - map.y, blip.far)
    if (!at) continue
    context.beginPath()
    context.arc(...at, 2.7 * unit, 0, Math.PI * 2)
    context.fillStyle = blip.color
    context.fill()
    context.strokeStyle = 'rgba(10, 10, 16, 0.9)'
    context.lineWidth = unit
    context.stroke()
  }

  const north = place(0, 1e5, true)!
  context.fillStyle = '#fff'
  context.font = `700 ${7 * unit}px Inter, sans-serif`
  context.textAlign = 'center'
  context.textBaseline = 'middle'
  context.fillText('N', ...north)

  context.translate(middle, playerY)
  context.rotate(-radians(map.facing) + view)
  context.beginPath()
  context.moveTo(0, -5.5 * unit)
  context.lineTo(4.2 * unit, 4.5 * unit)
  context.lineTo(0, 2.2 * unit)
  context.lineTo(-4.2 * unit, 4.5 * unit)
  context.closePath()
  context.fillStyle = '#fff'
  context.strokeStyle = 'rgba(10, 10, 16, 0.9)'
  context.lineWidth = 1.4 * unit
  context.stroke()
  context.fill()
}
