# Link Opener

A tiny macOS app you set as your default browser. Every link you click shows a
picker with your Chrome profiles (photo + color), then opens the link in that
profile's window and brings it to the front.

- Click a profile, or press 1–9
- Return = last used profile, Esc = cancel
- Profiles, photos and colors are read from Chrome automatically

## Rules (skip the picker)

`~/Library/Application Support/Link Opener/rules.json` sends sites straight to a
profile. Keys are a profile name, email or Chrome folder; values are domains
(subdomains included). Changes apply on the next click, no rebuild.

```json
{
  "serbiasistem": ["x.com", "twitter.com", "t.co", "espn.com", "github.com", "facebook.com", "fb.com", "fb.me", "instagram.com", "instagr.am", "tiktok.com"]
}
```

## Build & install

```bash
./build.sh
```

Installs to `~/Applications/Link Opener.app`. Then pick it in
System Settings → Desktop & Dock → Default web browser.

Log: `~/Library/Logs/LinkOpener.log`
