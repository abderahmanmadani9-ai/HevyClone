#!/usr/bin/env python3
"""Matches Forge's exercises to the public-domain free-exercise-db (github.com/yuhonas/free-exercise-db,
Unlicense) and writes replica/tools/image_map.json: {forge_id: free_db_id}. Manual picks win.

    python match_images.py <path to free-exercise-db exercises.json>
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

MANUAL = {
    "barbell_bench_press": "Barbell_Bench_Press_-_Medium_Grip",
    "incline_barbell_bench_press": "Barbell_Incline_Bench_Press_-_Medium_Grip",
    "decline_barbell_bench_press": "Decline_Barbell_Bench_Press",
    "dumbbell_bench_press": "Dumbbell_Bench_Press",
    "incline_dumbbell_press": "Incline_Dumbbell_Press",
    "dumbbell_fly": "Dumbbell_Flyes",
    "pec_deck": "Butterfly",
    "cable_crossover": "Cable_Crossover",
    "push_up": "Pushups",
    "chest_dip": "Dips_-_Chest_Version",
    "deadlift": "Barbell_Deadlift",
    "sumo_deadlift": "Sumo_Deadlift",
    "barbell_row": "Bent_Over_Barbell_Row",
    "one_arm_dumbbell_row": "One-Arm_Dumbbell_Row",
    "seated_cable_row": "Seated_Cable_Rows",
    "lat_pulldown": "Wide-Grip_Lat_Pulldown",
    "close_grip_lat_pulldown": "Close-Grip_Front_Lat_Pulldown",
    "pull_up": "Pullups",
    "chin_up": "Chin-Up",
    "inverted_row": "Inverted_Row",
    "barbell_shrug": "Barbell_Shrug",
    "dumbbell_shrug": "Dumbbell_Shrug",
    "face_pull": "Face_Pull",
    "overhead_press": "Standing_Military_Press",
    "seated_dumbbell_shoulder_press": "Seated_Dumbbell_Press",
    "dumbbell_lateral_raise": "Side_Lateral_Raise",
    "dumbbell_front_raise": "Front_Dumbbell_Raise",
    "barbell_curl": "Barbell_Curl",
    "dumbbell_curl": "Dumbbell_Bicep_Curl",
    "hammer_curl": "Hammer_Curls",
    "preacher_curl": "Preacher_Curl",
    "concentration_curl": "Concentration_Curls",
    "triceps_pushdown": "Triceps_Pushdown",
    "rope_pushdown": "Triceps_Pushdown_-_Rope_Attachment",
    "skull_crusher": "EZ-Bar_Skullcrusher",
    "close_grip_bench_press": "Close-Grip_Barbell_Bench_Press",
    "back_squat": "Barbell_Squat",
    "front_squat": "Front_Barbell_Squat",
    "goblet_squat": "Goblet_Squat",
    "hack_squat": "Hack_Squat",
    "leg_press": "Leg_Press",
    "walking_lunge": "Dumbbell_Lunges",
    "step_up": "Dumbbell_Step_Ups",
    "leg_extension": "Leg_Extensions",
    "romanian_deadlift": "Romanian_Deadlift",
    "stiff_leg_deadlift": "Stiff-Legged_Barbell_Deadlift",
    "good_morning": "Good_Morning",
    "lying_leg_curl": "Lying_Leg_Curls",
    "seated_leg_curl": "Seated_Leg_Curl",
    "barbell_hip_thrust": "Barbell_Hip_Thrust",
    "glute_bridge": "Butt_Lift_Bridge",
    "kettlebell_swing": "One-Arm_Kettlebell_Swings",
    "standing_calf_raise": "Standing_Calf_Raises",
    "seated_calf_raise": "Seated_Calf_Raise",
    "plank": "Plank",
    "crunch": "Crunches",
    "cable_crunch": "Cable_Crunch",
    "hanging_leg_raise": "Hanging_Leg_Raise",
    "ab_wheel_rollout": "Ab_Roller",
    "power_clean": "Power_Clean",
    "farmers_carry": "Farmers_Walk",
    "box_jump": "Front_Box_Jump",
    "jump_rope": "Rope_Jumping",
    "rowing_machine": "Rowing_Stationary",
    "stationary_bike": "Bicycling_Stationary",
    "running": "Running_Treadmill",
    "treadmill_run": "Running_Treadmill",
    "elliptical": "Elliptical_Trainer",
}

STOP = {"the", "a", "with", "and", "of", "on", "to", "machine", "version"}


def tokens(s):
    s = s.lower().replace("dumbbell", "dumbbell ").replace("-", " ")
    return {t for t in re.findall(r"[a-z]+", s) if t not in STOP}


def main():
    db = json.load(open(sys.argv[1], encoding="utf-8"))
    by_id = {e["id"]: e for e in db}
    catalog = json.load(open(os.path.join(HERE, "..", "..", "App", "Resources", "ranked_exercises_male.json"), encoding="utf-8"))
    forge = [{"id": e["id"], "title": e["name"]} for e in catalog["exercises"]]
    out, misses = {}, []
    for f in forge:
        if f["id"] in MANUAL and MANUAL[f["id"]] in by_id and by_id[MANUAL[f["id"]]]["images"]:
            out[f["id"]] = MANUAL[f["id"]]
            continue
        want = tokens(f["title"])
        best, score = None, 0.0
        for e in db:
            if not e["images"]:
                continue
            have = tokens(e["name"])
            inter = len(want & have)
            if not inter:
                continue
            s = inter / len(want | have)
            if s > score:
                best, score = e["id"], s
        if best and score >= 0.6:
            out[f["id"]] = best
        else:
            misses.append(f["title"])
    json.dump(out, open(os.path.join(HERE, "image_map.json"), "w", encoding="utf-8"), indent=1, sort_keys=True)
    print(len(out), "matched,", len(misses), "without photo")
    missing_manual = [k for k, v in MANUAL.items() if v not in by_id]
    print("manual ids not found:", missing_manual)


if __name__ == "__main__":
    main()
