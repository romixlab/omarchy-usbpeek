# USB Tree for Omarchy

This plugin adds a USB icon to the Omarchy bar. Click the icon to see the live tree of hubs and devices, and everything about the device you select.

- The icon lights up for a moment when a device is plugged in or unplugged.
- The icon turns to the alert color when a port reports too much current, or when a device reconnects three times within a minute. Opening the panel clears it.
- An unplugged device stays in the tree for a minute, struck through, so you can see what went away.
- A device that supports USB 3 but runs at USB 2 speed is marked.

The plugin only reads. It never resets, unbinds, or powers off a device, and it needs no root.

## Install the plugin

The plugin shows what the [`usbpeek`](https://github.com/romixlab/usbpeek) command reports, so install that command first:

```sh
cargo install --locked --git https://github.com/romixlab/usbpeek usbpeek_cli
```

Then add the plugin:

```sh
omarchy plugin add https://github.com/romixlab/omarchy-usbpeek --enable
```

## Use the keyboard

| Key | Action |
|---|---|
| Up and Down, or `k` and `j` | Move |
| Left and Right, or `h` and `l` | Switch between the tree and the details |
| Enter | Open or close a section, or copy a value |
| `e` | Open or close every descriptor |
| Escape | Close the panel |

## Settings

| Setting | Default | Meaning |
|---|---|---|
| `showCount` | `false` | Show the number of devices beside the icon |
| `showRootHubs` | `false` | Show the root hubs, which are the USB controllers of the PC itself |
| `goneSeconds` | `60` | How long an unplugged device stays in the tree |

## License

You can use this project under the [MIT license](LICENSE-MIT) or the [Apache License 2.0](LICENSE-APACHE), at your choice.
