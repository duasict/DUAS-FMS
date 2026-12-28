import { useId } from 'react';
import styles from './Choices.module.css';
import controls from './controls.module.css';

interface ChoicesProps<T extends string> {
  label: string;
  /** For a choice that already has its name in a heading, or needs none. */
  hideLabel?: boolean;
  items: { value: T; label: string; color?: string }[];
  value: T;
  onChange: (value: T) => void;
}

/** A few choices side by side, of which one is on. */
export function Choices<T extends string>({ label, hideLabel, items, value, onChange }: ChoicesProps<T>) {
  const name = useId();
  const choices = (
    <div role="radiogroup" aria-label={label} className={styles.choices}>
      {items.map((item) => (
        <label key={item.value} className={`${controls.control} ${styles.choice}`}>
          <input
            type="radio"
            name={name}
            checked={value === item.value}
            onChange={() => onChange(item.value)}
          />
          {item.color && <span className={styles.dot} style={{ background: item.color }} />}
          {item.label}
        </label>
      ))}
    </div>
  );
  if (hideLabel) return choices;
  return (
    <div className={styles.field}>
      <span className={styles.label}>{label}</span>
      {choices}
    </div>
  );
}
