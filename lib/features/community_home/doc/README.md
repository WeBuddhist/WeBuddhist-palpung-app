# Community home

The top of Home in a community's own app: the community, and today's practice with one large button. On only with `BRAND_FEATURE_COMMUNITY_HOME`, for the space in `BRAND_SPACE_ID`. Off in `webuddhist` and `template`.

Most members of the first community to use it are elders, so practice must be one tap away. See the [User Constitution](../../../../docs/USER_CONSTITUTION.md).

## What each person sees

`communityStandingProvider` decides:

| Standing | Shown |
|---|---|
| `guest` | Sign in |
| `notMember` | Ask to join, which opens the community's page |
| `waiting` | The request is with an admin |
| `member` | Today's practice, or that there is none yet |
| `unknown` | It did not load, with Retry |
| `loading` | A spinner |

## Key files

| File | Holds |
|---|---|
| `domain/simple_practice.dart` | A plan's day count, and which plan comes first (`inOrderOfUse`) |
| `presentation/community_home_section.dart` | The section on Home, and the standing |
| `presentation/practice_today.dart` | Today's practice, earlier days, other practices |
| `presentation/simple_practice_providers.dart` | Loads the space's plans |
| `presentation/start_practice.dart` | Opens the first thing not done yet, playing at once |
| `presentation/simple_player_controls.dart` | The large controls of the plan player |
| `presentation/simple_widgets.dart` | Large buttons, rows, cards and text |

## Keep these true

- **Read `simplePracticesProvider` for members only.** It joins the member to the space's plans, and a private space answers 404 to others.
- **Never ask a member to join because something failed to load.** Show `unknown` with Retry.
- **One practice that fails must not hide the others.**
- **Every button and row has words**, not only an icon, and is at least 56 high. Text wraps at the largest text size.
- **A new day shows its own practice**, also when the app was left open overnight.

## Used by

`home` shows the section first. `plans` uses the large controls in its player.

## Try and test

- `tool/community_home_mock/` is a pretend backend with sample practices, for local use only.
- `fvm flutter test test/features/community_home/`
