# List the recipes
default:
    @just --list

# The model's tests, without a shell or a screen. Needs Qt 6 with Qt Quick Test
test:
    QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests -o -,txt

# Check the manifest as Omarchy does
lint:
    omarchy plugin validate {{justfile_directory()}}

# Link this checkout into the Omarchy shell and put the widget on the bar
install:
    ln -sfn {{justfile_directory()}} ~/.config/omarchy/plugins/io.github.romixlab.usbpeek
    omarchy plugin enable io.github.romixlab.usbpeek

# Bring this checkout up to main; the shell reloads by itself
deploy:
    git pull --ff-only
