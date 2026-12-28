const brief = 'fms.brief';

/** Whether to stay signed in after this tab or browser is closed. */
export function staySignedIn(stay: boolean): void {
  if (stay) sessionStorage.removeItem(brief);
  else sessionStorage.setItem(brief, 'yes');
}

/** Keeps the session in the browser, or only in this tab. */
export const sessionStore = {
  getItem: (key: string) => sessionStorage.getItem(key) ?? localStorage.getItem(key),
  setItem(key: string, value: string) {
    const [use, clear] = sessionStorage.getItem(brief)
      ? [sessionStorage, localStorage]
      : [localStorage, sessionStorage];
    use.setItem(key, value);
    clear.removeItem(key);
  },
  removeItem(key: string) {
    sessionStorage.removeItem(key);
    localStorage.removeItem(key);
  },
};
