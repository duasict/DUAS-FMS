import { House, Settings, Users } from 'lucide-react';
import type { CSSProperties } from 'react';
import { NavLink, Navigate, Route, Routes, useLocation } from 'react-router';
import { useAccount } from '../core/account';
import { Choices } from '../core/Choices';
import controls from '../core/controls.module.css';
import skeleton from '../core/skeleton.module.css';
import { hadTeam } from '../core/spaces';
import { HomePage } from './HomePage';
import { modules } from './modules';
import { ModuleView } from './ModuleView';
import { OrganizationPage } from './organization/OrganizationPage';
import { SettingsPage } from './settings/SettingsPage';
import styles from './Shell.module.css';

const links = [{ path: '/', name: 'Home', icon: House }, ...modules];
const tools = [
  { path: '/organization', name: 'Organization', icon: Users },
  { path: '/settings', name: 'Settings', icon: Settings },
];

export function Shell() {
  const { pathname } = useLocation();
  const { space, organization, openSpace } = useAccount();
  const color = space.kind === 'organization' ? organization?.primary_color : undefined;
  return (
    <div className={styles.shell} style={color ? ({ '--fms-primary': color } as CSSProperties) : undefined}>
      <div className={styles.side}>
        <header className={styles.bar}>
          <Brand />
          <div className={styles.tools}>
            {tools.map(({ path, name, icon: Icon }) => (
              <NavLink
                key={path}
                to={path}
                className={`${controls.control} ${styles.tool}`}
                aria-label={name}
                title={name}
              >
                <Icon aria-hidden size={20} />
              </NavLink>
            ))}
          </div>
          {organization && (
            <div className={styles.spaces}>
              <Choices
                label="Space"
                hideLabel
                items={[
                  { value: 'organization', label: organization.name },
                  { value: 'personal', label: 'Personal' },
                ]}
                value={space.kind}
                onChange={openSpace}
              />
            </div>
          )}
        </header>
        <nav className={styles.nav} aria-label="Main">
          {links.map(({ path, name, icon: Icon }) => (
            <NavLink key={path} to={path} end={path === '/'} className={`${controls.control} ${styles.link}`}>
              <Icon aria-hidden size={20} />
              {name}
            </NavLink>
          ))}
        </nav>
      </div>
      <main className={styles.main}>
        {/* Everything on a page belongs to one space, so another space starts it afresh. */}
        <div key={`${space.id}${pathname}`} className={styles.content}>
          <Routes>
            <Route path="/" element={<HomePage />} />
            {modules.map(({ path, name, load }) => (
              <Route key={path} path={path} element={<ModuleView name={name} load={load} />} />
            ))}
            <Route path="/organization" element={<OrganizationPage />} />
            <Route path="/settings" element={<SettingsPage />} />
            <Route path="*" element={<Navigate to="/" replace />} />
          </Routes>
        </div>
      </main>
    </div>
  );
}

function Brand() {
  return (
    <span className={styles.brand}>
      <img src="./icon.png" alt="" width={32} height={32} />
      DUAS FMS
    </span>
  );
}

/** Shown while it is not known yet who is signed in. */
export function ShellSkeleton() {
  const block = (style: string) => `${skeleton.block} ${style}`;
  return (
    <div role="status" aria-label="Loading DUAS FMS" className={styles.shell}>
      <div className={styles.side}>
        <header className={styles.bar}>
          <Brand />
          <div className={styles.tools}>
            {tools.map(({ path }) => (
              <div key={path} className={block(styles.toolOutline!)} />
            ))}
          </div>
          {hadTeam() && (
            <div className={styles.spaces}>
              <div className={block(styles.switchOutline!)} />
            </div>
          )}
        </header>
        <div className={styles.nav}>
          {links.map(({ path }) => (
            <div key={path} className={block(styles.link!)} />
          ))}
        </div>
      </div>
      <div className={styles.main}>
        <div className={styles.content}>
          <div className={block(styles.titleOutline!)} />
        </div>
      </div>
    </div>
  );
}
