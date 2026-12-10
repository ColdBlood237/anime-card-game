# Prompt: "Frost & Flame" chair (Todoroki-themed chair skin)

Reference render: [todoroki-chair-reference.png](todoroki-chair-reference.png) (side ¾ view from
the chair's right, made in Blender from the spec below). Copy everything below the line into your
AI session (Claude Code, Cursor…) opened at `C:\Users\ryanu\Documents\anime-card-game`.

---

## Task

Model a new chair skin themed on a hero who controls **ice and fire** (Todoroki-style), matching
the reference render. Then add it to the game like our other chairs.

At a glance it's a **compact, blocky dark-navy chair**:
- with a **white square outline** on its tall backrest;
- with **a huge mass of light-blue ice shards bursting out of its back and left side, down to
  the ground**;
- with **cartoon flames** streaming off the top of the backrest and engulfing the front legs.

It's **themed, not a likeness**: no face, hair, scar, logo or show name on the model.

Display name: **"Frost & Flame"** (ask me if I want another).

Before you start:
1. Read `CLAUDE.md` and `game.md` (the chair section and "Look & feel"). They take priority over
   this prompt.
2. Use the **Blender MCP** (Blender open, addon connected).
   - The reference model is in the open Blender file, in the scene **`FrostFlameRef`** (objects
     named `T_*`). Use it as the starting point.
   - Bring it into `assets/ui/lobby-chairs.blend` and export it to
     `src/shared/ChairBlueprints.json` with the chair exporter, like the other chairs.
3. Use the **Roblox Studio MCP** (`list_roblox_skills`, `get_best_practices`, docs via `http_get`)
   for `ParticleEmitter`, `PointLight`, `MeshPart` and the Neon/Glass materials. Load
   `rbx-import-asset` if you import the ice cluster or the flames as meshes.
4. Don't playtest, screenshot or record the game to check your work: I'll test it in Studio myself.

## Shape (studs; the chair faces +X in Blender = local -Z in Roblox; the pivot sits on the cushion)

Overall: the body is about **4.7 long × 3.3 wide × 7.3 tall**. With the ice and flames it reaches
about 8.5 tall and spreads ~3 studs behind the chair.

| Part | Look | Size / place |
|---|---|---|
| **Legs** (4) | Thick square navy blocks (`#1B2A55`) | 0.95 × 0.95 × 1.9, at the seat corners |
| **White boots** | White blocks (`#F2F5FA`) wrapped round the lower back legs | 1.0 × 1.0 × 0.9 |
| **Front foot** | A wider dark-navy block (`#121C3D`) under the front legs | 1.25 × 1.05 × 0.65 |
| **Seat** | A thick navy slab with **red-hot glowing edges** (thin Neon `#FF2A0A` strips) along the front and side top edges | 3.7 × 3.3 × 1.0, top at Y ≈ 2.85 |
| **Armrests** | Navy bars with a **white block** under the back half, a taller navy post at the front, and a hot red strip on the outer top edge | 3.0 × 0.75 × 0.6 |
| **Backrest (lower)** | A navy block rising from the back of the seat | 1.1 × 3.3 × 2.4 |
| **Backrest (top)** | A bigger dark-navy cube with a **white square outline** (4 bars ~0.16 thick, inset) on each side face, and a white-outlined inset panel on the front face. A short hot red strip runs along its top front edge | 1.9 × 3.3 × 2.2, top at Y ≈ 7.3 |

### Ice (back and left side)

- **~70 faceted ice shards** (5-sided, tapering to a sharp point, flat-shaded) packed densely
  behind the backrest and the back legs, so the chair looks frozen solid from behind.
- **Shape of the mass:**
  - Shards fan outward: the upper ones angle up and back, the middle ones straight back, the
    lower ones down and back to the ground.
  - A cluster also **drapes over the lower-left side** (over the back leg and the armrest's white
    block).
  - A few small shards stick up from the ground at the feet.
- **Sizes:** length 1–3.3, base radius 0.3–0.65.
- **Colours:** mix three blues, `#3FA9F5`, `#6CC6FF` and `#9ADCFF`, glossy, with a very slight glow.
- In Roblox, build the whole ice mass as **one or two MeshParts** (not 70 parts), in
  Glass/SmoothPlastic with ~0.1 transparency.

### Flames (top and front)

- **Cartoon flames**: flat, layered flame shapes, each with a **red outline layer (`#D81B0C`), an
  orange middle (`#FF8A00`) and a yellow core (`#FFE14A`)**, all glowing (Neon). They have 2–4
  pointed tongues and lean in the direction they stream.
- **Top of the backrest:** 4 flames trailing forward and up off its front edge, like the chair is
  blazing forward, each 1–2.2 tall.
- **Front legs:** a big cluster engulfing the front leg and the armrest post (one large flame
  ~2.7 tall with 4 tongues plus 2–3 smaller ones), and a small flame at the front foot.
- **Far side:** mirror a couple of flames on the other side so it burns all round.

## Effects in Roblox (blueprint `fx` presets)

- **Flames:** the flame shapes are **billboard sprites or flat Neon meshes that face outwards**.
  - Animate them on the client: a gentle flicker in scale (±10 %, ~0.4 s, offset per flame) and a
    slight sway.
  - Add a few rising ember particles and an orange `PointLight` (range 8) that flickers
    (brightness 1.2 ↔ 1.8).
- **Ice:** a faint cold mist drifting down from the ice mass (white, very low rate) and occasional
  sparkle glints. The shards themselves stay still.
- **When someone sits** at a table: one short burst of frost from the back and sparks from the
  front (~0.5 s).
- **Performance and settings:** keep particle counts modest (the chair can appear at many
  tables), and turn effects off when `ReduceArenaEffects` is set.
- **Previews:** in `ViewportFrame` previews (Shop / Skins), particles and lights don't show. The
  Neon flame shapes and the ice mesh must carry the look on their own.

## Add to the game

- **Model:** add it to `lobby-chairs.blend` and export it to `ChairBlueprints.json`. The body is
  blocks. Reference the ice mass and the flame shapes as MeshParts or decals in the blueprint.
- **Catalogue:** add it to `LobbyCatalog.Skins` with a new id (e.g. `frostflame`), the name, a
  price (ask me) and a preview colour. Leave the existing chairs and ids unchanged.
- **Where it shows:** it then appears in the Shop, the Skins locker, the chair showcase and at
  tables through `ChairModels.Create`.
- **Checks:** `selene src` and `stylua --check src` pass, and `game.md` lists the new chair.
