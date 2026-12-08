"""Build the database ERD from the live schema.

Reads tables, columns and constraints from the PostgreSQL database named by
DATABASE_URL (from the environment or backend/.env) with psql and pg_dump,
then writes:

  schema.sql      schema-only pg_dump
  cropcheck.dbml  paste into https://dbdiagram.io to export PNG/PDF
  ERD.md          Mermaid diagram that GitHub renders
  erd.svg         the drawn diagram
  index.html      shareable page: diagram plus a column reference

Run from the repository root:  python docs/erd/generate_erd.py
"""

import glob
import html
import json
import os
import shutil
import subprocess
from pathlib import Path
from urllib.parse import unquote, urlsplit

OUT = Path(__file__).resolve().parent
BACKEND = OUT.parent.parent / "backend"
SKIP = ("spatial_ref_sys", "alembic_version", "geography_columns", "geometry_columns")


def database_url() -> str:
    url = os.environ.get("DATABASE_URL")
    if not url and (BACKEND / ".env").exists():
        for line in (BACKEND / ".env").read_text(encoding="utf-8").splitlines():
            if line.startswith("DATABASE_URL="):
                url = line.split("=", 1)[1].strip()
    if not url:
        raise SystemExit("Set DATABASE_URL or add it to backend/.env")
    return url


def pg_tool(name: str) -> str:
    """Find psql or pg_dump on PATH, or in a Windows PostgreSQL install."""
    found = shutil.which(name)
    if found:
        return found
    installs = sorted(glob.glob(f"C:/Program Files/PostgreSQL/*/bin/{name}.exe"),
                      key=lambda p: int(Path(p).parts[-3]) if Path(p).parts[-3].isdigit() else 0)
    if installs:
        return installs[-1]
    raise SystemExit(f"{name} not found: install the PostgreSQL client tools")


def pg_run(tool: str, *args: str) -> str:
    # Pass the password through the environment, not the command line.
    u = urlsplit(database_url().replace("+psycopg", ""))
    env = dict(os.environ, PGPASSWORD=unquote(u.password or ""))
    conn = ["-h", u.hostname or "127.0.0.1", "-p", str(u.port or 5432), "-U", unquote(u.username or ""),
            "-d", u.path.lstrip("/")]
    out = subprocess.run([pg_tool(tool), *conn, *args], env=env, check=True, capture_output=True, text=True,
                         encoding="utf-8").stdout
    return out.replace("\r\n", "\n")


def psql(sql: str) -> str:
    return pg_run("psql", "-At", "-v", "ON_ERROR_STOP=1", "-c", sql).strip()


def load():
    skip = ",".join(f"'{t}'" for t in SKIP)
    cols = json.loads(psql(f"""
        select json_agg(x order by x.t, x.pos) from (
          select c.table_name t, c.column_name c, c.ordinal_position pos,
                 case when c.data_type='USER-DEFINED' then c.udt_name else c.data_type end dt,
                 c.character_maximum_length len, c.is_nullable='YES' nullable,
                 c.column_default dflt, c.is_generated='ALWAYS' generated
          from information_schema.columns c
          where c.table_schema='public' and c.table_name not in ({skip})) x"""))
    cons = json.loads(psql(f"""
        select json_agg(x) from (
          select conrelid::regclass::text t, contype k, conname n,
                 (select json_agg(attname order by array_position(conkey, attnum)) from pg_attribute
                   where attrelid=conrelid and attnum=any(conkey)) cols,
                 confrelid::regclass::text ref,
                 (select json_agg(attname order by array_position(confkey, attnum)) from pg_attribute
                   where attrelid=confrelid and attnum=any(confkey)) refcols,
                 confdeltype del
          from pg_constraint
          where connamespace='public'::regnamespace and contype in ('p','u','f')
            and conrelid::regclass::text not in ({skip})) x"""))
    idx = json.loads(psql("""
        select json_agg(x) from (select tablename t, indexname n, indexdef d from pg_indexes
        where schemaname='public' and indexname like 'ix_%') x"""))
    head = psql("select version_num from alembic_version")
    return cols, cons, idx, head


SHORT = {
    "character varying": "varchar", "timestamp with time zone": "timestamptz", "integer": "int",
    "double precision": "float8", "boolean": "bool",
}

