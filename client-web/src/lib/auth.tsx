import { createContext, createSignal, onMount, useContext, type Accessor, type JSX } from "solid-js";
import { api, clearToken, getToken, setToken, setUnauthorizedHandler, type User } from "./api";

interface AuthState {
  user: Accessor<User | null>;
  /** False while a stored token is being checked on first load. */
  ready: Accessor<boolean>;
  login: (email: string, password: string) => Promise<void>;
  logout: () => Promise<void>;
}

const AuthContext = createContext<AuthState>();

export function AuthProvider(props: { children: JSX.Element }) {
  const [user, setUser] = createSignal<User | null>(null);
  const [ready, setReady] = createSignal(!getToken());

  // The API said our token is no good: drop it and show the signed-out UI.
  setUnauthorizedHandler(() => {
    clearToken();
    setUser(null);
  });

  onMount(async () => {
    if (!getToken()) return;
    try {
      setUser(await api.me());
    } catch {
      // 401 is handled above. Any other failure (server down) leaves us signed out
      // for now but keeps the token, so a reload can recover.
    } finally {
      setReady(true);
    }
  });

  const state: AuthState = {
    user,
    ready,
    login: async (email, password) => {
      const result = await api.login(email, password);
      setToken(result.token);
      setUser(result.user);
    },
    logout: async () => {
      try {
        await api.logout();
      } catch {
        /* the token is dropped locally either way */
      }
      clearToken();
      setUser(null);
    },
  };

  return <AuthContext.Provider value={state}>{props.children}</AuthContext.Provider>;
}

export function useAuth(): AuthState {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error("useAuth must be used inside <AuthProvider>");
  return ctx;
}
