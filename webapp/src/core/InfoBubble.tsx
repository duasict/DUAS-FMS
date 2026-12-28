import { useId, type ReactNode } from 'react';
import controls from './controls.module.css';
import styles from './InfoBubble.module.css';

/** A small (i) that opens an explanation. Esc or a press outside closes it. */
export function InfoBubble({ about, children }: { about: string; children: ReactNode }) {
  const id = useId();
  return (
    <>
      <button
        type="button"
        className={`${controls.control} ${styles.button}`}
        aria-label={`About ${about}`}
        popoverTarget={id}
      >
        i
      </button>
      <div id={id} popover="auto" className={styles.bubble}>
        {children}
      </div>
    </>
  );
}