# Allowed values of the string "enum" columns (stored as varchar(32), checked in the app).
ENUMS = {
    "crop": "cassava | maize",
    "classes.kind": "disease | pest | healthy",
    "classes.referral_type": "dealer | clean_cuttings | extension_office",
    "places.type": "dealer | clean_cuttings | extension_office",
    "api_keys.status": "active | revoked",
    "advice.review_status": "unreviewed | reviewed",
    "model_versions.status": "draft | live | retired",
    "packs.kind": "content | model",
    "reports.status": "open | resolved",
    "workers.role": "worker | admin",
    "upgrade_requests.status": "pending | approved | rejected",
}
NOTES = {
    "places.location": "Generated from longitude/latitude, GiST index",
    "farmer_scans.primary_class": "Holds a classes.id (no foreign key)",
    "contributions.predicted_class": "Holds a classes.id (no foreign key)",
    "farmer_scans.model_version": "Model version string",
    "diagnosis_log.model_version": "Model version string",
    "farmer_scans.client_id": "Id from the phone; unique per tenant",
    "usage_counters.bucket": "month:YYYY-MM or minute:… window",
    "plans.features": "e.g. worker_tools, white_label",
    "api_keys.key_hash": "SHA-256; the key itself is never stored",
}
ABOUT = {
    "plans": "Subscription plans: monthly quota, rate limit, price in UGX and feature flags.",
    "tenants": "Partner organisations. API keys, workers, farmers and usage all belong to one.",
    "api_keys": "Hashed partner API keys. Only the prefix is shown to staff.",
    "usage_counters": "Request counts per tenant per month or minute, for quotas and rate limits.",
    "usage_events": "One row per partner API request: endpoint, status and latency.",
    "diagnosis_log": "Partner diagnosis results. Holds no images and no coordinates, by design.",
    "upgrade_requests": "Plan upgrades paid by mobile money, which staff approve or reject.",
    "workers": "Paid-tier users, such as extension workers, who sign in by phone.",
    "worker_sessions": "Hashed sign-in tokens for workers.",
    "otp_codes": "Hashed 6-digit sign-in codes, keyed by phone number rather than worker.",
    "farmers": "Farmers recorded by a tenant's workers.",
    "farmer_scans": "Diagnosis results synced from the app. No photos and no coordinates.",
    "classes": "Diseases, pests and healthy states per crop, with text ids.",
    "advice": "Advice for each class in each language, with its review status.",
    "places": "Help locations: dealers, clean-cutting sources and extension offices.",
    "reports": "Reports from app users about a place's details.",
    "model_versions": "Trained model files with their checksum and metrics.",
    "packs": "Content and model packs that phones download.",
    "contributions": "Photos people chose to share for training, with the consent version.",
}

ZONES = [
    ("Organisations and billing", ["plans", "tenants", "api_keys", "usage_counters", "usage_events",
                                   "diagnosis_log", "upgrade_requests"]),
    ("Paid tier: workers and farmers", ["workers", "worker_sessions", "otp_codes", "farmers", "farmer_scans"]),
    ("Content and app updates", ["classes", "advice", "contributions", "places", "reports",
                                 "model_versions", "packs"]),
]

# Diagram layout: column of each table, top to bottom.
COLS = [
    ["api_keys", "usage_counters", "usage_events", "diagnosis_log"],
    ["plans", "tenants", "upgrade_requests"],
    ["workers", "farmers", "farmer_scans"],
    ["worker_sessions", "otp_codes"],
    ["classes", "advice", "contributions"],
    ["places", "reports", "model_versions", "packs"],
]
X0, CW, GAP, Y0, VGAP, HEAD, ROW = 40, 270, 70, 100, 40, 30, 20

# (child, column, parent, child side, parent side, lane x) for each drawn link.
EDGES = [
    ("api_keys", "tenant_id", "tenants", "R", "L", 316),
    ("usage_counters", "tenant_id", "tenants", "R", "L", 325),
    ("usage_events", "tenant_id", "tenants", "R", "L", 334),
    ("diagnosis_log", "tenant_id", "tenants", "R", "L", 343),
    ("upgrade_requests", "plan_id", "plans", "L", "L", 356),
    ("tenants", "plan_id", "plans", "L", "L", 368),
    ("upgrade_requests", "tenant_id", "tenants", "R", "R", 660),
    ("upgrade_requests", "requested_by", "workers", "R", "L", 672),
    ("farmer_scans", "tenant_id", "tenants", "L", "R", 684),
    ("farmers", "tenant_id", "tenants", "L", "R", 696),
    ("workers", "tenant_id", "tenants", "L", "R", 708),
    ("farmers", "created_by", "workers", "R", "R", 1002),
    ("farmer_scans", "farmer_id", "farmers", "R", "R", 1014),
    ("farmer_scans", "worker_id", "workers", "R", "R", 1026),
    ("worker_sessions", "worker_id", "workers", "L", "R", 1044),
    ("farmer_scans", "primary_class", "classes", "R", "L", 1362),
    ("contributions", "predicted_class", "classes", "L", "L", 1376),
    ("advice", "class_id", "classes", "L", "L", 1388),
    ("reports", "place_id", "places", "R", "R", 2030),
]


