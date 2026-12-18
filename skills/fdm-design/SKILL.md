---
name: fdm-design
description: Design rules for parts printed on desktop FDM printers (0.4 mm nozzle, PLA/PETG/ABS/ASA/TPU) - print orientation, wall and feature minimums, overhangs and bridges, hole sizes and fits, strength and layer direction, heat-set inserts, nut traps and screws, warping, material heat limits, jigs and battery holders. Use when designing or reviewing any 3D-printable part, enclosure, fixture or bracket, in any CAD tool. Not for slicer settings or printer setup.
metadata:
  tags: fdm, 3d printing, design for printing, printable, overhang, bridge, support, wall thickness, tolerance, clearance, fit, press fit, heat-set insert, nut trap, teardrop, chamfer, elephant foot, warping, pla, petg, abs, asa, tpu, snap fit, battery holder, jig, fixture
  version: "1.0"
  sources: "Prusa KB (modeling-with-3d-printing-in-mind, materials, elephant-foot compensation, warping), Hubs/Protolabs Network design guides (key considerations, FDM, snap-fits, living hinges, threaded fasteners), UltiMaker design for FFF, UZH AMF FDM guideline, JLC3DP design guideline, Unimelb FabLab, UF makerspace tolerances (MK4/XL), CNC Kitchen tests (orientation, layer height, temperature, annealing, inserts datasheet, threaded-insert strength), Hydraraptor polyholes, Hackaday (sacrificial bridges, snap fits), madegooddesigns battery holder generator; checked 2026-12-15"
---

# Designing for FDM printing

Numbers assume a 0.4 mm nozzle (line width ~0.45 mm) and 0.2 mm layers. Generic guides are
conservative (made for any printer); tuned Prusa/Bambu machines do better. Where they differ,
this skill gives the robust value, and **a test print decides**.

**Ask the owner first** when it changes the design: which printer and material, what the part
must survive (load, heat, outdoors), whether it must come apart, and whether tight fits can be
tested on their printer.

## 1. Orientation first, then features

Choose the print orientation before detailing anything:

1. A large flat face on the bed.
2. Loads in the XY plane: layer bonds hold about **half** the in-plane strength (CNC Kitchen PLA:
   63 MPa flat, 31 MPa upright). Never rely on layers in tension, peel or bending.
3. Round holes that must be accurate: axis vertical (Z).
4. Cosmetic faces up or vertical; the bed side is flat, the top side is ribbed.
5. Then fix overhangs and bridges for that orientation (§3). If support is still needed, split the
   part instead and join it with pins, screws or a dovetail.

## 2. Walls and small features

| Feature | Rule |
|---|---|
| Wall | Multiple of the line width: 0.9 (2 lines) absolute minimum, **1.2 mm** safe minimum, **1.6-2.4 mm** load-bearing; grow with size (JLC3DP: 1.6 at 50 mm, 2.0 at 100 mm, 2.5 at 200 mm) |
| Webs between holes or pockets | ≥ 1.2 mm, better 2 mm; under ~1 mm they break or print as gaps |
| Bosses, snaps, protrusions | ≥ 1.5 mm walls |
| Pins | ≥ 3 mm diameter; ≥ 5 mm if loaded (thinner pins are perimeters only); fillet the root; metal dowels for precision |
| Holes | ≥ 2 mm |
| Raised / engraved text | strokes ≥ 0.5 mm (1 mm better), ≥ 0.6-1.0 mm high or deep; on top or vertical faces |
| Heights | multiples of the layer height (0.2 mm) |
| Gap between separate parts | ≥ 0.3-0.4 mm in XY, ≥ 1 layer in Z |

## 3. Overhangs, bridges, holes

- **Overhangs ≤ 45° from vertical** (design target); 60° only with good cooling; steeper needs
  support or a redesign.
- **Bridges ≤ 10 mm**; 10-20 mm only on hidden faces. PETG bridges worse than PLA, TPU worse
  still. A ceiling is a bridge: span ≤ 10 mm, or give it a 45° gable/chamfered roof.
