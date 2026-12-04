# Last Island of Survival — multiplayer architecture plan

## Target

Online co-op / shared survival world is a planned product direction. It is not implemented in the current prototype. The current gameplay remains local single-player until the networking milestones below are completed and tested.

## Recommended architecture

- Use a dedicated authoritative Godot server for persistent worlds. A player-hosted peer should only be used for a short-lived LAN experiment, not as the final authority for a persistent survival world.
- The server owns player health, inventory, ammunition, weapon fire cadence, hit validation, zombie AI, loot rolls, resource nodes, crafting, building placement and world persistence.
- Clients send compact input intents (movement axes, look direction, jump/crouch/sprint, weapon/action requests). Clients must not send trusted world positions, damage values, loot results or zombie decisions.
- Replicate remote player state with snapshots and client-side interpolation. Add prediction/reconciliation for the local player only after basic replication is stable.
- Use ENet/UDP for the first Godot prototype, with server-side RPC validation, rate limits, ownership checks and reconnect handling.
- Keep visual-only effects (camera shake, muzzle flash, hit markers, local UI) client-side. Gameplay outcomes remain server-authoritative.

## Milestones

1. Network session layer: host/join/leave, connection state, player IDs, disconnect cleanup and a small LAN test scene.
2. Player replication: spawn/despawn remote survivor avatars, replicate position/rotation/animation state, interpolate snapshots.
3. Combat replication: server-validated fire requests, ammo/reload state, hit validation and damage events.
4. Survival replication: inventory, resource gathering, loot containers, hunger/thirst and death state.
5. World replication: zombie spawn/AI state, doors, storage, crafting and building placement.
6. Persistence and operations: account identity, server-side saves, backups, version compatibility, moderation and abuse protection.
7. Internet deployment: dedicated Linux server, matchmaking/lobby, region selection, telemetry and load testing.

## Acceptance criteria before calling online playable

- Two Android clients can join the same server and see each other move without large snapping.
- Disconnecting a client cleans up its avatar and releases owned state.
- The server rejects impossible movement, fire-rate, ammo, inventory and building requests.
- Zombie AI and loot results are consistent for all clients.
- Rejoining restores the server-saved character and world state.
- A soak test with the target player count completes without memory growth or repeated desync.

## Scope warning

Online multiplayer is a major subsystem, not a toggle. It must not be advertised as available until the acceptance criteria are met on an actual server and at least two separate clients.
