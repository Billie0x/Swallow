<p align="center">
  <img src="docs/hero.svg" alt="Swallow: app cards are pulled into the Dynamic Island, swallowed, and poured back out" width="100%">
</p>

<p align="center">
  <a href="https://github.com/Billie0x/Swallow/releases"><img src="https://img.shields.io/github/v/release/Billie0x/Swallow?include_prereleases&label=download&color=4c7dff" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/iOS-15%20to%2026-3557b8" alt="Made for iOS 15 to 26">
  <img src="https://img.shields.io/badge/jailbreak-rootless%20%7C%20roothide-152454" alt="Rootless and roothide">
</p>

<p align="center">
  <b>Swallow feeds your apps to the Dynamic Island.</b><br>
  Swipe one away and it melts, burns, shatters or folds its way in. Pinch, and they all go.
</p>

<p align="center">
  <a href="https://github.com/Billie0x/Swallow/releases"><b>⬇️ Download Swallow</b></a>
</p>

## Eleven animations

<p align="center">
  <img src="docs/animations.svg" alt="Liquid, Vortex, Noodles, Pixels, Ink, Fold, Burn, Shatter, Genie, Glitch and Smoke" width="100%">
</p>

Pick one in Settings, or press **Surprise Me** and let the dice choose a different one each time. Bring them back plays it in reverse.

## Four motions

<p align="center">
  <img src="docs/motions.svg" alt="Smooth, Bounce, Elastic and Snap" width="100%">
</p>

How the cards move is up to you too. **Bounce** crouches, jumps in, and bounces when it lands back. **Elastic** stretches like rubber and wobbles. **Snap** starts slowly, then goes all at once. **Smooth** just glides. Each one works with every animation.

## What it does

| | |
|---|---|
| 🏝️ **Swallowed, not swiped** | Swipe an app up in the App Switcher and the island pulls it in, with the animation you picked. |
| 💧 **Connected while you drag** | The card reaches for the island while your finger still holds it. Pull back down and it springs free. |
| 🤏 **Pinch to close all** | Pinch the cards together with two fingers and they all lean in. Let go to close them, or spread your fingers to cancel. |
| ↩️ **Bring them back** | For five seconds after closing all, one tap pours every card back out, just as it was. It waits for you on the Home Screen too. |
| 👅 **Spit it back** | Swiped the wrong app? Touch and hold the island within eight seconds and it pops back out. |
| 🌀 **Black hole** | Close them all and the cards circle the island, then spiral in one by one. |
| 🎵 **Keeps the music** | Closing all leaves the app that is playing audio. |
| ✋ **One-finger way** | Turn on Hold a Card Up: drag a card up, keep still, and let go to close all. |
| 🎨 **App colors** | The liquid, smoke and embers take the color of the app that is being swallowed. |
| 📱 **An animation per app** | Burn for one, Smoke for another. The rest use the one you picked. |
| 🫃 **Full belly** | The island gets fatter with every app you feed it. After three or more, it burps. |
| 🔊 **Sounds** | A gulp, a crackle, breaking glass: one for every animation. Off at first, and quiet in silent mode. |
| 📊 **Stats** | How many apps it has swallowed, and its favorite snack. Counted on your phone only. |
| ⚙️ **Your way** | Slow, normal or fast, with or without haptics. The settings page plays every animation and motion live, and every part has its own switch. |

<p align="center">
  <img src="docs/settings-light.png" width="300" alt="Swallow's settings page, with a live preview in the banner">
  &nbsp;&nbsp;
  <img src="docs/settings-dark.png" width="300" alt="The end of the page in dark mode, with the stats">
</p>

**No Dynamic Island?** The cards go into the notch. On iPhones with a Home button and on iPad, a small drop comes out of the top edge for them.

## Install

1. Open [Releases](https://github.com/Billie0x/Swallow/releases) on your iPhone and download the file for your jailbreak:

   | Your jailbreak | File |
   |---|---|
   | Rootless | `Swallow_…_rootless.deb` |
   | roothide | `Swallow_…_roothide.deb` |

2. Open it in Sileo or Zebra and install it. It needs PreferenceLoader and your jailbreak's tweak loader.
3. Respring, open the App Switcher and swipe an app up. Everything else is in **Settings → Swallow**.

> [!NOTE]
> Swallow is in beta. It is written for iOS 15 to 26, but not every version has been tried on a real iPhone. On a version where something doesn't match, that part stays off and the App Switcher works as usual. If something goes wrong, enter your jailbreak's safe mode and remove Swallow.

**Found a bug?** [Open an issue](https://github.com/Billie0x/Swallow/issues) with your iPhone model, iOS version and jailbreak.

<details>
<summary><b>Build it yourself</b></summary>

<br>

You need a Mac with [roothide's Theos](https://github.com/roothide/theos), which builds both kinds of package, and the iPhoneOS 16.5 SDK.

```sh
python3 tools/make_plists.py
gmake package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless   # or roothide
```

Packages built on Linux or Windows only work on A11 and older iPhones (iPhone X and earlier). `tools/check_abi.py` tells you which kind you have.

| Where | What |
|---|---|
| `src/Tweak.m` | The hooks |
| `src/GPSwitcher.m` | Dragging, pinching, closing all and bringing back |
| `src/GPStage.m` | Runs the animations, in a window above the App Switcher |
| `src/GPFigure.m` | Draws one card |
| `src/GPMotion.c` | The four motions, Black hole's orbit, and the island's spring |
| `src/GPMouth.m` | Feels a finger on the island, for Spit it back |
| `src/GPColor.m`, `src/GPSound.m` | The colors of the apps, and the sounds |
| `src/GPShape.c`, `src/GPEffect.c` | The shapes of Liquid and of the others, tested by `tools/tests/shape_test.c` |
| `src/Prefs/` | The settings page. Its preview uses the same shapes |
| `tools/tests/sim/` | Tries Swallow in the App Switcher of simulated iPhones |
| `tools/make_hero.py` | Draws the moving pictures above |
| `tools/make_sounds.py` | Makes every sound from scratch |

</details>

<br>

<p align="center">
  <img src="docs/billie.png" width="64" alt=""><br>
  <b>Made By Billie</b>
</p>