- **Down-facing edges: chamfer 45°, never fillet** (a fillet ends in a near-horizontal overhang).
  Fillets are fine on vertical edges and top edges.
- **Bottom edge chamfer 0.4-0.6 mm** on parts and mating features: hides elephant's foot.
- **Horizontal holes: teardrop** (45° pointed roof, the point only adds material above the hole);
  or flat-topped if ≤ 10 mm. Not where the hole must be truly round (bearing seats): print those
  vertically.
- **Counterbores and nut traps facing down:** add a 1-layer sacrificial bridge (0.2 mm) over the
  bolt hole and drill it out; or two stepped bridge layers, perpendicular.
- **Sealed cavities:** support inside cannot be removed; open the cavity, split the part, or keep
  the ceiling a short bridge.

## 4. Accuracy and fits

- Typical accuracy ±0.2-0.3 mm up to 100 mm, ±0.4 % beyond; Z is quantised to layers.
- **Vertical holes print small** (faceting, corner cutting): export with fine facets (≥ 32
  segments; ≥ 0.1 mm tolerance) and add 0.1-0.3 mm to small holes, or drill/ream to size.
- Clearance **per side** (diameter: twice):

| Fit | Per side | Use |
|---|---|---|
| Press | 0.0-0.1 mm | pins, bearings pressed in (test first) |
| Snug / locating | 0.1-0.15 mm | alignment, lids that stay put |
| Sliding | 0.2-0.25 mm | rails, drawers, tabs |
| Free / rotating | 0.3-0.4 mm | hinges, shafts that turn |
| Print-in-place | 0.3 mm XY (0.4-0.5 safe), ≥ 1 layer Z | moving parts printed assembled |
| Generic / unknown printer | 0.5 mm | service bureaus, untested machines |

Guides differ about 2× between tuned printers (0.15-0.3) and generic (0.5). For anything that
must fit, **design a fit-test coupon** (the same feature at 0.1 / 0.15 / 0.2 / 0.3 / 0.4 mm) and
let the owner print it, or make the clearance a named parameter.

## 5. Strength

- Strength comes from **perimeters**, not infill: functional parts 4 perimeters, 5+ top/bottom
  layers, 15-25 % gyroid/cubic infill; 40-50 % only for compression. Note these as print
  settings in the deliverable.
- Fillet internal corners (stress raisers). Outer radius = inner radius + wall.
- Uniform wall thickness: thick-thin transitions warp and crack.
- **Snap-fits:** beam in XY (never built along Z), layers along its length; length ≥ 10 × thickness;
  width ≥ 5 mm; taper toward the tip; root fillet ≥ 0.5 × thickness; design strain ≤ 2-3 %
  (root strain ≈ 1.5 · t · deflection / L²); PETG, ABS or nylon, not PLA; 0.5 mm clearance.
- **Living hinges:** FDM is poor at them (nylon or TPU only, 0.4-0.6 mm, printed so the hinge is
  one continuous strand). Prefer a pin hinge.

## 6. Fasteners

**Heat-set inserts** (CNC Kitchen/Ruthex style; other brands: check their drawing). Hole straight,
no chamfer; blind hole ≥ insert length + 1 mm; wall around the hole ≥ W:

| Insert | Insert OD | Hole | Min wall W |
|---|---|---|---|
| M2 × 3 | 3.6 | 3.2 | 1.3 |
| M2.5 × 4 | 4.6 | 4.0 | 1.6 |
| M3 × 5.7 or × 3 | 4.6 | 4.0 | 1.6 |
| M3 × 5 × 4 (Voron) | 5.0 | 4.4 | 1.6 |
| M4 × 8.1 or × 4 | 6.3 | 5.7 | 2.1 |
| M5 × 9.5 | 7.1 | 6.5 | 2.6 |

Inserts are the default for joints that are opened again (PETG torque-out: insert 3 Nm, direct
screw 1 Nm). Pull-out is similar for inserts and direct screws; a nut in a side slot is weakest,
a nut pocketed from below strongest.

