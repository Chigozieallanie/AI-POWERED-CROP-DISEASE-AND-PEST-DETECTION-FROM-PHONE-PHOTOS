# Backend Clean Architecture Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Move `backend/app` into five DDD bounded contexts with four clean layers each, test-first, with no change in API behaviour or database schema.

**Architecture:** Each area (`diagnosis`, `advisory`, `partners`, `fieldwork`, `distribution`) has `domain/` (pure rules), `application/` (use cases on ports), `infrastructure/` (SQLAlchemy, LiteRT, files) and `api/` (FastAPI). `app/shared/` is the kernel. `app/wiring.py` builds the adapters that cross areas. `app/main.py`, `app/admin.py` and `app/cli.py` are outer shells. import-linter enforces the boundaries.

**Tech Stack:** Python 3.12, FastAPI, SQLAlchemy 2 (sync), Alembic, PostGIS, SQLAdmin, pytest, import-linter, uv.

**Spec:** `docs/superpowers/specs/2026-11-13-backend-clean-architecture-design.md`

## Global Constraints

- All commands run in `backend/`. Tests: `env -u PYTHONPATH uv run pytest`. The test database is the `crop-backend-db-1` container on port 5544.
- Every API route, status code, JSON body, header and error code stays identical. The existing integration tests are the proof; only their `import` lines may change.
- No schema change. `env -u PYTHONPATH uv run alembic revision --autogenerate -m check` must produce empty `upgrade()` and `downgrade()` bodies; delete that file afterwards.
- `domain/` and `application/` never import fastapi, starlette, pydantic, sqlalchemy or sqladmin.
- No area's `domain`, `application` or `infrastructure` imports another area. Only `api/`, `app/wiring.py`, `app/main.py`, `app/admin.py` and `app/cli.py` cross areas.
- Use cases are plain classes with `__call__`. No dependency-injection library. FastAPI `Depends` builds them in each area's `api/deps.py`.
- Domain errors carry the current `code` and `message` strings verbatim.
- import-linter is a dev dependency only.
- Work on branch `refactor/clean-architecture`. Commit after each task as Joel: `git -c user.name=Joel commit ...` (configured email), ending with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Every task ends with the full suite green: `env -u PYTHONPATH uv run pytest` (77 existing tests plus new ones) and `env -u PYTHONPATH uv run lint-imports`.

## Review Focus

1. **Transaction behaviour on errors.** `verify_code` today commits the attempt counter *before* raising `invalid_code`, and `metered_tenant` commits before raising 429. A unit of work that rolls back on exception would silently lose the attempt count (brute-force protection) and the counter. Each such use case must call `uow.commit()` before raising. Tests pin it (Task 7, Task 5).
2. **Usage middleware still records tenant id.** `request.state.tenant_id` must still be set by the partner key dependency, or usage events stop. Test pins it (Task 5).
3. **Dependency override in tests.** `tests/integration/test_workers.py` overrides `get_sender`; the new `get_sender` must be the exact callable the routes depend on, or real sign-in codes go to the log path in tests and assertions fail silently. Test pins it (Task 8).
4. **ORM relationship resolution across modules.** Relationships by string (`relationship("Tenant")`) resolve only if every area's `orm.py` is imported before first query. `app/orm.py` must be imported by `app/main.py`, `app/cli.py` and `migrations/env.py`. Test pins it (Task 2).
5. **Race on scan sync.** The `IntegrityError` fallback returning the stored scan with status 200 must survive the move into a repository. Test pins it (Task 7).

---

### Task 1: Branch, shared kernel, error mapping, boundary checks

**Files:**
- Create: `app/shared/__init__.py`, `app/shared/domain/__init__.py`, `app/shared/domain/errors.py`, `app/shared/domain/clock.py`, `app/shared/domain/crop.py`, `app/shared/domain/unit_of_work.py`
- Create: `app/shared/infrastructure/__init__.py`, `app/shared/infrastructure/clock.py`, `app/shared/infrastructure/unit_of_work.py`
- Create: `app/shared/api/__init__.py`, `app/shared/api/errors.py`, `app/shared/api/rate_limit.py`
- Move: `app/config.py` to `app/shared/infrastructure/config.py`, `app/db.py` to `app/shared/infrastructure/db.py`, `app/storage.py` to `app/shared/infrastructure/storage.py`. Leave one-line re-export shims at the old paths until Task 10.
- Move: `app/errors.py` content into `app/shared/api/errors.py`; leave a shim.
- Move: `tests/test_api.py`, `tests/test_workers.py`, `tests/test_verdict.py`, `tests/conftest.py` into `tests/integration/` (conftest stays shared: move the env setup into `tests/conftest.py`, DB fixtures into `tests/integration/conftest.py`). Create `tests/unit/__init__.py`.
- Modify: `pyproject.toml` (dev dependency `import-linter`, `[tool.importlinter]`)
- Test: `tests/unit/shared/test_errors.py`, `tests/unit/test_architecture.py`

