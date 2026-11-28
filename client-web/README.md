# starter-web

Web client for the [starter](../starter) API. **SolidJS 1.9 + TypeScript + Vite 7**, with
`@solidjs/router`. No UI framework and no CSS library: one hand-written stylesheet, fonts
self-hosted through Fontsource.

## Run it

```sh
# 1. API (in ../starter): printed verification links should point at this app
cd ../starter && APP_URL=http://localhost:5173 make dev

# 2. Client
cd ../starter-web
npm install
npm run dev          # http://localhost:5173
```

The dev server proxies `/api`, `/uploads` and `/verify` to `http://localhost:3000`
(change with `API_PROXY_TARGET`), so there is no CORS to configure. Setting `APP_URL` on the API to
`http://localhost:5173` makes the console verification link open through the proxy; the default
`http://localhost:3000` works too.

## Screens

| Route | What it does |
|---|---|
| `/` | Feed, newest first, with "Load more" (cursor pagination from `next_before`). |
| `/posts/:id` | One post: title, image, body. |
| `/register` | Create an account, then a "Check your email" step with a resend button. |
| `/login` | Sign in. If the email is unverified, explains why and offers to resend the link. |
| `/write` | Signed-in only. Title, body, optional image, and a live preview of the feed card. |

Opening the emailed link (`/verify?token=…`) shows the server's own ECR page; this app only proxies it.

## How it fits together

```
src/
  index.tsx              routes
  styles.css             design tokens + all styles
  lib/api.ts             typed fetch wrapper, ApiError, token storage, endpoint functions
  lib/auth.tsx           AuthProvider / useAuth (user, ready, login, logout)
  lib/config.ts          build-time settings from VITE_* env vars
  components/            Layout, RequireAuth, PostCard, ImageInput, TextField
  pages/                 Home, PostPage, Login, Register, NewPost, NotFound
```

- **Auth**: the API returns an opaque bearer token on login. It is kept in `localStorage` and sent as
  `Authorization: Bearer …`. On load, the app calls `/api/me` to restore the session. A 401 on any
  request clears the token and shows the signed-out UI.
- **Uploads**: sent as `multipart/form-data` via `FormData`. The picker checks type and size before
  upload for fast feedback; the server enforces both again.
- **Errors**: every API error is `{"error": "..."}`; `api.ts` turns it into an `ApiError` whose message is shown as-is.
  A network failure becomes "Can't reach the server."

## Build and deploy

```sh
npm run typecheck
npm run build        # outputs dist/
npm run preview      # serve dist/ locally (same proxy as dev)
```

Two ways to host `dist/`:

1. **Same origin (simplest)**: put a reverse proxy in front that serves `dist/` (with a fallback to
   `index.html` for client-side routes) and forwards `/api`, `/uploads` and `/verify` to the API.
   Leave `VITE_API_URL` empty.
2. **Different origin**: build with `VITE_API_URL=https://api.example.com` and set the API's
   `CORS_ORIGIN` to this app's origin. Verification links still point at the API's `APP_URL`.

## Settings (`.env.local`, all optional)

See `.env.example`: `VITE_API_URL`, `VITE_PASSWORD_MIN_LENGTH` and `VITE_MAX_UPLOAD_MB` (keep these two
in step with the API), and `API_PROXY_TARGET` for the dev proxy.

## Notes

- Pinned to the Solid 1.9 line (with Router 0.15): `vite-plugin-solid` does not support Solid 2 yet.
- The API returns only `user_id` for posts, so the UI shows dates but no author names. Add an author
  name to the API's post JSON if you want bylines.
- Post bodies are plain text: paragraphs split on blank lines, and HTML is never interpreted.
