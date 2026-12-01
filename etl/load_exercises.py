"""
Load the outside data source -- wger (https://wger.de) -- into PostgreSQL.

wger is an open-source workout manager with a public exercise database.
Exercise data is Creative Commons licensed (CC-BY-SA 3/4 or CC0, per exercise).

Fills: data_sources, muscle_groups, muscles, equipment,
       exercises, exercise_muscles, exercise_equipment

Usage:
    python etl/load_exercises.py          # load the snapshot in data/wger/ (wger's official
                                          #   data fixtures from github.com/wger-project/wger)
    python etl/load_exercises.py --api    # pull the live data from the wger REST API instead

Cleaning applied to the raw data:
  * only the English translation of each exercise is kept (wger is multilingual)
  * HTML is stripped from descriptions and whitespace is normalized
  * duplicate names (wger has ~25, e.g. "Barbell Squat" vs "Barbell squat") are made
    unique: the first keeps the name, later ones get their equipment or a number appended
  * a muscle listed as both primary and secondary is stored once, as primary
Idempotent: re-running updates rows instead of duplicating them.
"""
import argparse
import html
import json
import os
import re
import urllib.request
from pathlib import Path

from db import get_connection

SNAPSHOT_DIR = Path(__file__).resolve().parent.parent / "data" / "wger"
API_BASE = os.environ.get("WGER_API_BASE", "https://wger.de/api/v2")
ENGLISH = 2  # wger language id for English

SOURCE = {
    "source_name": "wger",
    "source_url": "https://wger.de",
    "maintainer": "wger project (github.com/wger-project/wger)",
    "license": "Exercise data: CC-BY-SA 3.0/4.0 or CC0 (per exercise, see exercises.license)",
}

# wger category -> (body region, description)
CATEGORY_INFO = {
    "Arms":      ("upper",     "Biceps, triceps and forearms"),
    "Chest":     ("upper",     "Pectorals: pressing and fly movements"),
    "Back":      ("upper",     "Lats, rhomboids, traps and lower back: pulls and rows"),
    "Shoulders": ("upper",     "Deltoids and upper traps: overhead pressing and raises"),
    "Legs":      ("lower",     "Quads, hamstrings and glutes: squats, hinges and lunges"),
    "Calves":    ("lower",     "Gastrocnemius and soleus: calf raises"),
    "Abs":       ("core",      "Abdominals and obliques: trunk flexion and stability"),
    "Cardio":    ("full body", "Conditioning and whole-body movements"),
}

LICENSE_FALLBACK = {1: "CC-BY-SA 3", 2: "CC-BY-SA 4", 3: "CC0", 4: "CC-BY 4", 5: "ODbL"}


# ---------------------------------------------------------------- reading
def _id(x):
    """wger returns related objects either as ids or as {"id": ...} dicts."""
    return x["id"] if isinstance(x, dict) else x


def read_snapshot() -> dict:
    def load(name):
        return json.loads((SNAPSHOT_DIR / name).read_text(encoding="utf-8"))

    categories = {r["pk"]: r["fields"]["name"] for r in load("categories.json")}
    muscles = {r["pk"]: r["fields"] for r in load("muscles.json")}
    equipment = {r["pk"]: r["fields"]["name"] for r in load("equipment.json")}
    licenses = {r["pk"]: r["fields"]["short_name"] for r in load("licenses.json")}

    english = {}  # exercise pk -> its English translation (lowest pk wins)
    for r in sorted(load("translations.json"), key=lambda r: r["pk"]):
        f = r["fields"]
        if r["model"] == "exercises.translation" and f.get("language") == ENGLISH:
            english.setdefault(f["exercise"], f)

    exercises = []
    for r in load("exercise-base-data.json"):
        base, tr = r["fields"], english.get(r["pk"])
        if tr is None:
            continue
        exercises.append({
            "uuid": base["uuid"],
            "category": categories[base["category"]],
            "primary": base["muscles"],
            "secondary": base["muscles_secondary"],
            "equipment": [equipment[e] for e in base["equipment"]],
            "name": tr["name"],
            "description": tr.get("description"),
            "author": tr.get("license_author") or base.get("license_author"),
            "license": licenses.get(tr.get("license") or base["license"]),
        })
    return {"categories": list(categories.values()), "muscles": muscles,
            "equipment": list(equipment.values()), "exercises": exercises}


