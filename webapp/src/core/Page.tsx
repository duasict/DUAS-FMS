import { useId, type ButtonHTMLAttributes, type ReactNode } from 'react';
import controls from './controls.module.css';
import { InfoBubble } from './InfoBubble';
import styles from './Page.module.css';

export function Page({ title, children }: { title: string; children: ReactNode }) {
  return (
    <div className={`${styles.page} ${styles.entering}`}>
      <h1 className={styles.title}>{title}</h1>
      {children}
    </div>
  );
}

export function Panel({ title, info, children }: { title?: string; info?: ReactNode; children: ReactNode }) {
  const id = useId();
  return (
    <section className={styles.panel} aria-labelledby={title && id}>
      {title && (
        <div className={styles.heading}>
          <h2 id={id}>{title}</h2>
          {info && <InfoBubble about={title.toLowerCase()}>{info}</InfoBubble>}
        </div>
      )}
      {children}
    </section>
  );
}

interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  /** The main thing to do here. At most one in each form. */
  primary?: boolean;
}

export function Button({ primary = false, ...props }: ButtonProps) {
  return (
    <button
      type="button"
      {...props}
      className={`${controls.control} ${primary ? controls.primary : ''} ${styles.button}`}
    />
  );
}
