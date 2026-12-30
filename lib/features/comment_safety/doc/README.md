# Comment safety

Report and Block for what other people write. On only with `BRAND_FEATURE_COMMENT_SAFETY`; off in `webuddhist` and `template`.

## What members can do

| Where | Report | Block |
|---|---|---|
| Comments on a post | To the community's moderators | Yes |
| Comments on the verse of the day | To the WeBuddhist team, through `POST /feedback` | Yes |
| Posts | To the community's moderators | No: a post belongs to a community |

Settings has "Blocked people", where a member can unblock someone.

## Limits, until the backend has blocking

- A block is kept on the phone, for each account apart. It doesn't follow the member to another phone.
- It hides comments only. The blocked person is not told, and can still comment.
- Post comments name their author by email and verse comments by user ID, so someone has to be blocked in each place (`authorKey`).

## Keep these true

- A blocked person's comment takes the replies under it along (`withoutBlocked`).
- Reporting something twice counts as sent (the server answers 409).
- Reporting needs an account; blocking doesn't.

Tests: `test/features/comment_safety/`.
