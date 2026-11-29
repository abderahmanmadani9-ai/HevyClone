#!/usr/bin/env python3
"""Writes App/Resources/exercises.json, the seed library. Written for this app:
generic exercise names, our own muscle and equipment tags. Edit the table, re-run."""
import json
import os
import re

TYPES = {
    "WR": "weight_reps", "RO": "reps_only", "BW": "bodyweight_reps", "AS": "bodyweight_assisted_reps",
    "DU": "duration", "WD": "weight_duration", "DD": "distance_duration", "SD": "short_distance_weight",
}

# title | type | primary | secondary (comma separated) | equipment
ROWS = """
Barbell Bench Press|WR|chest|triceps,shoulders|barbell
Incline Barbell Bench Press|WR|chest|shoulders,triceps|barbell
Decline Barbell Bench Press|WR|chest|triceps|barbell
Dumbbell Bench Press|WR|chest|triceps,shoulders|dumbbell
Incline Dumbbell Press|WR|chest|shoulders,triceps|dumbbell
Dumbbell Fly|WR|chest|shoulders|dumbbell
Cable Crossover|WR|chest|shoulders|machine
Machine Chest Press|WR|chest|triceps,shoulders|machine
Pec Deck|WR|chest||machine
Smith Machine Bench Press|WR|chest|triceps,shoulders|machine
Push-Up|BW|chest|triceps,shoulders|none
Chest Dip|BW|chest|triceps,shoulders|none
Weighted Dip|WR|chest|triceps|plate
Assisted Dip|AS|triceps|chest|machine
Deadlift|WR|lower_back|glutes,hamstrings,traps|barbell
Trap Bar Deadlift|WR|quadriceps|glutes,hamstrings,lower_back|barbell
Sumo Deadlift|WR|hamstrings|glutes,adductors,lower_back|barbell
Rack Pull|WR|lower_back|traps,glutes|barbell
Barbell Row|WR|upper_back|lats,biceps|barbell
Pendlay Row|WR|upper_back|lats,biceps|barbell
T-Bar Row|WR|upper_back|lats,biceps|barbell
One-Arm Dumbbell Row|WR|lats|upper_back,biceps|dumbbell
Chest-Supported Dumbbell Row|WR|upper_back|lats,biceps|dumbbell
Seated Cable Row|WR|upper_back|lats,biceps|machine
Lat Pulldown|WR|lats|biceps,upper_back|machine
Close-Grip Lat Pulldown|WR|lats|biceps|machine
Straight-Arm Pulldown|WR|lats||machine
Pull-Up|BW|lats|biceps,upper_back|none
Chin-Up|BW|lats|biceps|none
Weighted Pull-Up|WR|lats|biceps,upper_back|plate
Assisted Pull-Up|AS|lats|biceps|machine
Inverted Row|BW|upper_back|biceps|none
Suspension Row|BW|upper_back|biceps|suspension
Back Extension|BW|lower_back|glutes,hamstrings|none
Weighted Back Extension|WR|lower_back|glutes,hamstrings|plate
Barbell Shrug|WR|traps||barbell
Dumbbell Shrug|WR|traps||dumbbell
Face Pull|WR|shoulders|upper_back|machine
Band Pull-Apart|RO|upper_back|shoulders|resistance_band
Overhead Press|WR|shoulders|triceps|barbell
Seated Dumbbell Shoulder Press|WR|shoulders|triceps|dumbbell
Arnold Press|WR|shoulders|triceps|dumbbell
Machine Shoulder Press|WR|shoulders|triceps|machine
Landmine Press|WR|shoulders|chest,triceps|barbell
Dumbbell Lateral Raise|WR|shoulders||dumbbell
Cable Lateral Raise|WR|shoulders||machine
Dumbbell Front Raise|WR|shoulders||dumbbell
Rear Delt Dumbbell Fly|WR|shoulders|upper_back|dumbbell
Reverse Pec Deck|WR|shoulders|upper_back|machine
Barbell Upright Row|WR|shoulders|traps|barbell
Pike Push-Up|BW|shoulders|triceps|none
Handstand Push-Up|BW|shoulders|triceps|none
Barbell Curl|WR|biceps|forearms|barbell
EZ-Bar Curl|WR|biceps|forearms|barbell
Dumbbell Curl|WR|biceps|forearms|dumbbell
Hammer Curl|WR|biceps|forearms|dumbbell
Incline Dumbbell Curl|WR|biceps||dumbbell
Preacher Curl|WR|biceps||barbell
Cable Curl|WR|biceps||machine
Concentration Curl|WR|biceps||dumbbell
Band Curl|RO|biceps||resistance_band
Triceps Pushdown|WR|triceps||machine
Overhead Cable Triceps Extension|WR|triceps||machine
Overhead Dumbbell Triceps Extension|WR|triceps||dumbbell
Skull Crusher|WR|triceps||barbell
Close-Grip Bench Press|WR|triceps|chest,shoulders|barbell
Bench Dip|BW|triceps|chest|none
Dumbbell Triceps Kickback|WR|triceps||dumbbell
Wrist Curl|WR|forearms||dumbbell
Reverse Barbell Curl|WR|forearms|biceps|barbell
Farmers Carry|SD|forearms|traps,full_body|dumbbell
Dead Hang|DU|forearms|lats|none
Back Squat|WR|quadriceps|glutes,hamstrings|barbell
Front Squat|WR|quadriceps|glutes,abdominals|barbell
Goblet Squat|WR|quadriceps|glutes|dumbbell
Hack Squat|WR|quadriceps|glutes|machine
Smith Machine Squat|WR|quadriceps|glutes|machine
Leg Press|WR|quadriceps|glutes,hamstrings|machine
Bulgarian Split Squat|WR|quadriceps|glutes|dumbbell
Walking Lunge|WR|quadriceps|glutes,hamstrings|dumbbell
Reverse Lunge|WR|quadriceps|glutes|dumbbell
Step-Up|WR|quadriceps|glutes|dumbbell
Bodyweight Squat|BW|quadriceps|glutes|none
Pistol Squat|BW|quadriceps|glutes|none
Leg Extension|WR|quadriceps||machine
Romanian Deadlift|WR|hamstrings|glutes,lower_back|barbell
Dumbbell Romanian Deadlift|WR|hamstrings|glutes,lower_back|dumbbell
Good Morning|WR|hamstrings|lower_back,glutes|barbell
Lying Leg Curl|WR|hamstrings||machine
Seated Leg Curl|WR|hamstrings||machine
Nordic Hamstring Curl|BW|hamstrings||none
Barbell Hip Thrust|WR|glutes|hamstrings|barbell
Glute Bridge|BW|glutes|hamstrings|none
Cable Glute Kickback|WR|glutes|hamstrings|machine
Kettlebell Swing|WR|glutes|hamstrings,lower_back|kettlebell
Hip Abduction Machine|WR|abductors|glutes|machine
Hip Adduction Machine|WR|adductors||machine
Standing Calf Raise|WR|calves||machine
Seated Calf Raise|WR|calves||machine
Single-Leg Calf Raise|BW|calves||none
Sled Push|SD|quadriceps|glutes,calves|other
Plank|DU|abdominals|shoulders|none
Side Plank|DU|abdominals||none
Weighted Plank|WD|abdominals|shoulders|plate
Hollow Body Hold|DU|abdominals||none
L-Sit|DU|abdominals|triceps|none
Crunch|BW|abdominals||none
Cable Crunch|WR|abdominals||machine
Hanging Leg Raise|BW|abdominals||none
Lying Leg Raise|BW|abdominals||none
Russian Twist|WR|abdominals||plate
Ab Wheel Rollout|BW|abdominals|lats|other
Dead Bug|BW|abdominals||none
Pallof Press|WR|abdominals||machine
Mountain Climber|DU|abdominals|cardio|none
Running|DD|cardio||none
Treadmill Run|DD|cardio||machine
Walking|DD|cardio||none
Cycling|DD|cardio|quadriceps|other
Stationary Bike|DD|cardio|quadriceps|machine
Rowing Machine|DD|cardio|upper_back,quadriceps|machine
Ski Erg|DD|cardio|lats,triceps|machine
Swimming|DD|cardio|full_body|none
Elliptical|DU|cardio||machine
Stair Climber|DU|cardio|glutes,quadriceps|machine
Jump Rope|DU|cardio|calves|other
Battle Ropes|DU|full_body|shoulders|other
Burpee|BW|full_body||none
Box Jump|BW|quadriceps|glutes,calves|other
Power Clean|WR|full_body|traps,quadriceps|barbell
Clean and Press|WR|full_body|shoulders|barbell
Barbell Thruster|WR|full_body|quadriceps,shoulders|barbell
Dumbbell Snatch|WR|full_body|shoulders|dumbbell
Turkish Get-Up|WR|full_body|shoulders,abdominals|kettlebell
Wall Ball|WR|full_body|quadriceps,shoulders|other
Plate Neck Flexion|WR|neck||plate
Plate Neck Extension|WR|neck||plate
"""

MUSCLES = set(("abdominals shoulders biceps triceps forearms quadriceps hamstrings calves glutes abductors "
               "adductors lats upper_back traps lower_back chest cardio neck full_body other").split())
EQUIPMENT = set("none barbell dumbbell kettlebell machine plate resistance_band suspension other".split())


def main():
    out, seen = [], set()
    for line in ROWS.strip().splitlines():
        title, t, prim, sec, eq = [x.strip() for x in line.split("|")]
        slug = re.sub(r"[^a-z0-9]+", "_", title.lower()).strip("_")
        secondary = [s for s in sec.split(",") if s]
        assert t in TYPES, line
        assert prim in MUSCLES and eq in EQUIPMENT and all(s in MUSCLES for s in secondary), line
        assert slug not in seen, slug
        seen.add(slug)
        out.append({"id": slug, "title": title, "type": TYPES[t], "primary": prim,
                    "secondary": secondary, "equipment": eq})
    dest = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                         "..", "..", "App", "Resources", "exercises.json"))
    with open(dest, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(out, fh, indent=1, ensure_ascii=False)
    print(len(out), "exercises ->", dest)


if __name__ == "__main__":
    main()
