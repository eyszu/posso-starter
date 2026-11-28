import { Navigate, useLocation } from "@solidjs/router";
import { Show, type JSX } from "solid-js";
import { useAuth } from "../lib/auth";

/** Wraps a page that needs a signed-in user; sends everyone else to /login. */
export default function RequireAuth(props: { children: JSX.Element }) {
  const auth = useAuth();
  const location = useLocation();

  return (
    <Show when={auth.ready()} fallback={<p class="muted">Loading…</p>}>
      <Show
        when={auth.user()}
        fallback={<Navigate href={`/login?next=${encodeURIComponent(location.pathname)}`} />}
      >
        {props.children}
      </Show>
    </Show>
  );
}
