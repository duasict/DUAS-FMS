import { useState } from 'react';
import controls from '../core/controls.module.css';
import { InfoBubble } from '../core/InfoBubble';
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
        <div className={styles.heading}>
          <h2 id="theme">Theme</h2>
          <InfoBubble about="theme">Device matches the light or dark setting of this device.</InfoBubble>
        </div>
        <div role="radiogroup" aria-labelledby="theme" className={styles.choices}>
          {themes.map(({ value, label }) => (
            <label key={value} className={`${controls.control} ${styles.choice}`}>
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
      </Panel>
    </Page>
  );
}
