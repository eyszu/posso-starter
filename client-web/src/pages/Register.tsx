import { A } from "@solidjs/router";
import { Show, createSignal } from "solid-js";
import TextField from "../components/TextField";
import { api, errorMessage } from "../lib/api";
import { PASSWORD_MIN_LENGTH } from "../lib/config";
import { usePageTitle } from "../lib/title";

export default function Register() {
  usePageTitle(() => "Create account");

  const [email, setEmail] = createSignal("");
  const [password, setPassword] = createSignal("");
  const [busy, setBusy] = createSignal(false);
  const [error, setError] = createSignal("");
  const [sentTo, setSentTo] = createSignal<string | null>(null);
  const [resent, setResent] = createSignal(false);

  const submit = async (e: SubmitEvent) => {
    e.preventDefault();
    setError("");
    setBusy(true);
    try {
      await api.register(email().trim(), password());
      setSentTo(email().trim().toLowerCase());
    } catch (err) {
      setError(errorMessage(err));
    } finally {
      setBusy(false);
    }
  };

  const resend = async () => {
    setError("");
    try {
      await api.resendVerification(sentTo() ?? "");
      setResent(true);
    } catch (err) {
      setError(errorMessage(err));
    }
  };

  return (
    <Show
      when={sentTo()}
      fallback={
        <section class="form-page">
          <h1 class="page-title">Create your account</h1>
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
              autocomplete="new-password"
              required
              minLength={PASSWORD_MIN_LENGTH}
              maxLength={256}
              hint={`At least ${PASSWORD_MIN_LENGTH} characters.`}
              value={password()}
              onInput={(e) => setPassword(e.currentTarget.value)}
            />
            <Show when={error()}>
              <p class="notice notice-error" role="alert">
                {error()}
              </p>
            </Show>
            <button class="btn btn-primary btn-block" type="submit" disabled={busy()}>
              {busy() ? "Creating account…" : "Create account"}
            </button>
          </form>
          <p class="form-alt">
            Already have an account? <A href="/login">Sign in</A>
          </p>
        </section>
      }
    >
      {(address) => (
        <section class="form-page">
          <h1 class="page-title">Check your email</h1>
          <p>
            We sent a verification link to <strong>{address()}</strong>. Open it, then sign in.
          </p>
          <p class="muted">
            Running the starter API on your own machine? The link is printed in the API server's console instead
            of being emailed.
          </p>
          <Show when={error()}>
            <p class="notice notice-error" role="alert">
              {error()}
            </p>
          </Show>
          <Show when={resent()}>
            <p class="notice notice-ok" role="status">
              Sent a new link. The old one still works until it expires.
            </p>
          </Show>
          <p class="actions">
            <A href="/login" class="btn btn-primary">
              Go to sign in
            </A>
            <button type="button" class="btn btn-secondary" onClick={resend}>
              Send the link again
            </button>
          </p>
        </section>
      )}
    </Show>
  );
}
