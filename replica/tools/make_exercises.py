#!/usr/bin/env python3
"""Writes App/Resources/exercises.json, the seed library. Written for this app:
generic exercise names, our own muscle and equipment tags, French and English search aliases.

Titles are movement first, equipment in brackets ("Bench Press (Barbell)") so variants of one
movement sort together. Ids never change once shipped: they link to the user's history.
An id removed from this table is archived on the phone if it was used, deleted otherwise.
Edit the table, run this script, ship: the app syncs the library on launch (Seed.sync)."""
import json
import os

TYPES = {
    "WR": "weight_reps", "RO": "reps_only", "BW": "bodyweight_reps", "AS": "bodyweight_assisted_reps",
    "DU": "duration", "WD": "weight_duration", "DD": "distance_duration", "SD": "short_distance_weight",
}

# id | title | type | primary | secondary (comma) | equipment | aliases (semicolon)
ROWS = """
barbell_bench_press|Bench Press (Barbell)|WR|chest|triceps,shoulders|barbell|developpe couche;developpe couche barre;bench;dc;flat bench
incline_barbell_bench_press|Incline Bench Press (Barbell)|WR|chest|shoulders,triceps|barbell|developpe incline;developpe incline barre
decline_barbell_bench_press|Decline Bench Press (Barbell)|WR|chest|triceps|barbell|developpe decline
dumbbell_bench_press|Bench Press (Dumbbell)|WR|chest|triceps,shoulders|dumbbell|developpe couche halteres;db bench
incline_dumbbell_press|Incline Bench Press (Dumbbell)|WR|chest|shoulders,triceps|dumbbell|developpe incline halteres
smith_machine_bench_press|Bench Press (Smith Machine)|WR|chest|triceps,shoulders|machine|developpe couche smith;cadre guide
incline_smith_bench_press|Incline Bench Press (Smith Machine)|WR|chest|shoulders,triceps|machine|developpe incline smith
floor_press_barbell|Floor Press (Barbell)|WR|chest|triceps|barbell|developpe au sol
machine_chest_press|Chest Press (Machine)|WR|chest|triceps,shoulders|machine|presse pectoraux;developpe machine
incline_chest_press_machine|Incline Chest Press (Machine)|WR|chest|shoulders,triceps|machine|presse incline machine
dumbbell_fly|Chest Fly (Dumbbell)|WR|chest|shoulders|dumbbell|ecarte halteres;ecarte couche
pec_deck|Chest Fly (Machine)|WR|chest||machine|pec deck;butterfly;ecarte machine
cable_crossover|Cable Fly (Crossover)|WR|chest|shoulders|machine|ecarte poulie;vis a vis;cable crossover
low_to_high_cable_fly|Cable Fly (Low to High)|WR|chest|shoulders|machine|ecarte poulie basse
push_up|Push-Up|BW|chest|triceps,shoulders|none|pompes;pompe
chest_dip|Dip (Chest)|BW|chest|triceps,shoulders|none|dips;dips pectoraux
weighted_dip|Dip (Weighted)|WR|chest|triceps|plate|dips lestes
assisted_dip|Dip (Assisted)|AS|triceps|chest|machine|dips assistes
dumbbell_pullover|Pullover (Dumbbell)|WR|lats|chest,triceps|dumbbell|pull over haltere
deadlift|Deadlift (Barbell)|WR|lower_back|glutes,hamstrings,traps|barbell|souleve de terre;sdt;deadlift conventionnel
trap_bar_deadlift|Deadlift (Trap Bar)|WR|quadriceps|glutes,hamstrings,lower_back|barbell|hex bar;souleve de terre trap bar
sumo_deadlift|Sumo Deadlift (Barbell)|WR|hamstrings|glutes,adductors,lower_back|barbell|souleve de terre sumo
rack_pull|Rack Pull (Barbell)|WR|lower_back|traps,glutes|barbell|souleve partiel
barbell_row|Bent Over Row (Barbell)|WR|upper_back|lats,biceps|barbell|rowing barre;rowing buste penche;barbell row
pendlay_row|Pendlay Row (Barbell)|WR|upper_back|lats,biceps|barbell|rowing pendlay
t_bar_row|T-Bar Row|WR|upper_back|lats,biceps|barbell|rowing t;rowing barre t
chest_supported_t_bar_row|T-Bar Row (Chest Supported)|WR|upper_back|lats,biceps|machine|rowing t poitrine appuyee
one_arm_dumbbell_row|Single-Arm Row (Dumbbell)|WR|lats|upper_back,biceps|dumbbell|rowing haltere;rowing un bras
chest_supported_dumbbell_row|Chest-Supported Row (Dumbbell)|WR|upper_back|lats,biceps|dumbbell|rowing incline halteres
seal_row|Seal Row (Barbell)|WR|upper_back|lats,biceps|barbell|rowing allonge
seated_cable_row|Seated Row (Cable)|WR|upper_back|lats,biceps|machine|tirage horizontal;rowing poulie;low row
machine_row|Seated Row (Machine)|WR|upper_back|lats,biceps|machine|rowing machine
single_arm_cable_row|Single-Arm Row (Cable)|WR|lats|upper_back,biceps|machine|rowing poulie un bras
lat_pulldown|Lat Pulldown (Cable)|WR|lats|biceps,upper_back|machine|tirage vertical;tirage poitrine;tirage nuque
close_grip_lat_pulldown|Lat Pulldown (Close Grip)|WR|lats|biceps|machine|tirage vertical prise serree;prise neutre
single_arm_lat_pulldown|Single-Arm Lat Pulldown (Cable)|WR|lats|biceps|machine|tirage vertical un bras
straight_arm_pulldown|Straight-Arm Pulldown (Cable)|WR|lats||machine|pull over poulie;tirage bras tendus
pull_up|Pull-Up|BW|lats|biceps,upper_back|none|traction;tractions pronation
chin_up|Chin-Up|BW|lats|biceps|none|traction supination;tractions supination
weighted_pull_up|Pull-Up (Weighted)|WR|lats|biceps,upper_back|plate|tractions lestees
assisted_pull_up|Pull-Up (Assisted)|AS|lats|biceps|machine|tractions assistees
inverted_row|Inverted Row|BW|upper_back|biceps|none|rowing inverse;australian pull up
suspension_row|Row (Suspension)|BW|upper_back|biceps|suspension|trx row;rowing trx
back_extension|Back Extension|BW|lower_back|glutes,hamstrings|none|extension lombaires;hyperextension;banc a lombaires
weighted_back_extension|Back Extension (Weighted)|WR|lower_back|glutes,hamstrings|plate|extension lombaires lestee
reverse_hyperextension|Reverse Hyperextension (Machine)|WR|glutes|hamstrings,lower_back|machine|reverse hyper
barbell_shrug|Shrug (Barbell)|WR|traps||barbell|haussement epaules;shrugs
dumbbell_shrug|Shrug (Dumbbell)|WR|traps||dumbbell|haussement epaules halteres
face_pull|Face Pull (Cable)|WR|shoulders|upper_back|machine|tirage visage
band_pull_apart|Band Pull-Apart|RO|upper_back|shoulders|resistance_band|ecartement elastique
overhead_press|Overhead Press (Barbell)|WR|shoulders|triceps|barbell|developpe militaire;ohp;military press
seated_dumbbell_shoulder_press|Shoulder Press (Dumbbell)|WR|shoulders|triceps|dumbbell|developpe epaules halteres;developpe assis
machine_shoulder_press|Shoulder Press (Machine)|WR|shoulders|triceps|machine|developpe epaules machine
smith_shoulder_press|Shoulder Press (Smith Machine)|WR|shoulders|triceps|machine|developpe militaire smith
push_press|Push Press (Barbell)|WR|shoulders|triceps,quadriceps|barbell|developpe pousse
landmine_press|Landmine Press|WR|shoulders|chest,triceps|barbell|developpe landmine
dumbbell_lateral_raise|Lateral Raise (Dumbbell)|WR|shoulders||dumbbell|elevations laterales;elevation laterale
cable_lateral_raise|Lateral Raise (Cable)|WR|shoulders||machine|elevations laterales poulie
machine_lateral_raise|Lateral Raise (Machine)|WR|shoulders||machine|elevations laterales machine
dumbbell_front_raise|Front Raise (Dumbbell)|WR|shoulders||dumbbell|elevations frontales
rear_delt_dumbbell_fly|Rear Delt Fly (Dumbbell)|WR|shoulders|upper_back|dumbbell|oiseau;oiseau halteres
reverse_pec_deck|Rear Delt Fly (Machine)|WR|shoulders|upper_back|machine|reverse pec deck;oiseau machine
rear_delt_cable_fly|Rear Delt Fly (Cable)|WR|shoulders|upper_back|machine|oiseau poulie
pike_push_up|Pike Push-Up|BW|shoulders|triceps|none|pompes piquees
handstand_push_up|Handstand Push-Up|BW|shoulders|triceps|none|pompes en equilibre
barbell_curl|Bicep Curl (Barbell)|WR|biceps|forearms|barbell|curl barre;curl biceps
ez_bar_curl|Bicep Curl (EZ Bar)|WR|biceps|forearms|barbell|curl barre ez
dumbbell_curl|Bicep Curl (Dumbbell)|WR|biceps|forearms|dumbbell|curl halteres
hammer_curl|Hammer Curl (Dumbbell)|WR|biceps|forearms|dumbbell|curl marteau
incline_dumbbell_curl|Incline Curl (Dumbbell)|WR|biceps||dumbbell|curl incline
preacher_curl|Preacher Curl (EZ Bar)|WR|biceps||barbell|curl pupitre;larry scott
machine_preacher_curl|Preacher Curl (Machine)|WR|biceps||machine|curl pupitre machine
dumbbell_preacher_curl|Preacher Curl (Dumbbell)|WR|biceps||dumbbell|curl pupitre haltere
cable_curl|Bicep Curl (Cable)|WR|biceps||machine|curl poulie
bayesian_curl|Bayesian Curl (Cable)|WR|biceps||machine|curl poulie derriere
spider_curl|Spider Curl (Dumbbell)|WR|biceps||dumbbell|curl araignee
concentration_curl|Concentration Curl (Dumbbell)|WR|biceps||dumbbell|curl concentre
band_curl|Bicep Curl (Band)|RO|biceps||resistance_band|curl elastique
triceps_pushdown|Triceps Pushdown (Cable)|WR|triceps||machine|extension triceps poulie;pushdown
rope_pushdown|Triceps Pushdown (Rope)|WR|triceps||machine|extension triceps corde
overhead_cable_triceps_extension|Overhead Triceps Extension (Cable)|WR|triceps||machine|extension triceps nuque poulie
overhead_dumbbell_triceps_extension|Overhead Triceps Extension (Dumbbell)|WR|triceps||dumbbell|extension triceps nuque haltere
skull_crusher|Skull Crusher (EZ Bar)|WR|triceps||barbell|barre au front;extension triceps couche
dumbbell_skull_crusher|Skull Crusher (Dumbbell)|WR|triceps||dumbbell|extension triceps couche halteres
close_grip_bench_press|Close-Grip Bench Press (Barbell)|WR|triceps|chest,shoulders|barbell|developpe couche prise serree
jm_press|JM Press (Barbell)|WR|triceps|chest|barbell|jm press
cable_triceps_kickback|Triceps Kickback (Cable)|WR|triceps||machine|kickback poulie
seated_dip_machine|Seated Dip (Machine)|WR|triceps|chest|machine|dips machine
wrist_curl|Wrist Curl (Dumbbell)|WR|forearms||dumbbell|flexion poignets
reverse_barbell_curl|Reverse Curl (Barbell)|WR|forearms|biceps|barbell|curl pronation
farmers_carry|Farmer's Carry (Dumbbell)|SD|forearms|traps,full_body|dumbbell|marche du fermier;farmer walk
dead_hang|Dead Hang|DU|forearms|lats|none|suspension barre
back_squat|Squat (Barbell)|WR|quadriceps|glutes,hamstrings|barbell|squat;back squat;squat barre
front_squat|Front Squat (Barbell)|WR|quadriceps|glutes,abdominals|barbell|squat avant
goblet_squat|Goblet Squat (Dumbbell)|WR|quadriceps|glutes|dumbbell|squat gobelet
hack_squat|Hack Squat (Machine)|WR|quadriceps|glutes|machine|hack squat
pendulum_squat|Pendulum Squat (Machine)|WR|quadriceps|glutes|machine|squat pendule
belt_squat|Belt Squat (Machine)|WR|quadriceps|glutes|machine|squat ceinture
smith_machine_squat|Squat (Smith Machine)|WR|quadriceps|glutes|machine|squat smith;squat cadre guide
leg_press|Leg Press (Machine)|WR|quadriceps|glutes,hamstrings|machine|presse a cuisses;presse jambes
bulgarian_split_squat|Bulgarian Split Squat (Dumbbell)|WR|quadriceps|glutes|dumbbell|fentes bulgares;split squat
walking_lunge|Walking Lunge (Dumbbell)|WR|quadriceps|glutes,hamstrings|dumbbell|fentes marchees;fentes
reverse_lunge|Reverse Lunge (Dumbbell)|WR|quadriceps|glutes|dumbbell|fentes arriere
step_up|Step-Up (Dumbbell)|WR|quadriceps|glutes|dumbbell|montee sur banc
bodyweight_squat|Squat (Bodyweight)|BW|quadriceps|glutes|none|air squat;squat poids du corps
pistol_squat|Pistol Squat|BW|quadriceps|glutes|none|squat une jambe
sissy_squat|Sissy Squat|BW|quadriceps||none|sissy squat
leg_extension|Leg Extension (Machine)|WR|quadriceps||machine|extension quadriceps;leg extension
romanian_deadlift|Romanian Deadlift (Barbell)|WR|hamstrings|glutes,lower_back|barbell|rdl;souleve de terre roumain
dumbbell_romanian_deadlift|Romanian Deadlift (Dumbbell)|WR|hamstrings|glutes,lower_back|dumbbell|rdl halteres;souleve de terre roumain halteres
stiff_leg_deadlift|Stiff-Leg Deadlift (Barbell)|WR|hamstrings|glutes,lower_back|barbell|souleve de terre jambes tendues
single_leg_rdl|Single-Leg Romanian Deadlift (Dumbbell)|WR|hamstrings|glutes|dumbbell|rdl une jambe
good_morning|Good Morning (Barbell)|WR|hamstrings|lower_back,glutes|barbell|good morning
lying_leg_curl|Lying Leg Curl (Machine)|WR|hamstrings||machine|leg curl allonge;ischios allonge
seated_leg_curl|Seated Leg Curl (Machine)|WR|hamstrings||machine|leg curl assis;ischios assis
standing_leg_curl|Standing Leg Curl (Machine)|WR|hamstrings||machine|leg curl debout
nordic_hamstring_curl|Nordic Hamstring Curl|BW|hamstrings||none|nordic curl;nordiques
glute_ham_raise|Glute-Ham Raise|BW|hamstrings|glutes|none|ghr
barbell_hip_thrust|Hip Thrust (Barbell)|WR|glutes|hamstrings|barbell|hip thrust;releve de bassin
machine_hip_thrust|Hip Thrust (Machine)|WR|glutes|hamstrings|machine|hip thrust machine
glute_bridge|Glute Bridge|BW|glutes|hamstrings|none|pont fessier
cable_glute_kickback|Glute Kickback (Cable)|WR|glutes|hamstrings|machine|kickback fessier poulie
kettlebell_swing|Kettlebell Swing|WR|glutes|hamstrings,lower_back|kettlebell|swing kettlebell
hip_abduction_machine|Hip Abduction (Machine)|WR|abductors|glutes|machine|abducteurs;machine abducteurs
hip_adduction_machine|Hip Adduction (Machine)|WR|adductors||machine|adducteurs;machine adducteurs
standing_calf_raise|Standing Calf Raise (Machine)|WR|calves||machine|mollets debout;extension mollets
seated_calf_raise|Seated Calf Raise (Machine)|WR|calves||machine|mollets assis
leg_press_calf_raise|Calf Press (Leg Press)|WR|calves||machine|mollets presse
single_leg_calf_raise|Single-Leg Calf Raise|BW|calves||none|mollets une jambe
sled_push|Sled Push|SD|quadriceps|glutes,calves|other|pousse traineau;prowler
plank|Plank|DU|abdominals|shoulders|none|gainage;planche
side_plank|Side Plank|DU|abdominals||none|gainage lateral
weighted_plank|Plank (Weighted)|WD|abdominals|shoulders|plate|gainage leste
hollow_body_hold|Hollow Body Hold|DU|abdominals||none|hollow
l_sit|L-Sit|DU|abdominals|triceps|none|l sit
crunch|Crunch|BW|abdominals||none|abdos;crunch au sol
cable_crunch|Cable Crunch (Kneeling)|WR|abdominals||machine|crunch poulie
machine_crunch|Crunch (Machine)|WR|abdominals||machine|crunch machine
hanging_leg_raise|Hanging Leg Raise|BW|abdominals||none|releve de jambes suspendu
captains_chair_knee_raise|Knee Raise (Captain's Chair)|BW|abdominals||other|releve de genoux;chaise romaine
lying_leg_raise|Lying Leg Raise|BW|abdominals||none|releve de jambes allonge
ab_wheel_rollout|Ab Wheel Rollout|BW|abdominals|lats|other|roue abdominale
dead_bug|Dead Bug|BW|abdominals||none|dead bug
pallof_press|Pallof Press (Cable)|WR|abdominals||machine|anti rotation
mountain_climber|Mountain Climber|DU|abdominals|cardio|none|grimpeur
running|Running|DD|cardio||none|course a pied;footing;jogging
treadmill_run|Running (Treadmill)|DD|cardio||machine|tapis de course
incline_treadmill_walk|Incline Walk (Treadmill)|DD|cardio|glutes,calves|machine|marche inclinee tapis
walking|Walking|DD|cardio||none|marche
cycling|Cycling|DD|cardio|quadriceps|other|velo
stationary_bike|Stationary Bike|DD|cardio|quadriceps|machine|velo appartement;velo stationnaire
rowing_machine|Rowing (Machine)|DD|cardio|upper_back,quadriceps|machine|rameur
ski_erg|Ski Erg|DD|cardio|lats,triceps|machine|ski erg
swimming|Swimming|DD|cardio|full_body|none|natation
elliptical|Elliptical|DU|cardio||machine|velo elliptique
stair_climber|Stair Climber|DU|cardio|glutes,quadriceps|machine|escalier;stairmaster
jump_rope|Jump Rope|DU|cardio|calves|other|corde a sauter
battle_ropes|Battle Ropes|DU|full_body|shoulders|other|cordes ondulatoires
burpee|Burpee|BW|full_body||none|burpees
box_jump|Box Jump|BW|quadriceps|glutes,calves|other|saut sur boite
power_clean|Power Clean (Barbell)|WR|full_body|traps,quadriceps|barbell|epaule;power clean
hang_clean|Hang Clean (Barbell)|WR|full_body|traps,quadriceps|barbell|epaule suspendu
clean_and_press|Clean and Press (Barbell)|WR|full_body|shoulders|barbell|epaule jete
barbell_thruster|Thruster (Barbell)|WR|full_body|quadriceps,shoulders|barbell|thruster
dumbbell_snatch|Snatch (Dumbbell)|WR|full_body|shoulders|dumbbell|arrache haltere
turkish_get_up|Turkish Get-Up (Kettlebell)|WR|full_body|shoulders,abdominals|kettlebell|releve turc
hamstring_stretch|Hamstring Stretch|DU|hamstrings||none|etirement ischios;stretch
hip_flexor_stretch|Hip Flexor Stretch|DU|quadriceps|glutes|none|etirement psoas;fente etirement
couch_stretch|Couch Stretch|DU|quadriceps||none|etirement quadriceps
pigeon_stretch|Pigeon Stretch|DU|glutes||none|pigeon;etirement fessier
childs_pose|Child's Pose|DU|lower_back|lats|none|posture enfant;etirement dos
cat_cow|Cat-Cow|RO|lower_back|abdominals|none|chat vache;mobilite
thread_the_needle|Thread the Needle|RO|upper_back|shoulders|none|enfiler aiguille;rotation thoracique
worlds_greatest_stretch|World's Greatest Stretch|RO|full_body||none|meilleur etirement;mobilite
doorway_chest_stretch|Doorway Chest Stretch|DU|chest|shoulders|none|etirement pectoraux
band_shoulder_dislocate|Shoulder Dislocate (Band)|RO|shoulders|upper_back|resistance_band|passe epaule elastique
deep_squat_hold|Deep Squat Hold|DU|quadriceps|glutes,adductors|none|squat profond;mobilite hanches
calf_stretch|Calf Stretch|DU|calves||none|etirement mollets
wall_ball|Wall Ball|WR|full_body|quadriceps,shoulders|other|wall ball
"""

MUSCLES = set(("abdominals shoulders biceps triceps forearms quadriceps hamstrings calves glutes abductors "
               "adductors lats upper_back traps lower_back chest cardio neck full_body other").split())
EQUIPMENT = set("none barbell dumbbell kettlebell machine plate resistance_band suspension other".split())


def main():
    out, ids, titles = [], set(), set()
    for line in ROWS.strip().splitlines():
        eid, title, t, prim, sec, eq, aliases = [x.strip() for x in line.split("|")]
        secondary = [s for s in sec.split(",") if s]
        assert t in TYPES, line
        assert prim in MUSCLES and eq in EQUIPMENT and all(s in MUSCLES for s in secondary), line
        assert eid not in ids, eid
        assert title.lower() not in titles, title
        ids.add(eid)
        titles.add(title.lower())
        out.append({"id": eid, "title": title, "type": TYPES[t], "primary": prim, "secondary": secondary,
                    "equipment": eq, "aliases": [a.strip() for a in aliases.split(";") if a.strip()]})
    dest = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                         "..", "..", "App", "Resources", "exercises.json"))
    with open(dest, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(out, fh, indent=1, ensure_ascii=False)
    print(len(out), "exercises ->", dest)


if __name__ == "__main__":
    main()
