extends Node3D
## Handling after the reference video: strong acceleration up to high speed,
## quick and smooth lane changes, steady at speed and no drifting. Releasing
## the steering lines the car up with the road.
## The car drives on a flat plane (XZ). Forward is -Z. Steering input > 0 turns right.

@export_group("Engine")
## Top speed in metres per second (about 288 km/h).
@export var max_speed: float = 80.0
## Top reverse speed in metres per second.
@export var max_reverse_speed: float = 9.0
## Wheel power divided by mass (W/kg). Sets acceleration at higher speeds.
@export var power_to_mass: float = 170.0
## Strongest acceleration the front tyres can deliver from low speed (m/s^2).
@export var traction_acceleration: float = 8.0
## Full brake deceleration on a dry road (m/s^2).
@export var brake_deceleration: float = 15.0
## Reverse acceleration in metres per second squared.
@export var reverse_acceleration: float = 3.0
## Rolling resistance (m/s^2).
@export var rolling_resistance: float = 0.13
## Air drag: deceleration = air_drag * speed^2.
@export var air_drag: float = 0.00026
## Engine braking with the accelerator released (m/s^2), plus a part that
## grows with speed.
@export var engine_braking: float = 0.45
@export var engine_braking_per_speed: float = 0.008
## How fast the pedals go down and come back up (full travel per second).
@export var pedal_press_rate: float = 6.0
@export var pedal_release_rate: float = 10.0
## Half width of the asphalt in metres (16 m road -> 8.0).
@export var road_half_width: float = 8.0
## How firmly sideways speed is taken away near the road edge (m/s^2).
## Lower values start the soft stop farther from the edge.
@export var edge_deceleration: float = 90.0
## How fast the car turns to run along the edge (radians per second).
@export var edge_align_rate: float = 9.0

@export_group("Handling")
## Distance between front and rear axles in metres.
@export var wheel_base: float = 2.65
## Maximum steering angle at low speed in radians.
@export var low_speed_steer: float = 0.55
## Cornering asked for by full steering, at low and at high speed (m/s^2).
## About 1.2 to 1.3 g, a sporty road car.
@export var cornering_low_speed: float = 17.0
@export var cornering_high_speed: float = 16.0
## How fast the steering input builds and returns (full lock per second).
## Full lock takes about 0.13 s, full return about 0.09 s, so a quick
## counter-steer in traffic answers at once without feeling twitchy.
@export var steer_rate: float = 10.0
@export var steer_return_rate: float = 14.0
## How fast the steering crosses to the opposite lock when the driver
## changes their mind mid lane-change. Much faster than building steering
## from centre, so counter-steering arrests the move into the next lane
## and brings the car back instead of letting momentum carry it over.
@export var counter_steer_rate: float = 22.0
## Speed scrubbed off by hard cornering: deceleration grows with the square
## of the sideways acceleration, so clean lines keep their speed and
## constant full-lock weaving slowly bleeds it away.
@export var cornering_scrub: float = 0.0035
## Time the body needs to start turning, at low and high speed (seconds).
@export var yaw_response_low: float = 0.05
@export var yaw_response_high: float = 0.055
## Total tyre grip on a dry road (m/s^2). Braking and cornering share it.
@export var tyre_grip: float = 40.0
## How stiffly the tyres remove sideways slip (per second). Kept soft so
## the car glides between lanes with momentum, like the reference video;
## counter-steering temporarily stiffens it (see player_car.gd).
@export var lateral_grip: float = 30.0
## Largest slide angle in degrees, so a slide is always catchable.
@export var max_slip_angle: float = 7.0
## Sideways speed (m/s) reached while a steering button is held. It limits the
## heading angle, so lane changes feel the same at any speed and never spin.
@export var max_side_speed: float = 15.0
## How quickly the car straightens along the road when steering is released.
## Gentle, so releasing the steering settles the car smoothly in its lane
## instead of snapping it straight.
@export var straighten_rate: float = 14.0
## Largest slide angle while drifting (long hard turn), in degrees.
@export var drift_slip_angle: float = 7.0
## Below this speed (m/s) hard turns do not start a drift.
@export var drift_min_speed: float = 16.0
## Largest slide angle in degrees after a long hard turn, so the rear steps
## out a little and the slide stays easy to catch.
@export var slide_slip_angle: float = 7.0
## How much rear grip is given up during that light slide (0..1).
@export_range(0.0, 1.0, 0.05) var slide_grip_loss: float = 0.0
## Extra turning while the light slide settles.
@export var slide_yaw_boost: float = 0.0
## Share of a light drift that a long hard turn starts (0..1).
@export_range(0.0, 1.0, 0.05) var hard_turn_drift: float = 0.0
## How hard the rear slides outward while drifting and steering (m/s^2).
@export var drift_slide_acceleration: float = 0.0
## Share of the dry grip that is left on a wet road.
@export_range(0.3, 1.0, 0.05) var wet_grip_factor: float = 0.65
@export_group("Nodes")
## Path to the CarVisuals node that animates the wheels.
@export var visuals_path: NodePath

