import type { ButtonHTMLAttributes, ReactNode } from 'react';
import styles from './Page.module.css';

export function Page({ title, children }: { title: string; children: ReactNode }) {
  return (
    <div className={styles.page}>
      <h1 className={styles.title}>{title}</h1>
      {children}
    </div>
  );
}

export function Panel({ children }: { children: ReactNode }) {
  return <section className={styles.panel}>{children}</section>;
}

export function Button(props: ButtonHTMLAttributes<HTMLButtonElement>) {
  return <button type="button" {...props} className={styles.button} />;
}
