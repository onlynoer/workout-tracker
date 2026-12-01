"""
Generate realistic app data: the rows the tracker itself would create as people use it.
Fills: users, workout_plans, plan_workouts, plan_exercises,
       workout_sessions, session_exercises, exercise_sets

Run AFTER load_exercises.py (plans reference exercises from the outside source).

    python etl/seed_app_data.py            # wipes app tables and regenerates
    python etl/seed_app_data.py --seed 7   # different but repeatable data

Every demo account's password is "Passw0rd!" (stored as a PBKDF2 hash).
"""
import argparse
import hashlib
import os
import random
from datetime import datetime, timedelta, timezone

from db import get_connection

DEMO_PASSWORD = "Passw0rd!"
LAST_DAY = datetime(2026, 11, 29, tzinfo=timezone.utc)  # newest possible session date

# (exercise name in the wger library, target sets, target reps, base weight lbs or None = bodyweight)
TEMPLATES = {
    "Push Pull Legs": {
        "desc": "Classic 3-day split: pushing muscles, pulling muscles, then legs.",
        "workouts": {
            "Push Day": [("Bench Press", 4, 8, 135), ("Incline Dumbbell Press", 3, 10, 50),
                         ("Shoulder Press, Barbell", 3, 8, 85), ("Lateral Raises", 3, 12, 15),
                         ("Triceps Pushdown", 3, 12, 45)],
            "Pull Day": [("Deadlifts", 3, 5, 185), ("Lat Pulldown (Wide Grip)", 4, 10, 100),
                         ("Seated Cable Row", 3, 10, 100), ("Facepull", 3, 15, 40),
                         ("Biceps Curls With Barbell", 3, 10, 55)],
            "Leg Day":  [("Barbell Full Squat", 4, 8, 155), ("Barbell Romanian Deadlift (RDL)", 3, 10, 115),
                         ("Leg Press", 3, 12, 230), ("Leg Curls (laying)", 3, 12, 70),
                         ("Standing Calf Raises", 4, 15, 120)],
        },
    },
    "Upper Lower Split": {
        "desc": "4 days a week alternating upper-body and lower-body sessions.",
        "workouts": {
            "Upper A": [("Bench Press", 4, 6, 145), ("Barbell Row (Overhand)", 4, 8, 115),
                        ("Shoulder Press, Dumbbells", 3, 10, 40), ("Lat Pull Down", 3, 10, 100),
                        ("Hammer Curls", 3, 12, 25)],
            "Lower A": [("Front Squats", 4, 6, 135), ("Stiff-legged Deadlifts", 3, 8, 125),
                        ("Leg Presses (wide)", 3, 12, 200), ("Calf Raise with machine (seated)", 4, 15, 70)],
            "Upper B": [("Incline Dumbbell Press", 4, 10, 50), ("Bent Over Dumbbell Rows", 4, 10, 50),
                        ("Arnold Shoulder Press", 3, 10, 35), ("Cable Fly", 3, 12, 30),
                        ("Skullcrusher SZ-bar", 3, 10, 50)],
            "Lower B": [("Deadlifts", 3, 5, 205), ("Leg Press", 4, 10, 250),
                        ("Dumbbell Lunges Walking", 3, 10, 30), ("Leg Curls (laying)", 3, 12, 70),
                        ("Hanging Leg Raises", 3, 12, None)],
        },
    },
    "Full Body 3x": {
        "desc": "Beginner-friendly full-body routine, three non-consecutive days a week.",
        "workouts": {
            "Full Body A": [("Barbell Full Squat", 3, 8, 115), ("Dumbbell Bench Press", 3, 10, 40),
                            ("Seated Cable Row", 3, 10, 80), ("Crunches", 3, 20, None)],
            "Full Body B": [("Deadlifts", 3, 5, 145), ("Shoulder Press, Barbell", 3, 8, 65),
                            ("Lat Pull Down", 3, 10, 80), ("Lying Leg Raise", 3, 12, None)],
            "Full Body C": [("Dumbbell Goblet Squat", 3, 12, 35), ("Push-Ups", 3, 15, None),
                            ("Bent Over Dumbbell Rows", 3, 10, 35), ("Barbell Hip Thrust", 3, 10, 135)],
        },
    },
    "Bro Split": {
        "desc": "One muscle group per day, five days a week.",
        "workouts": {
            "Chest":     [("Bench Press", 4, 8, 155), ("Incline Bench Press - Barbell", 3, 8, 125),
                          ("Fly With Dumbbells", 3, 12, 30), ("Cable Fly", 3, 15, 30)],
            "Back":      [("Pull-ups", 4, 8, None), ("Barbell Row (Overhand)", 4, 8, 135),
                          ("Seated Cable Row", 3, 10, 120), ("Shrugs, Barbells", 3, 12, 185)],
            "Shoulders": [("Shoulder Press, Barbell", 4, 8, 95), ("Lateral Raises", 4, 12, 20),
                          ("Rear Delt Raises", 3, 15, 15), ("Upright Row, SZ-bar", 3, 10, 65)],
            "Arms":      [("Biceps Curls With Barbell", 4, 10, 65), ("Close-Grip Bench Press", 4, 8, 115),
                          ("Preacher Curls", 3, 10, 50), ("Dips", 3, 12, None),
                          ("Hammer Curls", 3, 12, 25)],
            "Legs":      [("Barbell Full Squat", 5, 5, 185), ("Hack Squats", 3, 10, 180),
                          ("Leg Curls (laying)", 4, 10, 80), ("Standing Calf Raises", 4, 15, 150)],
        },
    },
    "Home Bodyweight": {
        "desc": "Minimal-equipment routine: bodyweight plus one pair of dumbbells.",
        "workouts": {
            "Home A": [("Push-Ups", 4, 15, None), ("Lunges", 4, 12, None),
                       ("Chin-ups", 3, 6, None), ("Crunches", 3, 25, None)],
            "Home B": [("Dumbbell Lunges Standing", 3, 12, 20), ("Dips", 3, 10, None),
                       ("Biceps Curls With Dumbbell", 3, 12, 20), ("Lying Leg Raise", 3, 15, None)],
        },
    },
}

