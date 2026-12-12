# Server patches (prepared 2026-12-09, not deployed)

Source of truth: local branch `delivery-zone` in
`C:\Users\Yrysbek\projects\personnal\tap-tamak-delivery-zone` (git worktree of tap-tamak, not pushed):

| Commit | What |
| --- | --- |
| `b15aabd` | Production baseline: `origin/feat/address-search` (bc48714) + 5 files copied read-only from the Oracle VM `~/taptamak/tap-tamak` (payment receipt) |
| `bc86f77` | cook-privacy (`tap-tamak-patches/cook-privacy.patch`, applied cleanly) |
| `f08377c` | delivery districts + 2 km cook distance |

Patches (all `git diff`, LF line endings; the VM copy uses CRLF, so apply with
`git apply --ignore-whitespace` there or apply in the worktree and copy files):

- `cook-privacy-on-prod.patch` — b15aabd → bc86f77. Applies to production as is.
- `delivery-zone-on-prod.patch` — bc86f77 → f08377c. Applies after cook-privacy.
- `combined.patch` — b15aabd → f08377c.
- `flutter-send-delivery-coords.patch` — mobile app: sends `deliveryLatitude`/`deliveryLongitude`
  and maps the new error codes to notices. NOT in the installed build: current production
  rejects unknown fields (`forbidNonWhitelisted`), so apply only after the server change is live.

Rollout: server with `REQUIRE_DELIVERY_COORDS` unset → app with the Flutter patch →
`REQUIRE_DELIVERY_COORDS=true` once old builds and the web app send coordinates.
Details: `docs/delivery-zone.md` in the worktree.
