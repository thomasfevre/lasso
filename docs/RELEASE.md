# Release checklist

1. Update [VERSION](../VERSION), `extension/manifest.json`, and the MCP server
   version together. `scripts/build-app.sh` refuses to package a mixed version.
2. Run the full test suite:

   ```bash
   swift test
   node --test extension/test/*.test.mjs
   ```

3. Build, notarize, staple, package, and verify the app and DMG:

   ```bash
   LASSO_NOTARIZE=1 LASSO_NOTARY_PROFILE=lasso-notary scripts/build-app.sh
   ```

4. Test `build/Lasso-<version>-macos.dmg` on a clean macOS user account. Drag
   Lasso to Applications, then test launch, the menu-bar icon, Screen Recording
   permission, rectangular capture, annotation, Claude/Codex MCP registration,
   and the optional Chrome extension.
5. Create the matching `v<version>` GitHub release. Upload the DMG twice: once as
   `Lasso-<version>-macos.dmg` and once as the stable `Lasso-macos.dmg` alias used
   by the landing page. Upload the versioned ZIP as a fallback. Include SHA-256
   hashes for both versioned artifacts in the release notes.
6. Download `Lasso-macos.dmg` through the real public URL and repeat the launch
   and menu-bar smoke test before announcing the release.

Never publish an artifact before the build script's mounted-DMG verification has
passed.
