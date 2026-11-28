#!/usr/bin/env bash
# Regenerate README screenshots and the extension icon from the Swift helper.
set -euo pipefail
cd "$(dirname "$0")/.."
B=swift/.build/release/keyglance-overlay
"$B" --icon assets/icon.png
"$B" --config '{"theme":"glass","layoutId":"com.apple.keylayout.Colemak"}' --snapshot media/glass.png
"$B" --config '{"theme":"glass","layoutId":"com.apple.keylayout.Colemak"}' --snapshot media/glass-shift.png --layer shift
"$B" --config '{"theme":"midnight","layoutId":"com.apple.keylayout.Dvorak","modifiers":"corners"}' --snapshot media/midnight-corners.png
"$B" --config '{"theme":"paper","layoutId":"com.apple.keylayout.Colemak","physical":"iso"}' --snapshot media/paper-iso.png
"$B" --config '{"theme":"dusk","layoutId":"com.apple.keylayout.Dvorak"}' --snapshot media/dusk.png
"$B" --config '{"theme":"matcha","layoutId":"com.apple.keylayout.Colemak","dismiss":"toggle"}' --snapshot media/matcha.png
"$B" --config '{"theme":"glass","practice":true,"layoutId":"com.apple.keylayout.Colemak"}' --snapshot media/practice.png
