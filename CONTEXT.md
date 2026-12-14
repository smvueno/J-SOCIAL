# J-SOCIAL

macOS (Apple Silicon) multi-account WebKit shell for web messaging/mail services.

## Language

**Recipe**:
A declarative service pack: folder with `recipe.json` plus optional local JS. Overlayable without rebuilding the app.
_Avoid_: service definition, plugin, adapter pack (prefer naming the JS pieces Adapters)

**Service**:
A user-facing account type backed by one `recipeID`.
_Avoid_: app (except when meaning a third-party web product the user adds), integration

**Adapter**:
Local JS and bridge contract beside a recipe (`unread.js`, profile, ready hooks). Never downloaded at runtime by the engine.
_Avoid_: remote script, userscript, extension

**Engine**:
Shared Swift/WebKit runtime: WebView pool, profiles, bridges, notify policy, recipe catalog. Service-agnostic.
_Avoid_: core, host, shell (shell may mean the app UI chrome)

**Hardcoded**:
Behavior keyed to a specific `RecipeID` or site DOM outside a recipe folder.
_Avoid_: “magic”, special-case (unless naming a temporary exception)

**Overlay**:
A recipe folder in Application Support that adds or replaces a bundled recipe by `id` after restart (or catalog reload).
_Avoid_: patch, mod, plugin install

**Resume URL**:
The page an account returns to when you open it again (usually the chat or screen you left).
_Avoid_: lastURL as the unread-check location

**Unread-check URL**:
The page used only to count unread in the background; default is the recipe start/inbox page, separate from Resume URL.
_Avoid_: checking unread on the open chat by default
