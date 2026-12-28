import { Component, lazy, Suspense, useState, type ComponentType, type ReactNode } from 'react';
import pageStyles from '../core/Page.module.css';
import { Button, Page, Panel } from '../core/Page';
import skeleton from '../core/skeleton.module.css';
import styles from './ModuleView.module.css';

export type ModuleLoader = () => Promise<{ default: ComponentType }>;

/** Shows a module once it has loaded. A failure stays inside it, with a retry. */
export function ModuleView({ name, load }: { name: string; load: ModuleLoader }) {
  const [attempt, setAttempt] = useState(() => ({ count: 0, Content: lazy(load) }));
  const retry = () => setAttempt(({ count }) => ({ count: count + 1, Content: lazy(load) }));

  return (
    <Boundary key={attempt.count} fallback={<Failed name={name} onRetry={retry} />}>
      <Suspense fallback={<Skeleton name={name} />}>
        <attempt.Content />
      </Suspense>
    </Boundary>
  );
}

class Boundary extends Component<{ fallback: ReactNode; children: ReactNode }, { failed: boolean }> {
  state = { failed: false };

  static getDerivedStateFromError() {
    return { failed: true };
  }

  render() {
    return this.state.failed ? this.props.fallback : this.props.children;
  }
}

function Failed({ name, onRetry }: { name: string; onRetry: () => void }) {
  return (
    <Page title={name}>
      <Panel>
        <div role="alert" className={styles.failed}>
          <p>{name} hit some turbulence! Everything else still flies, so give it another go.</p>
          <Button onClick={onRetry}>Try again</Button>
        </div>
      </Panel>
    </Page>
  );
}

function Skeleton({ name }: { name: string }) {
  return (
    <div role="status" aria-label={`Loading ${name}`} className={pageStyles.page}>
      <div className={`${skeleton.block} ${styles.title}`} />
      <div className={`${skeleton.block} ${styles.panel}`} />
    </div>
  );
}
