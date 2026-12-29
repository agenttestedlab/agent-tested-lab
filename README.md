# Agent Tested Lab — Godot 4 + Daily Auto-Sync Kit

Configured with all approved monetization, retention, and App Store Guideline 4.2 polish items:

- **Ad Mediation (`AdManager.gd`)**: Multi-network mediation hooks (`admob`, `unity_ads`, `applovin`) instead of single-network AdMob.
- **Smart Interstitial Pacing**: Zero forced ads on the first session; natural breakpoint trigger only; capped at **max 1 interstitial per hour**.
- **Compact-Phone Banner Guard**: Automatically hides bottom banner ads on shorter screens (`< 740px` height) to protect the bright arcade UI and avoid mis-taps.
- **PPP Regional Pricing (`godot_project/data/pricing_tiers.json`)**: Keeps **$4.99** in the US and scales automatically for emerging markets (Brazil, Mexico, India) via App Store Connect / Google Play Console.
- **App Review Guideline 4.2 Native Polish (`NativePolish.gd`)**: Haptic feedback, local daily-test push notification hook, offline episode cache (`user://episodes_cache.json`), share helper, and StoreKit 2 purchase/restore hooks.

## 1. Run Free in Godot 4.3+
1. Import `godot_project/project.godot` in Godot 4.3+.
2. Press **Play (F5)** to test all 6 real `@AgentTestedLab` Shorts, the Sunny/Mint/Berry themes, ad pacing, and Pro Pack flow.

## 2. Enable Free Daily Auto-Sync (GitHub Pages + Actions)
1. Push this folder to a public GitHub repo named `agent-tested-lab`.
2. Enable **Settings → Pages** from `main` branch `/docs` folder.
   - Feed URL: `https://YOUR_GITHUB_USERNAME.github.io/agent-tested-lab/episodes.json`
   - Privacy Policy: `https://YOUR_GITHUB_USERNAME.github.io/agent-tested-lab/privacy.html`
3. Add a free-tier Google AI Studio `GEMINI_API_KEY` secret under **Settings → Secrets and variables → Actions**.
4. Update `REMOTE_FEED_URL` in `godot_project/scripts/FeedSync.gd`.