**Interfaces:**
- Produces:
  - `class DomainError(Exception)` with `code: str`, `message: str`; subclasses `NotFound`, `Invalid`, `Unauthorized`, `PaymentRequired`, `Forbidden`, `Conflict`, `Unavailable`, and `RateLimited(code, message, retry_after: int | None = None)`.
  - `class Clock(Protocol): def now(self) -> datetime` (aware UTC); `SystemClock` in infrastructure; tests use `FixedClock(at: datetime)` from `tests/unit/fakes.py`.
  - `class Crop(StrEnum)` (moved from `app/models.py`, same values).
  - `class UnitOfWork(Protocol)`: `__enter__`, `__exit__` (rolls back if not committed), `commit()`, `rollback()`.
  - `SqlUnitOfWork(session_factory)` base class exposing `self.session`; each area subclasses it to attach repositories.
  - `install_error_handlers(app)` handles `ApiError` (unchanged), `DomainError` via `STATUS = {NotFound: 404, Invalid: 422, Unauthorized: 401, PaymentRequired: 402, Forbidden: 403, Conflict: 409, RateLimited: 429, Unavailable: 503}` and adds `Retry-After` when `retry_after` is set.
  - `IpRateLimiter`, `client_ip`, `rate_limited(request)` dependency in `app/shared/api/rate_limit.py`.

- [ ] **Step 1:** `git switch -c refactor/clean-architecture`, then `uv add --dev import-linter`.
- [ ] **Step 2: Write failing tests** in `tests/unit/shared/test_errors.py`:

```python
@pytest.mark.parametrize("error, status", [
    (NotFound("not_found", "x"), 404), (Invalid("invalid_phone", "x"), 422),
    (Unauthorized("invalid_code", "x"), 401), (PaymentRequired("plan_required", "x"), 402),
    (Forbidden("admin_only", "x"), 403), (Conflict("already_pending", "x"), 409),
    (Unavailable("model_unavailable", "x"), 503),
])
def test_domain_error_maps_to_status_and_body(error, status):
    response = _client_raising(error).get("/boom")
    assert response.status_code == status
    assert response.json() == {"error": {"code": error.code, "message": "x"}}

def test_rate_limited_sets_retry_after():
    response = _client_raising(RateLimited("rate_limited", "x", retry_after=17)).get("/boom")
    assert response.status_code == 429 and response.headers["Retry-After"] == "17"
```

  `_client_raising` builds a bare FastAPI app with `install_error_handlers` and one route that raises the error.
- [ ] **Step 3:** Run `env -u PYTHONPATH uv run pytest tests/unit -v`. Expected: FAIL (import error).
- [ ] **Step 4:** Implement the shared modules listed above, move the tests and add the shims.
- [ ] **Step 5: Add import-linter contracts** in `pyproject.toml`, `root_package = "app"`, `include_external_packages = true`:
  - `forbidden` "pure core": sources `app.shared.domain`; forbidden `fastapi`, `starlette`, `pydantic`, `sqlalchemy`, `sqladmin`. Later tasks append each area's `domain` and `application` to this source list.
  - `layers` "shared layers": `containers = ["app.shared"]`, `layers = ["api", "infrastructure", "(application)", "domain"]`. Later tasks append each area to `containers`.
- [ ] **Step 6:** Write `tests/unit/test_architecture.py`: runs `subprocess.run(["lint-imports"], cwd=BACKEND)` and asserts `returncode == 0`, printing stdout on failure.
- [ ] **Step 7:** Run the full suite and `lint-imports`. Expected: all pass, contracts kept.
- [ ] **Step 8:** Commit: `refactor: add shared kernel, domain errors and import checks`.

### Task 2: Split ORM models by area

