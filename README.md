# RoundTable

RoundTable is a World of Warcraft: Forever raid loot ledger for a designated recorder.

Copy the inner `RoundTable` directory to `World of Warcraft/_forever_/Interface/AddOns/` and restart the client. Join a raid and enter `/rt start Molten Core`. The client roster populates the session, and players remain in its history if they leave.

## Example raid workflow

1. Enter `/rt item gear Azuresong Mageblade`. The dashboard shows a unique drop number, even for duplicate items.
2. Enter `/rt roll 1 Frostbolt 96` for each Need result. The dashboard recommends the highest eligible roller and flags ties. For a reroll, enter the replacement values for the tied players.
3. Distribute the item in game, then enter `/rt award 1 Frostbolt need` to record the award. Use the full Name-Realm shown in the dashboard when a short name is ambiguous.
4. Use `/rt reverse 1` to reverse a recorded award or `/rt adjust Frostbolt +1 Officer correction` to adjust credits. Corrections apply during the active session.
5. Use `/rt end` to archive the raid, and `/rt history` to browse completed sessions. The dashboard text can be copied for sharing.

Players start each session with two credits by default. Only confirmed Need awards spend credits. `/rt limit N` applies to future sessions. Raid members receive credits regardless of guild membership.

Use `/rt item free Item name` for exempt loot such as mounts, BoEs, or recipes and record its winner with the `free` award type. When no eligible Need roll is recorded for gear, use the `greed` or `transmog` award type. Include the vendor price in copper for transmog. Collect and deposit the gold in game.

## Prototype scope

The prototype stores an active session and completed history in the recorder's per-character SavedVariables. Drops, rolls, and awards are entered manually. The dashboard is a scrollable text report with slash-command controls. RoundTable recommends a winner, while the game and the raid leader handle actual distribution.

The next integration is a client-tested native group loot observer. It should associate events with distinct drop instances, capture only readable fields, and preserve manual correction when results are restricted or incomplete. Announcements, officer synchronization, structured exports, and historical analytics are follow-up work.
