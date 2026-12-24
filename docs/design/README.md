# Deepbelt design docs

Read [Vision](../vision.md) first for the project's goals and taste, then use these documents for concrete rules and data:

- [Game design](game-design.md): world layout, core loop, layers, economy, progression, rebirth, events, and social rules.
- [Simulation spec](sim-spec.md): authoritative behaviour, formulas, commands, budgets, and required tests for `src/shared/sim`.
- [UX spec](ux-spec.md): controls, build flow, HUD layout, onboarding, feedback effects, lighting, and audio.
- [Content v1](content-v1.md): items, variants, buildings, floor node layouts, Core Quests, hand tools, upgrade tracks, Sparks rewards, and tuning constants for `src/shared/content`.
- [Art style](art-style.md): how models are shaped, coloured and lit to match the kits already in the game, and how to check a new one beside them.
- [Runtime architecture](runtime-architecture.md): server services, tick loop, command intake, Blink network contract, client mirror sim, renderer, build mode, saving, security, and test plan.

[Before publishing](../before-publishing.md) is a checklist of what Roblox asks for before the game could be made public, and where the game stands on each point.

## How these docs are kept

The design docs are the source of truth for behaviour and numbers. Any pull request that changes gameplay, simulation rules, UX behaviour, or content numbers must update the matching design doc in the same pull request.
