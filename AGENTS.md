# Working on USB Tree

An Omarchy shell plugin in QML. The command `usbpeek` does all the reading; the plugin only shows it.

## Records

- [FEATURES.md](FEATURES.md) is the only place for status, updated in the commit that changes the code.
- [CHANGELOG.md](CHANGELOG.md) gets one line of at most 20 words for each change a user notices, under `[Unreleased]`.

## Layout

- `Panel.qml`: the icon and the popup.
- `ThemeColors.qml`: the named colors of the theme.
- `Usb.qml`: the processes `usbpeek watch --json` and `usbpeek show`, and what came and went.
- `Model.js`: rows and rules worked out from the JSON. No QML, tested by `tests/tst_model.qml`.
- `tests/processes/`: runs `Usb.qml` in Quickshell against a fake `usbpeek` that hangs or never stops printing.
- `i18n/`: the strings.
- `preview.png`: the picture for the plugin store, drawn from invented devices.

The version of `usbpeek` to install stands in `Panel.qml` and `README.md`. Change both together.

## Commands

`just test`, `just lint`, `just install`. See the widget with `omarchy agent look plugin "$PWD"`.

The shell runs the copy that `just install` makes. A plugin reload may keep old code, so judge a change only after the restart that recipe does.

## Rules

- Names and strings of a device are untrusted: `Text.PlainText` everywhere, arguments as a list, never through a shell.
- Never write to a device or to sysfs.
- Everything `usbpeek` prints has a size limit, held before parsing, and an answer has a deadline.
- No polling. The watch sleeps in the kernel, and timers run only while something fades.
- `Model.SCHEMA` is the JSON schema this plugin reads. A newer one shows a message, never wrong data.
- Property names never start with `on` and a capital: QML takes them for signal handlers.
- Everything here is public: no private names, paths or device dumps.
