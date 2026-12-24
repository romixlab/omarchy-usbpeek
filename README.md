# USB Tree for Omarchy

![The tree of USB devices on the left, and the details of the selected device on the right](preview.png)

This plugin adds a USB icon to the Omarchy bar. Click the icon to see the live tree of hubs and devices, and everything about the device you select.

- The icon lights up for a moment when a device is plugged in or unplugged.
- The icon turns to the alert color when a port reports too much current, or when a device connects five times within a minute. The panel and the tooltip say why. Closing the panel clears it.
- An unplugged device stays in the tree for a minute, struck through, so you can see what went away.
- Colors show the speed of each device and how busy it is.
- A device that supports USB 3 but runs at USB 2 speed is marked.

The plugin only reads. It never resets, unbinds, or powers off a device, and it needs no root.

## Install the plugin

The plugin shows what the [`usbpeek`](https://github.com/romixlab/usbpeek) command reports, so install that command first. You need a [Rust toolchain](https://rustup.rs). The names of vendors come from the package `hwdata`, which is optional.

```sh
cargo install --locked --git https://github.com/romixlab/usbpeek --rev 8fdda48ca5fd2f4e46d3394e025ed4eb671c45ca usbpeek_cli
```

Then add the plugin:

```sh
omarchy plugin add https://github.com/romixlab/omarchy-usbpeek --enable
```

## Remove the plugin

Remove the plugin, and then the command:

```sh
omarchy plugin remove io.github.romixlab.usbpeek
cargo uninstall usbpeek_cli
```

## Use the keyboard

| Key | Action |
|---|---|
| Letters and digits | Filter the tree by name, id, serial number, class, driver, or device file |
| Up and Down | Move |
| Left and Right | Switch between the tree and the details |
| Enter | Open or close a section, or copy a value |
| Ctrl+E | Open or close every descriptor |
| Escape | Clear the filter, then close the panel |

## Settings

| Setting | Default | Meaning |
|---|---|---|
| `showCount` | `false` | Show the number of devices beside the icon |
| `showRootHubs` | `false` | Show the root hubs, which are the USB controllers of the PC itself |
| `goneSeconds` | `60` | How long an unplugged device stays in the tree |

## License

You can use this project under the [MIT license](LICENSE-MIT) or the [Apache License 2.0](LICENSE-APACHE), at your choice.
