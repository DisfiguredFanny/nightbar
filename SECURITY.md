# Security policy

## Supported versions

Only the newest Nightbar release and the newest Nightbar (beta) get security fixes. A fix ships as a new release, and Nightbar installs it through its updater.

## Reporting a vulnerability

Please don't open a public issue. Report it privately on GitHub instead: open the [Security tab](https://github.com/philfreshman/nightbar/security) and choose **Report a vulnerability**.

Please include:

- what is affected and what an attacker could do with it
- steps to reproduce it, or a proof of concept
- your Nightbar version and macOS version

## What happens next

- You get a reply within 7 days.
- I'll keep you posted while I look into it and work on a fix.
- Once a fix is released, I publish a security advisory. It credits you unless you'd rather not be named.
- Please wait 90 days, or until the fix is out, before you share details publicly.

## Scope

In scope:

- The Nightbar app and Nightbar (beta)
- Updates: the update feeds (`appcast.xml`, `appcast-beta.xml`), their signatures, and anything that could make Nightbar install an update not signed with its own key
- The install script at `https://nightbar.app/install.sh` and the release downloads (signing, notarization)
- The release and CI workflows in `.github/workflows`, for example leaked secrets, or pull request code that runs with access to secrets
- The website at nightbar.app

Out of scope:

- Nightbar breaking after a macOS update. It uses private macOS functions, so that is a bug, not a vulnerability: please open an issue.
- Attacks that need someone who already has admin access to your Mac
- Automated scanner results with no real impact shown
- Vulnerabilities in Sparkle or macOS themselves. Please report those to their makers, but tell me if Nightbar is affected.
