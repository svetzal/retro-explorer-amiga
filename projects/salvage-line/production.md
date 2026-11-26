# Production in Salvage Line

<!-- markdownlint-configure-file { "MD013": { "tables": false } } -->

This draft describes how the player builds robots and, later, androids.
Recipe quantities, production rates and unlock prices are open.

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
| Plastics | Cases and packaging | Insulation and moulded housings |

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
| Controller | Salvaged board, copper conductors and plastic insulation | Robots and androids |
| Sensor head | Salvaged sensor, controller and aluminum housing | Scouts and androids |
| Joint | Motor, steel bearing and position sensor | Industrial arms and androids |
| Body shell | Aluminum ribs and moulded plastics | Androids |
| Synthetic tissue | Reclaimed polymer and nutrient gel | Androids |

Recover nutrient gel from sealed medical waste in a later district.
It supplies a branch of the line that opens after the first robots.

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
