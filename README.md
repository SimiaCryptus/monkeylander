# MONKEYLANDER

> *"Forget the farming simulator. You're a monkey with a sword. There can be only one."*

A third-person vertical action RPG and territorial swordfighting game built for Roblox in strict vanilla Luau (`--!strict`). Duel rival monkey warriors across treetops, barn rafters, and the overgrown industrial ruins of **Facility 07**—balancing a 6-limb weapon budget and choosing with every victory whether to **consume fallen rivals for Essence** or **haul their corpses to FARMER-7's Iron Merchant** for forged steel.

- **Player Guide:** [`COGNOTIK.md`](./COGNOTIK.md)
- **Repo & Toolchain Guide:** [`TOOLCHAIN.md`](./TOOLCHAIN.md) *(setup, `rojo serve`, Lune tests, `.rbxl` builds, and releasing)*
- **Latest `.rbxl` Release:** [GitHub Releases](https://github.com/SimiaCryptus/monkeylander/releases)

## Highlights

- **6-Limb Primate Budget:** Equip weapons across two hands, two feet, a prehensile tail, and mouth—unlocking Dual, Tailblade, Quad, and Hex stances at the cost of free climbing limbs.
- **Vertical 3D Swordplay:** Fight upright, wall-clinging, brachiating across chains, or hanging inverted from rafters.
- **Consume vs. Sell Economy:** Absorb defeated opponents for permanent Essence and inherited traits, or deliver them to FARMER-7's Receiving Conveyor for Corpse Credits.
- **Seven Kingdoms & Market Stimulus Events:** Emergent faction warfare and satirical sci-fi narrative with unlockable terminal literacy.

## Game Specifications (`docs/`)

- [`docs/00-overview-and-roadmap.md`](./docs/00-overview-and-roadmap.md) — Master vision, core loop, multiplayer session structure, and roadmap
- [`docs/01-lore-and-worldbuilding.md`](./docs/01-lore-and-worldbuilding.md) — Canonical timeline (*The Monkey Farm*), FARMER-7 terminal UX, the 7 Kingdoms, and bosses
- [`docs/02-gameplay-and-combat-mechanics.md`](./docs/02-gameplay-and-combat-mechanics.md) — 6-slot primate limb budget, 3D locomotion state machine, directional swordplay, and stances
- [`docs/03-essence-economy-and-progression.md`](./docs/03-essence-economy-and-progression.md) — Essence vs. Corpse Conveyor economy, aspect inheritance, Iron Merchant catalog, and endgame branches
- [`docs/04-technical-architecture.md`](./docs/04-technical-architecture.md) — Strict Luau architecture, Rojo layout, 6-socket rig/IK, networking, DataStore schema, and Lune tests

## Quick Start

```bash
rokit install
./validate.sh
rojo serve
```

See [`TOOLCHAIN.md`](./TOOLCHAIN.md) for complete setup, testing, building, and publishing instructions.
