# Poke Show implementation plan

Build a native macOS desktop aquarium using Winter Is Coming's overlay approach. Animated water spans the bottom of the display, and five Pokémon species breach the surface at irregular intervals before diving back beneath it. The macOS version is implemented; see `README.md` for installation and testing, and `ASSETS.md` for artwork sources.

## Confirmed direction

**Implemented interaction update:** Airborne Pokémon can be clicked to capture them into animated Poké Balls. Occupied balls fall into the same moving water, float and drift, and release their stored Pokémon when clicked. Input uses alpha masks and selective mouse routing, preserving empty-space click-through and keyboard focus. Capture records persist locally between launches. All phases use the existing simulation clock and ocean; no cutscenes or scene changes are introduced.

**Implemented visual revision:** The initial 2D direction below was superseded for Gyarados, Lapras, and Mantine after visual feedback. These now use textured Pokémon models and skeletal animation through SceneKit/Metal, composited into the SpriteKit ocean. Magikarp and Finizen retain the approved illustration animation. Gyarados uses an arc-length spine so its tail follows the head's path after the head reenters. Each species has its own random stream and deadline, and travelling waves have an independent timer and menu controls. See `ASSETS.md` for model provenance and `README.md` for current testing instructions.

- Use smooth 2D artwork.
- Extend the water across the full bottom edge of the display.
- Place the average water surface about 20 px above the Dock, while keeping Dock icons visible and clickable.
- Include Magikarp and Gyarados, with clearly different jump heights, plus at least three other Pokémon.
- Allow multiple jumps to overlap, with a dolphin-like rise, forward arc, and return to the water.
- Keep the new project inside `Poke show`, alongside `WINTER_IS_COMING`.

The proposed five species are Magikarp, Gyarados, Lapras, Mantine, and Finizen. The interpretation is five available species, with occasional simultaneous appearances; five do not need to remain airborne continuously.

## What the existing project provides

The macOS implementation is a 1,505-line Swift file using Cocoa and SpriteKit. Windows and Linux have separate implementations; they are not a shared rendering engine. The first Poke Show version should target this Mac using Swift, Cocoa, and SpriteKit.

| Existing component | Source | Use in Poke Show |
| --- | --- | --- |
| Transparent, borderless, nonactivating `NSPanel` | `../WINTER_IS_COMING/WinterIsComing.swift`, `OverlayWindow` and `AppDelegate` | Reuse the overlay approach and keep mouse events passing through. |
| SpriteKit rendering at a preferred 60 fps | `AppDelegate.applicationDidFinishLaunching` | Use for water, Pokémon, and splash animation. |
| Dock bounds through Accessibility | `DockTracker` and `SnowScene.updateDock` | Adapt the detection logic, with a useful fallback that needs no permission. |
| Menu bar app with pause and quit | `AppDelegate.setupMenu` | Adapt into Poke Show controls and settings. |
| Sleep, wake, lock, and display handling | `AppDelegate.suspendRendering`, `wakeUp`, and `screensChanged` | Preserve this lifecycle behavior and reset the animation clock when resuming. |
| Optimized builds and app packaging | `../WINTER_IS_COMING/build.sh` and `../WINTER_IS_COMING/make_app.sh` | Provide equivalent commands for a project with several source files and bundled art. |

The snow particles, snow accumulation, snowballs, lights, and repeated scanning of other apps' window frames are specific to the old effect. Water and creature animation need their own small systems. Keep the original project intact and retain its MIT license notice wherever substantial upstream code is reused.

The original app uses only the first display and converts window coordinates using that display's height. Poke Show should explicitly handle the selected display's origin so moving the Dock to another monitor does not misplace the scene.

## Water and desktop composition

Fill the area from the bottom of the display to an average surface 20 logical points above the stable top of the Dock. macOS lays out windows in points; treat the requested 20 px as a visual spacing of 20 points so it looks consistent on Retina displays. Provide a surface-offset adjustment in settings.

Use the same basic stacking as Winter Is Coming: the overlay appears above ordinary app windows and below the system Dock and menu bar. Verify that layering on this Mac before building the rest of the animation. Every part of the effect remains click-through.

The water should feel like a small ocean rather than a uniformly moving blue rectangle:

