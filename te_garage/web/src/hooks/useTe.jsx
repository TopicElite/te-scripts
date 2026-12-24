import { useCallback, useEffect, useRef, useState } from "react";

/**
 * Entrance after the TE UI pattern (ch. 06): the element renders with
 * `te-enter`, two frames later `te-enter--in` is added.
 *
 * Through state instead of classList: React sets className on every render
 * and would remove a class added by hand. Without the two frames the browser
 * merges both states and shows no transition.
 */
export function useEntered() {
  const [entered, setEntered] = useState(false);
  useEffect(() => {
    let inner = 0;
    const outer = requestAnimationFrame(() => {
      inner = requestAnimationFrame(() => setEntered(true));
    });
    return () => {
      cancelAnimationFrame(outer);
      cancelAnimationFrame(inner);
    };
  }, []);
  return entered;
}

/**
 * Short feedback in the panel. The exit runs 140 ms before the toast
 * disappears. All timers hang on unmount, so a closed panel fires nothing
 * afterwards.
 */
export function useToast() {
  const [toast, setToast] = useState(null);
  const timers = useRef([]);

  const clear = () => {
    timers.current.forEach(clearTimeout);
    timers.current = [];
  };
  useEffect(() => clear, []);

  const show = useCallback((message, kind = "info") => {
    clear();
    setToast({ id: Date.now(), message, kind, leaving: false });
    timers.current.push(
      setTimeout(() => setToast((t) => t && { ...t, leaving: true }), 3200),
    );
    timers.current.push(setTimeout(() => setToast(null), 3200 + 140));
  }, []);

  return [toast, show];
}

/**
 * Mesh surface (te-mesh.js) on a React element. TEMesh.mount only searches
 * below the root, so the parent node is passed; surfaces already mounted
 * are skipped by it.
 */
export function MeshField({ density = 1, className, children }) {
  const ref = useRef(null);
  useEffect(() => {
    const el = ref.current;
    if (el?.parentElement) window.TEMesh?.mount(el.parentElement);
    // Tear down on collapse: canvas, observer and listeners go with it.
    return () => window.TEMesh?.unmount(el);
  }, []);
  return (
    <div
      ref={ref}
      className={className}
      data-te-mesh=""
      data-mesh-density={density}
    >
      {children}
    </div>
  );
}
