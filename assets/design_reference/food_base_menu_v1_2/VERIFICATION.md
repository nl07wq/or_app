# FOOD BASE CAMP MENU V1.2 local verification

Baseline `20d4cf8dfe85431673e72e4fda7f3cd0deabc641`. The prior cross-module WIP remains at `dacec527d76aae30a656c435eb280cc209389fee`.

The embedded menu and AppBar SVGs are retained here. The decorative facility paths are extracted from `../food_training_v1_1/food_base_menu.svg` (source artwork rectangle x17–303, y64–192). The nameplate is native text because flutter_svg does not reliably render SVG text. Runtime nutrition uses the existing FoodSummary notifier.

| Verification | Evidence |
| --- | --- |
| Local release build | Flutter JavaScript production build succeeded |
| Widget and regression tests | 79 passed across the menu, Food Entry and Report Sync suites |
| Chromium 390×844 | `build/menu-evidence/menu-390x844.png`, full reference-width layout |
| Chromium 320×568 | `build/menu-evidence/menu-320x568.png` and `menu-320x568-bottom.png`, covering all five rows |
| Visual check against embedded SVG | Facility crop and shell, title hierarchy, PFC bands, water and ordered rows inspected |
| Original JPEG comparison | Pending. IMG_2316.jpeg and IMG_2317.jpeg were absent from the attachment and workspace searches |
| Matched performance and release | Pending |

The Chromium profile contains isolated preferences and no user records. It initializes the BASE CAMP presentation and illustration preference before navigating to the production Food route. Run the local capture with `node tool/food_menu_v12_local_probe.mjs` after a release build with base href `/or_app/`.