1. Combine three or four waves with different wavelengths, amplitudes, speeds, and phases. Use broad slow swells with smaller ripples; initially keep the surface motion within roughly 3–7 points of its average height.
2. Shade the body from darker blue at the bottom to translucent turquoise near the surface. Add subtle moving highlights and sparse foam along selected crests.
3. Add localized ripples and spray where Pokémon leave and reenter the water. Larger creatures displace more water.
4. Vary these details gradually, without a visibly short repeated animation loop.

Use one shared surface function for rendering, creature clipping, and splash positions. Clip airborne Pokémon against that moving boundary so a submerged tail cannot show through the translucent water. Layer the scene as water body, clipped airborne Pokémon, foreground surface highlights, and splashes.

The first version can use sampled SpriteKit paths for the surface and a lightweight shader for the moving color and highlights. This provides controlled, natural-looking motion without a full fluid simulation or live desktop capture.

## Pokémon and their movements

These are initial tuning ranges in logical screen points, measured from the average waterline to the character's animation anchor at its highest point. They are proposed values, not measurements of the existing project. Clamp height and body bounds to the available display area.

| Pokémon | Approximate displayed size | Jump height | Movement | Initial wait between its appearances |
| --- | --- | --- | --- | --- |
| Magikarp | 45–65 pt body length | 35–75 pt | Short, awkward hop, flapping fins, small sideways flop | 4–10 s |
| Gyarados | 180–260 pt total body length | 240–400 pt | Powerful head-first breach; curved body and tail follow; heavy reentry | 18–35 s |
| Lapras | 95–135 pt body length | 65–120 pt | Broad, gentle breach with flipper motion and a substantial splash | 12–24 s |
| Mantine | 80–120 pt wingspan | 110–190 pt | Wide forward arc, smooth fin motion, brief glide-like pose | 8–18 s |
| Finizen | 65–95 pt body length | 100–180 pt | Clean dolphin-style leap and nose-first dive | 5–12 s |

Randomize launch position, horizontal direction, travel distance, height within the species' range, and pose variation. Avoid identical motion paths. Gyarados should remain noticeably rarer and higher than Magikarp.

Each appearance follows this sequence:

1. **Anticipation:** a brief surface bulge, ripple, or bubbles hints at movement underneath.
2. **Exit:** the Pokémon emerges through the waterline, with an upward spray and trailing droplets.
3. **Flight:** it follows an arc that rises quickly, slows near the apex, then accelerates down. Orient the body along its direction of travel using species-specific angle limits.
4. **Entry:** the nose or leading body part reaches the current wave surface. Trigger spray and spreading ripples as the rest of the body disappears.
5. **Cleanup:** finish the remaining ripple and droplets, then return nodes to their pools.

Use a ballistic path as the starting point: `x(t) = x0 + vx*t` and `y(t) = y0 + vy*t - 0.5*g*t*t`, with launch speed derived from the selected height. Detect exit and entry against the moving surface rather than a fixed baseline. Visual poses and tail motion can be stylized independently of this path.

Gyarados needs special treatment: use a connected body rig or coherent pose frames with a curved spine and trailing tail. Rotating one long rigid image would not produce the requested motion. Lapras should keep a stable shell and neck, while Mantine and Finizen use their own fin and body animation.

## Random scheduling and overlap

Give each species an independent randomized next-appearance time. Schedule its next wait after the current jump finishes, which prevents a single creature from repeatedly launching on top of itself. Independent timers allow natural overlap without synchronized cycles.

Allow up to six active jump instances, including at most one Gyarados. Occasional secondary instances of smaller species can create short overlapping groups. Ensure the system can display all five species together during validation.

Check the entire projected arc and sprite bounds before choosing a launch point. Keep large silhouettes separated, constrain landings to the visible water, and avoid screen-edge clipping. If a slot or suitable position is unavailable, retry after a short randomized delay; do not queue a backlog that erupts later.

Provide Calm, Lively, and Busy activity settings by changing waits and concurrency limits. A seeded random source and a controllable simulation clock will let us reproduce crowded cases during testing. Pause and sleep freeze simulation time, so resuming does not trigger missed jumps in a burst.

## Artwork

Use a matching set of transparent 2D Pokémon assets with consistent lighting, outline weight, and camera angle. Each species needs useful takeoff, airborne, and dive poses, or separated body parts suitable for a small rig. Gyarados requires additional body and tail coverage.

Check recognizability at actual desktop size before tuning animation. Magikarp's orange body and fins, Gyarados's blue serpentine silhouette, Lapras's shell and neck, Mantine's broad fins, and Finizen's dolphin shape should read immediately. Avoid stretching a still image to simulate body articulation.

