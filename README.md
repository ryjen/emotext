# Emotext

Emotext is an Elixir/Phoenix chat application inspired by IRC and 1990s Multi-User Dungeons (MUDs). It began as an experiment in moving from Rails-style object-oriented application development toward functional programming and the BEAM concurrency model.

## Status

**Modernization in progress.** This source targets a supported BEAM/Phoenix release, but production readiness remains gated by independent security review, immutable image publication, and deployment qualification. Legacy runtime and browser behavior are characterized by the repository CI.

The intended core remains:

- room-based real-time chat over Phoenix Channels;
- MUD-style actions such as `/smile` and `/laugh`;
- user-defined aliases for actions;
- persisted chat/action history;
- authenticated user accounts and guest sessions.

Features should be considered demonstrated only when covered by the repository validation pipeline.

## Development environment

The repository owns its build/test environment through Nix. The runner or developer host should not need project-specific language dependencies installed globally.

```bash
nix develop
mise run setup
mise run check
```

The upgrade candidate pins Elixir 1.20.4, Erlang/OTP 29.1.1, and Phoenix 1.8, with the reproducible Nix environment and OCI builder kept aligned. Preserve exact-head test and dependency-audit evidence before accepting a release.

The default test suite uses PostgreSQL 16 in CI. For a local SQLite run, see Single-node SQLite below.

## Useful tasks

```bash
mise run setup     # Hex/Rebar + Mix dependencies
mise run format    # formatting gate
mise run compile   # warnings-as-errors compile
mise run test      # ExUnit
mise run assets    # Tailwind/esbuild asset build
mise run check     # canonical validation
mise run release   # production release build
```

## Runtime configuration

Production secrets are runtime inputs and must not be committed.

Required production variables include:

```text
DATABASE_URL or DATABASE_URL_FILE (PostgreSQL)
SQLITE_DATABASE_PATH (SQLite)
SECRET_KEY_BASE or SECRET_KEY_BASE_FILE
GUARDIAN_SECRET_KEY or GUARDIAN_SECRET_KEY_FILE
GITHUB_CLIENT_ID
GITHUB_CLIENT_SECRET
FACEBOOK_CLIENT_ID
FACEBOOK_CLIENT_SECRET
```

Optional OAuth callback overrides:

```text
GITHUB_REDIRECT_URI
FACEBOOK_REDIRECT_URI
```

Generate `SECRET_KEY_BASE` with `mix phx.gen.secret`.

For the database URL, endpoint key and Guardian key, a configured `_FILE` path takes precedence over the direct value. Mount each file read-only and readable by the container user. The application reads up to 64 KiB per secret at startup and trims trailing whitespace. An empty path or a missing, unreadable, empty or oversized file fails startup without fallback. Keep the Guardian and endpoint keys independent.

## Security model

- Browser sessions are verified with Guardian.
- API routes require an authenticated Guardian bearer token.
- API user resources are scoped beneath `/api/v1/users/:user_id` and must match the authenticated principal.
- Historical admin import functionality is available only through development routes and requires authentication.
- OAuth provider credentials are read from runtime environment variables.

Security-sensitive changes should include tests for anonymous access, cross-user access, malformed credentials, and expired/invalid sessions.

## Architecture

```text
HTTP / Phoenix Channels
          |
          v
controllers / channel protocol
          |
          v
domain + authorization rules
          |
          v
Ecto / PostgreSQL or SQLite
          |
          v
Phoenix PubSub / connected clients
```

The current code predates this target separation in places. Modernization should preserve observable behavior while moving authorization and domain rules out of transport-specific controllers/channels.

## Text emotes

Type `/` or select the slash button to browse available commands. Narrow the
list by typing, then tap a command or press Tab. Send `/wave` to the room,
`/wave Fred` to a person or `:)` as a shortcut for `/smile`.

Migrations create tables only. After migrating a new release database, run
`/app/bin/emotext eval 'Ecto.Migrator.with_repo(Emotext.Repo, fn _ -> IO.inspect(Emotext.Catalog.install!()) end)'`
before the first start. The installer loads the original seed definitions
in one transaction when both global tables are empty. Expect 244 actions
and 76 aliases. If either table already has global entries, it reports the
counts without changing them. Investigate partial catalogs separately.

## Single-node SQLite

PostgreSQL remains the default. Ecto selects the adapter at compile time.
For SQLite, run `EMOTEXT_DB=sqlite mix test` or build the image with
`podman build --build-arg EMOTEXT_DB=sqlite -t localhost/emotext:sqlite .`.
Rebuild when switching adapters. The SQLite release requires an absolute
`SQLITE_DATABASE_PATH` instead of DATABASE_URL. Both releases require the
same signing secrets.

Mount a writable local directory for the database, WAL and shared-memory
files. Run migrations against a fresh volume before starting one replica.
The release uses WAL, foreign keys, one connection and a 5-second busy
timeout. It retains the newest 500 history rows, breaking timestamp ties
by insertion order. This does not convert existing PostgreSQL or legacy
SQLite data. Test recovery before storing real user data.

## Docker

The historical Docker Compose file is **development-only**, not a production deployment manifest: it currently uses an unpinned PostgreSQL image, default development database credentials, and no durable database volume. Do not treat the following invocation as a qualified public deployment:

```bash
SECRET_KEY_BASE="$(mix phx.gen.secret)" GUARDIAN_SECRET_KEY="$(mix phx.gen.secret)" docker compose up --build
```

Use independent, non-default secrets for any actual deployment. The production release workflow targets PostgreSQL. All deployments need durable storage, verified recovery and authorized ingress and secrets.

## OCI publication and Hyperion

The source-owned [manual release workflow](.github/workflows/publish-oci.yml) runs only when explicitly dispatched for an accepted `main` revision. It requires successful exact-main CI, the browser injection regression, a production OCI build, PostgreSQL migrations, unprivileged HTTP startup with a read-only mounted `SECRET_KEY_BASE_FILE`, and authenticated Phoenix WebSocket/history persistence across container replacement **before** publishing to GHCR. It records a source-bound image digest; no mutable `latest` tag is a deployment identity.

Image publication is separate from deployment. Hyperion's historical Emotext manifest still references a mutable GitLab image and SQLite configuration, while the modernized application uses PostgreSQL and Guardian. **Do not swap image tags in that manifest.** Require a reviewed PostgreSQL persistence/migration and backup plan, compatible runtime identity and file-secret projection, explicit registry pull trust, digest-pinned overlay, and staged rollback/restart proof. See [Emotext #15](https://github.com/ryjen/emotext/issues/15) and [Hyperion #91](https://github.com/hackelia-micrantha/hyperion/issues/91). Oracle ARM64 remains a separate portability qualification.

## Roadmap

Near-term priorities:

1. qualify the combined BEAM/Phoenix/client candidate with exact-head CI and independent review;
2. merge only with authorized release gates and preserve the supported-runtime and security-invariant tests;
3. publish one immutable, source-bound OCI digest under explicit GHCR release authorization;
4. qualify PostgreSQL, secret delivery, image pull trust, migration, rollback, and one staged Hyperion deployment;
5. finish repository static/security analysis before public exposure;
6. then consider additional bots, actions, integrations, i18n, and client features.

See GitHub Issues for executable work rather than treating this README as a feature-completeness claim.

## License

The project is intended to be distributed under GPL-3.0. A canonical license file should be present before the next tagged release.
