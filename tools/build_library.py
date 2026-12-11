import json, os, sys, io, urllib.request
from PIL import Image
DB = json.load(open('/home/claude/dl/fedb/exercises.json'))
BYID = {x['id']: x for x in DB}
OUT = '/home/claude/lwb/assets'
# (id, name, muscle, kind, dbid)   kind: weight | bodyweight | time
L = [
 # --- user's program ---
 ('pullup_wide','Pull-ups (wide grip)','Back','bodyweight','Wide-Grip_Rear_Pull-Up'),
 ('bench_press','Bench press','Chest','weight','Barbell_Bench_Press_-_Medium_Grip'),
 ('db_press_close','Dumbbell press close grip','Chest','weight','Dumbbell_Bench_Press_with_Neutral_Grip'),
 ('db_upright_row','Dumbbells pull up','Shoulders','weight','Standing_Dumbbell_Upright_Row'),
 ('lateral_raise','Lateral raises','Shoulders','weight','Side_Lateral_Raise'),
 ('biceps_curl_db','Biceps extension','Biceps','weight','Dumbbell_Bicep_Curl'),
 ('skull_crusher','Skull crusher','Triceps','weight','EZ-Bar_Skullcrusher'),
 ('standing_calf','Standing calf raises','Calves','weight','Standing_Calf_Raises'),
 ('squat','Sit downs (squat)','Legs','weight','Barbell_Squat'),
 ('leg_curl','Leg curl','Legs','weight','Lying_Leg_Curls'),
 ('hyperextension','Hyperextension','Core','bodyweight','Hyperextensions_Back_Extensions'),
 ('plank','Plank','Core','time','Plank'),
 ('lat_pulldown','Lat pulldown','Back','weight','Wide-Grip_Lat_Pulldown'),
 ('seated_cable_row','Seated cable row','Back','weight','Seated_Cable_Rows'),
 ('incline_db_press','Incline dumbbell press','Chest','weight','Incline_Dumbbell_Press'),
 ('reverse_butterfly','Reverse butterfly','Shoulders','weight','Reverse_Machine_Flyes'),
 ('db_around','Dumbbell around','Biceps','weight','Alternate_Incline_Dumbbell_Curl'),
 ('triceps_pushdown','Triceps pulldown','Triceps','weight','Triceps_Pushdown'),
 ('leg_press','Leg press','Legs','weight','Leg_Press'),
 ('romanian_deadlift','Romanian deadlift','Legs','weight','Romanian_Deadlift'),
 ('leg_raises','Leg raises','Core','bodyweight','Hanging_Leg_Raise'),
 ('db_row','Dumbbell row','Back','weight','One-Arm_Dumbbell_Row'),
 ('incline_bench','Incline bench press','Chest','weight','Barbell_Incline_Bench_Press_-_Medium_Grip'),
 ('butterfly','Butterfly','Chest','weight','Butterfly'),
 ('cable_front_raise','Cable front raise','Shoulders','weight','Front_Cable_Raise'),
 ('hammer_curl','Hammers','Biceps','weight','Hammer_Curls'),
 ('overhead_db_ext','Overhead dumbbell extension','Triceps','weight','Standing_Dumbbell_Triceps_Extension'),
 ('leg_extension','Leg extension','Legs','weight','Leg_Extensions'),
 ('db_lunges','Dumbbell lunges','Legs','weight','Dumbbell_Lunges'),
 ('body_curl','Body curl','Core','bodyweight','Crunches'),
 # --- common bodybuilding ---
 ('deadlift','Deadlift','Back','weight','Barbell_Deadlift'),
 ('barbell_row','Barbell row','Back','weight','Bent_Over_Barbell_Row'),
 ('tbar_row','T-bar row','Back','weight','T-Bar_Row_with_Handle'),
 ('chin_up','Chin-ups','Back','bodyweight','Chin-Up'),
 ('pullups','Pull-ups','Back','bodyweight','Pullups'),
 ('close_pulldown','Close-grip pulldown','Back','weight','Close-Grip_Front_Lat_Pulldown'),
 ('straight_arm_pulldown','Straight-arm pulldown','Back','weight','Straight-Arm_Pulldown'),
 ('db_pullover','Dumbbell pullover','Back','weight','Bent-Arm_Dumbbell_Pullover'),
 ('shrug_db','Dumbbell shrug','Traps','weight','Dumbbell_Shrug'),
 ('shrug_bb','Barbell shrug','Traps','weight','Barbell_Shrug'),
 ('db_bench','Dumbbell bench press','Chest','weight','Dumbbell_Bench_Press'),
 ('close_bench','Close-grip bench press','Triceps','weight','Close-Grip_Barbell_Bench_Press'),
 ('decline_bench','Decline bench press','Chest','weight','Decline_Barbell_Bench_Press'),
 ('machine_bench','Machine chest press','Chest','weight','Machine_Bench_Press'),
 ('db_fly','Dumbbell flyes','Chest','weight','Dumbbell_Flyes'),
 ('incline_db_fly','Incline dumbbell flyes','Chest','weight','Incline_Dumbbell_Flyes'),
 ('cable_crossover','Cable crossover','Chest','weight','Cable_Crossover'),
 ('dips_chest','Dips (chest)','Chest','bodyweight','Dips_-_Chest_Version'),
 ('pushups','Push-ups','Chest','bodyweight','Pushups'),
 ('ohp','Overhead press','Shoulders','weight','Standing_Military_Press'),
 ('db_shoulder_press','Dumbbell shoulder press','Shoulders','weight','Dumbbell_Shoulder_Press'),
 ('arnold_press','Arnold press','Shoulders','weight','Arnold_Dumbbell_Press'),
 ('machine_shoulder_press','Machine shoulder press','Shoulders','weight','Machine_Shoulder_Military_Press'),
 ('front_db_raise','Dumbbell front raise','Shoulders','weight','Front_Dumbbell_Raise'),
 ('cable_lateral','Cable lateral raise','Shoulders','weight','Cable_Seated_Lateral_Raise'),
 ('rear_delt_fly','Rear delt fly (dumbbell)','Shoulders','weight','Seated_Bent-Over_Rear_Delt_Raise'),
 ('face_pull','Face pull','Shoulders','weight','Face_Pull'),
 ('upright_row_bb','Barbell upright row','Shoulders','weight','Upright_Barbell_Row'),
 ('barbell_curl','Barbell curl','Biceps','weight','Barbell_Curl'),
 ('ez_curl','EZ-bar curl','Biceps','weight','Close-Grip_EZ_Bar_Curl'),
 ('preacher_curl','Preacher curl','Biceps','weight','Preacher_Curl'),
 ('incline_curl','Incline dumbbell curl','Biceps','weight','Incline_Dumbbell_Curl'),
 ('concentration_curl','Concentration curl','Biceps','weight','Concentration_Curls'),
 ('cable_hammer','Rope hammer curl','Biceps','weight','Cable_Hammer_Curls_-_Rope_Attachment'),
 ('rope_pushdown','Rope pushdown','Triceps','weight','Triceps_Pushdown_-_Rope_Attachment'),
 ('overhead_cable_ext','Overhead cable extension','Triceps','weight','Cable_Rope_Overhead_Triceps_Extension'),
 ('dips_triceps','Dips (triceps)','Triceps','bodyweight','Dips_-_Triceps_Version'),
 ('bench_dips','Bench dips','Triceps','bodyweight','Bench_Dips'),
 ('front_squat','Front squat','Legs','weight','Front_Barbell_Squat'),
 ('hack_squat','Hack squat','Legs','weight','Hack_Squat'),
 ('split_squat','Split squat (dumbbells)','Legs','weight','Split_Squat_with_Dumbbells'),
 ('goblet_squat','Goblet squat','Legs','weight','Goblet_Squat'),
 ('seated_leg_curl','Seated leg curl','Legs','weight','Seated_Leg_Curl'),
 ('stiff_leg_dl','Stiff-legged deadlift','Legs','weight','Stiff-Legged_Barbell_Deadlift'),
 ('hip_thrust','Hip thrust','Glutes','weight','Barbell_Hip_Thrust'),
 ('glute_bridge','Glute bridge','Glutes','weight','Barbell_Glute_Bridge'),
 ('adductor','Hip adduction (cable)','Legs','weight','Cable_Hip_Adduction'),
 ('abductor','Hip abduction machine','Glutes','weight','Thigh_Abductor'),
 ('seated_calf','Seated calf raises','Calves','weight','Seated_Calf_Raise'),
 ('leg_press_calf','Calf press on leg press','Calves','weight','Calf_Press_On_The_Leg_Press_Machine'),
 ('crunches','Crunches','Core','bodyweight','Crunches'),
 ('cable_crunch','Cable crunch','Core','weight','Cable_Crunch'),
 ('reverse_crunch','Reverse crunch','Core','bodyweight','Reverse_Crunch'),
 ('lying_leg_raise','Lying leg raise','Core','bodyweight','Flat_Bench_Lying_Leg_Raise'),
 ('russian_twist','Russian twist','Core','bodyweight','Russian_Twist'),
 ('ab_roller','Ab roller','Core','bodyweight','Ab_Roller'),
 ('side_plank','Side plank','Core','time','Push_Up_to_Side_Plank'),
 ('wrist_curl','Wrist curl','Forearms','weight','Palms-Up_Barbell_Wrist_Curl_Over_A_Bench'),
 ('farmers_walk','Farmer\'s walk','Forearms','weight','Farmers_Walk'),
]
ids=set()
missing=[x[4] for x in L if x[4] not in BYID]
if missing: print('MISSING',missing); sys.exit(1)
os.makedirs(OUT+'/ex', exist_ok=True)
lib=[]
for (i,n,m,k,db) in L:
    assert i not in ids, i; ids.add(i)
    e=BYID[db]
    imgs=[]
    for j,p in enumerate(e['images'][:2]):
        dst=f'{OUT}/ex/{db}_{j}.jpg'
        if not os.path.exists(dst):
            url='https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/'+urllib.request.quote(p)
            data=urllib.request.urlopen(url, timeout=60).read()
            im=Image.open(io.BytesIO(data)).convert('RGB')
            im.thumbnail((640,640))
            im.save(dst,'JPEG',quality=72,optimize=True,progressive=True)
        imgs.append(f'assets/ex/{db}_{j}.jpg')
    lib.append(dict(id=i,name=n,muscle=m,kind=k,images=imgs,equipment=e.get('equipment') or '',instructions=e['instructions']))
json.dump(lib, open(OUT+'/exercises.json','w'), indent=0, ensure_ascii=False)
print(len(lib))