**Files:**
- Create: `app/shared/infrastructure/orm_base.py` (`Base`, `enum_column`)
- Create: `app/<area>/__init__.py` and `app/<area>/{domain,application,infrastructure,api}/__init__.py` for all five areas
- Create: `app/partners/infrastructure/orm.py`: `Plan`, `Tenant`, `ApiKey`, `UsageCounter`, `UsageEvent`, `UpgradeRequest`, `KeyStatus`, `UpgradeStatus`
- Create: `app/advisory/infrastructure/orm.py`: `ProblemClass`, `Advice`, `Place`, `Report`, `ClassKind`, `PlaceType`, `ReviewStatus`, `ReportStatus`
- Create: `app/diagnosis/infrastructure/orm.py`: `DiagnosisLog`, `Contribution`
- Create: `app/fieldwork/infrastructure/orm.py`: `Worker`, `OtpCode`, `WorkerSession`, `Farmer`, `FarmerScan`, `WorkerRole`
- Create: `app/distribution/infrastructure/orm.py`: `ModelVersion`, `Pack`, `ModelStatus`, `PackKind`
- Create: `app/orm.py`: imports every area's `orm` module and re-exports `Base` (the single metadata)
- Modify: `app/models.py` becomes a re-export shim of all names (deleted in Task 10)
- Modify: `migrations/env.py:7` to `from app.orm import Base`
- Test: `tests/integration/test_schema.py`

**Interfaces:**
- Produces: the ORM classes above at their new paths, column definitions copied unchanged. Cross-area relationships use string targets (`relationship("Tenant", lazy="joined")`) and string foreign keys, so no area imports another.

- [ ] **Step 1: Write failing test** `tests/integration/test_schema.py::test_models_match_migrations`: uses `alembic.autogenerate.compare_metadata(MigrationContext.configure(connection), app.orm.Base.metadata)` and asserts the diff list is empty, ignoring PostGIS-generated objects the same way `migrations/env.py` does today. Also `test_relationships_resolve`: `configure_mappers()` raises nothing.
- [ ] **Step 2:** Run it. Expected: FAIL (`app.orm` missing).
- [ ] **Step 3:** Move the classes, write `app/orm.py`, turn `app/models.py` into the shim, update `migrations/env.py`.
- [ ] **Step 4:** Run full suite and `lint-imports`. Expected: PASS. Also run the autogenerate check from Global Constraints; expect empty bodies; delete the file.
- [ ] **Step 5:** Commit: `refactor: split ORM models into bounded contexts`.

### Task 3: Diagnosis domain and use case

**Files:**
- Create: `app/diagnosis/domain/verdict.py` (moved from `app/verdict.py`, unchanged), `app/diagnosis/domain/model.py`, `app/diagnosis/domain/imaging.py`, `app/diagnosis/domain/errors.py`
- Create: `app/diagnosis/application/diagnose_plant.py`, `app/diagnosis/application/ports.py`
- Test: `tests/unit/diagnosis/test_verdict_cases.py` (moved from `tests/integration/test_verdict.py`), `tests/unit/diagnosis/test_imaging.py`, `tests/unit/diagnosis/test_diagnose_plant.py`, `tests/unit/diagnosis/fakes.py`

**Interfaces:**
- Consumes: `Unavailable`, `Invalid` from Task 1.
- Produces:
  - `domain/model.py`: `ModelCard` (moved, with `from_dict(data: dict)`; file reading moves to infrastructure), `class Model(Protocol): card: ModelCard; def predict(self, batch: np.ndarray) -> np.ndarray`, `calibrate(probabilities, temperature) -> np.ndarray`, `GATE_MODEL = "gate"`.
  - `domain/imaging.py`: `ImageLimits(max_bytes: int, max_pixels: int, min_brightness: float, min_sharpness: float)`, `decode_image(data: bytes, index: int, limits: ImageLimits) -> Image.Image` raising `Invalid("invalid_image", ...)` with today's three messages, `quality_status(image, limits) -> str | None`, `center_square(image, keep) -> Image.Image`, `to_batch(image, size, keep) -> np.ndarray`, `strip_metadata_jpeg(image) -> bytes` (quality 90).
  - `domain/model.py` also: `LeafResult`, `Diagnosis` (moved), `class_id_for(crop: str, label: str) -> str`.
  - `application/ports.py`: `class ModelCatalog(Protocol): def get(self, name: str) -> Model | None`; `class DiagnosisLogRepository(Protocol): def add(self, tenant_id: int, crop: Crop, verdict: str, model_version: str) -> None`.
  - `application/diagnose_plant.py`: `DiagnosePlant(catalog: ModelCatalog, limits: ImageLimits, gate_min_score: float)`, `__call__(crop: Crop, images: list[bytes]) -> Diagnosis`. Raises `Unavailable("model_unavailable", f"The {crop} model is not installed on this server.")`. `LogDiagnosis(uow)` `__call__(tenant_id, diagnosis, crop) -> None` commits.

