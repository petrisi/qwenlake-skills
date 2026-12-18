# Sculta model runs

Sculta 0.4.7 (Linux musl binary) in an offline `debian:bookworm-slim` container on Ubuntu 26.04.
Model: deepseek-v4-pro, effort high, one script per try, the engine's JSON report fed back,
at most 3 tries. Pass: exit 0, one component, expected genus (through holes), size within
0.6 mm and bottom at z 0.

## Held-out parts (not among the skill's examples), 2026-12-15

| Part | `sculta spec` only | spec + this skill |
|---|---|---|
| Knob, bevelled rim, blind hole from below | pass, try 2 | pass, try 1 |
| Tray, 2 mm walls, 3 dividers | **fail** (3 tries, ended 4 mm short and off the bed) | pass, try 1 |
| Flange, tube, bore, 6 bolt holes | pass, try 3 | pass, try 1 |
| Hex standoff with through hole | pass, try 1 | pass, try 1 |
| Sign, 2 holes, raised text | pass, try 3 | pass, try 1 |
| **First try** | **1/5** | **5/5** |
| Output tokens | 86k | 24k |

Errors without the skill: method or attribute syntax (`unexpected character '.'`, 4 of 5
first tries), an unassigned mesh expression, parts placed off-centre in z.

## Earlier run without the skill (its examples now cover these parts)

Bracket, enclosure, gear, plaque, vase: 5/5 passed in the end, 0/5 on the first try, 12 tries.
build123d 0.14 with no reference on the same parts: 2/5 first try, 10 tries.