## False while the start menu is open: the pedals and steering are ignored.
var controls_enabled := true

## Largest heading sine to the road at high speed without drift (about 9 degrees).
const HIGH_SPEED_HEADING_SINE := 0.085
## Largest heading sine at low speed, so low-speed steering stays agile.
const LOW_SPEED_HEADING_SINE := 0.20
## Speed (m/s) by which the heading limit reaches its high-speed value.
const HEADING_SPEED_SPAN := 42.0
## How firmly the heading is eased into its limit (per second).
const HEADING_LIMIT_GAIN := 6.0
## The physics always runs in fixed steps of this length, so the driving
## feels the same at every frame rate.
const PHYSICS_STEP := 1.0 / 120.0
## Length of the smooth drop in pull while the gearbox changes up (seconds).
const SHIFT_DIP_TIME := 0.12
## Deepest part of that drop, as a share of the pull.
const SHIFT_DIP := 0.12

## Half size of the body of the chosen car, used for the road edge and every
## collision.
var half_width := CarCatalog.DENA_HALF_SIZE.x
var half_length := CarCatalog.DENA_HALF_SIZE.y
## How strongly potholes slow and tug the car (lower with stability upgrades).
var bump_effect := 1.0

var _visuals: CarVisuals

var _velocity: Vector2 = Vector2.ZERO
var _yaw: float = 0.0
var _steer: float = 0.0
## Smoothed steering input, -1..1.
var _steer_input: float = 0.0
var _yaw_rate: float = 0.0
## 0 = gripping, 1 = drifting. Changes smoothly.
var _drift: float = 0.0
## Light tail step-out after a long hard turn, 0..1.
var _slide: float = 0.0
## Seconds the steering has been held, so a quick lane change stays clean
## while a long hard turn eases into a light drift.
var _steer_hold: float = 0.0
## True while steering against the sideways motion: the driver has changed
## their mind and wants back into their own lane.
var _counter_steering := false
## Pedal travel before the smoothing curve, -1..1.
var _throttle_raw: float = 0.0
var _brake_raw: float = 0.0
var _throttle: float = 0.0
var _brake: float = 0.0
var _long_accel: float = 0.0
var _lat_accel: float = 0.0
var _engine: EngineAudio
var _last_gear: int = 1
var _shift_time: float = 0.0
var _forward_speed: float = 0.0
## Heading change from a crash that is still to be applied (radians).
var _crash_turn: float = 0.0
## Time not yet simulated by a fixed physics step (seconds).
var _step_left: float = 0.0
## Indicator state: -1 left, 0 off, +1 right. Hazards blink both sides.
var indicator_side := 0
var hazards_on := false
var lights_on := false
var _blink_t := 0.0
## Lane-change commitment: once the driver has clearly asked for the next
## lane, releasing the button still finishes the glide into that lane
## instead of straightening early and drifting back. Counter-steering
## cancels it at once.
var _commit_target_x := 0.0
var _commit_dir := 0.0
var _commit_start_x := 0.0
var _commit_hold := 0.0
var _commit_time := 0.0