- [ ] **Step 1: Write failing tests**:
  - `test_verdict_cases.py`: unchanged cases from `content/verdict_cases.json`, new import path.
  - `test_imaging.py`: `test_center_square_keeps_share_of_short_side` (400x300 image, keep 0.6, size 180x180); `test_dark_photo_is_too_dark`; `test_flat_photo_is_too_blurry`; `test_oversized_bytes_rejected` (asserts `.code == "invalid_image"` and message `"Image 0 is too large."`); `test_strip_metadata_drops_exif` (input with EXIF GPS, output `Image.open(...).getexif()` empty).
  - `test_diagnose_plant.py` with `FakeModel` and `FakeCatalog`: `test_missing_model_is_unavailable`; `test_other_is_not_leaf`; `test_wrong_crop_leaf`; `test_low_gate_score_is_not_leaf` (score 0.5 under 0.6); `test_accepted_leaves_feed_verdict` (three diseased leaves give `problem_found`, `very_likely`); `test_versions_reported`.
- [ ] **Step 2:** Run `pytest tests/unit/diagnosis -v`. Expected: FAIL (imports).
- [ ] **Step 3:** Implement. Keep `app/verdict.py` and `app/inference.py` as shims re-exporting the new names (the old routes still use them).
- [ ] **Step 4:** Add `app.diagnosis` to the layers containers and its `domain`, `application` to the forbidden sources. Add a `forbidden` contract "diagnosis is isolated": sources `app.diagnosis.domain`, `app.diagnosis.application`, `app.diagnosis.infrastructure`; forbidden the other four areas. Run full suite and `lint-imports`. Expected: PASS.
- [ ] **Step 5:** Commit: `refactor: move diagnosis rules into domain and use case`.

### Task 4: Diagnosis infrastructure and API

**Files:**
- Create: `app/diagnosis/infrastructure/models.py` (`LiteRtModel`, `ModelRegistry` implementing `ModelCatalog`, with `from_directory(root)` and `.models` dict kept), `app/diagnosis/infrastructure/repositories.py`, `app/diagnosis/infrastructure/unit_of_work.py`
- Create: `app/diagnosis/application/contribute.py`
- Create: `app/diagnosis/api/schemas.py` (`DiagnosisOut`, `LeafOut`, `VerdictOut`, `FindingOut`, `CreatedOut`), `app/diagnosis/api/deps.py`, `app/diagnosis/api/routes.py`
- Modify: `app/main.py` to include `app.diagnosis.api.routes.partner_router` and `app_router`; remove `/v1/diagnose` from `app/routers/partner.py` and `/app/v1/contributions` from `app/routers/mobile.py`
- Modify: `tests/conftest.py` import of `ModelCard`, `ModelRegistry` to the new paths
- Test: `tests/unit/diagnosis/test_contribute.py`

**Interfaces:**
- Consumes: Task 3 names. Partner metering is still `app.security.metered_tenant` until Task 5 swaps it.
- Produces:
  - `Contribute(uow, storage: FileStore, limits: ImageLimits)`, `__call__(consent_version: str, crop: Crop, image: bytes, predicted_class: str | None) -> int` (new id). Key format `contributions/{uuid4 hex}.jpg`.
  - `class FileStore(Protocol): def put_bytes(self, key: str, data: bytes) -> None` in `app/diagnosis/application/ports.py`. `LocalStorage` satisfies it.
  - Referral lookup: the `/v1/diagnose` route gets referral types from `app.advisory.api.deps.get_referrals` once Task 5's advisory work lands; until then it keeps the current inline query. Overall referral rules (first finding's referral, `None` if healthy, else `"extension_office"`) move to `app/diagnosis/domain/model.py::overall_referral(findings_referrals: list[str | None], state: str) -> str | None`, with a unit test for each of the three cases.

- [ ] **Step 1: Write failing tests**: `test_contribute.py::test_saves_clean_jpeg_and_row` (fake store gets a key matching `^contributions/[0-9a-f]{32}\.jpg$`, fake uow committed once); `test_bad_image_saves_nothing`; `test_overall_referral` (three cases).
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement infrastructure, use case, routes. Same paths, same response models, same `MAX_LEAVES = 6` message.
- [ ] **Step 4:** Run full suite and `lint-imports`. Expected: PASS (diagnose and contribution integration tests unchanged).
- [ ] **Step 5:** Commit: `refactor: diagnosis infrastructure and routes`.

### Task 5: Advisory and partners

Advisory is mostly reads, so it is folded in here with partners, which owns the key dependency every partner route needs.

