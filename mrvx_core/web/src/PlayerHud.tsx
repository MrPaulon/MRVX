// Health, money, weapon and speed, sent by client/hud.lua. What is absent does not show.
import { Heart, Shield, Wind, Zap, type LucideIcon } from 'lucide-react'
import { useEffect, useState, type ReactNode } from 'react'
import { Minimap } from './minimap/Minimap'
import type { NuiMessage, PlayerState } from './nui'
import './hud.css'

const money = (amount: number) => `${amount.toLocaleString('fr-FR')} $`

/** `children` go under the top right corner, whatever it shows: the notifications. */
export function PlayerHud({ children }: { children: ReactNode }) {
  const [player, setPlayer] = useState<PlayerState>()

  useEffect(() => {
    function onMessage({ data }: MessageEvent<NuiMessage>) {
      if (data.type === 'player') setPlayer(data.player)
    }
    window.addEventListener('message', onMessage)
    return () => window.removeEventListener('message', onMessage)
  }, [])

  const { ammo, money: balance, speed, unit } = player ?? {}
  return (
    <>
      <div className="vitals">
        <Bar label="Gilet" kind="armour" icon={Shield} value={player?.armour} />
        <Bar label="Santé" kind="health" icon={Heart} value={player?.health} />
        <Bar label="Endurance" kind="stamina" icon={Zap} value={player?.stamina} />
        <Bar label="Oxygène" kind="oxygen" icon={Wind} value={player?.oxygen} />
      </div>

      <div className="top-right">
        {ammo && <div className="ammo">{ammo.clip}<small>{ammo.reserve}</small></div>}
        {balance && (
          <div className="money">
            {(['cash', 'bank'] as const).map((account) => (
              <div key={account}>
                {balance.change?.account === account && (
                  <span key={balance[account]} className={balance.change.amount > 0 ? 'gain' : 'loss'}>
                    {balance.change.amount > 0 && '+'}{money(balance.change.amount)}
                  </span>
                )}
                {money(balance[account])}
                <small>{account === 'cash' ? 'Liquide' : 'Banque'}</small>
              </div>
            ))}
          </div>
        )}
        {children}
      </div>

      <Minimap />
      {speed !== undefined && (
        <div className="speed"><i>{'0'.repeat(Math.max(0, 3 - String(speed).length))}</i>{speed}<small>{unit}</small></div>
      )}
    </>
  )
}

function Bar({ label, kind, icon: Icon, value }: { label: string; kind: string; icon: LucideIcon; value?: number }) {
  if (value === undefined) return null
  return (
    <div className={`vital ${kind} ${value <= 25 ? 'low' : ''}`} role="meter" aria-label={label} aria-valuenow={value} aria-valuemin={0} aria-valuemax={100}>
      <Icon />
      <span><i style={{ transform: `scaleX(${value / 100})` }} /></span>
    </div>
  )
}
