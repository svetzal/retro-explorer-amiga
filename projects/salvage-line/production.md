# Production in Salvage Line

<!-- markdownlint-configure-file { "MD013": { "tables": false } } -->

This draft describes how the player builds robots and, later, androids.
Recipe quantities, production rates and unlock prices are open.

## Research building types

Use one catalog for all building types. A belt, a 3D printer and a lab
are all things the player can place. Each building type has a footprint,
a build cost and a build time. It can have a research requirement.

Each placed building has a position and its own settings. A belt moves
items in its selected direction. A printer runs its selected recipe.
A lab studies its selected topic. The building type sets the options
that the player can choose.

Start with the workbench, hand-fed sorter and straight belt unlocked.
Let the player build a basic lab with materials from the first pile.
Each lab studies one topic at a time. It uses samples or parts from the
yard. Finished research unlocks building types or recipes for the base.

| Topic | Needs | Unlocks |
| --- | --- | --- |
| Material handling | Lab | Belt turns, splitters and storage bins |
| Plastic printing | Lab and sorted plastic | 3D printer and its first recipes |
| Steel refining | Lab and sorted iron and carbon | Foundry and the steel recipe |
| Batch moulding | Plastic printing, steel refining and a printed sample | Injection moulder and mould recipes |
| Robot assembly | Lab and a working motor and controller | Robot assembly station and scavenger recipe |
| Field robotics | Robot assembly and a tested sensor head | Field robot recipe |
| Tissue processing | Lab and a medical salvage sample | Tissue lab and synthetic tissue recipe |
| Android integration | Field robotics and tissue processing | Fabrication pod and android recipe |

The player can research material handling, plastic printing or steel
refining in any order. An early yard can improve its belts first or
start printing robot parts. Batch moulding joins the plastics and steel
branches when the player needs more output. It is an optional route to
more plastic parts.

In the build catalog, show the first missing research topic or part.
After research finishes, the player still pays the build cost and waits
for construction. The placed printer or moulder has its own cycle time.
Show research, construction and production times separately.

## Recover materials

Start with a workbench, a hand-fed sorter and one pile of domestic waste.
Use recovered steel for the first chassis. A foundry later makes steel
from recovered iron and carbon. That gives the yard a steady source of
steel when the stockpile runs low on reusable parts.

| Material | Example waste source | First use |
| --- | --- | --- |
| Iron | Radiators and motor cores | Motor cores and steel |
| Carbon | Graphite from spent cells | Foundry feed for steel |
| Recovered steel | Appliance panels and shelving | Frames and tracks |
| Aluminum | Heatsinks and window frames | Light casings and heat sinks |
| Copper | Wiring and motors | Coils and conductors |
| Lithium | Discarded batteries | Power cells |
| Rigid plastic | Appliance cases and rigid packaging | Housings and panels |
| Flexible plastic | Cable jackets and soft grips | Seals and pads |

Recover usable boards, sensors and memory modules from discarded
electronics. Keep them as separate salvage streams for later recipes.

## Make parts

These are game recipes. Each line names the parts or materials that the
player supplies.

| Part | Inputs | Used in |
| --- | --- | --- |
| Frame | Steel | Yard robots and industrial robots |
| Motor | Iron core, copper coil and steel shaft | Tracks and grippers |
| Gripper | Motor and steel jaws | Scavengers and industrial arms |
| Power pack | Lithium cell, copper contacts and aluminum casing | Mobile robots |
| Controller | Salvaged board, copper conductors and insulation sleeves | Robots and androids |
| Sensor head | Salvaged sensor, controller and aluminum housing | Scouts and androids |
| Joint | Motor, steel bearing and position sensor | Industrial arms and androids |
| Body shell | Aluminum ribs and rigid panels | Androids |
| Synthetic tissue | Reclaimed polymer and nutrient gel | Androids |

Recover nutrient gel from sealed medical waste in a later district.
It supplies a branch of the line that opens after the first robots.

## Choose how to make plastic parts

