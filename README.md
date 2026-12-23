# Offcut

Offcut is a physics-based building game for one to four players. Cut timber, pour concrete and assemble structures in a shared workshop.

[Windows playtest builds](https://github.com/mipsofc/offcut/releases) are available for x64 PCs. To run from source, import `project.godot` in Godot 4.8 stable and press F5. On Windows, `Play Offcut.cmd` also works with Godot on your PATH or at `.runtime/Godot.exe`.

## Online co-op for up to four players

Use the same build on all PCs. Version 0.1.3 smooths remote movement and reduces traffic when players and pieces are idle. Open a workshop, press Esc and choose Host for friends > Host online (beta). Wait for the server menu, select Copy join code, share it privately and Resume. Friends choose Join friend and paste the entire code. Stop hosting closes the tunnel. A fresh session creates a different code.

Host online uses Windows OpenSSH to create a temporary localhost.run tunnel. Allow up to 30 seconds. If that fails, choose Cloudflare backup and allow up to 150 seconds. Both services forward connections to a local WebSocket server. Only share the code with trusted players.

Direct IP / LAN is optional. Enter your local IPv4 for LAN play. Direct internet hosting needs a reachable public IPv4 address and UDP 28461 forwarded to the host PC. Direct codes contain the IPv4 address and direct game traffic is unencrypted.

Under Esc > Manage server > Players and permissions, select the number above a player to change their role or remove them. Refresh to see new arrivals. Everyone joins as a Guest and can explore. Builders can place, pour, cut, remove, anchor and join pieces. Only the host can save, undo, reload, carry assemblies and weld. Host pause suspends edits. Large builds and long-distance links can delay edits.

Kick allows rejoining as a Guest. Ban blocks new connections for this workshop path until the owner selects the entry in Ban list and chooses Unban selected. Online bans use a random ID saved locally on the guest PC. A reset ID can bypass a ban. Direct mode uses IP bans, which may affect several players on a shared connection.

The Windows installer includes a helper for the Cloudflare backup. This helper is cloudflared 2026.12.2 from https://github.com/cloudflare/cloudflared/releases/tag/2026.12.2 under the Apache 2.0 license in Cloudflared-LICENSE.txt. Its SHA-256 is 6957105acaf646bd45a85f651057bde93738a7124dc41d6324f8abfe530a7264.

## Field guide

- Choose New game to name a workshop or Load game to open a local save. The original single save appears as Workshop (original). On Windows, saves and settings are in `%APPDATA%\Godot\app_userdata\offcut`.
- The active workshop autosaves every 12 seconds during play. F9 reloads the latest manual or automatic save. After a crash, choose the workshop in Load game to recover the last completed save.
- Select a workshop in Load game to see its last play time in local time. Older saves show the last save time until opened. New copies show â€œNot played yetâ€ until opened.
- To make an independent copy, choose Duplicate selected in Load game. Accept the suggested name or edit it and press Enter. The copy is selected automatically.
- To rename a workshop, select it in Load game, choose Rename selected, edit the name and press Enter. Esc cancels.
- To remove a workshop, select it in Load game, choose Delete selected, then confirm with Delete permanently. Esc cancels the deletion.
- Esc pauses and resumes play. Settings on either menu remembers mouse sensitivity, field of view and fullscreen. Returning to the main menu or quitting saves the current workshop automatically.
- Move with WASD and look with the mouse. Shift sprints. Space jumps. F toggles flight with Space to rise and Ctrl to descend.
- Press E to open or close the stockroom. Esc also closes it. Drag an item onto a numbered slot. Use 1â€“9 or the wheel to select a slot. Stock is unlimited.
- Slot 0 always holds the hand. Click a piece to pick up its connected assembly. Look around to move it, scroll to change distance, and use R to rotate. Click again to place or right-click to cancel. The outline marks the original position until placement. With empty hands, aim at a piece and press Q to anchor or release its connected structure.
- Left-click to place a green preview. Red means overlap, player obstruction or outside the plate. Aim at a side or top face for flush placement. G cycles 1, 0.5, 0.25, 0.1 metres and off. The starting grid is 0.5 m. Use 0.1 m for adjacent planks.
- Hold R and move the mouse for pitch and yaw. Hold R and Shift and move sideways to roll. T toggles 15-degree increments. X resets orientation.
- Drag concrete from a corner to the opposite corner on a horizontal plane. Scroll during the drag to adjust height in 5 cm steps. Release to pour. Right-click cancels a drag or joint.
- The hammer highlights the aimed piece in red. Click to remove it. Aim the saw at a surface, hold R and move the mouse left or right to rotate the cyan guide freely around the aim point, then click to cut. Hold Shift with R for fine control. Shift + wheel turns the guide in 15° steps. X resets the guide. The blade runs perpendicular to that face. The halves stay in place. Hammer one half to expose the cut.
- Click with nails to drive straight into wood at the crosshair. Screws and the drill work the same way on wood or metal. They join all touching layers along the face normal and stop at a gap. For cement, click two touching masonry pieces.
- Scroll to page 2 of the stockroom for the plank panel, tape measure and electrical parts. Click two surfaces with the tape to lock the measurement. The line and length stay visible when you switch tools. Equip the tape again and click to start over or right-click to clear.
- Mount a switch and lamp, then use Wire to click the switch followed by the lamp. Aim at the switch and press V to toggle it. Repeat the same wire to disconnect it. AND requires two active inputs, OR needs either input and NOT inverts one connected input. Wires carry signals without physically joining the pieces.
- Hold left-click and drag along touching metal edges to lay a continuous weld. Stop moving to pause the torch. Release to finish. Ctrl+Z undoes the stroke.
- Ctrl+Z undoes, Ctrl+Y or Ctrl+Shift+Z redoes. F5 saves the current workshop and F9 reloads it. F9 is undoable. Placement, joints and anchors persist. Motion resumes from rest.

## Project notes

The plate is 500 m square. Reach is 12 m. New pieces start loose. Gravity and collisions can slide, roll or tip them. Each connected structure forms one rigid body. The piece you anchor holds its structure in place until released or removed. Each connection is anchored at one point, including mortar and welds. A cut transfers it to the half containing that point. A cut exactly through an anchor assigns it to the first matching half. Point-only contacts have no fastening seam.

Duplicate an item resource in items and give it a unique filename. Standard stock uses size, tint and family. Custom shapes live in geometry.gd and icon drawings in hud.gd. New items append to the stockroom order. The mouse wheel pages through stock when more than 15 items are available. The font is Barlow Condensed SemiBold under the SIL Open Font License (OFL.txt).

Run tests after import with `godot --headless -s tests.gd`. Omit --headless for rendered checks on Windows. Tests use a separate user://test.save.

## Build the Windows installer

Install Node.js 22.12 or newer and Inno Setup 6. In `.runtime/`, place the Godot 4.8 stable Windows x64 editor as `Godot.exe`, the matching `windows_release_x86_64.exe` from the official Godot export templates, and the cloudflared binary listed above as `cloudflared.exe`. The editor builds the game pack and the installer ships the release runtime.

Run these commands in PowerShell from the repository root with ISCC.exe on PATH. You can also pass its full path using `-Compiler`.

```powershell
npm ci --prefix packaging
.\packaging\build.ps1
```

The installer is written to `dist/`.

## License

Offcut's original code is available under the [MIT License](LICENSE). Third-party components retain their own terms. See the [Godot notices](Godot-licenses.txt), [cloudflared license](Cloudflared-LICENSE.txt), [Jersey 10 license](Jersey10-OFL.txt), [Barlow license](OFL.txt) and [audio credits](audio/CREDITS.txt).
