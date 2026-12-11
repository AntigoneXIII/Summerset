# Summerset

A macOS menu bar app that warms your screen toward orange and red in the evening and at night, on a schedule you set.

- **Sunrise and sunset:** turn on "Follow sunrise and sunset" and day starts at sunrise and evening at sunset, worked out each day for where you are. Night stays at the bedtime you set. Summerset uses your Mac's location, or a city you type, and the location stays on your Mac. Near the poles, on days with no sunrise or sunset, it uses your set times.
- **Two modes:** *Schedule* follows the times below. *Always on* holds one Red and Dim level all day and night.
- **Schedule:** set when day, evening and night start. Each change fades in over the time you pick (default 40 minutes).
- **Red and dim:** set how red and how dim the screen gets for evening and for night.
- **Change it any time:** drag the Red or Dim slider at the top of the panel. Your setting holds until the next scheduled change, or until you click "Go back to the schedule".
- **Keyboard shortcuts that work in any app:** ⌃⌥⌘↑ adds 10% red, ⌃⌥⌘↓ takes 10% away, ⌃⌥⌘O turns Summerset on or off. A small overlay shows the new level. To change the keys, open the panel and click Shortcuts. The shortcuts need no Accessibility permission.
- **Pause:** for 1 hour, 3 hours, or until the next morning.
- Works on every connected display. The app scales each display's own calibrated colour curve, so your colour profile stays in effect.
- When the app quits or crashes, macOS puts the screen back to normal colours.

## Requirements

macOS 13 or later. You need only the Xcode Command Line Tools (`xcode-select --install`), not the full Xcode.

## Build and install

```sh
./build.sh            # builds build/Summerset.app
./build.sh --install  # also copies it to ~/Applications and opens it
```

To start Summerset when you log in, tick "Open at login" in the panel.

## Icons

The logo sources are in `Resources/source`. `python3 tools/make_icons.py` (needs Pillow) makes `AppIcon.icns` and the menu bar template images from them. The generated files are committed, so you only need to run it when the logo changes.

## Debug flags

```sh
.build/release/Summerset --print-day        # prints the schedule for each half hour of the day
.build/release/Summerset --snapshot <dir>   # writes the panel pages to PNGs in <dir>
.build/release/Summerset --sun <lat> <lon>  # prints sunrise and sunset for today and the solstices
.build/release/Summerset --find-city <name> # prints what the city search finds
```

## How it works

Summerset writes a gamma table to each display with `CGSetDisplayTransferByTable`. Up to 70% on the Red slider follows colour temperature from 6500 K down to 1900 K (candlelight). From 70% to 100% the app removes the remaining green, so 100% is pure red. Dim scales all three channels down.

Summerset works alongside Night Shift and True Tone. If you use Summerset, you will probably want to turn Night Shift off.
