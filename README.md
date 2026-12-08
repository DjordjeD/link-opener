<p align="center">
  <img src="docs/picker.png" width="386" alt="Link Opener's picker: a link from Slack, with five Chrome profiles to choose from">
</p>

# Link Opener

**Open every link in the right Chrome profile.**

If you have several Chrome profiles open (work, personal, a side project, each
on its own desktop), clicking a link in Mail, Slack or WhatsApp usually drops
it into whichever profile you used last. Link Opener fixes that.

Set it as your default browser. When you click a link, a small picker pops up
next to your mouse with your Chrome profiles, each shown with its Google photo
and Chrome color. Pick one, and the link opens in that profile's window, which
comes to the front.

For sites you always open in the same profile, add a rule and the picker is
skipped.

- Native macOS app, a single Swift file, no dependencies
- Reads your profiles, photos and colors straight from Chrome, nothing to set up
- Optional rules by site or by the app you clicked in, in a plain JSON file
- Runs in the background, no Dock icon

## Requirements

- macOS 14 (Sonoma) or later
- Google Chrome
- Xcode Command Line Tools, for building (`xcode-select --install`)

## Install

```bash
git clone https://github.com/DjordjeD/link-opener.git
cd link-opener
./build.sh
```

This builds `Link Opener.app` and installs it to `~/Applications`.

Then make it your default browser: **System Settings → Desktop & Dock →
Default web browser → Link Opener**.

## Using the picker

| Action | Result |
| --- | --- |
| Click a profile | Open the link there |
| `1`–`9` | Open in that profile, in list order |
| `Return` | Open in the profile you used last (marked ↩) |
| `Esc` or click elsewhere | Cancel |

Links you click inside Chrome stay in Chrome and don't go through Link Opener.

## Rules: skip the picker

Rules live in `~/Library/Application Support/Link Opener/rules.json`, which is
created empty on first run. Each key is a profile, and each value is a list of
**sites** and **apps** whose links go there:

```json
{
  "Personal": ["x.com", "t.co", "youtube.com", "app:WhatsApp"],
  "you@work.com": ["notion.so", "linear.app", "app:Slack", "app:Mail"],
  "Profile 2": ["github.com"]
}
```

- **Sites:** a domain also matches its subdomains: `github.com` covers
  `gist.github.com`. Add a path to match only part of a site:
  `google.com/maps` catches Google Maps without catching Google Search.
- **Apps:** `app:` plus the app's name (`app:Slack`) or bundle ID
  (`app:com.tinyspeck.slackmacgap`) sends every link clicked in that app to
  the profile.
- **Site rules win over app rules,** so with the example above, an `x.com`
  link clicked in Slack still opens in Personal.
- A profile can be named by its **name** as Chrome shows it, its **email**,
  or its **folder** (`Default`, `Profile 2`, …). Use the email if two
  profiles share a name.
- Changes apply on the next click. You don't need to rebuild.
- To find an app's exact name, click a link in it and check the log: each
  entry says `link from <App> (<bundle ID>)`. The picker also shows
  "from <App>" in its top corner.

See [`rules.example.json`](rules.example.json).

## Troubleshooting

- **Log:** `~/Library/Logs/LinkOpener.log` records every link and the profile
  it went to.
- **Undo:** set Chrome back as the default browser in System Settings.
- **After a rebuild:** `build.sh` restarts the app. Your default-browser
  setting is kept.

## How it works

- macOS sends `http`/`https` links to the default browser, which is Link Opener.
- Profiles come from Chrome's `Local State` file. Photos are each profile's
  `Google Profile Picture.png`.
- To open a link, Link Opener runs Chrome's binary with
  `--profile-directory=<folder> <url>`. When Chrome is already running, that
  passes the link to the running Chrome, which puts it in that profile's
  window. Link Opener then brings Chrome to the front.

## License

MIT