def build_model(cols, cons):
    tables = {}
    for c in cols:
        tables.setdefault(c["t"], []).append(c)
    pk, uq, fk = {}, {}, {}
    for k in cons:
        if k["k"] == "p":
            pk[k["t"]] = k["cols"]
        elif k["k"] == "u":
            uq.setdefault(k["t"], []).append(k["cols"])
        else:
            fk[(k["t"], k["cols"][0])] = (k["ref"], k["refcols"][0], {"c": "cascade", "n": "set null"}.get(k["del"], ""))
    return tables, pk, uq, fk


def typ(c, short=True):
    dt = SHORT.get(c["dt"], c["dt"]) if short else c["dt"]
    if c["dt"] == "geography":
        return "geography(Point,4326)"
    return f"{dt}({c['len']})" if c["len"] else dt


def keys(t, c, pk, uq, fk):
    out = []
    if c in pk.get(t, []):
        out.append("PK")
    if (t, c) in fk:
        out.append("FK")
    if any(c in u for u in uq.get(t, [])):
        out.append("UQ")
    return out


def note(t, c):
    return ENUMS.get(f"{t}.{c}") or (ENUMS["crop"] if c == "crop" else "") or NOTES.get(f"{t}.{c}", "")


# ---------------------------------------------------------------- outputs

def q(text):
    return text.replace("\\", "\\\\").replace("'", "\\'")


def write_dbml(tables, pk, uq, fk, idx):
    lines = ["// CropCheck backend schema. Paste into https://dbdiagram.io to view or export.", ""]
    for zone, names in ZONES:
        lines.append(f"TableGroup \"{zone}\" {{\n" + "".join(f"  {n}\n" for n in names) + "}\n")
    for t in sorted(tables):
        lines.append(f"Table {t} {{")
        for c in tables[t]:
            attrs = []
            if c["c"] in pk.get(t, []) and len(pk[t]) == 1:
                attrs.append("pk")
            if c["dflt"] and c["dflt"].startswith("nextval"):
                attrs.append("increment")
            if not c["nullable"]:
                attrs.append("not null")
            if [c["c"]] in uq.get(t, []):
                attrs.append("unique")
            if c["dflt"] and not c["dflt"].startswith("nextval"):
                attrs.append(f"default: `{c['dflt']}`")
            n = note(t, c["c"])
            if n:
                attrs.append(f"note: '{q(n)}'")
            dt = {"int": "integer", "bool": "boolean"}.get(typ(c).split("(")[0], typ(c))
            dt = "geography" if c["dt"] == "geography" else dt
            lines.append(f"  {c['c']} {dt}" + (f" [{', '.join(attrs)}]" if attrs else ""))
        multi = [u for u in uq.get(t, []) if len(u) > 1]
        extra = [i for i in idx if i["t"] == t and "gist" not in i["d"]]
        if len(pk.get(t, [])) > 1 or multi or extra:
            lines.append("  indexes {")
            if len(pk.get(t, [])) > 1:
                lines.append(f"    ({', '.join(pk[t])}) [pk]")
            for u in multi:
                lines.append(f"    ({', '.join(u)}) [unique]")
            for i in extra:
                inner = i["d"].split("(", 1)[1].rstrip(")")
                lines.append(f"    ({inner}) [name: '{i['n']}']")
            lines.append("  }")
        lines.append(f"  Note: '{q(ABOUT.get(t, ''))}'")
        lines.append("}\n")
    for (t, c), (r, rc, d) in sorted(fk.items()):
        lines.append(f"Ref: {t}.{c} > {r}.{rc}" + (f" [delete: {d}]" if d else ""))
    (OUT / "cropcheck.dbml").write_text("\n".join(lines) + "\n", encoding="utf-8")


