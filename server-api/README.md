# starter

A server-API boilerplate for **Crystal 1.22** on the [Spectre](https://github.com/eyszu/spectre)
microframework and **PostgreSQL**, with plain SQL migrations and **no ORM**.

| Feature | Where |
|---|---|
| Register with email + password; the verification email is **printed to the console** | `src/starter/routes/accounts.cr`, `src/starter/mailer.cr` |
| Opening the verification link in a browser **returns an ECR page** | `views/verify.ecr`, `src/starter/views.cr` |
| Login → bearer token; protected routes | `src/starter/auth.cr` |
| Post a blog entry with an **uploaded image** | `src/starter/routes/posts.cr`, `src/starter/uploads.cr` |
| Settings from **`.env`** | `.env.example`, `src/starter/config.cr` |
| PostgreSQL **migrations**, no ORM | `db/migrations/*.sql`, `src/starter/migrator.cr`, `src/migrate.cr` |

Only two shards: `spectre` and `pg` (crystal-pg). Password hashing, tokens and the `.env` loader use the stdlib.

## Quick start

```sh
cp .env.example .env         # edit DATABASE_URL etc.
docker compose up -d db      # or use your own PostgreSQL
shards install
make migrate                 # applies db/migrations/*.sql
make dev                     # http://localhost:3000
```

## Try it

```sh
# 1. Register. Watch the server console: it prints the verification email and link.
curl -X POST localhost:3000/api/register -H 'Content-Type: application/json' \
  -d '{"email":"ann@example.com","password":"hunter2hunter2"}'

# 2. Open the printed link in your browser -> "Email verified" page (ECR).
#    http://localhost:3000/verify?token=...

# 3. Log in -> bearer token.
curl -X POST localhost:3000/api/login -H 'Content-Type: application/json' \
  -d '{"email":"ann@example.com","password":"hunter2hunter2"}'

# 4. Post a blog entry with an image (multipart).
curl -X POST localhost:3000/api/posts -H "Authorization: Bearer $TOKEN" \
  -F title="Hello" -F body="My first post" -F image=@photo.jpg

# 5. Read it back; image_url is served from /uploads/.
curl localhost:3000/api/posts
```

## API

| Method & path | Auth | Notes |
|---|---|---|
| `POST /api/register` | – | `{email, password}` → 201. 409 if the email exists. Prints the verification email. |
| `POST /api/resend-verification` | – | `{email}` → always 202 (does not reveal whether the email exists). |
| `GET /verify?token=…` | – | Browser page. 200 verified · 400 invalid/used · 410 expired. Token is single-use. |
| `POST /api/login` | – | `{email, password}` → `{token, token_type, expires_at, user}`. 403 until the email is verified. |
| `POST /api/logout` | Bearer | Deletes the session. 204. |
| `GET /api/me` | Bearer | Current user. |
| `POST /api/posts` | Bearer | `multipart/form-data`: `title`, `body`, optional `image` (JPEG/PNG/GIF/WebP). |
| `GET /api/posts` | – | `?limit=20&before=<id>` → `{posts, next_before}`, newest first. |
| `GET /api/posts/:id` | – | One post. |
| `GET /uploads/<file>` | – | Uploaded images. |
| `GET /health`, `GET /` | – | Liveness (`/health` pings the DB). |

Errors are JSON: `{"error": "message"}`.

## Configuration (`.env`)

Real environment variables always override `.env`. See `.env.example` for every setting:
`APP_NAME`, `APP_ENV`, `HOST`, `PORT`, `APP_URL` (used in email links), `DATABASE_URL`,
`CORS_ORIGIN`, `SESSION_TTL_HOURS`, `VERIFICATION_TTL_HOURS`, `PASSWORD_MIN_LENGTH`,
`UPLOAD_DIR`, `MAX_UPLOAD_MB`, `LOG_LEVEL`.

## Migrations

SQL files in `db/migrations/NNNN_name.sql`, each with `-- +up` and `-- +down` sections.
Applied versions are tracked in `schema_migrations`; each migration runs in a transaction.

```sh
make migrate                       # apply all pending
make rollback                      # roll back the latest
make migrate-status                # list applied / pending
make new-migration name=add_tags   # create the next numbered file
```

Statements end with `;` at end of line. Wrap anything containing inner semicolons
(functions, `DO` blocks) in `-- +begin` / `-- +end`. The server logs a warning at boot if migrations are pending.

## Project layout

```
src/starter.cr            server entrypoint (boot + listen)
src/migrate.cr            migration CLI
src/starter/app.cr        builds the Spectre app (middleware, routes, error handling)
src/starter/routes/       accounts.cr, posts.cr
src/starter/repos.cr      plain parameterised SQL, one class per table
src/starter/models.cr     structs mapped from rows (DB::Serializable)
src/starter/uploads.cr    multipart parsing, size limit, magic-byte image check
src/starter/security.cr   PBKDF2 password hashing, token digests
src/starter/mailer.cr     Mailer interface + ConsoleMailer
views/verify.ecr          the page shown after clicking the email link
db/migrations/            SQL migrations
spec/                     unit specs + DB-backed API specs
```

## Tests

```sh
crystal spec                                   # unit specs (API specs are skipped)
createdb starter_test
TEST_DATABASE_URL=postgres://starter:starter@localhost:5432/starter_test crystal spec
```

The API specs **drop and recreate the tables** in `TEST_DATABASE_URL`; use a throwaway database.

## Design notes and what to change for production

- **Auth** is opaque bearer tokens stored (hashed) in `sessions`, not JWTs: revocable, no signing keys.
  Passwords use PBKDF2-HMAC-SHA256 (210k iterations) from the stdlib. Swap in argon2/bcrypt via a shard if you prefer.
- **Mail**: replace `ConsoleMailer` (in `src/starter.cr`) with a subclass of `Starter::Mailer` that talks to SMTP or an email API.
- **Uploads** are stored on local disk and served by Spectre's static middleware. File type is decided by magic bytes,
  names are random, and size is capped by `MAX_UPLOAD_MB`. For multiple servers, use object storage instead.
  The multipart endpoint requires a `Content-Length` header (chunked uploads get 411).
- **Not included**: rate limiting (put a reverse proxy in front, or add a Spectre layer for `/api/login` and `/api/register`),
  password reset, post edit/delete, and HTTPS (terminate TLS at a proxy and set `APP_URL` to the https URL).
- Spectre answers 405 with a plain-text body; everything else is JSON.
- Registration returns 409 for a taken email, which reveals that the email exists. If that matters, return the same
  response for both cases and email the existing user instead.
