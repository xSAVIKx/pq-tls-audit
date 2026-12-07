# Provider files

Load when: you add a provider to this skill, or you must find a part of a
provider file. An audit does not need this file.

Each provider file has the same parts, in this order:

1. "Load when": the condition from the table "Which file to read" of
   `SKILL.md`.
2. "Inventory": the read-only commands.
3. Rules for the `client-edge` hop and for the `edge-backend` hop, and for
   the `service-service` hop if the file has them.
4. "Traps": the trap IDs of that provider, with their priority.
5. "Evidence": the statement IDs of `references/evidence.md` that the rules use.

A new provider is one new file with these parts and one new line in that table.
