import { House, Settings } from 'lucide-react';
import { HashRouter, NavLink, Navigate, Route, Routes, useLocation } from 'react-router';
import controls from '../core/controls.module.css';
import styles from './App.module.css';
import { HomePage } from './HomePage';
import { modules } from './modules';
import { ModuleView } from './ModuleView';
import { SettingsPage } from './SettingsPage';

export function App() {
  // The page is kept after the # in the address, which works on any static host.
  return (
    <HashRouter>
      <Shell />
    </HashRouter>
  );
}

const links = [{ path: '/', name: 'Home', icon: House }, ...modules];

function Shell() {
  const { pathname } = useLocation();
  return (
    <div className={styles.shell}>
      <header className={styles.bar}>
        <span className={styles.brand}>
          <img src="./icon.png" alt="" width={32} height={32} />
          DUAS FMS
        </span>
        <NavLink to="/settings" className={`${controls.control} ${styles.settings}`} aria-label="Settings">
          <Settings aria-hidden size={20} />
        </NavLink>
      </header>
      <nav className={styles.nav} aria-label="Main">
        {links.map(({ path, name, icon: Icon }) => (
          <NavLink key={path} to={path} end={path === '/'} className={`${controls.control} ${styles.link}`}>
            <Icon aria-hidden size={20} />
            {name}
          </NavLink>
        ))}
      </nav>
      <main className={styles.main}>
        <div key={pathname} className={styles.content}>
          <Routes>
            <Route path="/" element={<HomePage />} />
            {modules.map(({ path, name, load }) => (
              <Route key={path} path={path} element={<ModuleView name={name} load={load} />} />
            ))}
            <Route path="/settings" element={<SettingsPage />} />
            <Route path="*" element={<Navigate to="/" replace />} />
          </Routes>
        </div>
      </main>
    </div>
  );
}
