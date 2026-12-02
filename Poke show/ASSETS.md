# Pokémon artwork sources

The app bundles textured Pokémon models and transparent PNG illustrations. Magikarp and Finizen use the illustrations for local sprite animation. Gyarados, Lapras, and Mantine use imported skinned meshes, with their bones animated in `Sources/PokeShow/CreatureRigs.swift`. No network access is needed while the app runs.

## Skinned models

| Bundled model | Original files |
| --- | --- |
| `Models/gyarados.usdz` | [Pokémon 3D API: regular Gyarados GLB](https://github.com/Pokemon-3D-api/assets/blob/main/models/opt/regular/130.glb) |
| `Models/lapras.usdz` | [PoGo-Devs: Lapras FBX, body texture, and eyes texture](https://github.com/PoGo-Devs/PoGo-3D-Assets/tree/master/Pokemon-Gen1/131_Lapras) |
| `Models/mantine.usdz` | [PokeMiners: Mantine rig, body texture, and face texture](https://github.com/PokeMiners/pogo_assets/tree/master/3D%20Assets/Pokemon/pm0226_00_Rig) |

Original downloads are retained under `assets-source/models`. `sources.json` records each exact download URL and SHA-256 hash. `scripts/prepare_models.py` converts these files to USDZ using Blender 5, preserving skeletons and embedding textures. It reconstructs Lapras's body/eye materials and Mantine's tiled body/face UV materials. The app does not download or convert models at runtime.

## Illustrations

These transparent PNG illustrations come from the public [PokeAPI sprites collection](https://github.com/PokeAPI/sprites). Downloads were made on 3 December 2026. The three model-based species' illustrations remain bundled as reference assets.

| File in `Sources/PokeShow/Resources/Pokemon` | Source |
| --- | --- |
| `magikarp.png` | https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/129.png |
| `magikarp-golden.png` | https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/shiny/129.png |
| `gyarados.png` | https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/130.png |
| `lapras.png` | https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/131.png |
| `mantine.png` | https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/226.png |
| `finizen.png` | https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/963.png |

Pokémon names, models, textures, and illustrations belong to their respective rights holders, including Nintendo, Creatures, and GAME FREAK. The program's MIT license does not grant rights to these assets. The linked community repositories are the distribution sources, not the creators of the Pokémon characters.

Golden Magikarp uses its official shiny illustration. Golden Gyarados is a custom gold palette of the existing regular Gyarados model, rather than its canonical red shiny form. A surface material modifier changes blue pigment to gold while preserving texture shading, the cream belly, white fins, red eyes, and the original model geometry and skeleton. Regular Gyarados retains its blue materials.

The app icon is drawn by `scripts/make_icon.swift`. The overlay and lifecycle approach is adapted from Winter Is Coming by Shi Yike; its MIT notice is retained in `LICENSE`.

The field guide's `gyarados-golden-guide.png` is rendered from the same imported Gyarados model and gold surface palette, with the complete body framed for the table. It can be regenerated with the executable's `--export-golden-guide` option. Other guide entries use the bundled illustrations above. All ten ball shells, patterns, seams and buttons are drawn locally in `BallArtwork.swift`, using [Serebii's ItemDex](https://www.serebii.net/itemdex/list/pokeball.shtml) as the design reference. Golden Ball is a custom gold/white design. No remote images are fetched while the app runs.
