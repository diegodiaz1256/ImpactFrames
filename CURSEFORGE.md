# Publishing to CurseForge

The release workflow already uploads every tagged release to CurseForge, but only once these are set.

1. Create the project at https://authors.curseforge.com (WoW > Addons). Use the name `ImpactFrames`, the
   addon folder name must stay `ImpactFrames`. The first release goes through moderation.
2. Note the numeric **Project ID** (project page > About Project).
3. Create an API token at https://legacy.curseforge.com/account/api-tokens.
4. In the GitHub repo: Settings > Secrets and variables > Actions:
   - secret `CF_API_KEY` = the token
   - variable `CF_PROJECT_ID` = the project id
5. Run the **CurseForge versions** workflow (Actions tab) with a filter such as `forever` or `1.15`, pick the
   id of the game version(s) the addon targets, then set the variable `CF_GAME_VERSION_IDS` (comma separated).
6. Put the project id in the toc as `## X-Curse-Project-ID: <id>` so addon managers match it.
7. Push a new tag `vX.Y.Z`. The workflow builds the zip, publishes the GitHub release and uploads to CurseForge.