def mermaid(tables, pk, uq, fk):
    m = ["erDiagram"]
    for (t, c), (r, rc, d) in sorted(fk.items()):
        nullable = next(x for x in tables[t] if x["c"] == c)["nullable"]
        m.append(f"    {r} {'|o' if nullable else '||'}--o{{ {t} : \"{c}\"")
    m.append('    classes |o..o{ farmer_scans : "primary_class (no FK)"')
    m.append('    classes |o..o{ contributions : "predicted_class (no FK)"')
    for t in sorted(tables):
        m.append(f"    {t} {{")
        for c in tables[t]:
            k = ",".join("UK" if x == "UQ" else x for x in keys(t, c["c"], pk, uq, fk))
            dt = typ(c).split("(")[0]
            n = note(t, c["c"]).replace('"', "'")
            m.append(f"        {dt} {c['c']}" + (f" {k}" if k else "") + (f' "{n}"' if n else ""))
        m.append("    }")
    return "\n".join(m)


def write_md(mm, head, tables, fk):
    md = f"""# CropCheck database ERD

Generated from the live schema at Alembic revision `{head}` by `generate_erd.py`.
{len(tables)} tables, {len(fk)} foreign keys. PostGIS adds `spatial_ref_sys`, which is left out.

Dashed lines are columns that hold another table's id without a foreign key.

Other formats in this folder: `erd.svg` (drawing), `cropcheck.dbml` (paste into
[dbdiagram.io](https://dbdiagram.io) to export PNG or PDF), `schema.sql` (schema-only dump), `index.html` (page).

```mermaid
{mm}
```
"""
    (OUT / "ERD.md").write_text(md, encoding="utf-8")


def layout(tables):
    pos = {}
    for i, col in enumerate(COLS):
        y = Y0
        for t in col:
            h = HEAD + ROW * len(tables[t])
            pos[t] = (X0 + i * (CW + GAP), y, h)
            y += h + VGAP
    return pos


def row_y(pos, tables, t, c):
    x, y, _ = pos[t]
    i = [k["c"] for k in tables[t]].index(c)
    return y + HEAD + i * ROW + ROW / 2


