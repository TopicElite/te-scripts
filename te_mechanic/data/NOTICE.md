# Chameleon paint data — third-party files

These four files are not part of te_mechanic's own code and are not under its AGPL-3.0. They are taken unchanged
(byte for byte) from [BJDevelopes/esx-chameleonpaint](https://github.com/BJDevelopes/esx-chameleonpaint)
(commit `a5469ca`, 2025-09-13; the data files date from 2022-10-31) and stay under that repository's license, the
**GNU General Public License v3.0** (full text: `LICENSE-GPL-3.0.txt` in this folder):

| File | What |
|---|---|
| `data/carcols_gen9.meta` | the 16 chameleon colours (`G9_PAINT01` … `G9_PAINT16`) with their ramp texture names |
| `data/carmodcols_gen9.meta` | the chameleon id of each colour |
| `data/carmodcols.ymt` | the same as binary game data |
| `stream/vehicle_paint_ramps.ytd` | the 16 colour ramp textures |

That repository names `MrZedo/Cameleon-Color` (no longer online) as the source of the paint data. The paint names
(`Monochrome`, `Night & Day` …) are the ones Rockstar Games uses for these paints in Grand Theft Auto V.

GPL-3.0 and AGPL-3.0 may be combined (section 13 of both). If you replace these files with your own, te_mechanic
needs the same 16 entries and ramp texture names `vehicle_paint_ramps_01` … `_16`.