- **Bolt clearance holes** (model oversize because holes shrink): M2 2.4, M2.5 2.9, M3 **3.4-3.5**,
  M4 **4.5**, M5 5.5 mm.
- **Nut traps** (hex, flats horizontal): M3 5.7-5.8 across flats, 2.6-2.8 deep; M4 7.2-7.3 × 3.4;
  M2.5 5.2. (ISO 4032 nut + typical clearance; test-fit.)
- **Self-tapping into plastic:** pilot ≈ M3 2.5 mm, M4 3.3 mm (maker practice, not a measured
  standard); 3-4 perimeters around; hole axis vertical.
- **Printed threads:** only M8 and up (coarse pitch, axis vertical, 0.2-0.3 mm radial clearance).
  Below M6 or for repeated assembly: inserts, nuts or self-tappers.

## 7. Warping and size

- ABS/ASA/PC/nylon warp (ABS shrinks 1-2 %): enclosure, brim, part centred; split parts longer
  than ~150 mm. PLA and TPU barely warp.
- Design side: avoid large flat slabs, round vertical corners, keep walls uniform, give enough
  bed contact. Mouse ears (0.2-0.4 mm discs at corners) are a design-side brim.
- Typical build volume ~200 × 200 × 200 mm (check the owner's printer); split larger parts.

## 8. Materials and heat

| Material | Use below | Notes |
|---|---|---|
| PLA | **~50 °C** (HDT 53-58 °C) | stiff, brittle, **creeps under constant load**, UV-weak. Indoor, cool, low load |
| PETG | ~70 °C (Tg 80-85) | tough, slightly flexible, worse bridges/overhangs. Good default for functional parts |
| ABS | ~85 °C (HDT 93-98) | needs enclosure, warps, yellows in UV |
| ASA | ~85 °C | like ABS, UV-stable: outdoors |
| TPU | — | flexible (60A-95A), poor overhangs and bridges |
| Nylon | high | tough, low friction, absorbs water (up to 10 %), warps (CF grades less) |

Near heat (spot welding, soldering, motors, a car in the sun): **not PLA**. PETG at least, ASA/
ABS/PC/PA-CF better; keep 2-3 mm air or open windows around hot spots; never hold a clamp load
with PLA (creep).

## 9. Holders, jigs and fixtures

- Cylindrical parts (cells, dowels, tubes): **measure the real parts**; hole = diameter + 0.4-0.6 mm
  (vertical axis), lead-in chamfer 0.5-1 mm at the entry, webs between holes ≥ 1.2-2 mm.
  Pocket depth ~35-70 % of the part length is enough to hold it.
  18650: 18.8-19.0 mm holes; 21700: 21.7-22.0 mm.
- Locating precisely: 0.2-0.3 mm diametral clearance with relief slots or flexible fingers rather
  than a tight full circle.
- Keep work areas open (electrodes, strips, tools); plastic away from heat.
- **Plan removal:** how does the work come out after welding, gluing or soldering? A part
  trapped between two plates needs a split fixture, slotted holes or open sides.
- Clamp forces: heat-set inserts, not plastic threads.

## 10. Checklist before export

1. Orientation chosen and stated; loads in XY.
2. No overhang > 45°, no bridge > 10 mm, no sealed cavity, down edges chamfered.
3. Walls ≥ 1.2 mm (load-bearing ≥ 1.6), webs ≥ 1.2 mm, pins ≥ 3 mm, text ≥ 0.5 mm strokes.
4. Fits from the table, clearances as named parameters; holes oversized or noted for drilling.
5. Fasteners sized from §6; insert walls ≥ W.
6. Material fits temperature, load duration and UV.
7. Fits on the bed; large ABS/ASA parts split.
8. Deliverable states: orientation, material, perimeters/infill, supports (none, ideally), and
   which dimensions to test-fit.

In build123d, `analyze_printability` (overhangs, thin walls, bridges) and `find_holes` check
several of these; in Sculta, `--profile print` lint and `section()` do. Neither replaces §1-§9.