The sorter separates rigid and flexible plastic. Prepare each stream as
feedstock for either a 3D printer or an injection moulder. The rigid
feedstock has the properties of ABS in the game. The flexible feedstock
has a rubber-like finish.

| Feedstock | Parts the player can select |
| --- | --- |
| Rigid | Controller housing, cable clip or body panel |
| Flexible | Insulation sleeve, joint seal or gripper pad |

| Machine | Research and construction | Production |
| --- | --- | --- |
| 3D printer | Little research and a short build | Makes parts slowly. Select a new recipe between parts. |
| Injection moulder | More research and a long build | Makes batches quickly. Fit a mould for the selected part. |

Each machine runs one selected recipe at a time. The part has the same
use in an assembly from either machine. Keep a printer for short runs
and repairs. Give the moulder a steady order for a part that many builds
need. A change of mould stops production until the new mould is in place.

For example, print the first sleeves for the scavenger controllers.
When several lines start to use sleeves, build a moulder for the regular
supply. The printer can switch to gripper pads or a spare housing.

The machine panel shows the installed feedstock, the selected part and
the output rate.
When the moulder needs a change, show the required mould in the panel.

## Build machines that change the yard

| Tier | What you assemble | What it lets you do |
| --- | --- | --- |
| Scavenger | Tracked frame, motor, gripper, power pack and controller | Pull scrap from one pile and feed it into the sorter |
| Hauler | Cargo frame, motors, power pack and controller | Carry bins between stockpiles, workshops and belts |
| Industrial arm | Steel frame, joints, sensor head and controller | Sort intact components and feed foundries or presses |
| Field robot | Armoured frame, joints, sensor head, power pack and controller | Scout new waste sites and recover parts beyond the fence |
| Android | Body shell, joints, sensor head, power pack, synthetic tissue and cognition core | Read unfamiliar systems and fix supply failures outside the yard |

A scavenger keeps working after the yard can build androids. It costs
less to replace and still has useful work. Haulers and industrial arms can
share motors and controllers with other lines. When a robot wears out, its
usable parts go back to the workbench.

The android line brings together three branches. The machine shop supplies
the body and joints. The electronics shop makes a cognition core from
tested control boards and a salvaged memory module. The tissue lab makes
synthetic tissue. The fabrication pod joins those parts and runs a test
before it releases the android.

## Show the bottleneck

Start with the first scavenger. The player feeds scrap to the sorter,
reserves enough copper for a motor and assembles the robot. The player
assigns it to the stockpile and sees it take over the trip to the sorter.
The same bench can build a second scavenger or save parts for a hauler.

The machine panel shows the recipe, the number of parts on hand, and the
first missing input. For example, a stopped assembly line can show
`WAITING FOR MOTOR`. Select the motor to see which shop makes it and what
that shop lacks. Keep the full production tree in a separate view.

## Defend the base

The owner chose a tower-defence direction for the world. The first
version is smaller than the research tree above. It has no labs and no
research.

| Tier | Building | Cost | Work |
| --- | --- | --- | --- |
| 0 | Gatherer, belt, bend, sorter and bins | Plastic and steel | Recover and sort scrap. The bins add to the resources. |
| 1 | Workshop | Plastic and steel | Makes one part at a time from the resources: frame, casing or motor. |
| 2 | Wall | Steel | Blocks the aliens. |
| 2 | Turret | Frame, casing and motor | Shoots the aliens in its range. |
| 3 | Core | Placed at the start | The base. The player loses when it falls. |

The owner made these choices:

- All buildings and the workshop take materials from the shared pool of
  resources. Belts do not carry parts.
- The aliens find a path around the buildings to the core. Walls change
  their path. The path search runs only when the map changes.
- A turret has no running cost. It fires after the player builds it.
- A timer in the HUD shows when the next wave comes. The waves become
  larger over time.

Build in this order, with one check for each step:

1. Building costs in plastic and steel, with a starting pool.
2. The workshop and the three parts.
3. Walls and turrets.
4. The core and the alien waves.
5. Damage to the buildings and the loss of the base.
