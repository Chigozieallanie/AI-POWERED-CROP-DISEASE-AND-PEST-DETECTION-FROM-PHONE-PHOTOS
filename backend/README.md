# Crop backend

FastAPI service with PostgreSQL and PostGIS. It provides the partner API, the phone app's update endpoints, and the staff admin site. The phone app does not need this server for diagnosis.

## Run

The API runs in Docker and uses a PostgreSQL server with PostGIS on the host machine, which it reaches through `host.docker.internal`. Create its role and database once, as a superuser, replacing the password:

```bash
psql -h 127.0.0.1 -U postgres -c "CREATE ROLE crop LOGIN PASSWORD 'change-me'"
psql -h 127.0.0.1 -U postgres -c "CREATE DATABASE crop OWNER crop"
psql -h 127.0.0.1 -U postgres -d crop -c "CREATE EXTENSION postgis"
```

Then put the same password in `.env` as `DB_PASSWORD` and in `DATABASE_URL`, and start the API. It runs the migrations when it starts.

```bash
cp .env.example .env        # then replace every value
docker compose up -d --build
docker compose exec api python -m app.cli seed
docker compose exec api python -m app.cli publish-content
```

- API docs: http://127.0.0.1:8010/docs
- Admin site: http://127.0.0.1:8010/admin

## Staff commands

Run inside the `api` container with `python -m app.cli`:

| Command | Purpose |
|---|---|
| `seed` | Load plans, classes, advice and sample places |
| `create-key --slug acme --name "Acme" --plan starter` | Create an organisation if needed, and print its API key once |
| `import-places file.csv` | Add places. Columns match `content/sample_places.csv`. |
| `create-worker --slug acme --phone 0772123456 --name "Amina" --role admin` | Add a paid-tier worker who signs in by phone |
| `publish-content` | Build a new content pack for phones |
| `publish-model path/` | Install a trained model folder (`model.tflite`, `model_card.json`), then restart the API |

## Test

The tests need a `crop_test` database with PostGIS and a `crop_tester` role on the local PostgreSQL server. Create them once as a superuser:

```bash
psql -h 127.0.0.1 -U postgres -c "CREATE ROLE crop_tester LOGIN PASSWORD 'test-only' SUPERUSER"
psql -h 127.0.0.1 -U postgres -c "CREATE DATABASE crop_test OWNER crop_tester"
psql -h 127.0.0.1 -U postgres -d crop_test -c "CREATE EXTENSION postgis"
env -u PYTHONPATH uv run pytest
```

The tests connect to `127.0.0.1:5432` by default. Set `TEST_DATABASE_URL` to use another server.

`env -u PYTHONPATH` is only needed on machines where ROS adds its packages to the Python path.

## Paid tier

Workers sign in with a 6-digit code sent to their phone. Only numbers that staff or `create-worker` added can sign in. Farmer records, scan sync and reports need a plan with `worker_tools`. Organisations upgrade by paying with mobile money and sending the transaction reference. Staff check the payment, then use **Approve** on the request in the admin site.

Sign-in codes are written to the server log while `OTP_SENDER=log`. That is for development only. Connect a real SMS or phone-verification provider before real workers sign in.

## Production notes

- Run one server process. The app rate limiter and each model interpreter live in memory.
- Keep access logs off, because query strings can hold partner coordinates.
- Put HTTPS and an upload size limit in front of the service, for example with nginx or Caddy. Set the proxy to forward client IPs, or per-IP limits will apply to the proxy.
- Quality-check limits in `app/config.py` are starting values. Tune them on real phone photos.
