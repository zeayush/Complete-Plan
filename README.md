# Complete Plan

A native Mac and iPhone app that turns my own training, food and care plan into one plain daily checklist.

> **This is designed for personal use.** It is built around one person's plan, with that plan inside the app. It isn't medical, fitness or diet advice, and it isn't a general-purpose tracker. You are welcome to look around and borrow ideas.

![Summary on the Mac](docs/mac-summary.png)

| Today | Gym |
|---|---|
| ![Today on the Mac](docs/mac-today.png) | ![Gym on the Mac](docs/mac-gym.png) |

<p>
  <img src="docs/iphone-summary.png" width="260" alt="Summary on the iPhone">
  <img src="docs/iphone-gym.png" width="260" alt="Gym on the iPhone">
</p>

The screenshots use made-up ticks.

## How it works

- **Training waits for you.** The app always shows the next unticked workout, in order. Week numbers are serial numbers, not dates: nothing is ever late, and there is no end date.
- **One workout a day.** After ticking it, the next one comes tomorrow, or straight away with "Do another today".
- **MMA has its own box every day.** Ticking it doesn't use up the workout.
- **The day's count** includes Work, Content and Creative once something is written in them, and Diet once calories are within the day's total and protein is within 20% of it.
- **Meals, care and the journal follow the real date.** Monthly tasks appear on the 1st and stay until ticked.
- **Summary** is a month calendar: words on the Mac, symbols on the iPhone. Clicking a day opens it, and past days can be edited.
- **Gym** has every exercise, set and rep by stage, every run step by step, and every week in order. You can jump to any week.
- The Mac app can also show today's list on the desktop.

No points, streaks, badges or guilt messages.

## Privacy

There is no account, server, analytics or tracking. Everything is kept in a SQLite file on the device, outside the app, so updates don't touch it.

The iPhone and Mac can sync directly over the same Wi-Fi. It is off until you turn it on. The devices find each other with Bonjour and talk over TLS with a key made from a pairing code. If the same text box was edited on both, both texts are kept.

## Build it

The Mac app needs an Apple silicon Mac with macOS 13 or later, and Apple's Command Line Tools:

```bash
./build.sh 2.3
```

The app is then at `build/Complete Plan.app`.

The iPhone app needs iOS 16 or later, Xcode signed in to an Apple account, and a paired iPhone with Developer Mode on. Change the bundle identifier in the Xcode project to one of your own, then:

```bash
./install-phone.sh
```

With a free Apple account, Apple lets the app open for 7 days at a time. `renew-phone.sh` reinstalls it when few days are left, if something runs it regularly.

## Tests

```bash
./test.sh
```

This runs 68 checks of the plan and day rules (72 with the run file, see below), and 21 of the storage and sync, including 1,500 random edits across three devices.

## The run file

The steps of each run come from the running apps I use, so they are not mine to publish and `Shared/runs.json` is left out of this repository. Without it the app builds and works as usual: the Runs tab is hidden and a run only shows its week and day.

## What's where

| Folder | Contents |
|---|---|
| `Shared/` | Day rules, storage, sync and the screens both apps use |
| `Sources/` | Mac app |
| `Phone/` | iPhone app |
| `Resources/plan.json` | The plan itself |
| `Tests/` | Tests, and hooks that are only compiled into test builds |

Written in Swift and SwiftUI, with no third-party packages.