def svg(tables, pk, uq, fk):
    pos = layout(tables)
    W = X0 + len(COLS) * (CW + GAP) - GAP + 50
    H = max(y + h for _, y, h in pos.values()) + 40
    e = html.escape
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" role="img" '
           f'aria-label="Entity relationship diagram of the CropCheck database: {len(tables)} tables in three groups, '
           f'with tenants at the centre of the organisation, billing and paid-tier tables." '
           f'font-family="Inter, Segoe UI, Arial, sans-serif" font-size="12">']
    # zones
    zx = [(0, 2), (2, 4), (4, 6)]
    fills = ["#e9edf0", "#f6f7f8", "#e9edf0"]
    for (zone, _), (a, b), f in zip(ZONES, zx, fills):
        x1 = X0 + a * (CW + GAP) - 25
        x2 = X0 + b * (CW + GAP) - GAP + (45 if b == 6 else 25)
        out.append(f'<rect class="zone" x="{x1}" y="20" width="{x2 - x1}" height="{H - 30}" rx="10" fill="{f}"/>')
        out.append(f'<text class="zt" x="{x1 + 20}" y="62" font-size="18" font-weight="700" fill="#111">{e(zone)}</text>')
    # edges under the boxes
    marks = []
    for child, col, parent, cs, ps, lane in EDGES:
        cx, _, _ = pos[child]
        px, _, _ = pos[parent]
        sx = cx + (CW if cs == "R" else 0)
        tx = px + (CW if ps == "R" else 0)
        sy = row_y(pos, tables, child, col)
        ty = row_y(pos, tables, parent, "id")
        logical = (child, col) not in fk
        dash = ' stroke-dasharray="5 4"' if logical else ""
        colr = "#7a838b" if logical else "#111"
        out.append(f'<path d="M{sx} {sy} H{lane} V{ty} H{tx}" fill="none" stroke="{colr}" stroke-width="1.4"{dash}/>')
        nullable = next(x for x in tables[child] if x["c"] == col)["nullable"]
        marks.append(crow(sx, sy, 1 if cs == "R" else -1, colr))
        marks.append(one(tx, ty, 1 if ps == "R" else -1, colr, nullable))
    # tables
    for t, (x, y, h) in pos.items():
        hub = t == "tenants"
        hd = "#e8251a" if hub else "#111"
        out.append(f'<g class="tbl"><rect x="{x}" y="{y}" width="{CW}" height="{h}" rx="6" fill="#fff" stroke="{hd}" stroke-width="{2 if hub else 1.2}"/>')
        out.append(f'<path d="M{x} {y + HEAD} V{y + 6} a6 6 0 0 1 6 -6 H{x + CW - 6} a6 6 0 0 1 6 6 V{y + HEAD} Z" fill="{hd}"/>')
        out.append(f'<text x="{x + 12}" y="{y + 20}" font-size="14" font-weight="700" fill="#fff">{e(t)}</text>')
        for i, c in enumerate(tables[t]):
            ry = y + HEAD + i * ROW
            if i % 2:
                out.append(f'<rect x="{x + 1}" y="{ry}" width="{CW - 2}" height="{ROW}" fill="#f3f5f6"/>')
            k = keys(t, c["c"], pk, uq, fk)
            ink = "#8a9299" if c["nullable"] else "#111"
            out.append(f'<text x="{x + 10}" y="{ry + 14}" font-size="10" font-weight="700" fill="#e8251a">{" ".join(k)}</text>')
            out.append(f'<text x="{x + 62}" y="{ry + 14}" fill="{ink}" font-weight="{600 if "PK" in k else 400}">{e(c["c"])}</text>')
            out.append(f'<text x="{x + CW - 10}" y="{ry + 14}" text-anchor="end" fill="#5c656d">{e(typ(c))}</text>')
        out.append("</g>")
    out.extend(marks)
    # legend in the free space under otp_codes
    lx, ly = X0 + 3 * (CW + GAP), pos["otp_codes"][1] + pos["otp_codes"][2] + 50
    out.append(f'<g class="legend"><rect x="{lx}" y="{ly}" width="{CW}" height="196" rx="6" fill="#fff" stroke="#c4cbd1"/>')
    out.append(f'<text x="{lx + 14}" y="{ly + 26}" font-size="14" font-weight="700" fill="#111">How to read it</text>')
    rows = [("PK FK UQ", "primary, foreign, unique key"), ("grey name", "column can be null")]
    for i, (a, b) in enumerate(rows):
        yy = ly + 52 + i * 24
        out.append(f'<text x="{lx + 14}" y="{yy}" font-size="10" font-weight="700" fill="{"#e8251a" if i == 0 else "#8a9299"}">{a}</text>')
        out.append(f'<text x="{lx + 96}" y="{yy}" fill="#111">{b}</text>')
    yy = ly + 108
    out.append(f'<path d="M{lx + 14} {yy} H{lx + 80}" stroke="#111" stroke-width="1.4"/>' + crow(lx + 14, yy, -1, "#111", inner=True) + one(lx + 80, yy, 1, "#111", False, inner=True))
    out.append(f'<text x="{lx + 96}" y="{yy + 4}" fill="#111">foreign key: many to one</text>')
    yy += 28
    out.append(f'<path d="M{lx + 14} {yy} H{lx + 80}" stroke="#111" stroke-width="1.4"/>' + one(lx + 80, yy, 1, "#111", True, inner=True))
    out.append(f'<text x="{lx + 96}" y="{yy + 4}" fill="#111">circle: optional link</text>')
    yy += 28
    out.append(f'<path d="M{lx + 14} {yy} H{lx + 80}" stroke="#7a838b" stroke-width="1.4" stroke-dasharray="5 4"/>')
    out.append(f'<text x="{lx + 96}" y="{yy + 4}" fill="#111">holds an id, no foreign key</text></g>')
    out.append("</svg>")
    return "\n".join(out), W, H


def crow(x, y, d, c, inner=False):
    """'Zero or many' end at a box edge; d is the direction the line leaves the box."""
    if inner:
        d = -d
        tip, base = x - d * 0, x
        return (f'<path d="M{x} {y - 6} L{x - d * 12} {y} M{x} {y + 6} L{x - d * 12} {y}" stroke="{c}" stroke-width="1.4" fill="none"/>'
                f'<circle cx="{x - d * 17}" cy="{y}" r="4" fill="#fff" stroke="{c}" stroke-width="1.4"/>')
    return (f'<path d="M{x} {y - 6} L{x + d * 12} {y} M{x} {y + 6} L{x + d * 12} {y}" stroke="{c}" stroke-width="1.4" fill="none"/>'
            f'<circle cx="{x + d * 17}" cy="{y}" r="4" fill="#fff" stroke="{c}" stroke-width="1.4"/>')


