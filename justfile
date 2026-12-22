# List the recipes
default:
    @just --list

# The model's tests, without a shell or a screen. Needs Qt 6 with Qt Quick Test
test:
    QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests -o -,txt

# Check the manifest as Omarchy does
lint:
    omarchy plugin validate {{justfile_directory()}}

# Copy the plugin into the Omarchy shell, put it on the bar and restart the shell, which keeps old code in memory
install:
    rsync -a --delete manifest.json *.qml Model.js i18n LICENSE-MIT LICENSE-APACHE ~/.config/omarchy/plugins/io.github.romixlab.usbpeek/
    omarchy plugin enable io.github.romixlab.usbpeek
    omarchy restart shell

# Bring this checkout up to main and install it
deploy:
    git pull --ff-only
    just install
