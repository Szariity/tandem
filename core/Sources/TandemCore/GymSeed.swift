import Foundation

/// Gym seed — 14 ladders (06-gym §7.1) + §7.3 baseline program. IDs deterministic.
public struct TDGymData {
    public var ladders: [TDLadder] = []
    public var exercises: [TDExercise] = []
    /// Template name → ordered ladder names (§7.3).
    public var templates: [(name: String, ladders: [String])] = [
        ("Push A", ["Push-up", "Pike press", "Dip", "Plank"]),
        ("Legs & Core", ["Squat", "Hinge / bridge", "Calf raise", "Leg raise", "Side plank"]),
        ("Pull & Full", ["Row / pull", "Back extension", "Push-up", "Squat", "Hollow"]),
        ("Cardio 15", ["Cardio"]),
    ]
    /// weekday 1=Mon…7=Sun → (template, start time)
    public var program: [(day: Int, template: String?, time: String)] = [
        (1, "Push A", "06:30"), (2, nil, "06:30"), (3, "Legs & Core", "06:30"),
        (4, nil, "06:30"), (5, "Pull & Full", "06:30"), (6, "Cardio 15", "09:00"), (7, nil, "06:30"),
    ]
    /// Equipment ON by default (GYM-1): floor, wall, chair, table, door+towel. OFF: step, anchor, bar.
    public static let defaultEquipment: Set<String> = ["wall", "chair", "table", "door_towel"]
    public init() {}
}

public enum TDGymSeed {
    public static let ns = TDDemo.ns + ".gym"