# username, strength factor, active plan, previous (retired) plan or None, sessions/week, weeks of history
USERS = [
    ("alex_lifts",     1.15, "Push Pull Legs",    "Full Body 3x",    4, 16),
    ("maria.g",        0.70, "Full Body 3x",      None,              3, 12),
    ("jordan_fit",     1.30, "Bro Split",         "Push Pull Legs",  5, 14),
    ("sam_runs_too",   0.85, "Upper Lower Split", None,              4, 10),
    ("priya_strong",   0.95, "Upper Lower Split", "Full Body 3x",    4, 15),
    ("chris_m",        1.05, "Push Pull Legs",    None,              3, 9),
    ("taylor.home",    0.60, "Home Bodyweight",   None,              3, 11),
    ("devon_b",        1.20, "Bro Split",         None,              5, 8),
    ("nina_k",         0.75, "Push Pull Legs",    "Home Bodyweight", 3, 13),
    ("new_user_ben",   0.90, "Full Body 3x",      None,              3, 0),   # brand-new account, no sessions yet
    ("lee_powerhouse", 1.40, "Upper Lower Split", None,              4, 12),
    ("ava_t",          0.65, "Home Bodyweight",   "Full Body 3x",    3, 10),
]

SESSION_NOTES = ["Felt strong today", "Short on sleep, kept it light", "Gym was packed, swapped order",
                 "Great pump", "Lower back a bit tight", "New PR attempt!", "Rushed - only had 45 min",
                 "Deload-ish week", "Good energy after a rest day"]
EXERCISE_NOTES = ["Increase weight next time", "Form check: slow the eccentric", "Grip was the limiter",
                  "Used straps on last set", "Felt it in the shoulder, reduce load", "Easy - add a set"]


def hash_password(pw: str, salt: bytes) -> str:
    digest = hashlib.pbkdf2_hmac("sha256", pw.encode(), salt, 120_000)
    return f"pbkdf2_sha256$120000${salt.hex()}${digest.hex()}"


def round_to(x: float, step: float = 2.5) -> float:
    return max(step, round(x / step) * step)


def create_plan(cur, user_id, name, is_active, created_at, strength, ex_ids):
    tpl = TEMPLATES[name]
    cur.execute(
        "INSERT INTO workout_plans (user_id, plan_name, description, created_at, is_active) "
        "VALUES (%s, %s, %s, %s, %s) RETURNING plan_id",
        (user_id, name, tpl["desc"], created_at, is_active),
    )
    plan_id = cur.fetchone()[0]
    workouts = []  # [(plan_workout_id, [(plan_exercise_id, sets, reps, target_weight)])]
    for w_order, (w_name, exercises) in enumerate(tpl["workouts"].items(), start=1):
        cur.execute(
            "INSERT INTO plan_workouts (plan_id, workout_name, workout_order) VALUES (%s, %s, %s) "
            "RETURNING plan_workout_id", (plan_id, w_name, w_order))
        pw_id = cur.fetchone()[0]
        items = []
        for e_order, (ex_name, sets, reps, base) in enumerate(exercises, start=1):
            target = None if base is None else round_to(base * strength, 5)
            cur.execute(
                "INSERT INTO plan_exercises (plan_workout_id, exercise_id, exercise_order, target_sets, "
                "target_reps, target_weight_lbs) VALUES (%s, %s, %s, %s, %s, %s) RETURNING plan_exercise_id",
                (pw_id, ex_ids[ex_name], e_order, sets, reps, target))
            items.append((cur.fetchone()[0], sets, reps, target))
        workouts.append((pw_id, items))
    return workouts


