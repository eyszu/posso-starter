import { A, useNavigate, type RouteSectionProps } from "@solidjs/router";
import { Show } from "solid-js";
import { useAuth } from "../lib/auth";

export default function Layout(props: RouteSectionProps) {
  const auth = useAuth();
  const navigate = useNavigate();

  const signOut = async () => {
    await auth.logout();
    navigate("/", { replace: true });
  };

  return (
    <>
      <a class="skip-link" href="#main">
        Skip to content
      </a>
      <header class="topbar">
        <div class="wrap topbar-inner">
          <A href="/" class="wordmark">
            starter
          </A>
          <nav class="nav" aria-label="Main">
            <Show when={auth.ready()}>
              <Show
                when={auth.user()}
                fallback={
                  <>
                    <A href="/login" class="nav-link">
                      Sign in
                    </A>
                    <A href="/register" class="btn btn-primary">
                      Create account
                    </A>
                  </>
                }
              >
                {(user) => (
                  <>
                    <span class="nav-user" title={user().email}>
                      {user().email}
                    </span>
                    <button type="button" class="nav-link" onClick={signOut}>
                      Sign out
                    </button>
                    <A href="/write" class="btn btn-primary">
                      Write a post
                    </A>
                  </>
                )}
              </Show>
            </Show>
          </nav>
        </div>
      </header>
      <main id="main" class="wrap main" tabindex="-1">
        {props.children}
      </main>
    </>
  );
}
