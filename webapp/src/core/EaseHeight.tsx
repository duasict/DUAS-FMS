import { useEffect, useRef, useState, type ReactNode } from 'react';
import styles from './EaseHeight.module.css';

/** Glides to the height of what it holds. A new `part` fades in. */
export function EaseHeight({ part, children }: { part?: string; children: ReactNode }) {
  const outer = useRef<HTMLDivElement>(null);
  const inner = useRef<HTMLDivElement>(null);
  // The first part comes in with its page, so it does not fade by itself.
  const [first] = useState(part);
  const [changed, setChanged] = useState(false);
  if (part !== first && !changed) setChanged(true);

  useEffect(() => {
    if (!inner.current || typeof ResizeObserver === 'undefined') return;
    const watcher = new ResizeObserver(() => {
      if (outer.current && inner.current) {
        outer.current.style.height = `${inner.current.offsetHeight}px`;
      }
    });
    watcher.observe(inner.current);
    return () => watcher.disconnect();
  }, []);

  return (
    <div ref={outer} className={styles.outer}>
      <div ref={inner} className={styles.inner}>
        <div key={part} className={changed ? styles.part : undefined}>
          {children}
        </div>
      </div>
    </div>
  );
}