def one(x, y, d, c, optional, inner=False):
    """'One' (||) or 'zero or one' (o|) end at a box edge."""
    if inner:
        d = -d
    s = f'<path d="M{x + d * 6} {y - 6} V{y + 6}" stroke="{c}" stroke-width="1.6"/>'
    if optional:
        s += f'<circle cx="{x + d * 15}" cy="{y}" r="4" fill="#fff" stroke="{c}" stroke-width="1.4"/>'
    else:
        s += f'<path d="M{x + d * 11} {y - 6} V{y + 6}" stroke="{c}" stroke-width="1.6"/>'
    return s


def page(svg_text, W, tables, pk, uq, fk, idx, head, mm):
    e = html.escape
    zone_html = []
    for zone, names in ZONES:
        cards = []
        for t in names:
            rows = []
            for c in tables[t]:
                k = " ".join(keys(t, c["c"], pk, uq, fk))
                ref = fk.get((t, c["c"]))
                n = note(t, c["c"])
                if ref:
                    n = f"→ {ref[0]}.{ref[1]}" + (f", on delete {ref[2]}" if ref[2] else "") + (f". {n}" if n else "")
                rows.append(f'<tr><td class="k">{k}</td><td class="c">{e(c["c"])}</td><td class="ty">{e(typ(c))}</td>'
                            f'<td class="nl">{"" if c["nullable"] else "not null"}</td><td>{e(n)}</td></tr>')
            multi = [u for u in uq.get(t, []) if len(u) > 1]
            extra = [i["n"] for i in idx if i["t"] == t]
            foot = ""
            if multi or extra or len(pk.get(t, [])) > 1:
                bits = ([f"primary key ({', '.join(pk[t])})"] if len(pk[t]) > 1 else []) + \
                       [f"unique ({', '.join(u)})" for u in multi] + [f"index {i}" for i in extra]
                foot = f'<p class="foot">{e("; ".join(bits))}</p>'
            cards.append(f'<section class="card" id="t-{t}"><h3>{t}</h3><p>{e(ABOUT[t])}</p>'
                         f'<div class="scroll"><table class="stack"><thead><tr><th>Key</th><th>Column</th><th>Type</th><th>Null</th><th>Notes</th></tr></thead>'
                         f'<tbody>{"".join(rows)}</tbody></table></div>{foot}</section>')
        zone_html.append(f'<h2>{e(zone)}</h2><div class="cards">{"".join(cards)}</div>')
    dbml = (OUT / "cropcheck.dbml").read_text(encoding="utf-8")
    nfk = len(fk)
    return f"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>CropCheck database ERD</title>
<meta name="claude:search" content="Entity relationship diagram of the CropCheck backend PostgreSQL database, drawn as linked table boxes with crow's-foot connectors and grouped into organisations and billing, paid-tier workers and farmers, and content. Below it is a column-by-column reference of every table, plus DBML and Mermaid source to copy. Also known as a database schema diagram or data model.">
<link rel="preconnect" href="https://fonts.googleapis.com"><link href="https://fonts.googleapis.com/css2?family=Inter+Tight:wght@600;700&family=Inter:wght@400;600;700&display=swap" rel="stylesheet">
<style>
/* VOICE work: a technical reference shown to colleagues
   IDEA an engineering drawing sheet: one exact plan, then the parts list
   PICTURE the full ERD, tables as boxes, crow's-foot links, three zones
   COLOUR white sheet, black ink, steel #d5dbe0 panels, alarm red for keys and the tenants hub
   TYPE Inter Tight display + Inter text
   LAYOUT title and figures across the top, drawing full width, then the parts list in two columns; one column on a phone */