**Files:**
- Create: `app/advisory/application/queries.py`, `app/advisory/application/report_place.py`, `app/advisory/infrastructure/queries.py` (classes, advice, nearby PostGIS SQL, referral map), `app/advisory/infrastructure/repositories.py`, `app/advisory/api/{schemas,deps,routes}.py`
- Create: `app/partners/domain/keys.py`, `app/partners/domain/metering.py`, `app/partners/domain/upgrades.py`, `app/partners/domain/plans.py`
- Create: `app/partners/application/{ports,authenticate_key,meter_request,record_usage,usage,request_upgrade,decide_upgrade,issue_key}.py`
- Create: `app/partners/infrastructure/{repositories,queries,unit_of_work}.py`
- Create: `app/partners/api/{schemas,deps,routes}.py` (`/v1/usage`, `/app/v1/tenants/{slug}/config`, `/app/v1/plans`, `/app/v1/upgrade-requests` GET and POST)
- Modify: `app/main.py` middleware calls `RecordUsage`; remove moved routes from `app/routers/*`
- Test: `tests/unit/partners/test_keys.py`, `test_metering.py`, `test_upgrades.py`, `test_authenticate_key.py`, `test_meter_request.py`, `test_request_upgrade.py`, `test_decide_upgrade.py`, `tests/unit/advisory/test_report_place.py`, `tests/integration/test_usage_recorded.py`

**Interfaces:**
- Consumes: Task 1 errors, `Clock`, UoW.
- Produces:
  - `keys.py`: `hash_key(raw: str) -> str` (SHA-256 hex), `new_key() -> tuple[str, str, str]` (raw `ck_{8 hex}_{token}`, prefix, hash).
  - `metering.py`: `month_bucket(now) -> "month:%Y-%m"`, `minute_bucket(now) -> "minute:%Y-%m-%dT%H:%M"`, `retry_after(now) -> int` (`60 - now.second`).
  - `plans.py`: `PlanTerms(name: str, monthly_quota: int, rate_limit_per_minute: int, price_ugx: int, worker_tools: bool)`, `Organisation(id: int, name: str, active: bool, plan: PlanTerms)`.
  - `upgrades.py`: `check_upgrade(plan: PlanTerms | None, pending_count: int) -> None` raising `Invalid("invalid_plan", "Choose a paid plan.")` or `Conflict("already_pending", "An upgrade request is already waiting for staff.")`; `decide(status: str, approve: bool) -> str` raising `ValueError("Only pending requests can be decided.")`.
  - `ports.py`: `ApiKeyRepository.find_active(key_hash) -> tuple[int, Organisation] | None` and `.touch(key_hash, at)`; `UsageCounters.consume(tenant_id, bucket, limit) -> int | None`, `.drop_old_minutes(tenant_id, keep_bucket)`, `.count(tenant_id, bucket) -> int`; `UsageEvents.add(...)`; `UpgradeRepository` (`pending_count`, `add`, `get`, `list_for`); `PlanRepository.get(plan_id) -> PlanTerms | None`.
  - `AuthenticateKey(uow, clock)(raw_key: str | None) -> Organisation`, raising `Unauthorized("invalid_api_key", "Send a valid key in the X-API-Key header.")`.
  - `MeterRequest(uow, clock)(org: Organisation) -> None`, raising `RateLimited("rate_limited", "Too many requests this minute.", retry_after)` or `RateLimited("quota_exceeded", "This plan's monthly quota is used up.")`; commits **before** raising.
  - `partners/api/deps.py`: `require_tenant(request, raw_key) -> Organisation` sets `request.state.tenant_id`; `metered_tenant` wraps it with `MeterRequest`. All partner routes in every area depend on these.
  - `advisory/api/deps.py`: `get_referrals(db) -> dict[str, str | None]`.
  - `RequestUpgrade(uow, country_code)(tenant_id, worker_id, plan_id, payment_reference, payer_phone) -> UpgradeView`; phone normalising is passed in as a callable `normalise: Callable[[str], str]` so partners does not import fieldwork (wired in `api/deps.py`).
  - `DecideUpgrade(uow, clock)(request_id: int, approve: bool) -> None`.
  - `IssueKey(uow)(slug, name, plan_name) -> str` (used by CLI and admin).

- [ ] **Step 1: Write failing unit tests**, one behaviour each:
  - `test_keys.py`: hash is 64 hex and stable; new key starts `ck_` and its hash matches.
  - `test_metering.py`: buckets for `datetime(2026, 11, 13, 9, 5, 42, tzinfo=UTC)` are `"month:2026-11"`, `"minute:2026-11-13T09:05"`; retry after `18`.
  - `test_authenticate_key.py`: missing key, unknown key and inactive organisation all raise `invalid_api_key`; a good key touches `last_used_at` with the clock time.
  - `test_meter_request.py`: under the limit passes; at the minute limit raises `rate_limited` with `retry_after == 18` **and** `uow.commits == 1`; at the monthly limit raises `quota_exceeded` and commits; first hit of a new minute drops older minute buckets.
  - `test_upgrades.py` / `test_request_upgrade.py`: free plan rejected; missing plan rejected; second pending rejected; good request stored with trimmed reference.
  - `test_decide_upgrade.py`: approve moves the organisation to the plan and sets `decided_at`; deciding twice raises `ValueError`.
  - `test_report_place.py`: unknown place raises `NotFound("not_found", "That place does not exist.")`.
  - `tests/integration/test_usage_recorded.py::test_partner_call_records_usage_event`: one `/v1/classes` call adds one `usage_events` row with endpoint `/v1/classes`.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement domain, application, infrastructure (the counter upsert SQL and the PostGIS query copied verbatim), routes. `app/security.py` becomes a shim re-exporting `metered_tenant`, `require_tenant` from `app.partners.api.deps` and `IpRateLimiter`, `client_ip` from shared.
