import { A, useNavigate, useSearchParams } from "@solidjs/router";
import { Show, createSignal } from "solid-js";
import TextField from "../components/TextField";
import { ApiError, api, errorMessage } from "../lib/api";
import { useAuth } from "../lib/auth";
import { safeNext } from "../lib/format";
import { usePageTitle } from "../lib/title";

export default function Login() {
  usePageTitle(() => "Sign in");
  const auth = useAuth();
  const navigate = useNavigate();
  const [params] = useSearchParams();

  const [email, setEmail] = createSignal("");
  const [password, setPassword] = createSignal("");
  const [busy, setBusy] = createSignal(false);
  const [error, setError] = createSignal("");
  const [unverified, setUnverified] = createSignal(false);
  const [resent, setResent] = createSignal(false);

  const submit = async (e: SubmitEvent) => {
    e.preventDefault();
    setError("");
    setUnverified(false);
    setResent(false);
    setBusy(true);
    try {
      await auth.login(email().trim(), password());
      navigate(safeNext(params.next), { replace: true });
    } catch (err) {
      setUnverified(err instanceof ApiError && err.status === 403);
      setError(errorMessage(err));
    } finally {
      setBusy(false);
    }
  };

  const resend = async () => {
    try {
      await api.resendVerification(email().trim());
      setResent(true);
    } catch (err) {
      setError(errorMessage(err));
    }
  };

  return (
    <section class="form-page">
      <h1 class="page-title">Sign in</h1>
      <Show when={auth.user()}>
        {(user) => (
          <p class="notice notice-ok">
            You're already signed in as {user().email}. <A href="/">Go to the feed</A>
          </p>
        )}
      </Show>
      <form class="form" onSubmit={submit}>
        <TextField
          label="Email"
          type="email"
          name="email"
          autocomplete="email"
          required
          value={email()}
          onInput={(e) => setEmail(e.currentTarget.value)}
        />
        <TextField
          label="Password"
          type="password"
          name="password"
          autocomplete="current-password"
          required
          value={password()}
          onInput={(e) => setPassword(e.currentTarget.value)}
        />
        <Show when={error()}>
          <p class="notice notice-error" role="alert">
            {error()}
            <Show when={unverified() && !resent()}>
              {" "}
              <button type="button" class="link-btn" onClick={resend}>
                Send the verification link again
              </button>
            </Show>
          </p>
        </Show>
        <Show when={resent()}>
          <p class="notice notice-ok" role="status">
            Sent a new verification link. Open it, then sign in.
          </p>
        </Show>
        <button class="btn btn-primary btn-block" type="submit" disabled={busy()}>
          {busy() ? "Signing in…" : "Sign in"}
        </button>
      </form>
      <p class="form-alt">
        New here? <A href="/register">Create an account</A>
      </p>
    </section>
  );
}