def _get_all(path: str) -> list[dict]:
    """Follow wger's paginated API ("next" links) and return every result."""
    url, results = f"{API_BASE}/{path}", []
    while url:
        req = urllib.request.Request(url, headers={"Accept": "application/json",
                                                   "User-Agent": "fitness-tracker-class-project"})
        with urllib.request.urlopen(req, timeout=60) as resp:
            page = json.load(resp)
        results.extend(page["results"])
        url = page.get("next")
        print(f"  fetched {len(results)} from /{path.split('?')[0]}", end="\r")
    print()
    return results


def read_api() -> dict:
    categories = {c["id"]: c["name"] for c in _get_all("exercisecategory/?limit=100")}
    muscles = {m["id"]: m for m in _get_all("muscle/?limit=100")}
    equipment = {e["id"]: e["name"] for e in _get_all("equipment/?limit=100")}

    exercises = []
    for ex in _get_all("exerciseinfo/?limit=100"):
        translations = ex.get("translations") or ex.get("exercises") or []
        tr = next((t for t in translations if _id(t.get("language")) == ENGLISH), None)
        if tr is None:
            continue
        lic = ex.get("license")
        lic_name = lic.get("short_name") if isinstance(lic, dict) else LICENSE_FALLBACK.get(lic)
        exercises.append({
            "uuid": str(ex["uuid"]),
            "category": categories[_id(ex["category"])],
            "primary": [_id(m) for m in ex.get("muscles", [])],
            "secondary": [_id(m) for m in ex.get("muscles_secondary", [])],
            "equipment": [equipment[_id(e)] for e in ex.get("equipment", [])],
            "name": tr["name"],
            "description": tr.get("description"),
            "author": tr.get("license_author") or ex.get("license_author"),
            "license": lic_name,
        })
    return {"categories": list(categories.values()), "muscles": muscles,
            "equipment": list(equipment.values()), "exercises": exercises}


# ---------------------------------------------------------------- cleaning
def clean_text(s):
    if not s:
        return None
    s = re.sub(r"</p>|<br\s*/?>|</li>", "\n", s)
    s = html.unescape(re.sub(r"<[^>]+>", " ", s))
    lines = [re.sub(r"\s+", " ", line).strip() for line in s.splitlines()]
    return "\n".join(line for line in lines if line) or None


def unique_names(exercises: list[dict]) -> int:
    """Give every exercise a case-insensitively unique name. Returns how many were renamed."""
    taken, renamed = set(), 0
    # exercises with the most complete data claim the plain name first
    order = sorted(exercises, key=lambda e: (-(len(e["primary"]) + len(e["equipment"])), e["uuid"]))
    for ex in order:
        name = re.sub(r"\s+", " ", ex["name"]).strip()
        candidate = name
        if candidate.lower() in taken and ex["equipment"]:
            label = ex["equipment"][0]
            label = "Bodyweight" if label.lower().startswith("none") else label
            if label.lower() not in name.lower():       # avoid "Barbell Squat (Barbell)"
                candidate = f"{name} ({label})"
        n = 2
        while candidate.lower() in taken:
            candidate, n = f"{name} ({n})", n + 1
        renamed += candidate != name
        taken.add(candidate.lower())
        ex["name"] = candidate
    return renamed


