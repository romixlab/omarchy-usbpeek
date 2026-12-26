# Changelog

Ids refer to [FEATURES.md](FEATURES.md).

## [Unreleased]

### Added

- USB icon that jumps to the accent color, then fades back, on a plug or unplug and turns urgent on trouble (BAR-1).
- Panel with the live tree and the decoded descriptors of the selected device (PANEL-1).
- Small bars show how busy each device is while the popup is open, up to the last minute (PANEL-6).
- The headings of the details have the accent color (PANEL-1).
- HID reports of the selected device, and selecting a device never wakes it (PANEL-1).
- Opening a group keeps the view in place, or scrolls just enough to show the group (PANEL-1).
- A new device shows in the accent color in the tree and fades to normal within 6 seconds (PANEL-1).
- The popup and the tooltip say why the icon is urgent, and the device is marked in the tree (PANEL-7).
- Typing while the popup is open filters the tree; Ctrl+E now opens every descriptor, instead of `e` (PANEL-2).
- Speeds, device files and activity bars have colors of the theme (PANEL-8).
- The install command names an exact version of `usbpeek` on crates.io, and the README says how to remove the plugin.
- A `usbpeek` that hangs or prints too much is stopped, and the popup says so (PANEL-9).
- Text that is cut short shows in full when the pointer rests on it (PANEL-5).
