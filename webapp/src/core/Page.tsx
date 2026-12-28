import type { ButtonHTMLAttributes, ReactNode } from 'react';
import controls from './controls.module.css';
import styles from './Page.module.css';

export function Page({ title, children }: { title: string; children: ReactNode }) {
  return (
    <div className={`${styles.page} ${styles.entering}`}>
      <h1 className={styles.title}>{title}</h1>
      {children}
    </div>
  );
}

export function Panel({ children }: { children: ReactNode }) {
  return <section className={styles.panel}>{children}</section>;
}

export function Button(props: ButtonHTMLAttributes<HTMLButtonElement>) {
  return <button type="button" {...props} className={`${controls.control} ${styles.button}`} />;
}
