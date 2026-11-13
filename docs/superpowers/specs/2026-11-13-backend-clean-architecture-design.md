# Backend restructure: clean architecture, DDD, TDD

Date: 13 November 2026

## Why

The backend works, and all 77 tests pass, but the code is grouped by technical role (`models.py`, `routers/`, `security.py`, `inference.py`). Business rules sit inside route handlers: quota counting, sign-in code limits, upgrade rules, scan de-duplication and report ranges. Every test needs PostgreSQL. As the paid tier, payments and more pests arrive, this gets harder to change safely.

Joel wants the backend split into clean layers grouped by business area, built test-first, and "strong": hard to break by accident.

## Goals

- Five business areas (bounded contexts), each with the same four layers.
- Business rules in plain Python, tested in milliseconds without a database.
- Every API route, status code, JSON body and error code stays exactly the same.
- The database schema stays exactly the same. No new migration.
- An automated test fails if a layer imports what it must not.

## Non-goals

- No new features, endpoints or tables.
- No async rewrite, no new framework, and no change from SQLAlchemy or SQLAdmin.
- The phone app and the ML notebooks are not touched.

## Anti-goals (failure even if it runs)

- Any change in API behaviour seen by the app or partners.
- Layers that only pass calls through, adding files without moving any rule out of the routes.
- A broken admin site or CLI.

## Constraints

- Python 3.12, FastAPI, SQLAlchemy 2 (sync), Alembic, PostGIS, SQLAdmin, uv. Tests run with `env -u PYTHONPATH uv run pytest`.
- `alembic revision --autogenerate` must produce an empty migration after the move. This proves the schema did not change.
- Secrets stay in `backend/.env`.

## Approaches considered

1. **Business areas, each with four layers (chosen).** The structure follows the business, so a change to sign-in or quotas stays inside one folder. It needs the most files.
2. **One set of layers for the whole app** (`domain/`, `application/`, `infrastructure/`, `api/`). This is simpler, but every layer mixes partners, workers and diagnosis together.
3. **Only a service layer pulled out of the routes.** This is the smallest change, but rules stay tied to the database, so it is not real DDD.

Joel chose approach 1.

## Structure

```
app/
  shared/            kernel used by all areas
    domain/          Crop, Clock port, DomainError base, NotFound, RateLimited, Forbidden...
    infrastructure/  db.py (engine, session), orm_base.py, storage.py, config.py
    api/             errors.py (one JSON error format, DomainError -> HTTP), ip limiter
  diagnosis/         run models on leaf photos, decide the verdict, keep contributions
  advisory/          problem classes, advice, places, place reports
  partners/          plans, tenants, API keys, quotas, usage, tenant config, upgrade requests
  fieldwork/         workers, phone sign-in, sessions, farmers, scans, reports, CSV
  distribution/      model versions, phone update packs, publishing
  admin.py           SQLAdmin views, uses each area's ORM models and use cases
  cli.py             calls use cases
  main.py            composition root: builds the app, wires adapters into use cases
```

Each area holds:

- `domain/`: entities and value objects as dataclasses, pure rules and domain errors. It imports only the standard library, numpy and `app.shared.domain`.
- `application/`: one use case per action, such as `RequestSignInCode`, `SyncScan` or `MeterRequest`. Each takes ports (Protocol classes for repositories, code sender, clock, model runner) and returns domain objects.
- `infrastructure/`: SQLAlchemy ORM models (the current tables, moved here unchanged), repositories that implement the ports, the LiteRT model runner and file storage.
- `api/`: FastAPI routers, Pydantic schemas, and dependencies that build use cases.

### Rules each area owns (examples, not the full list)

- **diagnosis:** quality check, centre crop, calibration, gate then crop model, verdict rules (`verdict_cases.json` stays the shared test fixture with the app), the healthy class id mapping, the referral choice, and EXIF stripping for contributions.
- **partners:** key format and hashing, minute and month buckets, quota and rate decisions, upgrade rules (paid plan only, one pending request per organisation), and the plan feature `worker_tools`.
- **fieldwork:** phone normalisation (a `PhoneNumber` value object), sign-in code limits, expiry and attempts, no number enumeration, session expiry, roles (paid worker, admin), cross-organisation farmers treated as not found, idempotent scan sync by `client_id`, the report date range and CSV formula neutralising.
- **advisory:** advice lookup by class and language, and the nearby-places query (stays PostGIS SQL in the repository).
- **distribution:** version ordering, latest pack per kind for an app version, and the content pack build.

### Aggregates

One aggregate is changed per transaction where possible:

