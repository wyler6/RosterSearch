# Changelog

## 1.1.0

- **Fixed "blocked from an action only available to the Blizzard UI".** Editing a guild or officer note (or changing a
  rank) after using the search no longer fails; the addon no longer touches Blizzard's roster list.
- **Dims instead of hides.** Non-matching members are dimmed in place, so the list no longer shrinks and every row
  stays clickable. Pending invites are dimmed rather than hidden.
- **Match count and scrollbar markers.** The box shows how many members match, and gold marks along the scrollbar
  show where they are in a long roster.

## 1.0.0

- **Search box on the Guild & Communities roster.** Type to filter members as you type; matches name, class,
  zone, rank, public note, officer note and professions, case-insensitively.
- **Level and multi-word search.** A number matches level exactly (`60` finds level 60s only), and multiple
  words must all match (`60 warrior`).
- **Nothing else breaks.** Sorting, the Show Offline Members toggle, scrolling and right-click menus keep
  working on the filtered list. Pending invites are hidden while a search is active.
- **Stays out of the way.** The box shows only in the roster view (not in chat) and clears when the window closes.
- Hover over the box for a tooltip listing what it searches. Compatible with Guild Roster Manager.