    public static func seed() -> TDGymData {
        var d = TDGymData()
        func L(_ key: String, _ name: String, _ area: TDArea, _ sec: [TDArea] = [], _ def: Int,
               _ rungs: [(String, TDMode, Int, Int, [String], [String])]) {
            let lid = ns + ".lad." + key
            d.ladders.append(TDLadder(id: lid, name: name, area: area, secondaryAreas: sec,
                                      defaultRung: def, sortOrder: d.ladders.count))
            for (i, r) in rungs.enumerated() {
                d.exercises.append(TDExercise(id: lid + ".r\(i)", ladderID: lid, rung: i,
                                              name: r.0, mode: r.1, lo: r.2, hi: r.3,
                                              equipment: r.4, cues: r.5))
            }
        }
        L("pushup", "Push-up", .chest, [.arms, .shoulders], 2, [
            ("Wall push-up", .reps, 8, 15, ["wall"], ["Body straight, hands at shoulder height", "Slow 2-second lower"]),
            ("Incline push-up", .reps, 8, 15, ["chair"], ["Hands on the edge, body in one line", "Elbows ~45° from the body"]),
            ("Knee push-up", .reps, 6, 15, [], ["Hips forward — no bend at the waist", "Chest to the floor, not chin"]),
            ("Push-up", .reps, 5, 15, [], ["Full body tension like a plank", "Chest nearly touches, full lockout"]),
            ("Diamond push-up", .reps, 5, 12, [], ["Thumbs and index fingers form a diamond", "Elbows track along the ribs"]),
            ("Decline push-up", .reps, 5, 12, ["chair"], ["Feet up on the chair", "Keep hips level — no sagging"]),
            ("Archer push-up", .repsEachSide, 3, 8, [], ["Wide hands; bend one arm, other stays straight", "Alternate sides each rep"]),
            ("One-arm incline push-up", .repsEachSide, 3, 8, ["table"], ["One hand on the table edge", "Resist rotation through the hips"]),
        ])
        L("dip", "Dip", .arms, [.chest], 0, [
            ("Bench dip, knees bent", .reps, 6, 15, ["chair"], ["Hands behind you on the chair", "Feet close, knees bent 90°"]),
            ("Bench dip, legs straight", .reps, 6, 15, ["chair"], ["Legs out straight", "Shoulders down, away from ears"]),
            ("Feet-elevated bench dip", .reps, 6, 12, ["chair"], ["Feet on a second chair", "Elbows track straight back"]),
        ])
        L("pike", "Pike press", .shoulders, [], 1, [
            ("Pike hold", .hold, 15, 40, [], ["Hips high, arms straight", "Push the floor away"]),
            ("Pike push-up", .reps, 4, 12, [], ["Head travels forward of the hands", "Press up, not back"]),
            ("Feet-elevated pike push-up", .reps, 4, 10, ["chair"], ["Feet on the chair — steeper angle", "Slow negative"]),
            ("Wall handstand hold", .hold, 15, 60, ["wall"], ["Chest to wall, fingers spread", "Push tall through the shoulders"]),
            ("Handstand push-up negative", .reps, 2, 6, ["wall"], ["Lower over 3–5 seconds", "Tripod: head forward of hands"]),
            ("Wall handstand push-up", .reps, 1, 8, ["wall"], ["Full range — head taps lightly", "Keep ribs in"]),
        ])
        L("row", "Row / pull", .back, [.arms], 0, [
            ("Prone Y-raise", .reps, 8, 15, [], ["Thumbs up, arms in a Y", "Lift with the shoulder blades"]),
            ("Prone pull-down", .reps, 8, 15, [], ["Arms overhead, pull elbows to ribs", "Squeeze lats at the bottom"]),
            ("Door towel row", .reps, 6, 15, ["door_towel"], ["Towel around the handle, lean back", "Row chest to the door"]),
            ("Table row, knees bent", .reps, 5, 12, ["table"], ["Hang under the table edge", "Chest to the table each rep"]),
            ("Table row, legs straight", .reps, 5, 12, ["table"], ["Legs straight, body rigid", "Pause at the top"]),
            ("Pull-up negative", .reps, 3, 6, ["bar"], ["Jump or step to the top", "Lower over 4–6 seconds"]),
            ("Pull-up", .reps, 1, 10, ["bar"], ["Dead hang start", "Chin over the bar, no swinging"]),
        ])
        L("squat", "Squat", .legs, [.glutes], 1, [
            ("Chair sit-to-stand", .reps, 8, 15, ["chair"], ["Tap the chair, stand tall", "Knees track over toes"]),
            ("Squat", .reps, 10, 20, [], ["Hips below parallel if able", "Weight through the whole foot"]),
            ("Tempo squat, 3s down", .reps, 8, 15, [], ["Three seconds down", "Drive up without bouncing"]),
            ("Split squat", .repsEachSide, 6, 12, [], ["Tall torso, staggered stance", "Drop straight down"]),
            ("Reverse lunge", .repsEachSide, 6, 12, [], ["Step back, light knee touch", "Push through the front heel"]),
            ("Bulgarian split squat", .repsEachSide, 6, 12, ["chair"], ["Rear foot on the chair", "Front knee over the ankle"]),
            ("Assisted pistol squat", .repsEachSide, 3, 8, ["door_towel"], ["Hold the door for balance", "Control the whole descent"]),
            ("Pistol squat", .repsEachSide, 2, 8, [], ["Free leg out front", "Full depth, stand tall"]),
        ])
        L("hinge", "Hinge / bridge", .glutes, [.legs], 0, [
            ("Glute bridge", .reps, 10, 20, [], ["Squeeze glutes at the top", "No arch in the lower back"]),
            ("Single-leg glute bridge", .repsEachSide, 6, 15, [], ["One leg extended", "Hips stay level"]),
            ("Hip thrust", .reps, 8, 15, ["chair"], ["Shoulders on the chair edge", "Full hip extension"]),
            ("Single-leg hip thrust", .repsEachSide, 6, 12, ["chair"], ["Chin tucked", "Pause at the top"]),
            ("Nordic curl negative", .reps, 2, 6, ["anchor"], ["Anchor the feet", "Lower as slowly as you can"]),
        ])
        L("calf", "Calf raise", .legs, [], 0, [
            ("Calf raise", .reps, 12, 25, [], ["Full range — stretch, then tall", "Pause at the top"]),
            ("Single-leg calf raise", .repsEachSide, 8, 20, [], ["Wall for balance only", "Slow on the way down"]),
            ("Single-leg calf raise on step", .repsEachSide, 8, 15, ["step"], ["Heel below the step edge", "Deep stretch at the bottom"]),
        ])
        L("plank", "Plank", .core, [], 1, [
            ("Knee plank", .hold, 20, 45, [], ["Hips forward", "Breathe steadily"]),
            ("Plank", .hold, 20, 60, [], ["Ribs down, glutes tight", "Push the floor away"]),
            ("Long-lever plank", .hold, 15, 45, [], ["Elbows ahead of shoulders", "Don't let the hips sag"]),
            ("Plank shoulder taps", .reps, 10, 24, [], ["Hips don't rock", "Slow alternating taps"]),
            ("Plank walk-out", .reps, 5, 12, [], ["Walk hands out to plank", "Walk back, stand tall"]),
        ])
        L("hollow", "Hollow", .core, [], 0, [
            ("Dead bug", .repsEachSide, 6, 12, [], ["Back flat on the floor", "Opposite arm and leg extend"]),
            ("Tuck hollow hold", .hold, 15, 40, [], ["Knees tucked to chest", "Lower back pressed down"]),
            ("Hollow hold", .hold, 15, 45, [], ["Legs straight, arms overhead", "Lower back stays down"]),
            ("Hollow rocks", .reps, 8, 20, [], ["Rock without losing shape", "Slow and controlled"]),
        ])
        L("legraise", "Leg raise", .core, [], 0, [
            ("Lying knee raise", .reps, 8, 15, [], ["Knees to chest", "Lower with control"]),
            ("Lying leg raise", .reps, 6, 15, [], ["Legs straight", "Stop before the back arches"]),
            ("Reverse crunch", .reps, 8, 15, [], ["Hips lift off the floor", "Roll down slowly"]),
            ("V-up", .reps, 5, 12, [], ["Legs and torso rise together", "Touch shins at the top"]),
        ])
        L("sideplank", "Side plank", .core, [], 1, [
            ("Knee side plank", .holdEachSide, 15, 40, [], ["On forearm and knees", "Hips forward"]),
            ("Side plank", .holdEachSide, 15, 45, [], ["Stacked feet, body straight", "Top arm reaches up"]),
            ("Side plank with leg lift", .holdEachSide, 10, 30, [], ["Lift the top leg slowly", "Keep hips forward"]),
        ])
        L("backext", "Back extension", .back, [.glutes], 0, [
            ("Superman hold", .hold, 15, 40, [], ["Arms and legs lift together", "Look down — long neck"]),
            ("Superman raises", .reps, 8, 15, [], ["Small controlled lifts", "Squeeze at the top"]),
            ("Reverse snow angel", .reps, 6, 12, [], ["Arms sweep overhead to hips", "Keep chest lifted"]),
        ])
        L("cardio", "Cardio", .cardio, [], 2, [
            ("Marching in place", .interval, 20, 45, [], ["Knees up, arms swing", "Easy pace"]),
            ("Step jacks", .interval, 20, 45, [], ["Step out instead of jump", "Steady rhythm"]),
            ("Jumping jacks", .interval, 20, 45, [], ["Full arm range", "Soft landings"]),
            ("High knees", .interval, 20, 45, [], ["Knees to hip height", "Quick feet"]),
            ("Mountain climbers", .interval, 20, 45, [], ["Hips level in plank", "Knees drive to chest"]),
            ("Burpee without push-up", .interval, 20, 45, [], ["Squat, plank, squat, up", "Smooth, not rushed"]),
            ("Burpee", .interval, 20, 45, [], ["Add the push-up", "Full jump at the top"]),
        ])
        L("mobility", "Mobility", .mobility, [], 0, [
            ("Cat-cow", .reps, 8, 15, [], ["Slow spinal wave", "Match the breath"]),
            ("World's greatest stretch", .repsEachSide, 4, 8, [], ["Deep lunge + rotation", "Elbow to instep"]),
            ("Hip flexor stretch", .holdEachSide, 20, 45, [], ["Half-kneel, tuck pelvis", "Reach the same-side arm up"]),
            ("Hamstring stretch", .holdEachSide, 20, 45, [], ["Hinge from the hips", "Long spine, soft knee"]),
            ("Child's pose", .hold, 20, 45, [], ["Knees wide, arms long", "Slow breathing"]),
            ("Chest doorway stretch", .holdEachSide, 15, 40, ["door_towel"], ["Forearm on the frame", "Turn away gently"]),
            ("Thoracic rotation", .repsEachSide, 6, 12, [], ["Side-lying, arm opens up", "Hips stay stacked"]),
            ("Deep squat hold", .hold, 15, 45, [], ["Full squat, heels down", "Tall chest"]),
        ])

        // ── Library expansion (v2): every area has enough ladders to fill a 35-minute session ──
        // Appended after the original 14 so existing sort orders and IDs never change.

        // chest
        L("widepush", "Wide push-up", .chest, [.shoulders], 1, [
            ("Wide incline push-up", .reps, 8, 15, ["chair"], ["Hands wider than shoulders on the chair", "Chest to the edge"]),
            ("Wide knee push-up", .reps, 6, 15, [], ["Hands a hand-width outside the shoulders", "Elbows flare to about 60°"]),
            ("Wide push-up", .reps, 5, 15, [], ["Feel the stretch across the chest", "Squeeze the hands inward as you press"]),
            ("Wide decline push-up", .reps, 5, 12, ["chair"], ["Feet on the chair, hands wide", "Hips stay level"]),
        ])
        L("tempopush", "Tempo push-up", .chest, [.arms], 0, [
            ("Negative knee push-up", .reps, 4, 10, [], ["Lower for five slow seconds", "Reset at the top however you like"]),
            ("Negative push-up", .reps, 3, 8, [], ["Five seconds down, full body tight", "Drop the knees to push back up"]),
            ("Pause push-up", .reps, 4, 10, [], ["Hold two seconds just off the floor", "Press up without bouncing"]),
            ("One-and-a-half push-up", .reps, 4, 10, [], ["Down, halfway up, down, all the way up", "That is one rep"]),
        ])
        L("pushhold", "Push-up hold", .chest, [.core, .shoulders], 0, [
            ("High plank hold", .hold, 20, 60, [], ["Arms locked, shoulders over wrists", "Squeeze glutes and quads"]),
            ("Mid push-up hold, knees", .hold, 10, 30, [], ["Elbows at 90°, knees down", "Do not let the chest sink"]),
            ("Bottom push-up hold", .hold, 10, 30, [], ["Chest a fist off the floor", "Elbows tucked, breathe"]),
        ])

        // back
        L("proneraise", "Prone raise", .back, [.shoulders], 0, [
            ("Prone W-raise", .reps, 8, 15, [], ["Elbows bent, pull them toward the hips", "Squeeze the shoulder blades together"]),
            ("Prone T-raise", .reps, 8, 15, [], ["Arms straight out to the sides, thumbs up", "Lift from the upper back"]),
            ("Prone swimmer", .reps, 10, 20, [], ["Sweep arms from overhead to the hips", "Chest stays just off the floor"]),
            ("Prone W-raise hold", .hold, 15, 40, [], ["Hold the top of the W", "Long neck, eyes down"]),
        ])
        L("birddog", "Bird dog", .back, [.core, .glutes], 0, [
            ("Bird dog", .repsEachSide, 6, 12, [], ["Opposite arm and leg reach long", "Hips stay square to the floor"]),
            ("Bird dog hold", .holdEachSide, 10, 30, [], ["Hold the full reach", "No arch in the lower back"]),
            ("Bird dog elbow to knee", .repsEachSide, 6, 12, [], ["Touch elbow to knee under the body", "Reach long again each rep"]),
        ])
        L("scap", "Scapular control", .back, [.shoulders], 0, [
            ("Wall slide", .reps, 8, 15, ["wall"], ["Back, elbows and wrists on the wall", "Slide up without losing contact"]),
            ("Scapular push-up", .reps, 8, 15, [], ["Arms stay straight", "Sink between the shoulders, then push away"]),
            ("Reverse plank hold", .hold, 15, 45, [], ["Hands under shoulders, hips high", "Squeeze the shoulder blades back"]),
            ("Reverse plank bridge", .reps, 6, 12, [], ["Sit, then drive the hips up to a table", "Pause at the top"]),
        ])
        L("onearmrow", "Single-arm row", .back, [.arms], 0, [
            ("Single-arm door towel row", .repsEachSide, 6, 12, ["door_towel"], ["One hand on the towel, lean back", "Elbow drives past the ribs"]),
            ("Single-arm table row", .repsEachSide, 4, 10, ["table"], ["One hand on the table edge", "Do not let the body twist"]),
        ])

        // shoulders
        L("bear", "Bear", .shoulders, [.core], 0, [
            ("Bear hold", .hold, 15, 45, [], ["Knees hover an inch off the floor", "Flat back, push the floor away"]),
            ("Bear shoulder taps", .reps, 8, 20, [], ["Knees hovering, tap opposite shoulder", "Hips stay still"]),
            ("Bear crawl", .interval, 20, 45, [], ["Opposite hand and foot move together", "Small steps, knees low"]),
        ])
        L("wallwalk", "Wall walk", .shoulders, [.core, .arms], 0, [
            ("Plank to down-dog", .reps, 6, 12, [], ["From plank, push the hips up and back", "Head between the arms"]),
            ("Partial wall walk", .reps, 2, 6, ["wall"], ["Feet walk halfway up the wall", "Hands walk in only as far as is stable"]),
            ("Wall walk", .reps, 1, 6, ["wall"], ["Walk in until the chest nears the wall", "Walk back out under control"]),
        ])
        L("lean", "Planche lean", .shoulders, [.chest], 0, [
            ("Plank lean hold", .hold, 10, 30, [], ["From high plank, shift shoulders past the wrists", "Arms stay locked"]),
            ("Pseudo-planche lean", .hold, 10, 30, [], ["Fingers turned out, lean further forward", "Round the upper back slightly"]),
            ("Pseudo-planche push-up", .reps, 3, 10, [], ["Hands by the waist, lean forward", "Elbows brush the ribs"]),
        ])

        // arms
        L("closepush", "Close-grip push-up", .arms, [.chest], 1, [
            ("Close-grip incline push-up", .reps, 8, 15, ["chair"], ["Hands shoulder-width or closer on the chair", "Elbows stay against the ribs"]),
            ("Close-grip knee push-up", .reps, 6, 15, [], ["Hands under the chest", "Elbows point straight back"]),
            ("Close-grip push-up", .reps, 5, 15, [], ["Triceps do the work — elbows tight", "Full lockout at the top"]),
            ("Sphinx push-up", .reps, 4, 10, [], ["Start on forearms, press up to straight arms", "Lower the elbows together"]),
        ])
        L("triext", "Triceps extension", .arms, [], 0, [
            ("Wall triceps extension", .reps, 8, 15, ["wall"], ["Forearms on the wall, step back", "Press through the palms to straight arms"]),
            ("Table triceps extension", .reps, 6, 12, ["table"], ["Hands on the table edge, body in a line", "Bend only at the elbows"]),
            ("Floor triceps extension", .reps, 4, 10, [], ["From forearm plank, press to high plank", "Both arms together"]),
        ])
        L("curl", "Biceps curl", .arms, [.back], 0, [
            ("Towel curl isometric", .hold, 15, 40, ["door_towel"], ["Pull up on the towel as hard as you can", "Elbows at 90°, shoulders down"]),
            ("Door towel curl", .reps, 6, 12, ["door_towel"], ["Lean back, curl the body toward the hands", "Elbows stay high and still"]),
            ("Underhand table row", .reps, 5, 12, ["table"], ["Palms face you on the table edge", "Pull the chest to the hands"]),
        ])

        // legs
        L("lunge", "Lunge", .legs, [.glutes], 0, [
            ("Static lunge", .repsEachSide, 6, 12, [], ["Feet stay planted, drop straight down", "Front knee over the ankle"]),
            ("Forward lunge", .repsEachSide, 6, 12, [], ["Step forward, push back to standing", "Tall chest"]),
            ("Walking lunge", .repsEachSide, 8, 16, [], ["Step through into the next rep", "Soft back-knee touch"]),
            ("Jump lunge", .repsEachSide, 5, 12, [], ["Switch legs in the air", "Land quietly"]),
        ])
        L("wallsit", "Wall sit", .legs, [], 0, [
            ("Wall sit", .hold, 20, 60, ["wall"], ["Thighs parallel to the floor", "Back flat on the wall"]),
            ("Single-leg wall sit", .holdEachSide, 10, 30, ["wall"], ["One foot off the floor", "Hips stay level"]),
        ])
        L("stepup", "Step-up", .legs, [.glutes], 0, [
            ("Chair step-up", .repsEachSide, 6, 12, ["chair"], ["Whole foot on the chair", "Stand tall at the top"]),
            ("Slow step-down", .repsEachSide, 5, 10, ["chair"], ["Lower for three seconds", "Tap the heel, do not rest on it"]),
            ("Step-up with knee drive", .repsEachSide, 6, 12, ["chair"], ["Drive the trailing knee up", "Balance for a beat at the top"]),
        ])
        L("sidelunge", "Side lunge", .legs, [.glutes], 0, [
            ("Side lunge", .repsEachSide, 6, 12, [], ["Step wide, sit back into the hip", "Other leg stays straight"]),
            ("Cossack squat", .repsEachSide, 4, 10, [], ["Sink deep to one side, heel down", "Straight-leg toes point up"]),
        ])

        // glutes
        L("kick", "Glute kickback", .glutes, [], 0, [
            ("Donkey kick", .repsEachSide, 10, 20, [], ["On all fours, press the heel to the ceiling", "No arching the back"]),
            ("Fire hydrant", .repsEachSide, 10, 20, [], ["Knee lifts out to the side", "Hips stay square"]),
            ("Straight-leg kickback pulse", .repsEachSide, 12, 25, [], ["Leg straight behind, small pulses", "Squeeze at the top"]),
        ])
        L("abduct", "Hip abduction", .glutes, [], 0, [
            ("Clamshell", .repsEachSide, 10, 20, [], ["Side-lying, feet together, open the knee", "Do not roll the hips back"]),
            ("Side-lying leg raise", .repsEachSide, 10, 20, [], ["Top leg straight, lift slightly behind", "Lead with the heel"]),
            ("Side plank clamshell", .repsEachSide, 6, 12, [], ["Knee side plank, open the top knee", "Hips stay high"]),
        ])
        L("rdl", "Single-leg hinge", .glutes, [.legs, .back], 0, [
            ("Good morning", .reps, 10, 20, [], ["Hands behind the head, hinge at the hips", "Flat back, soft knees"]),
            ("Kickstand hinge", .repsEachSide, 8, 15, [], ["Back toe down for balance only", "Feel the front hamstring load"]),
            ("Single-leg RDL", .repsEachSide, 6, 12, [], ["Back leg and torso move as one line", "Hips stay square"]),
        ])

        // core
        L("crunch", "Crunch", .core, [], 0, [
            ("Crunch", .reps, 10, 20, [], ["Ribs toward hips, lower back stays down", "Hands light behind the head"]),
            ("Bicycle crunch", .repsEachSide, 8, 16, [], ["Elbow to the opposite knee", "Slow — no yanking the neck"]),
            ("Russian twist", .repsEachSide, 8, 16, [], ["Lean back, rotate the ribs", "Heels down to start, up when ready"]),
            ("Sit-up", .reps, 8, 20, [], ["Roll up one vertebra at a time", "Control the way down"]),
        ])

        // cardio
        L("skater", "Lateral cardio", .cardio, [.legs], 0, [
            ("Side steps", .interval, 20, 45, [], ["Quick steps side to side", "Stay low"]),
            ("Skater hops", .interval, 20, 45, [], ["Hop side to side, land on one leg", "Reach across the body"]),
            ("Lateral bounds", .interval, 20, 45, [], ["Bigger jumps, stick each landing", "Knee tracks over the toes"]),
        ])
        L("boxing", "Shadow boxing", .cardio, [.shoulders], 0, [
            ("Shadow boxing", .interval, 20, 45, [], ["Light on the feet, hands up", "Snap the punches back"]),
            ("Punches with squat ducks", .interval, 20, 45, [], ["Four punches, then duck under", "Keep the pace steady"]),
            ("Fast punches and sprawl", .interval, 20, 45, [], ["Six fast punches, drop to plank, back up", "Smooth, not frantic"]),
        ])
        L("plyo", "Jump squat", .cardio, [.legs], 0, [
            ("Squat to calf raise", .interval, 20, 45, [], ["Squat, then rise onto the toes", "No jump — steady rhythm"]),
            ("Squat jump", .interval, 20, 45, [], ["Land soft, straight into the next rep", "Arms help drive up"]),
            ("Tuck jump", .interval, 20, 45, [], ["Knees to the chest", "Reset between jumps if needed"]),
        ])

        // mobility
        L("mobhips", "Hip opener", .mobility, [], 0, [
            ("90/90 hip switch", .reps, 6, 12, [], ["Both knees at 90°, rotate side to side", "Tall chest"]),
            ("Pigeon stretch", .holdEachSide, 20, 45, [], ["Front shin across, back leg long", "Square the hips"]),
            ("Frog stretch", .hold, 20, 45, [], ["Knees wide, rock gently back", "Flat back"]),
        ])
        L("mobspine", "Spine mobility", .mobility, [], 0, [
            ("Thread the needle", .repsEachSide, 5, 10, [], ["On all fours, slide one arm under", "Follow the hand with the eyes"]),
            ("Cobra", .hold, 15, 40, [], ["Hips down, chest lifts", "Shoulders away from the ears"]),
            ("Jefferson curl", .reps, 5, 10, [], ["Roll down one vertebra at a time", "Slow, no weight"]),
        ])
        L("mobshoulder", "Shoulder opener", .mobility, [], 0, [
            ("Arm circles", .reps, 10, 20, [], ["Big slow circles, both directions", "Ribs stay down"]),
            ("Wall angel", .reps, 8, 15, ["wall"], ["Back flat on the wall", "Arms slide up and down in contact"]),
            ("Puppy pose", .hold, 20, 45, [], ["Hips over knees, chest melts down", "Arms long"]),
        ])
        L("mobleg", "Leg stretch", .mobility, [], 0, [
            ("Calf wall stretch", .holdEachSide, 20, 45, ["wall"], ["Back heel down, lean into the wall", "Straight back knee"]),
            ("Standing quad stretch", .holdEachSide, 20, 45, [], ["Heel to the glute, knees together", "Tuck the pelvis"]),
            ("Forward fold", .hold, 20, 45, [], ["Hinge at the hips, let the head hang", "Soft knees"]),
        ])
        return d
    }
}
