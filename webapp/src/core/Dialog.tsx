import { X } from 'lucide-react';
import { useEffect, useId, useRef, useState, type PointerEvent, type ReactNode } from 'react';
import controls from './controls.module.css';
import styles from './Dialog.module.css';

interface DialogProps {
  open: boolean;
  title: string;
  onClose: () => void;
  children: ReactNode;
}

/** What a dialog is about. It is kept while the dialog fades out. */
export function useDialog<T>() {
  const [state, setState] = useState<{ open: boolean; about?: T; turn: number }>({ open: false, turn: 0 });
  return {
    ...state,
    show: (about: T) => setState(({ turn }) => ({ open: true, about, turn: turn + 1 })),
    close: () => setState((before) => ({ ...before, open: false })),
  };
}

/**
 * A window over the dimmed page. Esc, the × or a press outside closes it, and
 * dragging its title moves it.
 */
export function Dialog({ open, title, onClose, children }: DialogProps) {
  const dialog = useRef<HTMLDialogElement>(null);
  const titleId = useId();

  useEffect(() => {
    const element = dialog.current;
    if (!element || element.open === open) return;
    if (open) {
      element.style.removeProperty('--fms-dialog-x');
      element.style.removeProperty('--fms-dialog-y');
      element.showModal();
    } else {
      element.close();
    }
  }, [open]);

  const drag = (event: PointerEvent<HTMLHeadingElement>) => {
    const element = dialog.current;
    if (!element || event.button !== 0) return;
    const handle = event.currentTarget;
    const box = element.getBoundingClientRect();
    const moved = (name: string) => parseFloat(element.style.getPropertyValue(name)) || 0;
    const from = { x: moved('--fms-dialog-x'), y: moved('--fms-dialog-y') };
    const within = (value: number, start: number, end: number, room: number) =>
      Math.min(Math.max(value, -start), Math.max(room - end, -start));
    const move = (to: globalThis.PointerEvent) => {
      const x = within(to.clientX - event.clientX, box.left, box.right, window.innerWidth);
      const y = within(to.clientY - event.clientY, box.top, box.bottom, window.innerHeight);
      element.style.setProperty('--fms-dialog-x', `${from.x + x}px`);
      element.style.setProperty('--fms-dialog-y', `${from.y + y}px`);
    };
    handle.setPointerCapture(event.pointerId);
    handle.addEventListener('pointermove', move);
    handle.addEventListener('lostpointercapture', () => handle.removeEventListener('pointermove', move), {
      once: true,
    });
  };

  return (
    <dialog
      ref={dialog}
      className={styles.dialog}
      aria-labelledby={titleId}
      onClose={onClose}
      onPointerDown={(event) => {
        if (event.target === event.currentTarget) onClose();
      }}
    >
      <div className={styles.bar}>
        <h2 id={titleId} className={styles.title} onPointerDown={drag}>
          {title}
        </h2>
        <button
          type="button"
          className={`${controls.control} ${styles.close}`}
          aria-label="Close"
          onClick={onClose}
        >
          <X aria-hidden size={20} />
        </button>
      </div>
      <div className={styles.body}>{children}</div>
    </dialog>
  );
}
