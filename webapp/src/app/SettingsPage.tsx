import { useState } from 'react';
import { Page, Panel } from '../core/Page';
import { applyTheme, savedTheme, type Theme } from '../core/theme';
import styles from './SettingsPage.module.css';

const themes: { value: Theme; label: string }[] = [
  { value: 'system', label: 'Device' },
  { value: 'light', label: 'Light' },
  { value: 'dark', label: 'Dark' },
];

export function SettingsPage() {
  const [theme, setTheme] = useState(savedTheme);
  const choose = (value: Theme) => {
    applyTheme(value);
    setTheme(value);
  };

  return (
    <Page title="Settings">
      <Panel>
        <fieldset className={styles.field}>
          <legend className={styles.legend}>Theme</legend>
          <div className={styles.choices}>
            {themes.map(({ value, label }) => (
              <label key={value} className={styles.choice}>
                <input
                  type="radio"
                  name="theme"
                  checked={theme === value}
                  onChange={() => choose(value)}
                />
                {label}
              </label>
            ))}
          </div>
        </fieldset>
      </Panel>
    </Page>
  );
}
