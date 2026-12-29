"""Builds and validates all canonical Star Trek JSON catalogs in data/."""
import json
from pathlib import Path

from catalog_data_races import RACES, UNIFORM_STYLES, NPC_PRESETS
from catalog_data_planets_blocks import BLOCKS, PLANETS
from catalog_data_ships_creatures import SHIPS, CREATURES

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "data"
DATA_DIR.mkdir(parents=True, exist_ok=True)


def write_json(name: str, payload: dict) -> None:
    path = DATA_DIR / name
    path.write_text(json.dumps(payload, indent=2), encoding="utf-8")
    print(f"Wrote {path.name}")


def main() -> None:
    block_ids = {b["id"] for b in BLOCKS}
    planet_ids = {p["id"] for p in PLANETS}
    race_ids = {r["id"] for r in RACES}
    uniform_ids = {u["id"] for u in UNIFORM_STYLES}

    # Referential integrity checks
    errors = []
    for p in PLANETS:
        for role, bid in p["block_palette"].items():
            if bid not in block_ids:
                errors.append(f"Planet {p['id']} palette.{role} references unknown block '{bid}'")
    for r in RACES:
        if r["homeworld_id"] not in planet_ids:
            errors.append(f"Race {r['id']} references unknown homeworld '{r['homeworld_id']}'")
        if r["default_uniform"] not in uniform_ids:
            errors.append(f"Race {r['id']} references unknown uniform '{r['default_uniform']}'")
    for n in NPC_PRESETS:
        if n["race_id"] not in race_ids:
            errors.append(f"NPC {n['id']} references unknown race '{n['race_id']}'")
        if n["uniform"] not in uniform_ids:
            errors.append(f"NPC {n['id']} references unknown uniform '{n['uniform']}'")
    for s in SHIPS:
        for field in ("hull_block", "accent_block", "glow_block", "interior_theme"):
            if s[field] not in block_ids:
                errors.append(f"Ship {s['id']}.{field} references unknown block '{s[field]}'")
    for c in CREATURES:
        if c["scan_unlock_block"] not in block_ids:
            errors.append(f"Creature {c['id']} unlock references unknown block '{c['scan_unlock_block']}'")
        for hp in c["habitat_planets"]:
            if hp not in planet_ids and hp != "deep_space_9":
                errors.append(f"Creature {c['id']} habitat references unknown planet '{hp}'")

    if errors:
        raise SystemExit("CATALOG VALIDATION FAILED:\n" + "\n".join(errors))

    write_json("races.json", {"version": 1, "uniform_styles": UNIFORM_STYLES, "races": RACES})
    write_json("npc_presets.json", {"version": 1, "npc_presets": NPC_PRESETS})
    write_json("blocks.json", {"version": 1, "blocks": BLOCKS})
    write_json("planets.json", {"version": 1, "planets": PLANETS})
    write_json("ships.json", {"version": 1, "ships": SHIPS})
    write_json("creatures.json", {"version": 1, "creatures": CREATURES})

    print(
        f"SUCCESS: {len(RACES)} races, {len(UNIFORM_STYLES)} uniforms, {len(NPC_PRESETS)} NPC presets, "
        f"{len(PLANETS)} planets, {len(BLOCKS)} blocks, {len(SHIPS)} ships, {len(CREATURES)} creatures."
    )


if __name__ == "__main__":
    main()
