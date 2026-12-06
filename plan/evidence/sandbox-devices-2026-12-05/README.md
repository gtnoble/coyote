# Sandbox device grants (PCR-167) — 2026-12-05

Developer verification, not product acceptance. No installed Coyote binary,
user profile, or host device permissions were changed.

- Root: `alr build --development` passed.
- Test crate: `cd test && alr build --development --profiles=coyote=development`
  passed.
- Full AUnit from `test/`: `xvfb-run -a -s '-screen 0 1920x1200x24' ./bin/coyote_test`
  passed 1,204/1,204, with zero failed assertions or errors (213.78 s wall).
- Native device helper: strict C11 syntax check with `-Wall -Wextra -Wpedantic
  -Werror` passed.
- Standalone GTK interactions passed 9/9. The GTK runner containment self-test
  passed, including intentionally injected abnormal exit and timeout. Help
  AUnit, Mallard validation and CLI checks, and offline HTTP lifecycle passed.

## Non-default device check

From the repository root, stage a harmless extra node in a disposable outer
Bubblewrap namespace, alongside a regular file used as a negative fixture:

```sh
scratch=$(mktemp -d /tmp/coyote-devices-staged.XXXXXX)
bwrap --ro-bind / / --dev /dev --proc /proc --bind /tmp /tmp \
  --dev-bind /dev/null /dev/coyote-test-device \
  --file 8 /dev/coyote-test-regular --chdir "$scratch" \
  -- "$PWD/test/bin/coyote_test" 'Sandbox allowDevices' 8</dev/null
rmdir "$scratch"
```

All three focused tests passed. The extra node was hidden with an empty grant
list, present as a character device and usable with a grant, and a regular-file
source was rejected. A missing device prevented the shell body from running.
The full suite also checked that the GTK editor loads and saves device-only
changes through its Save menu.

## Open qualification

The parent development sandbox does not expose `/dev/kvm`. The user's host
terminal probe confirmed KVM access outside Coyote; it did not verify
pass-through in the new build. DEM-054 in `plan/integration-test-guide.md`
covers the real-device check, comparing a dedicated grant profile against the
ordinary profile on that host.
