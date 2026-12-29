# Swallow

Swipe an app away in the App Switcher and the Dynamic Island swallows it. For iOS 15 to 26, rootless and roothide.

- **The effect**: the card pinches, sticks to the island and drains into it. On phones with a notch it goes into the
  notch; on phones with a Home button and on iPad, a small drop comes out of the top edge for it.
- **Close All button** at the bottom of the App Switcher (at the top on iPad).
- **Hold a card up**: drag any card up a little and keep still. Let go when it says so, and all of them close.
- **Bring them back**: for five seconds after closing all, one tap pours the cards back into the App Switcher.
  The apps themselves were closed, so they start fresh when opened.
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
- `src/GPSwitcher.m`: the button, holding, closing all and bringing back.
- `src/Tweak.m`: the hooks.
