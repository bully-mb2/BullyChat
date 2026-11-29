# BullyChat

BullyChat gives you more than one chat window in World of Warcraft: Forever, each with its own
tabs, so you can keep guild, party and trade chat apart and still see it all at once. It looks
and works like the chat you know, with a few extras: every message shows the time, channel names
are shorter, and web links can be clicked and copied. Loot rolls show up with icons, repeated
messages merge into one, and loot, gold and reputation add up as they come in. Your chat history
also persists between sessions.

## Usage

Windows and tabs:

- Drag a tab out of its window to give it a window of its own, and drag a one-tab window onto
  another window to merge it back.
- Drag a window's first tab to move the window, and its corner to resize it.
- Right-click a tab for Blizzard's tab menu (rename, chat settings, close) and BullyChat's own:
  Move to window, New window, Lock window, Show input box here and Set tab icon.
- The combat log stays Blizzard's own.

Commands (`/bchat` works too):

- `/bullychat config` opens the settings.
- `/bullychat lock` and `/bullychat unlock` lock or unlock every window.
- `/bullychat profile account` or `character` switches between the settings shared by all
  characters and this character's own, after a `/reload`. `/bullychat profile copy` copies this
  character's settings to all characters.
- `/bullychat off` brings Blizzard's chat back after a `/reload`, and `/bullychat on` undoes it.
- `/bullychat sim loot`, `combo`, `motion` or `badge` shows sample lines in BullyChat's windows
  only.

Options are under Options > AddOns > Bully > BullyChat, also reached from a tab's right-click menu
and the addon compartment:

- **Enable BullyChat** (on): replace Blizzard's chat windows, after a `/reload`.
- **Timestamps** (on): the time, 24-hour, in front of every line.
- **Short channel names** (on): show `[4. Trade - City]` as `[4. Trade]`.
- **Clickable web links** (on): click one to copy it, shift-click to put it in the chat input.
- **Link tooltips on hover** (on): items, spells, quests (Questie's too), appearances and more.
- **Loot roll icons** (on): group loot lines as roll icon, roll, player and item.
- **Hide pass lines** (off): hide who passed on an item. "Everyone passed" still shows.
- **Tabs set the chat type** (on): selecting a Guild-only tab makes the input box talk in guild.
- **Enter opens the selected tab's input** (on): for the Instant Messenger chat style.
- **Lock all windows** (off): no moving, resizing, dragging tabs out or merging.

Further sections on the same page:

- **Settings profile**: All characters or This character only, and Copy to all characters.
- **Tabs**, **Chat window** and **Input box**: tab labels (name, icon or both), sizes, borders
  (more with a LibSharedMedia pack), colours and paddings.
- **Fading**: the background, tabs and old messages fade as Blizzard's do, with their timings.
- **Repeated lines** (on): combine repeated lines with a count like (x3), add up loot, money,
  reputation, experience and honor, keep each loot roll together, within a 30-second window.
- **Motion** (on): animations, an unread count on tabs, and a border while you type.
- **Chat history** (500 lines per window): 0 turns it off, and Clear forgets it. The combat log
  and whisper pop-out tabs are never saved.
