# Level 70 world translations (v0.22.x)

Ukrainian and Russian names for the generated continents are built from translated parts, not typed one by one:

- `v1.py` (Varrowmere), `v2.py`, `v3.py`: land prefixes as adjectives (m, f, n, plural), land endings as nouns
  (nominative, genitive, gender), hunting place templates, warlord titles, people, monster names (nominative and
  genitive) and their lines.
- `loot.py`: every loot noun from `scripts/lib/lootthemes.mjs`. `common.py`: gathering spots, item flavor templates.
- `eng.py`: agreement and genitive rules. `tr8b.py <continent> <vocab>` reads `world.json` (lands, zones, monsters
  and items dumped from a DB with the continents) and writes `out_<continent>.json`; it lists every string it
  could not build. `gen8b.py` turns those files into a seed migration.

Python 3, no packages. Paths inside point at a scratch folder (`D`); change it before running.
