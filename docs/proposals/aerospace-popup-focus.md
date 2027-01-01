# Proposal: Stop pop-ups moving focus by patching AeroSpace

> **Status:** Draft for review. Nothing here is installed, and nothing has been
> posted to the AeroSpace project. It is not contract until it is added to
> [SPEC.md](../../SPEC.md). Tracked in
> [#22](https://github.com/zdrummond/omarchy-macos/issues/22) and
> [#19](https://github.com/zdrummond/omarchy-macos/issues/19).

Based on AeroSpace v0.23.0-Beta (`fa7f7c08`), reviewed 2027-01-01.

## Summary

| Question | Answer |
| --- | --- |
| What changes? | About 10 lines in two AeroSpace files |
| Effort | Small. The fix is prototyped; packaging and live testing are most of what remains |
| Risk of the code change | Low to medium: it runs whenever a window closes |
| Risk of running our own build | Medium: new signature, permission reset, and we own updates |
| Can we go back? | Yes, by reinstalling the official version and granting permission again |
| Recommendation | Offer the fix to AeroSpace's developer first. Run our own build only if you don't want to wait |

The developer already has an open issue for this bug,
[AeroSpace #2494](https://github.com/nikitabobko/AeroSpace/issues/2494), opened
on the day 0.23.0 was released. They fixed the previous version of it (#2444) in
0.22.0, so a fix we never have to maintain is a realistic outcome.

## Problem

A pop-up should appear above everything, go away, and change nothing else.
Instead, when a Steam notification or Touch ID prompt closes, AeroSpace can
bring a different app forward.

| Date | Version | Trigger | Focus went to |
| --- | --- | --- | --- |
| 2026-12-26 | 0.21.3 | Touch ID prompt closed | First app in the space |
| 2027-01-01 | 0.23.0 | Steam notification closed | A full-screen app in the same space |

In both cases the system log shows AeroSpace itself making the switch, within a
tenth of a second of the pop-up closing.

## Cause

When any window it manages closes, `MacWindow.garbageCollect` asks the
workspace for its "most recent" window and focuses it. It does this even if the
closed window never had focus.

That "most recent" order is unreliable. AeroSpace marks a window as most recent
whenever it attaches it to a workspace, for example when a window enters full
screen, whether or not anyone focused it.

I reproduced this in AeroSpace's own test suite:

- **Full-screen case (ours):** browser focused, another window goes full screen,
  a pop-up opens and closes. AeroSpace picks the full-screen window.
- **Floating case (#2494):** the same, with another floating window present.
  AeroSpace picks the floating window.

The tests reproduce the logic. AeroSpace's internal order was not captured
during the live incident.

## Proposed change

**If the window that closed didn't have focus, keep focus where it was.**
Otherwise, do what AeroSpace does today.

```swift
// focus.swift
/// If the dead window wasn't focused, the focus must stay where it was
@MainActor func focusAfterWindowDeath(_ workspace: Workspace, dead: Window, focusedBefore: Window?) -> LiveFocus {
    if let focusedBefore, focusedBefore !== dead, let live = focusedBefore.toLiveFocusOrNil(), live.workspace == workspace {
        return live
    }
    return workspace.toLiveFocus()
}
```

```diff
 // MacWindow.swift, garbageCollect
+        let focusedBefore = globalFocus.windowOrNil
         if MacWindow.allWindowsMap.removeValue(forKey: windowId) == nil {
 ...
-                    let deadWindowFocus = deadWindowWorkspace.toLiveFocus()
+                    let deadWindowFocus = focusAfterWindowDeath(deadWindowWorkspace, dead: self, focusedBefore: focusedBefore)
```

It needs no list of apps, so it covers pop-ups we haven't met yet.

### Prototype result

Built and tested in a scratch folder. The built app was never run.

- The two cases above pass with the change.
- All 420 of AeroSpace's existing tests pass.
- One case is **not** fixed: see the next section.

### Known gap: pop-ups that do take focus

If AeroSpace registers the pop-up itself as focused, closing it still falls back
to the unreliable order. My test for this still fails.

My first attempt at fixing it changed how AeroSpace records focus. It broke an
existing test (`testFocusFindMruLeaf`), so I dropped it. A safer option is to
remember the previously focused window, as the closed
[PR #2201](https://github.com/nikitabobko/AeroSpace/pull/2201) did.

AeroSpace's reports say 1Password and `sudo` Touch ID prompts don't take its
focus, so this gap may not affect us. Step 1 below checks that.

## Alternatives considered

| Option | Why not first choice |
| --- | --- |
| Classify Steam and Touch ID windows as pop-ups inside AeroSpace | Closest to "don't control pop-ups", and there is precedent. But it's one app at a time, and AeroSpace deliberately exempts Steam because its main window looks like a pop-up. Good follow-up. |
| Add an "ignore this window" setting to AeroSpace | The cleanest idea for users, but a new feature needs the developer's agreement and is much larger. |
| Put focus back from our own script | No custom build, but the jump still happens first, so it can flicker. Good stopgap. |
| Turn off Steam notifications | Free and immediate, but doesn't help with Touch ID. |

## Steps

### Phase 1: Prove the fix

1. Record a real Steam notification and Touch ID prompt with AeroSpace's
   read-only tools, to confirm whether either takes focus.
2. If one does, add the "previous window" fallback and a test for it.
3. Turn the scratch tests into tests in AeroSpace's style and run its full
   checks, including lint and formatting.

### Phase 2: Offer it upstream

4. Draft a pull request for #2494, with the evidence and tests and no personal
   details. **You read it before anything is posted.**
5. If it's accepted, update through Homebrew as usual and stop here.

### Phase 3: Run our own build (only if you don't want to wait)

6. Install the missing build tools: `swiftly`, a newer `bash`, and `fish`. Xcode
   and its Swift 6.4.4 already match what AeroSpace needs.
7. **You** create a self-signed code-signing certificate in Keychain Access.
   Reusing it for every build should avoid a new permission prompt each time.
8. Build the release app and check its signature and version. Give it a distinct
   version name so it can't be mistaken for the official one.
9. Save the window layout, and keep a copy of the official 0.23.0 app.
10. Replace `/Applications/AeroSpace.app` and restart it. **You** then re-grant
    Accessibility. Windows aren't managed until that's done.
11. Pin AeroSpace in Homebrew (`brew pin --cask`) so an upgrade can't silently
    replace our build.
12. Check the layout, shortcuts and the live tests below, then use it normally
    for about a week.

Our installer runs `brew install` only when AeroSpace is missing, so a refresh
won't overwrite the build. A fresh install on another Mac would still get the
official version, and the README should say so.

### Live tests

- A Steam notification closes while a browser is focused and another app is
  full screen in the same space: focus stays.
- A Touch ID prompt is approved on a crowded space: focus returns to the browser.
- Closing the window you *are* using still moves to a sensible next window.
- Closing an app's last window doesn't leave the keyboard going nowhere.
- Closing a window right after switching spaces doesn't pull you back.
- Everything above with the external monitor attached.

## Effort

| Work | My time | Your time |
| --- | --- | --- |
| Phase 1: tests and any fallback | A few minutes | Trigger one Steam notification and one Touch ID prompt |
| Phase 2: draft the pull request | About a minute | Read it and approve posting |
| Phase 3: build and install | Mostly waiting for builds | Create the certificate and re-grant permission |
| Soak test | None | About a week of normal use |
| Each later AeroSpace release | A few minutes if the patch still applies | Possibly a quick check |

My times are based on the prototype: a clean debug build took 43 seconds,
rebuilds under 11 seconds, and the tests about 5 seconds. I haven't made a
release build, which also compiles for Intel, so its time is unknown.

## Risks

| Risk | Likelihood | Impact | Mitigation |
| --- | --- | --- | --- |
| Focus is wrong after closing some other kind of window | Low to medium | Annoying | Behavior is unchanged when the closed window had focus; existing tests and the live tests above |
| Windows aren't managed until permission is re-granted | Certain, once | Minutes of disruption | Do it when you're free, with the layout saved first |
| Certificate is lost or changed | Low | Permission must be granted again | Keep it in your login keychain |
| Homebrew replaces our build | Medium without a pin | The bug returns and permission may need re-granting | Pin it |
| We miss upstream fixes while pinned | Medium | Older bugs stay; AeroSpace has released six versions since early July | Check each release; drop the patch once upstream has a fix |
| The patch stops applying | Medium | Rework | Those files and two related ones had 25 commits since September, but the patch is small |
| The change is declined upstream | Unknown | We keep maintaining it, or use the script workaround | Decide then |

### Going back

1. Quit our build and unpin AeroSpace.
2. Reinstall the official version with Homebrew.
3. Re-grant Accessibility and restore the saved layout.

## Recommendation

1. Turn off Steam notifications now.
2. Do Phases 1 and 2, and give upstream a couple of weeks.
3. Start Phase 3 only if the jumps are still bothering you and there's no fix in
   sight.

## Decisions for you

1. Are you happy for a pull request to be posted from your GitHub account, after
   you've read it?
2. Wait for upstream, or run our own build in the meantime?
3. Do you want the script workaround while we wait?
