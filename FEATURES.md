# USB Tree features

Status: ✅ done, 🚧 partly done, 🐛 has a known bug, 📋 planned, 💡 idea. Ids are never renumbered or reused.

## BAR: the icon

- ✅ **BAR-1 bar-icon**: lights up on a plug or unplug, urgent on over-current or a device that connects 5 times in a minute.
- 📋 **BAR-2 notifications**: a desktop notification on a plug or unplug, off by default.

## PANEL: the popup

- ✅ **PANEL-1 tree-and-details**: the live tree on the left, summary, interfaces, descriptors and HID reports on the right.
- ✅ **PANEL-6 last-minute**: small bars for how busy each device was since the popup opened, up to a minute.
- ✅ **PANEL-7 trouble-reason**: the popup and the tooltip say why the icon is urgent, and the device is marked in the tree.
- ✅ **PANEL-8 colors**: theme colors for speeds, device files and how busy a device is.
- ✅ **PANEL-2 filter**: typing narrows the tree, with the hubs above a match kept.
- ✅ **PANEL-9 output-limits**: output of `usbpeek` is limited to 4 MiB and an answer to 15 seconds; the popup names the reason.
- 📋 **PANEL-3 raw-bytes**: the bytes beside each descriptor.
- 📋 **PANEL-4 translations**: more languages than English.
- ✅ **PANEL-5 full-text**: a tooltip with the whole of a text that is cut short.