- [ ] **Step 4:** Swap the diagnosis route to `get_referrals`. Add `app.advisory` and `app.partners` to the contracts (layers, pure core, isolation). Run full suite and `lint-imports`. Expected: PASS.
- [ ] **Step 5:** Commit: `refactor: advisory and partners contexts`.

### Task 6: Fieldwork domain

**Files:**
- Create: `app/fieldwork/domain/phone.py`, `sign_in.py`, `access.py`, `scans.py`, `reports.py`
- Test: `tests/unit/fieldwork/test_phone.py`, `test_sign_in_rules.py`, `test_access.py`, `test_scans_rules.py`, `test_reports_rules.py`

**Interfaces:**
- Produces:
  - `normalise_phone(raw: str, country_code: str) -> str` raising `Invalid("invalid_phone", "Enter a valid phone number.")`.
  - `SignInPolicy(ttl_minutes: int, max_attempts: int, max_per_window: int, window_minutes: int, session_days: int)`; `new_code() -> str` (6 digits); `code_digest(secret: str, phone: str, code: str) -> str` (HMAC-SHA256 of `f"{phone}:{code}"`); `codes_match(stored: str, secret, phone, code) -> bool` (constant time); `new_session_token() -> tuple[str, str]` (token, SHA-256 hash); `token_hash(token) -> str`.
  - `WorkerAccess(worker_id: int, tenant_id: int, name: str, phone: str, role: str, active: bool, organisation: str, org_active: bool, plan: str, worker_tools: bool)`; `require_signed_in(access | None)` raising `Unauthorized("not_signed_in", "Sign in again.")`; `require_paid(access)` raising `PaymentRequired("plan_required", "Farmer records need a paid plan. Ask your admin to upgrade.")`; `require_admin(access)` raising `Forbidden("admin_only", "Only your organisation's admin can do this.")`.
  - `first_class(findings: list[dict]) -> str | None`.
  - `report_range(start: date | None, end: date | None, today: date) -> tuple[datetime, datetime]` raising `Invalid("invalid_range", "The start date is after the end date.")`; `csv_cell(value) -> str`; `search_pattern(q: str) -> str` (strips `%` and `_`, wraps in `%`).

- [ ] **Step 1: Write failing tests**:
  - phone: `"0772 123 456"`, `"772123456"`, `"256772123456"`, `"+256772123456"`, `"00256772123456"` all give `"+256772123456"`; `"12ab"` raises `invalid_phone`.
  - sign-in: code is 6 digits; digest differs per phone; `codes_match` true and false cases; token hash matches.
  - access: inactive worker or organisation raises `not_signed_in`; free plan raises `plan_required`; worker role raises `admin_only`; admin passes.
  - reports: no dates gives `2000-01-01T00:00` to end of today; start after end raises `invalid_range`; `csv_cell("=SUM(A1)") == "'=SUM(A1)"`, `csv_cell(None) == ""`, `csv_cell("Kasubi") == "Kasubi"`; `search_pattern("a%b_c") == "%abc%"`.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `pytest tests/unit/fieldwork -v`. Expected: PASS.
- [ ] **Step 5:** Commit: `refactor: fieldwork domain rules`.

### Task 7: Fieldwork use cases

**Files:**
- Create: `app/fieldwork/application/ports.py`, `sign_in.py` (`RequestSignInCode`, `VerifySignInCode`, `SignOut`, `CurrentWorker`), `farmers.py` (`SaveFarmer`, `DeleteFarmer`, `GetFarmer`), `scans.py` (`SyncScan`)
- Test: `tests/unit/fieldwork/fakes.py`, `test_request_code.py`, `test_verify_code.py`, `test_farmers.py`, `test_sync_scan.py`

