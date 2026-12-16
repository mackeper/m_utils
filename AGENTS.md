# Repository instructions

- Target WoW Classic Era Forever (`_forever_`, Interface `16001`).
- Local edits affect the installed addon via `/mnt/hdd1tb/SteamLibrary/World of Warcraft/_forever_/Interface/AddOns/m_utils`.
- Verify from the repo root: `lua tests/run.lua` (mocked WoW API).
- For new modules, copy [ExampleFeature.lua](Modules/ExampleFeature.lua), add the copy to [m_utils.toc](m_utils.toc) in dependency order, and update the [test roster](tests/run.lua#L933).
- `self.db` is unavailable during file load. Changing `DB_VERSION` resets character settings.
- Keep local [features.md](features.md) current if present; never commit it.