:root{{color-scheme:light dark;--bg:light-dark(#fff,#16191c);--ink:light-dark(#111,#e9edf0);--mute:light-dark(#5c656d,#9aa3ab);--steel:light-dark(#d5dbe0,#262b30);--panel:light-dark(#f3f5f6,#1d2125);--red:#e8251a;--rule:light-dark(#d5dbe0,#33393f)}}
:root[data-theme=light]{{color-scheme:light}}:root[data-theme=dark]{{color-scheme:dark}}
*{{box-sizing:border-box;min-width:0}}
html,body{{margin:0}}
body{{background:var(--bg);color:var(--ink);font:16px/1.55 Inter,"Segoe UI",Arial,sans-serif;overflow-x:clip}}
.band{{padding:clamp(24px,3.5vw,48px) max(4vw,16px)}}
.wrap{{max-width:1240px;margin:0 auto}}
header{{border-top:6px solid var(--ink)}}
h1,h2,h3{{font-family:"Inter Tight",Inter,sans-serif;letter-spacing:-.02em;line-height:1.05;margin:0}}
h1{{font-size:clamp(32px,4.4vw,48px);text-wrap:balance}}
.lede{{max-width:68ch;margin:12px 0 0;color:var(--mute)}}
.top{{display:grid;grid-template-columns:minmax(0,1fr) auto;gap:24px;align-items:end}}
.figs{{display:flex;gap:28px;flex-wrap:wrap}}
.figs div{{border-left:3px solid var(--red);padding-left:10px}}
.figs b{{display:block;font:700 clamp(28px,3vw,36px)/1 "Inter Tight",sans-serif;white-space:nowrap}}
.figs span{{font-size:13px;color:var(--mute)}}
.sheet{{background:var(--steel);padding:16px max(2vw,12px) 12px}}
.bar{{display:flex;gap:8px;flex-wrap:wrap;align-items:center;max-width:1240px;margin:0 auto 10px}}
.bar p{{margin:0 auto 0 0;font-size:14px;color:var(--mute)}}
button{{font:600 14px Inter,sans-serif;min-height:44px;padding:0 16px;border-radius:6px;border:1.5px solid var(--ink);background:var(--bg);color:var(--ink);cursor:pointer}}
button[aria-pressed=true]{{background:var(--ink);color:var(--bg)}}
button:focus-visible{{outline:3px solid var(--red);outline-offset:2px}}
.draw{{overflow:auto;background:#fff;border-radius:8px;max-height:82vh}}
.draw svg{{display:block;width:100%;height:auto}}
.draw.full svg{{width:{W}px;max-width:none}}
figcaption{{max-width:1240px;margin:10px auto 0;font-size:14px;color:var(--mute)}}
h2{{font-size:28px;margin:40px 0 16px;padding-top:12px;border-top:2px solid var(--ink)}}
h2:first-child{{margin-top:0}}
.cards{{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,540px),1fr));gap:20px}}
.card{{background:var(--panel);border-radius:8px;padding:18px}}
.card h3{{font-size:20px}}
.card h3::before{{content:"";display:inline-block;width:10px;height:10px;background:var(--red);margin-right:8px;vertical-align:2px}}
.card p{{margin:6px 0 10px;font-size:15px}}
.card .foot{{font-size:13px;color:var(--mute);margin:8px 0 0}}
table{{border-collapse:collapse;width:100%;font-size:14px}}
th{{text-align:left;font-weight:600;color:var(--mute);border-bottom:1.5px solid var(--ink);padding:4px 8px 4px 0}}
td{{border-bottom:1px solid var(--rule);padding:5px 8px 5px 0;vertical-align:top}}
td.k{{color:var(--red);font-weight:700;font-size:12px;white-space:nowrap}}
td.c{{font-weight:600}}
td.ty,td.nl{{color:var(--mute);white-space:nowrap}}
pre{{overflow-x:auto;background:var(--panel);padding:14px;border-radius:8px;font-size:13px;max-height:420px}}
details{{margin-top:14px}}
summary{{cursor:pointer;font-weight:600;min-height:44px;display:flex;align-items:center;gap:12px}}
.scroll{{overflow-x:auto}}
footer{{font-size:14px;color:var(--mute)}}
@media(max-width:700px){{.top{{grid-template-columns:1fr}}}}
@media(max-width:600px){{table{{font-size:13px}}.stack thead{{display:none}}.stack tr{{display:grid;padding-block:8px;border-bottom:1px solid var(--rule)}}.stack td{{display:flex;justify-content:space-between;gap:12px;border:0;padding:2px 0;white-space:normal;text-align:right}}.stack td::before{{content:attr(data-l);color:var(--mute);font-weight:400;text-align:left}}.stack td:empty{{display:none}}}}
</style></head><body>
<header class="band"><div class="wrap top">
<div><h1>CropCheck database ERD</h1>
<p class="lede">Every organisation record hangs off <b>tenants</b>, marked in red. Content tables stand alone so phones can download them as packs. Drawn from the live PostgreSQL/PostGIS schema at Alembic revision <code>{e(head)}</code>.</p></div>
<div class="figs"><div><b>{len(tables)}</b><span>tables</span></div><div><b>{nfk}</b><span>foreign keys</span></div><div><b>2</b><span>id links without a key</span></div></div>
</div></header>
<div class="sheet"><div class="bar"><p>Drag or scroll inside the drawing to pan.</p><button id="fit" aria-pressed="true" type="button">Fit width</button><button id="full" aria-pressed="false" type="button">Actual size</button></div>
<figure style="margin:0"><div class="draw" id="draw">{svg_text}</div>
<figcaption>Solid lines are foreign keys, with the crow's foot on the many side. Dashed lines are columns that store a classes.id without a foreign key. PostGIS adds spatial_ref_sys, which is left out. The model_version columns hold version text, not a link to model_versions.</figcaption></figure></div>
<main class="band"><div class="wrap">
{"".join(zone_html)}
<h2>Source to export</h2>
<p>Paste the DBML into <a href="https://dbdiagram.io">dbdiagram.io</a> to rearrange the diagram and export it as PNG, PDF or SQL. The Mermaid source renders in GitHub, GitLab and Notion.</p>
<details><summary>DBML <button type="button" data-copy="dbml">Copy</button></summary><pre id="dbml">{e(dbml)}</pre></details>
<details><summary>Mermaid <button type="button" data-copy="mm">Copy</button></summary><pre id="mm">{e(mm)}</pre></details>
</div></main>
<footer class="band"><div class="wrap">Generated by docs/erd/generate_erd.py from the running database.</div></footer>
<script>
{{
const d=document.getElementById('draw'),fit=document.getElementById('fit'),full=document.getElementById('full');
const set=f=>{{d.classList.toggle('full',f);fit.setAttribute('aria-pressed',String(!f));full.setAttribute('aria-pressed',String(f));}};
fit.addEventListener('click',()=>set(false));full.addEventListener('click',()=>set(true));
let drag=null;
d.addEventListener('pointerdown',ev=>{{if(ev.pointerType!=='mouse')return;drag={{x:ev.clientX,y:ev.clientY,l:d.scrollLeft,t:d.scrollTop}};d.style.cursor='grabbing';}});
addEventListener('pointermove',ev=>{{if(!drag)return;d.scrollLeft=drag.l-(ev.clientX-drag.x);d.scrollTop=drag.t-(ev.clientY-drag.y);}});
addEventListener('pointerup',()=>{{drag=null;d.style.cursor='';}});
for(const b of document.querySelectorAll('[data-copy]'))b.addEventListener('click',async ev=>{{ev.preventDefault();
  try{{await navigator.clipboard.writeText(document.getElementById(b.dataset.copy).textContent);b.textContent='Copied';}}catch(e){{b.textContent='Select and copy';}}
  setTimeout(()=>b.textContent='Copy',1800);}});
for(const t of document.querySelectorAll('table.stack')){{const h=[...t.tHead.rows[0].cells].map(c=>c.textContent);for(const r of t.tBodies[0].rows)[...r.cells].forEach((c,i)=>c.dataset.l=h[i]);}}
}}
</script>
</body></html>
"""


def main():
    cols, cons, idx, head = load()
    tables, pk, uq, fk = build_model(cols, cons)
    dump = pg_run("pg_dump", "--schema-only", "--no-owner", "--no-privileges", "--schema=public")
    (OUT / "schema.sql").write_text(dump, encoding="utf-8")
    write_dbml(tables, pk, uq, fk, idx)
    mm = mermaid(tables, pk, uq, fk)
    write_md(mm, head, tables, fk)
    s, W, _ = svg(tables, pk, uq, fk)
    (OUT / "erd.svg").write_text(s, encoding="utf-8")
    (OUT / "index.html").write_text(page(s, W, tables, pk, uq, fk, idx, head, mm), encoding="utf-8")
    print(f"{len(tables)} tables, {len(fk)} foreign keys, revision {head}. Wrote files to {OUT}")


if __name__ == "__main__":
    main()
