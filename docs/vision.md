# Deepbelt — Vision

Deepbelt (working title) is a 3D factory and automation game for Roblox. It combines the approachable money loop of a Roblox tycoon with the real belt-and-machine depth of factory games, built around a colourful vertical mining megafactory. Read this document before making any design, art, or engineering decision.

## What we are making

Players drill down through glowing cave layers and build conveyor-belt factories that process what they mine. The vertical mining megafactory theme was chosen because it is simple to grasp and easy to expand with new layers.

The strongest inspiration is Satisfactory, alongside Factorio and the Minecraft Create mod. We are adapting those ideas for the Roblox audience so the game fits that ecosystem rather than feeling like a direct PC port.

## Who it is for

Build for most Roblox players. Do not try to do too much or be clever in ways that make the game niche.

Roblox tycoons succeed on a simple idea: droppers that make money. Keep a familiar money loop at the centre of the game—players already understand it, and it is a reliable source of dopamine. Never over-fit the mining theme at the cost of the engagement fundamentals below.

## Non-negotiables

Every milestone and feature must protect these fundamentals:

- **Shared-server plots:** Each player gets their own plot on a shared server, so factories sit side by side and can be shown off.
- **Rewarding first minute:** Money starts flowing almost immediately after joining.
- **Real automation depth:** Include recipes with intermediate parts, splitters and mergers, lifts and vertical building, power, and later-stage logistics.
- **Milestone board:** Deliver sets of items to unlock tiers, anchored by one big visible long-term project.
- **Rare variants:** Any item coming off the line has a small chance to be a far more valuable variant, celebrated loudly.
- **Offline earning and retention:** Factories keep earning while the player is offline, alongside timed server-wide events and rebirth for permanent multipliers. Offline earning matters most: it makes a well-built factory genuinely valuable instead of rewarding players for idling in the game.
- **Mining-flavoured surprise rewards:** Opening something for a random reward (the "lucky block" loop) is welcome, provided it fits the theme—such as cracking open geodes—rather than using plain blocks.

## Pacing

Players must never feel they are just waiting for money to accumulate with nothing to do. Plan the core loop and economy deliberately, and prove the balance through testing rather than assuming it works.

## Look and feel

The bar is high: every part of the design should be well done, not merely acceptable.

- Use lots of saturation and colour—the bold, high-contrast look Roblox players love.
- Deliver impressive VFX and punchy feedback.
- Avoid a drab "factory labour" aesthetic and avoid looking like a typical boring factory game.
- When in doubt, choose interesting, unique, engaging, and dopamine-charged over realistic or consistent world-building. Apply this to everything: the items produced, the environments players progress through, machines, UI, and sound.

## How we work

- **Research first:** Before any major design or planning decision, research factory-game design, Roblox design conventions, expected keybinds and UI layout, and engagement and retention.
- **Own day-to-day decisions:** The project owner sets only the high-level direction. Make day-to-day design decisions independently and record them.
- **Keep everything private:** Nothing is ever published or made public without the owner's explicit prior approval. The repo is public, by the owner's choice. The game is not published, and uploaded assets stay private.
- **Protect the Roblox account:** Anything uploaded to Roblox must be clearly safe under Roblox's rules so the owner's account is never put at risk.
- **Evidence in every PR:** Every change lands through a squash-merged pull request carrying visual evidence (screenshots or clips) of the change.
- **Playable end state:** The goal is a complete game the owner can open in Roblox Studio and playtest in full.

## Pre-ship checklist

Before shipping any feature, ask:

- Is it readable within ten seconds by a typical Roblox player?
- Does it give the player something active to do now rather than waiting on money?
- Does it add colour, contrast, VFX, or feedback that makes the factory more exciting?
- Does it support the core money-and-automation loop without narrowing the audience?
- Does it keep the game and its assets private, stay clearly safe under Roblox's rules, and come with visual evidence in the PR?
