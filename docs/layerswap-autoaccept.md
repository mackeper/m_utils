# LayerSwap auto-accept

In `/mutils`, select **m_addon_extender → Layer-swap** and check
**Auto-accept invites for LayerSwap**. The module is enabled
by default; auto-accept is off by default and saves per character.

The extension hooks LayerSwap's global swap key function and its swap button.
It handles LayerSwap loading later and its panel being created lazily.
No patch or invite bridge in LayerSwap is required.

A swap key or button action opens (or restarts) a 10-second accept window.
LayerSwap's own controls can also stop a search or leave a group; this extension
does not inspect LayerSwap's private request state.
**Any group invite inside the window may be accepted, including unrelated invites.**
Invites outside the window remain manual.

Acceptance is deferred until the next frame and requires a visible invite popup
and an unexpired window. Cancelling or replacing an invite invalidates its pending
callback. Disabling the option or module also clears the window. A successful
group join closes the window. The extension does not leave the group.

The extension never changes or hides Blizzard's invite popup, because that taints the
Gamepad UI and makes the client block targeting and the action bars. The popup may
therefore stay open after you join, until you close it or it times out. After an API
error it is still there for manual use.

## In-game verification

1. Enable the option and use LayerSwap's swap key or panel button.
2. Verify an invite within 10 seconds joins automatically, and that you stay in the
   group when the leftover popup is closed or times out.
3. Verify an invite after 10 seconds remains manual.
4. Verify disabling the option/module restores manual acceptance.
5. If Forever blocks the API call, accept manually. No repeated attempts or
   restriction bypasses are used.
