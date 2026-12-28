import type { ReactNode } from 'react';
import { friendly } from './errors';
import { Button, Panel } from './Page';
import skeleton from './skeleton.module.css';
import type { Loaded } from './useLoad';

interface LoadedViewProps<T> {
  from: Loaded<T>;
  /** The height of each panel to come, in pixels. */
  outline: number[];
  children: (data: T) => ReactNode;
}

/** Outlines while something loads, then the thing itself, or a way to try again. */
export function LoadedView<T>({ from, outline, children }: LoadedViewProps<T>) {
  if (from.data !== undefined) return <div className={skeleton.arrived}>{children(from.data)}</div>;
  if (from.error) {
    return (
      <Panel>
        <div role="alert" className={skeleton.failed}>
          <p>{friendly(from.error)}</p>
          <Button onClick={from.reload}>Try again</Button>
        </div>
      </Panel>
    );
  }
  return (
    <div role="status" aria-label="Loading" className={skeleton.outline}>
      {outline.map((height, index) => (
        <div key={index} className={`${skeleton.block} ${skeleton.panel}`} style={{ height }} />
      ))}
    </div>
  );
}