**Interfaces:**
- Consumes: Task 6.
- Produces:
  - Ports: `CodeSender.send(phone, code)`; `SignInCodes` (`count_since(phone, since) -> int`, `add(phone, code_hash, expires_at)`, `latest_open(phone, now) -> CodeRecord | None` locked for update, `save(CodeRecord)`); `Workers.find_access(phone=None, worker_id=None) -> WorkerAccess | None`; `Sessions` (`add(worker_id, token_hash, expires_at)`, `find(token_hash, now) -> (session_id, WorkerAccess) | None`, `delete(session_id)`); `Farmers` (`get(farmer_id) -> FarmerRecord | None`, `add`, `save`, `delete`); `Scans` (`by_client_id(tenant_id, client_id) -> ScanRecord | None`, `add(ScanRecord) -> ScanRecord` raising `DuplicateScan` on unique violation).
  - `CodeRecord(id, code_hash, attempts, consumed_at)`; `FarmerRecord` and `ScanRecord` dataclasses with today's column names.
  - `RequestSignInCode(uow, sender, clock, policy, secret)(phone: str) -> None`. Raises `RateLimited("rate_limited", "Too many codes requested. Wait a few minutes.")`. Sends only to active workers of active organisations; stores the code either way.
  - `VerifySignInCode(uow, clock, policy, secret)(phone, code) -> tuple[str, WorkerAccess]`. Raises `Unauthorized("invalid_code", "The code is wrong or has expired.")`, committing the attempt **before** raising.
  - `SyncScan(uow)(access, farmer_id, scan_in: ScanRecord) -> tuple[ScanRecord, bool]` (bool = newly created). Another organisation's farmer raises `NotFound("not_found", "That farmer does not exist.")`.
  - `GetFarmer`, `SaveFarmer(uow, normalise)`, `DeleteFarmer(uow)` enforce the same cross-organisation not-found rule.

- [ ] **Step 1: Write failing tests** with in-memory fakes and `FixedClock`:
  - request: unknown number stores a code but sends nothing; known worker gets a 6-digit code; fourth request in 10 minutes raises `rate_limited`; inactive organisation gets nothing sent.
  - verify: right code returns a token and consumes the code; wrong code raises `invalid_code` with `attempts == 1` **and** `uow.commits == 1`; sixth try after five wrong raises even with the right code; expired code raises.
  - farmers: other organisation's farmer raises `not_found`; phone is normalised on save.
  - sync: first call returns created `True`; same `client_id` returns the stored scan with `False`; `DuplicateScan` from the repository (race) returns the stored scan with `False`; `primary_class` is the first finding's `class_id`.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `pytest tests/unit/fieldwork -v`. Expected: PASS.
- [ ] **Step 5:** Commit: `refactor: fieldwork use cases`.

### Task 8: Fieldwork infrastructure and API

**Files:**
- Create: `app/fieldwork/infrastructure/{repositories,queries,senders,unit_of_work}.py` (`LogSender` moves to `senders.py`; report summary and CSV rows queries in `queries.py`)
- Create: `app/fieldwork/api/{schemas,deps,routes}.py` (all `/app/v1/auth/*`, `/me`, `/farmers*`, `/reports/*` routes, same paths, same status codes)
- Create: `app/wiring.py`: `organisation_for_tenant(session, tenant_id)` adapter if fieldwork queries need plan data outside the joined ORM rows; otherwise omit and note why in the commit message.
- Modify: `app/main.py` includes the fieldwork router; delete `app/routers/workers.py` and `app/workers_auth.py` (keep a shim `app/workers_auth.py` exporting `get_sender`, `normalise_phone` only until Task 10)
- Modify: `tests/integration/test_workers.py:8` import to `from app.fieldwork.api.deps import get_sender` and `from app.fieldwork.domain.phone import normalise_phone`
- Test: `tests/integration/test_sender_override.py`

**Interfaces:**
- Consumes: Tasks 6 and 7; `app.shared.api.rate_limit.rate_limited` as router dependency.
- Produces: `get_sender(settings) -> CodeSender` raising `Unavailable("sign_in_unavailable", "Sign-in codes cannot be sent right now.")` for unknown senders; `current_session`, `current_worker`, `paid_worker`, `admin_worker` dependencies returning `WorkerAccess` (routes that used ORM `Worker` attributes now use `WorkerAccess` fields; response bodies unchanged). Partners routes for upgrades depend on `current_worker` from here.

- [ ] **Step 1: Write failing test** `test_sender_override.py::test_override_receives_code`: override `get_sender` with a fake, request a code for a seeded worker, assert the fake got exactly one 6-digit code.
- [ ] **Step 2:** Run. Expected: FAIL (import).
- [ ] **Step 3:** Implement. Repositories map ORM rows to `WorkerAccess`, `CodeRecord`, `FarmerRecord`, `ScanRecord`. `Scans.add` turns `IntegrityError` into `DuplicateScan` after rollback.
- [ ] **Step 4:** Add `app.fieldwork` to the contracts. Run full suite and `lint-imports`. Expected: PASS, including all 22 worker integration tests unchanged.
- [ ] **Step 5:** Commit: `refactor: fieldwork infrastructure and routes`.