- partners: `Tenant` (plan, active flag, API keys), `UpgradeRequest`.
- fieldwork: `Worker` (role, sessions), `SignInCode`, `Farmer`, `Scan` (unique per organisation by `client_id`).
- distribution: `Pack`, `ModelVersion`.
- diagnosis: `Diagnosis` (value result, not stored except as a log row), `Contribution`.

### Data mapping

ORM models stay as the persistence shape. Repositories convert rows to domain dataclasses for anything a use case decides on. The atomic counter upsert and the PostGIS query stay as SQL inside their repositories.

Cosmic Python prefers imperative mapping, where the ORM maps plain domain classes. It is not used here, because SQLAdmin needs declarative models. Explicit conversion in repositories gives the same rule: the domain never imports SQLAlchemy.

### Reads and writes

Commands go through the domain: sign-in, metering, upgrade, farmer edits, scan sync and publishing. Read-only views (classes, plans, advice, nearby places, farmer lists, report summary, CSV export) are query functions in each area's `infrastructure/queries.py`, called by thin application queries, with no domain round trip. This is the light CQRS split from Cosmic Python chapter 12.

### Transactions

The unit of work is a context manager that owns the repositories (`with uow: uow.farmers.add(...); uow.commit()`) and rolls back on exit if `commit` was not called. The SQLAlchemy version wraps one session. Tests use a fake version that records commits. One request is one unit of work, as today.

### Between areas

An area never imports another area's `domain` or `infrastructure`. When fieldwork needs the organisation's plan, it asks through a port (`OrganisationPlans`) that a partners adapter implements, wired in `main.py`. No domain events or message bus yet: nothing needs them, and they can be added later without moving code.

### Errors

The domain raises its own errors (`NotFound`, `RateLimited(retry_after)`, `PlanRequired`, `AdminOnly`, `InvalidCode` and others), each carrying the current error code and message. `shared/api/errors.py` maps them to the same status codes and JSON body as `ApiError` does today. `ApiError` stays available for pure HTTP checks, such as the upload size.

## TDD workflow

- Every rule that moves gets a unit test written first. The test fails against an empty stub, then passes once the rule moves in. Use cases are tested with in-memory fake repositories and a fixed clock.
- The current 77 integration tests stay as the safety net. Only their import lines may change. They must pass after every step.
- New test layout: `tests/unit/<area>/...` (no database) and `tests/integration/` (the current files).
- Most new tests run at the use-case level with fakes; few go to the database. This is the "high gear" testing from Cosmic Python chapter 5, so the tests survive later refactors.
- Boundaries are checked by import-linter (dev dependency, `lint-imports`), run as part of the test suite:
  - a layers contract per area: `api` > `infrastructure` > `application` > `domain`;
  - an independence contract between the five areas' `domain` and `infrastructure` packages;
  - a forbidden contract: no `domain` or `application` imports fastapi, sqlalchemy or pydantic.
- Final checks: all tests green, an empty `alembic --autogenerate` diff, the admin site loads, CLI commands run, and the app scans against the running backend.

## Order of work

Each step leaves the app working and all tests green, and is committed separately:

1. `shared/` kernel, the domain error mapping and the architecture test.
2. diagnosis (the most pure logic already; proves the pattern).
3. advisory.
4. partners (API keys, metering, usage, tenant config, upgrades).
5. fieldwork (the largest area).
6. distribution, then the CLI and admin moved onto the use cases.
7. Delete old modules, update `backend/README.md` and `docs/PROGRESS.md`.

## Builder's calls (decided here, open to correction)

- Use cases are plain classes with an `__call__` or `execute` method, not a framework or a dependency injection library. FastAPI `Depends` wires them in `api/`.
- ORM models are not split into separate files per table: one `orm.py` per area.
- Pydantic schemas move from `schemas.py` and `routers/workers.py` into each area's `api/schemas.py`, unchanged.
- The usage-recording middleware stays in `main.py` but calls a partners use case.
- import-linter is added as a dev dependency only; it does not ship in the Docker image.

## Checked against

- *Architecture Patterns with Python* (Percival and Gregory, "Cosmic Python"): repository, unit of work, service layer, fake-based tests, light CQRS. The design follows these, except imperative mapping (reason above).
- import-linter (used by Kraken Technologies on a very large Python codebase): layers, independence and forbidden contracts.
- Public FastAPI clean architecture examples (fastapi-clean-example, python-ddd-sandbox): one package per bounded context, four layers inside, a shared kernel, and dependencies pointing inward. This design matches that layout.
- Evans and Vernon DDD: bounded contexts, aggregates as transaction boundaries, and contexts talking through ports, not each other's models.
