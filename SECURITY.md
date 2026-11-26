# Security policy

## Supported versions

Security fixes go into the latest release. Please update before reporting.

| Version | Supported |
|---|---|
| 1.x (latest) | Yes |
| Older | No |

## Reporting a vulnerability

**Please don't open a public issue for security problems.**

Report them privately through GitHub: open the repository's
[**Security** tab → **Report a vulnerability**](https://github.com/Dev-Miftah/home-cams/security/advisories/new).

Please include:

- what the problem is and what an attacker could do with it
- steps to reproduce, or a proof of concept
- the Home Cams version and your macOS version

Leave out your own passwords, verification codes, cloud keys and camera addresses.

The maintainer aims to reply within a week. Once a fix is released, the advisory is published with credit
to you, unless you'd rather stay anonymous.

## Scope

In scope:

- the Home Cams app and its handling of camera logins, EZVIZ cloud keys, settings and pictures
- the release build and GitHub Actions workflows in this repository

Out of scope:

- vulnerabilities in camera firmware or in EZVIZ's cloud (report those to the camera maker)
- RTSP being unencrypted on the local network (a limitation of the cameras)
- the app not being signed with an Apple Developer ID (a known, documented choice)

See also [privacy and security](docs/privacy-and-security.md).
