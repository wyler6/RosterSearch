# Roster Search

Adds a search box to the Guild & Communities roster in WoW Forever. Typing
filters the member list; sorting, the Show Offline Members toggle, scrolling and
right-click menus all keep working on the filtered list.

## Install

Copy the `RosterSearch` folder into:

```
World of Warcraft\_forever_\Interface\AddOns\RosterSearch\
```

so that you end up with `...\AddOns\RosterSearch\RosterSearch.toc`. Restart the
client (or `/reload`) and enable it in the AddOns list.

## Usage

- Open the Guild & Communities window to the roster and type in the box at the
  top-right of the member list.
- It matches name, class, zone, rank, public note, officer note and professions,
  case-insensitively.
- A number matches level exactly: `60` shows level 60s only.
- Multiple words are ANDed: `60 warrior` matches level 60 warriors.
- Pending invites are hidden while a search is active.
- The box shows only in the roster view, not in chat, and clears when the
  window closes.
- Hover over the box for a tooltip summarising what it searches.

## Compatibility

- WoW Forever (interface 16001).
- Works alongside Guild Roster Manager.
- No configuration, no saved variables, no slash commands, no dependencies.

## How it works

The addon only filters what the roster displays; it never modifies Blizzard's
member lists, so sorting, "Show Offline Members" and other addons that read
them are unaffected.

## License

MIT — see [LICENSE](LICENSE).
