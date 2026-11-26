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
        return d
    }
}
