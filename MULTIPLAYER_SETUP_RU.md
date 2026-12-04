# LAN multiplayer test

This project contains an early ENet LAN prototype.

1. Open the same project build on two PCs/devices connected to the same Wi-Fi network.
2. On the host, open **ОНЛАЙН** and select **Создать сервер (порт 2456)**.
3. Find the host's local IPv4 address (for example `192.168.1.25`).
4. On the client, open **ОНЛАЙН**, enter that address and select **Подключиться**.
5. Allow UDP port 2456 through the host firewall if the operating system asks.
6. Use **Отключиться** to leave the session.

For internet play, a reachable public server address and UDP port forwarding or a hosted dedicated server are required. `127.0.0.1` only connects to the same device.

Current replication scope: player position and yaw only. Zombie state, weapon fire, damage, loot, inventory, construction, world persistence, authentication and server authority are not implemented yet. Do not expose a test host publicly.