# ---------------------------------------------------------------- loading
def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--api", action="store_true", help="read live data from the wger API")
    args = parser.parse_args()

    data = read_api() if args.api else read_snapshot()
    exercises = [e for e in data["exercises"] if e["name"] and e["name"].strip()]
    renamed = unique_names(exercises)
    print(f"Read {len(exercises)} English exercises from wger ({'API' if args.api else 'snapshot'}); "
          f"{renamed} duplicate names made unique")

    with get_connection() as conn, conn.cursor() as cur:
        cur.execute(
            """INSERT INTO data_sources (source_name, source_url, maintainer, license)
               VALUES (%(source_name)s, %(source_url)s, %(maintainer)s, %(license)s)
               ON CONFLICT (source_name) DO UPDATE
                  SET source_url = EXCLUDED.source_url, maintainer = EXCLUDED.maintainer,
                      license = EXCLUDED.license, retrieved_at = now()
               RETURNING source_id""", SOURCE)
        source_id = cur.fetchone()[0]

        group_ids = {}
        for name in data["categories"]:
            region, desc = CATEGORY_INFO.get(name, ("full body", None))
            cur.execute(
                """INSERT INTO muscle_groups (group_name, body_region, description) VALUES (%s, %s, %s)
                   ON CONFLICT (group_name) DO UPDATE
                      SET body_region = EXCLUDED.body_region, description = EXCLUDED.description
                   RETURNING muscle_group_id""", (name, region, desc))
            group_ids[name] = cur.fetchone()[0]

        muscle_ids = {}  # wger muscle id -> our muscle_id
        for wger_id, m in data["muscles"].items():
            cur.execute(
                """INSERT INTO muscles (muscle_name, common_name, is_front) VALUES (%s, %s, %s)
                   ON CONFLICT (muscle_name) DO UPDATE
                      SET common_name = EXCLUDED.common_name, is_front = EXCLUDED.is_front
                   RETURNING muscle_id""",
                (m["name"].strip(), (m.get("name_en") or "").strip() or None, m["is_front"]))
            muscle_ids[wger_id] = cur.fetchone()[0]

        equipment_ids = {}
        for name in data["equipment"]:
            cur.execute(
                """INSERT INTO equipment (equipment_name) VALUES (%s)
                   ON CONFLICT (equipment_name) DO UPDATE SET equipment_name = EXCLUDED.equipment_name
                   RETURNING equipment_id""", (name.strip(),))
            equipment_ids[name] = cur.fetchone()[0]

        cur.executemany(
            """INSERT INTO exercises (muscle_group_id, exercise_name, description, source_id,
                                      external_id, source_author, license)
               VALUES (%s, %s, %s, %s, %s, %s, %s)
               ON CONFLICT (source_id, external_id) DO UPDATE
                  SET muscle_group_id = EXCLUDED.muscle_group_id,
                      exercise_name   = EXCLUDED.exercise_name,
                      description     = EXCLUDED.description,
                      source_author   = EXCLUDED.source_author,
                      license         = EXCLUDED.license""",
            [(group_ids[e["category"]], e["name"], clean_text(e["description"]), source_id,
              e["uuid"], (e["author"] or "").strip()[:255] or None, e["license"]) for e in exercises])

        cur.execute("SELECT external_id, exercise_id FROM exercises WHERE source_id = %s", (source_id,))
        ex_ids = dict(cur.fetchall())

        # refresh the many-to-many links for this source's exercises
        cur.execute("DELETE FROM exercise_muscles WHERE exercise_id IN "
                    "(SELECT exercise_id FROM exercises WHERE source_id = %s)", (source_id,))
        cur.execute("DELETE FROM exercise_equipment WHERE exercise_id IN "
                    "(SELECT exercise_id FROM exercises WHERE source_id = %s)", (source_id,))
        muscle_rows, equipment_rows = [], []
        for e in exercises:
            eid = ex_ids[e["uuid"]]
            links = {m: True for m in e["primary"]}
            for m in e["secondary"]:
                links.setdefault(m, False)
            muscle_rows += [(eid, muscle_ids[m], primary) for m, primary in links.items() if m in muscle_ids]
            equipment_rows += [(eid, equipment_ids[q]) for q in dict.fromkeys(e["equipment"])]
        cur.executemany("INSERT INTO exercise_muscles (exercise_id, muscle_id, is_primary) "
                        "VALUES (%s, %s, %s)", muscle_rows)
        cur.executemany("INSERT INTO exercise_equipment (exercise_id, equipment_id) "
                        "VALUES (%s, %s)", equipment_rows)
        conn.commit()

    print(f"Loaded {len(group_ids)} muscle groups, {len(muscle_ids)} muscles, {len(equipment_ids)} equipment, "
          f"{len(exercises)} exercises, {len(muscle_rows)} exercise-muscle links, "
          f"{len(equipment_rows)} exercise-equipment links")


if __name__ == "__main__":
    main()