Bundle all assets for offline use, retain their source and reuse information with the project, and preload textures before the first jump. Placeholder shapes may help validate geometry internally, but the finished result needs the five recognizable species and their motion.

## Dock and macOS behavior

- Use the display's reserved bottom area as the initial Dock-height estimate. If exact tracking is needed, offer Accessibility-based tracking through a menu action; the effect should already run without that permission.
- Smooth changes to the water baseline so Dock resizing does not make the ocean jump. Prefer stable reserved Dock space over magnified icon bounds.
- With an automatically hidden Dock, retain the last useful water height. If no bottom Dock height is available, use an adjustable initial depth of approximately 90 points.
- If the Dock is on the left or right, keep the ocean along the bottom and use that fallback depth.
- Start with one overlay on the display containing the Dock. Follow display changes; fall back to the primary display when Dock detection is unavailable. Water on every monitor can be a later extension.
- Centralize conversion between Accessibility's global coordinates, Cocoa screen coordinates, and scene coordinates. Account for nonzero and negative display origins.
- Suspend rendering while the display sleeps or the session is inactive. Preserve a user's pause setting through wake-up.
- Keep the app in the menu bar with no separate Dock icon. Include Pause/Resume, Activity, Water Height, Pokémon toggles, and Quit; save settings between launches.

## Proposed project layout

The implementation groups simulation math in `Sources/PokeShowCore/OceanModel.swift` and keeps the desktop rendering in `Sources/PokeShow`. The original proposed layout was:

```text
Poke show/
  PLAN.md
  Package.swift
  Sources/PokeShow/
    main.swift
    AppDelegate.swift
    DesktopOverlay.swift
    DockTracker.swift
    OceanScene.swift
    WaterRenderer.swift
    PokemonCatalog.swift
    PokemonAnimator.swift
    JumpScheduler.swift
    JumpTrajectory.swift
    SplashEffects.swift
    Settings.swift
    Resources/Pokemon/
  Tests/PokeShowTests/
  build.sh
  make_app.sh
  README.md
  .gitignore
```

Use Swift Package Manager to organize sources and resources, with scripts to run the app and package `PokeShow.app`. Scripts must work with the spaces in both this folder and its parent path. Asset loading must work from the packaged app regardless of its launch directory.

## Implementation sequence

1. **Desktop and water foundation:** establish the transparent overlay, Dock layering, baseline detection and fallback, menu controls, and continuously moving water. Check click-through behavior before adding creatures.
2. **One complete jump:** add Magikarp with artwork, an arc, changing orientation, correct waterline clipping, and exit/entry effects. This validates the whole visual pipeline.
3. **All five species:** add Lapras, Mantine, Finizen, then Gyarados with its connected body motion. Tune distinct sizes, heights, and splashes.
4. **Random activity:** add independent scheduling, overlapping appearances, position selection, activity presets, and bounded particle/node pools.
5. **Desktop reliability and packaging:** verify Dock changes, display changes, pause and sleep recovery, saved settings, and asset loading in the packaged app. Finish the run instructions and app icon.

## Validation

Use focused automated checks for trajectory bounds, entry detection on a moving surface, seeded scheduling, concurrency limits, pause/resume timing, and coordinate conversion on displays with different origins. Visual quality needs an on-desktop review as well.

The desktop review should establish that:

- The water reaches about 20 points above the Dock and moves continuously with layered detail.
- Dock icons, desktop items, and app windows remain clickable; typing focus stays in the user's app.
- All five species are recognizable, appear over time, and can overlap. Magikarp stays low while Gyarados can jump much higher.
- Every Pokémon emerges from and disappears into the current water surface, with no square image backgrounds or bodies showing below the clipping boundary.
- Takeoff and landing effects match the creature's size and location, and Gyarados's body bends coherently.
- Dock auto-hide, magnification, screen scaling, display changes, and Spaces do not leave the effect misplaced. Verify fullscreen coexistence and system UI layering on this Mac.
- Pause freezes the effect; sleep and wake recover without a time jump, spawn burst, or permanently frozen scene.
- The app targets smooth 60 fps on this Apple silicon Mac, with a 30 fps economy setting available if needed. Measure performance during overlapping jumps, and verify that particle counts and memory use remain bounded.
- The packaged app runs offline with all assets present, including when launched outside the repository.

Windows and Linux versions can follow once the macOS water and animation are working well. They will need their own overlay integration, as in the original project.
