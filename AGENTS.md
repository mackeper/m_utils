# Repository instructions

- Target WoW Classic Era Forever (`_forever_`, Interface 16001), not Retail or TBC.
- Keep game mechanics and API usage compatible with that client.
- Installed addon symlink: `/mnt/hdd1tb/SteamLibrary/World of Warcraft/_forever_/Interface/AddOns/m_utils`
  points to `/home/marcus/git/m_utils`. Repository edits are reflected directly in the installed addon.
- Run `lua tests/run.lua` from the repository root to verify changes.

## Keep complexity low

- Follow YAGNI and KISS: implement the smallest, simplest solution that satisfies the current request.
- Do not add speculative features, extra slash commands, configuration options, or alternate workflows unless requested.
- Prefer the existing module UI and repository patterns over introducing new interfaces or abstractions.
- Use straightforward code; add helpers or abstractions only when they simplify an actual, current need.
- Keep changes focused. Do not bundle unrelated refactors or cleanup into a feature.
- Validate user input and respect WoW API restrictions, but avoid defensive scaffolding for hypothetical situations.
- If scope is ambiguous, ask rather than adding functionality "just in case."
