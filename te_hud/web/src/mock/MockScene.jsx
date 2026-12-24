import { useHud } from '../store/hud'
import { useG } from '../store/layout'

/**
 * Fixed scene behind the HUD, browser only: skyline, road and a placeholder
 * for the game's minimap. This lets you check readability over a light
 * (?scene=day) and a dark picture without starting the game.
 */
const SKYLINE = [
  [0, 7, 90], [7, 5, 150], [12, 8, 110], [20, 4, 190], [24, 7, 130], [31, 6, 80], [37, 5, 60],
  [58, 6, 70], [64, 5, 120], [69, 8, 170], [77, 5, 100], [82, 7, 140], [89, 4, 90], [93, 7, 160],
]

function Minimap() {
  const shape = useG('mapShape')
  const mode = useG('mapMode')
  const inVehicle = !!useHud('veh')
  if (mode === 'off' || (mode === 'vehicle' && !inVehicle)) return null
  return (
    <div className="mock-scene__map" data-shape={shape}>
      Minimap
    </div>
  )
}

export default function MockScene() {
  return (
    <div className="mock-scene" aria-hidden="true">
      {SKYLINE.map(([left, width, height]) => (
        <i key={left} style={{ left: left + '%', width: width + '%', height: (height / 720) * 100 + 'vh' }} />
      ))}
      <div className="mock-scene__road" />
      <div className="mock-scene__lane" />
    </div>
  )
}
