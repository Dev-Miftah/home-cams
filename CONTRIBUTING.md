# Contributing to Home Cams

Thanks for helping. Home Cams gets better with every camera people try it on, so even a short
"model X works with these settings" report is a real contribution.

## Ways to help

- **Report a camera.** Tried Home Cams with a camera that isn't in the guides? Open an
  ["Add my camera brand"](https://github.com/Dev-Miftah/home-cams/issues/new?template=camera_brand.yml)
  issue with the brand, model and the stream paths that worked (or didn't).
- **Report a bug** with the [bug template](https://github.com/Dev-Miftah/home-cams/issues/new?template=bug_report.yml).
- **Improve the docs.** Fixes to camera guides are very welcome, especially menu names that
  changed in a brand's app.
- **Suggest a feature** with the [feature template](https://github.com/Dev-Miftah/home-cams/issues/new?template=feature_request.yml).
  The [roadmap](README.md#roadmap) lists what's planned.
- **Send a pull request.**

## Keep your privacy

Issues and pull requests are public. Please **never post**:

- passwords, EZVIZ verification codes, serial numbers or cloud keys (AppKey/AppSecret)
- RTSP addresses with a login in them (`rtsp://user:password@…`)
- screenshots or pictures that show your home, your street or people, unless you want them public

Replace them with placeholders such as `192.168.1.50`, `PASSWORD` or `AB1234567`.

## Pull requests

1. For anything bigger than a small fix, open an issue first so we can agree on the approach.
2. Fork the repository and create a branch from `main`.
3. Set up the project as described in [docs/development.md](docs/development.md).
4. Make your change. Keep it focused: one fix or feature per pull request.
5. Before pushing, run:

   ```bash
   dart format lib test integration_test
   flutter analyze
   flutter test
   ```

   For changes to streaming, motion detection or camera setup, also run the end-to-end tests
   with the [fake camera](tools/fake-camera/README.md).
6. Update the docs and `CHANGELOG.md` (under *Unreleased*) if users will notice the change.
7. Open the pull request and fill in the template.

## Code style

- `dart format` with a line width of 120 (configured in `analysis_options.yaml`).
- Clean `flutter analyze`.
- Short comments that explain *why*, not *what*.
- Tests for new logic, especially in `lib/core` and `lib/services`.
- UI text in plain, short English, written for people who've never heard of RTSP.

## Code of conduct

This project follows the [Code of Conduct](CODE_OF_CONDUCT.md). Be kind and patient; many
people here are setting up cameras for the first time.

## Licence

By contributing, you agree that your contributions are licensed under the project's
[MIT licence](LICENSE).