def log_sessions(cur, rng, workouts, start, end, per_week, counters):
    """Simulate the user doing the plan's workouts in rotation between start and end."""
    gap_days = 7 / per_week
    day, i = start, 0
    while day <= end:
        pw_id, items = workouts[i % len(workouts)]
        weeks_in = (day - start).days / 7
        progress = 1 + 0.015 * weeks_in           # ~1.5% heavier per week of training
        when = day.replace(hour=rng.choice([6, 7, 12, 17, 18, 19]), minute=rng.choice([0, 15, 30, 45]))
        notes = rng.choice(SESSION_NOTES) if rng.random() < 0.25 else None
        cur.execute(
            "INSERT INTO workout_sessions (plan_workout_id, session_date, session_notes) "
            "VALUES (%s, %s, %s) RETURNING session_id", (pw_id, when, notes))
        session_id = cur.fetchone()[0]
        counters["sessions"] += 1
        total_sets = 0
        for pe_id, sets, reps, target in items:
            if rng.random() < 0.05:                # occasionally skip an exercise
                continue
            note = rng.choice(EXERCISE_NOTES) if rng.random() < 0.08 else None
            cur.execute(
                "INSERT INTO session_exercises (session_id, plan_exercise_id, notes) "
                "VALUES (%s, %s, %s) RETURNING session_exercise_id", (session_id, pe_id, note))
            se_id = cur.fetchone()[0]
            done_sets = sets - (1 if rng.random() < 0.10 else 0)
            weight = 0 if target is None else round_to(target * progress * rng.uniform(0.95, 1.03))
            for s in range(1, done_sets + 1):
                r = reps + rng.choices([-2, -1, 0, 1, 2], weights=[1, 2, 8, 2, 1])[0]
                if s == done_sets and reps > 3 and rng.random() < 0.3:   # fatigue on the last set
                    r -= 1
                if target is None and reps > 1:          # bodyweight: reps improve instead of weight
                    r += int(weeks_in // 3)
                cur.execute(
                    "INSERT INTO exercise_sets (session_exercise_id, set_number, repetitions, weight_lbs) "
                    "VALUES (%s, %s, %s, %s)", (se_id, s, max(1, r), weight))
            total_sets += done_sets
        duration = int(10 + total_sets * rng.uniform(2.2, 3.2))
        cur.execute("UPDATE workout_sessions SET duration_mins = %s WHERE session_id = %s",
                    (duration, session_id))
        day += timedelta(days=round(gap_days * (i + 1)) - round(gap_days * i) + (1 if rng.random() < 0.1 else 0))
        i += 1


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seed", type=int, default=42)
    rng = random.Random(parser.parse_args().seed)

    with get_connection() as conn, conn.cursor() as cur:
        cur.execute("SELECT exercise_name, exercise_id FROM exercises")
        ex_ids = dict(cur.fetchall())
        needed = {e[0] for t in TEMPLATES.values() for w in t["workouts"].values() for e in w}
        missing = needed - ex_ids.keys()
        if missing:
            raise SystemExit(f"Run load_exercises.py first - missing exercises: {sorted(missing)}")

        cur.execute("TRUNCATE users, workout_plans, plan_workouts, plan_exercises, workout_sessions, "
                    "session_exercises, exercise_sets RESTART IDENTITY CASCADE")

        counters = {"users": 0, "plans": 0, "sessions": 0}
        for username, strength, active, previous, per_week, weeks in USERS:
            end = LAST_DAY - timedelta(days=rng.randint(0, 3))
            start = end - timedelta(weeks=weeks)
            created = start - timedelta(days=rng.randint(1, 20), hours=rng.randint(0, 23))
            email = f"{username.replace('.', '_')}@example.com"
            cur.execute(
                "INSERT INTO users (username, email, password_hash, created_at) "
                "VALUES (%s, %s, %s, %s) RETURNING user_id",
                (username, email, hash_password(DEMO_PASSWORD, os.urandom(16)), created))
            user_id = cur.fetchone()[0]
            counters["users"] += 1

            switch = start + timedelta(weeks=weeks // 3) if previous else start
            if previous:
                old = create_plan(cur, user_id, previous, False, created, strength * 0.9, ex_ids)
                log_sessions(cur, rng, old, start, switch - timedelta(days=1), per_week, counters)
                counters["plans"] += 1
            new = create_plan(cur, user_id, active, True, switch - timedelta(days=1), strength, ex_ids)
            counters["plans"] += 1
            if weeks:
                log_sessions(cur, rng, new, switch, end, per_week, counters)
        conn.commit()

    print(f"Created {counters['users']} users, {counters['plans']} plans, {counters['sessions']} sessions")


if __name__ == "__main__":
    main()
