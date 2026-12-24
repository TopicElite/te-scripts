import { useEffect, useRef } from 'react'

/**
 * The system's mesh surface (ch. 04 "The mesh surface").
 *
 * te-mesh.js next to it draws - nothing is rebuilt here. The component only
 * does what the design system asks of a framework: it puts `data-te-mesh`
 * into the markup, registers the area on mount and unregisters it on unmount
 * ("Frameworks that mount and unmount areas (React, Vue) call `unmount` when
 * the element is torn down").
 *
 * WHERE IT BELONGS: on generous areas - key figure areas, record headers,
 * expanded blocks. NOT on dense lists, tables or tile grids; there is no free
 * space there and the mesh would come across as noise. And not on displays
 * without a mouse cursor (HUD, dyno): the system's only continuous motion is
 * allowed BECAUSE it answers the user - without a cursor only decoration
 * would remain.
 *
 * DENSITY: the node count is `area / 16000 x density`, capped to 10 to 54.
 * In the preview all areas end up at around 11-20 nodes; the guide values
 * there apply to the area sizes there. A wider area therefore needs a
 * SMALLER density for the same look, a merged one a larger one (two areas
 * into one: 2x10 -> 1x10).
 *
 * REST: no state of its own, no timer. The resource's panels are unmounted
 * when closed (App.jsx does not render them at all), so the cleanup runs
 * here, and when the last visible area is gone, te-mesh.js ends its
 * requestAnimationFrame loop by itself.
 *
 * REDUCED MOTION is handled by te-mesh.js: then it draws once statically,
 * without loop and without mouse reaction. `still` forces the same.
 */
export function MeshField({ className = '', density = 1, still = false, children }) {
  const ref = useRef(null)

  useEffect(() => {
    const el = ref.current
    if (!el) return undefined

    window.TEMesh.mount(el)
    return () => window.TEMesh.unmount(el)
  }, [density, still])

  return (
    <div
      ref={ref}
      className={className}
      data-te-mesh=""
      data-mesh-density={String(density)}
      {...(still ? { 'data-mesh-static': '' } : null)}
    >
      {children}
    </div>
  )
}
