# Swallow

Swipe an app away in the App Switcher and the Dynamic Island swallows it. For iOS 15 to 26, rootless and roothide.

- **The effect**: the card pinches, sticks to the island and drains into it. On phones with a notch it goes into the
  notch; on phones with a Home button and on iPad, a small drop comes out of the top edge for it.
- **Connected while you drag**: the card stretches and sticks to the island while your finger still holds it.
- **Pinch to close all**: pinch the cards together with two fingers and they all lean into the island. Let go to close
  them, or spread your fingers to cancel.
- **Hold a card up** (off at first): the one-finger way. Drag a card up, keep still, and let go when it says so.
- **Bring them back**: the apps really close four seconds after closing all, so until then one tap returns them as
  they were. Leaving the App Switcher or tapping elsewhere closes them right away.
- The app that is playing audio stays open when closing all. Every part can be turned off in Settings > Swallow.

## Build

`tools/build.sh` in WSL tests the shape and builds both packages, but **Linux builds only work on A11 and older
iPhones** (iPhone X, 8 and before). A12 and newer need a Mac: run the "Build" workflow on GitHub Actions.

## iOS versions

The SpringBoard methods used were compared in headers of iOS 15.0, 16.0, 16.5 and 17.0. No SpringBoard headers for
iOS 18 or 26 were at hand, so there Swallow checks each method as it loads and leaves out what doesn't match. What was
left out is listed under Status at the bottom of Settings > Swallow, with how the last swipe was noticed.

## Code

- `src/GPShape.c`: the liquid shape. Plain C, tested by `tests/shape_test.c`.
- `src/GPStage.m`: draws it, in a window above the App Switcher.
- `src/GPSwitcher.m`: dragging, pinching, closing all and bringing back.
- `Prefs/`: the settings page. Its preview uses the same shape.
- `src/Tweak.m`: the hooks.
