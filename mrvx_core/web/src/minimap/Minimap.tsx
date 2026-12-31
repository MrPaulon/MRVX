// Map which turns with the camera. Data sent by client/hud.lua.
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

  return <div className="minimap"><canvas ref={canvas} role="img" aria-label="Minicarte" /></div>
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
  const width = Math.round(canvas.clientWidth * devicePixelRatio), height = Math.round(canvas.clientHeight * devicePixelRatio)
  if (canvas.width !== width || canvas.height !== height) {
    canvas.width = width
    canvas.height = height
  }
  const context = canvas.getContext('2d')!
  const playerX = width / 2, playerY = height * 0.64 // more room ahead than behind
  const scale = height / 2 / map.range
  const view = radians(map.view)
  const unit = height / 80

  context.setTransform(1, 0, 0, 1, 0, 0)
  context.clearRect(0, 0, width, height)
  context.lineCap = context.lineJoin = 'round'

  context.imageSmoothingQuality = 'high'

  // In pixels of the map, north up
  const x = map.x * SCALE_X + ORIGIN_X, y = ORIGIN_Y - map.y * SCALE_Y
  context.translate(playerX, playerY)
  context.rotate(view)
  context.scale(scale / SCALE_X, scale / SCALE_Y)
  context.translate(-x, -y)
  const reach = (Math.hypot(playerX, playerY) / scale) * SCALE_X // to the furthest corner
  const inside = (index: number) => Math.max(0, Math.min(TILES - 1, Math.floor(index / TILE)))
  for (let column = inside(x - reach); column <= inside(x + reach); column++) {
    for (let row = inside(y - reach); row <= inside(y + reach); row++) {
      const image = tile(column, row, onLoad)
      if (image) context.drawImage(image, column * TILE, row * TILE, TILE + 0.5, TILE + 0.5) // no seam between tiles
    }
  }
  // Dims the ground, so that the route and the blips stand out
  context.save()
  context.setTransform(1, 0, 0, 1, 0, 0)
  context.globalCompositeOperation = 'multiply'
  context.fillStyle = '#9294a6'
  context.fillRect(0, 0, width, height)
  context.restore()

  if (route.length > 2) {
    context.beginPath()
    context.moveTo(x, y)
    for (let i = 0; i < route.length; i += 2) context.lineTo(route[i] * SCALE_X + ORIGIN_X, ORIGIN_Y - route[i + 1] * SCALE_Y)
    for (const [color, width] of [['rgba(12, 10, 26, 0.85)', 4.6], ['#9b8cff', 2.6]] as const) {
      context.strokeStyle = color
      context.lineWidth = (width * unit * SCALE_X) / scale
      context.stroke()
    }
  }

  // In pixels, upright
  context.setTransform(1, 0, 0, 1, 0, 0)
  function place(dx: number, dy: number, stays: boolean) {
    const x = (dx * Math.cos(view) + dy * Math.sin(view)) * scale
    const y = -(dy * Math.cos(view) - dx * Math.sin(view)) * scale
    const margin = 6 * unit
    // How far along the line from the player the frame is: under 1, the point is outside
    const edge = Math.min((playerX - margin) / Math.abs(x), ((y < 0 ? playerY : height - playerY) - margin) / Math.abs(y))
    if (edge < 1 && !stays) return
    const ratio = Math.min(1, edge)
    return [playerX + x * ratio, playerY + y * ratio] as const
  }
  for (const blip of blips) {
    const at = place(blip.x - map.x, blip.y - map.y, blip.far)
    if (!at) continue
    context.beginPath()
    context.arc(...at, 2.3 * unit, 0, Math.PI * 2)
    context.fillStyle = blip.color
    context.fill()
    context.strokeStyle = 'rgba(10, 10, 16, 0.9)'
    context.lineWidth = unit
    context.stroke()
  }

  const north = place(0, 1e5, true)!
  context.beginPath()
  context.arc(...north, 4.2 * unit, 0, Math.PI * 2)
  context.fillStyle = 'rgba(14, 14, 21, 0.9)'
  context.fill()
  context.fillStyle = '#fff'
  context.font = `700 ${5.2 * unit}px Inter, sans-serif`
  context.textAlign = 'center'
  context.textBaseline = 'middle'
  context.fillText('N', north[0], north[1] + 0.4 * unit)

  context.translate(playerX, playerY)
  context.beginPath()
  context.arc(0, 0, 8.5 * unit, 0, Math.PI * 2)
  context.fillStyle = 'rgba(155, 140, 255, 0.24)'
  context.fill()
  context.rotate(-radians(map.facing) + view)
  context.beginPath()
  context.moveTo(0, -4.8 * unit)
  context.lineTo(3.7 * unit, 4 * unit)
  context.lineTo(0, 2 * unit)
  context.lineTo(-3.7 * unit, 4 * unit)
  context.closePath()
  context.fillStyle = '#fff'
  context.strokeStyle = 'rgba(10, 10, 16, 0.9)'
  context.lineWidth = 1.4 * unit
  context.stroke()
  context.fill()
}