### Task 9: Distribution context, CLI and admin

**Files:**
- Create: `app/distribution/domain/versions.py` (`version_key`, `pick_latest(packs: list[PackInfo], app_version: str) -> list[PackInfo]`), `app/distribution/domain/packs.py` (`PackInfo`, `next_content_version(existing: list[str]) -> str`, `model_pack_key(name, version) -> str`, `check_model_files(card_dict, actual_sha) -> None` raising `ValueError` on mismatch)
- Create: `app/distribution/application/{ports,publish_content,publish_model,latest_packs}.py`
- Create: `app/distribution/infrastructure/{repositories,content_database,unit_of_work}.py` (`_write_content_database` moves to `content_database.py`, reading through a `ContentSource` port that an advisory adapter in `app/wiring.py` implements)
- Create: `app/distribution/api/{schemas,deps,routes}.py` (`/app/v1/packs/latest`, `/app/v1/packs/{id}/download`)
- Modify: `app/cli.py` to call `IssueKey`, `PublishContent`, `PublishModel`, and new `SeedContent` / `ImportPlaces` / `CreateWorker` use cases in their areas (advisory: seed classes, advice, places; partners: seed plans; fieldwork: create worker). Keep `seed(db, content_dir)`, `create_key(db, slug, name, plan)`, `create_worker(db, slug, phone, name, role)` as thin functions with the same signatures, because integration tests import them.
- Modify: `app/admin.py` to import ORM classes from each area and call `IssueKey`, `DecideUpgrade`, `PublishContent`
- Test: `tests/unit/distribution/test_versions.py`, `test_publish_model.py`

**Interfaces:**
- Consumes: earlier tasks' use cases.
- Produces: `PublishContent(uow, store, source: ContentSource)() -> PackInfo`; `PublishModel(uow, store, model_dir: Path)(source: Path, min_app_version: str = "0.0.0") -> PackInfo`; `LatestPacks(uow)(app_version: str) -> list[PackInfo]`.

- [ ] **Step 1: Write failing tests**: `version_key("1.10.0") > version_key("1.9.3")`; `version_key("1.x")` raises `ValueError`; `pick_latest` skips packs whose `min_app_version` is above the app and keeps the highest version per `(kind, name)`; `next_content_version(["1", "9", "10"]) == "11"` and `([]) == "1"`; `publish_model` with a card whose `sha256` does not match raises `ValueError` and stores nothing; publishing retires the previous live version of the same model.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement, then move CLI and admin onto the use cases.
- [ ] **Step 4:** Add `app.distribution` to the contracts. Run full suite and `lint-imports`. Manually: `env -u PYTHONPATH uv run python -m app.cli --help` lists the same 6 commands.
- [ ] **Step 5:** Commit: `refactor: distribution context, CLI and admin on use cases`.

### Task 10: Remove old modules and verify end to end

**Files:**
- Delete: `app/models.py`, `app/schemas.py`, `app/security.py`, `app/workers_auth.py`, `app/inference.py`, `app/verdict.py`, `app/packs.py`, `app/errors.py`, `app/config.py`, `app/db.py`, `app/storage.py`, `app/routers/`
- Modify: every remaining import to the new paths (`grep -rn "from app\.\(models\|schemas\|security\|workers_auth\|inference\|verdict\|packs\|errors\|config\|db\|storage\|routers\)" app tests migrations` must print nothing)
- Modify: `backend/README.md` (new layout section, how to add a use case test-first, `lint-imports`), `docs/PROGRESS.md` (backend line and test counts)

- [ ] **Step 1:** Delete the shims and fix imports.
- [ ] **Step 2:** Run the full suite and `lint-imports`. Expected: all pass, 77 integration tests among them.
- [ ] **Step 3:** Run the autogenerate check from Global Constraints. Expected: empty; delete the file.
- [ ] **Step 4:** Rebuild and restart: `docker compose up -d --build api`, then `curl -s localhost:8000/healthz` shows `"status": "ok"` and the three models; log in to `/admin`, open the Upgrade requests list; `curl` `/v1/classes` with a key returns 15 classes.
- [ ] **Step 5:** Update README and PROGRESS. Commit: `refactor: remove old backend modules and document the new layout`.
- [ ] **Step 6:** Use superpowers:finishing-a-development-branch.
