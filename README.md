<p align="center">
  <img src="assets/readme-banner.svg" alt="SAIC CAMPUS Animated Banner" width="100%" />
</p>

# SAIC CAMPUS — Project Documentation

> Central project reference for developers and AI coding assistants (Codex / Antigravity).
> Last updated: 17 December 2026

## 1. Project Overview

**SAIC CAMPUS** is the campus application project for SAIC Institute of Management and Technology.

The repository currently contains:

- `mobile/` — Flutter mobile application.
- `backend-php/` — the backend: PHP 8.1+ and MySQL, REST API plus the web
  pages and portals. See `backend-php/README.md` for setup and tests.

The old Node `backend/` directory was deleted on 17 December 2026.
`backend-php/` is the only backend now.

### Active repository

- GitHub: `https://github.com/rafsanrakibdskm75/SAIC-CAMPUS`
- Local path: `~/Documents/PROJECTS/SAIC-CAMPUS`
- Main branch: `main`
- Remote: `origin`

This is the active repository. Do not use the older `SAIC CAMPUS` or `college-management` project directories unless explicitly instructed.

## 2. Product Direction

The app is intended to support campus workflows for students and teachers, with Bangla and English localization.

When working on the project:

- Preserve existing product scope and working features.
- Prefer simple, maintainable, reusable implementations.
- Avoid adding unrelated features.
- Do not replace real API-backed data with hardcoded demo data.
- Do not change backend contracts for a UI-only task.
- Do not assume a dedicated Admin mobile dashboard exists.

## 3. Repository Structure

Known root structure:

```text
SAIC-CAMPUS/
├── backend-php/
├── mobile/
└── GEMINI.md
```

The Flutter application is under `mobile/`.

Before changing code, inspect the current tree because repository structure can evolve. Do not invent file paths or assume files from an older repository still exist.

## 4. Mobile Application Architecture

### App entry and setup

Known important files:

| File | Responsibility |
|---|---|
| `mobile/lib/main.dart` | Flutter entry point and Riverpod `ProviderScope` |
| `mobile/lib/app/app.dart` | `MaterialApp.router`, localization, themes, app-level overlays |
| `mobile/lib/app/router/app_router.dart` | GoRouter routes, shell navigation, redirects and guards |

### State and navigation

- State management uses Riverpod.
- Navigation uses GoRouter.
- Main tab navigation uses `StatefulShellRoute.indexedStack`.
- The indexed shell preserves tab branch state.
- Authentication, verification, and role-based redirects are handled by the router.
- Preserve existing route names, redirects, branch state, and navigation behavior during UI work.

### Role screens

Known screens:

| Role | File |
|---|---|
| Student dashboard | `mobile/lib/features/dashboard/presentation/student_home_screen.dart` |
| Teacher dashboard | `mobile/lib/features/teacher/presentation/teacher_home_screen.dart` |

The mobile feature audit found no dedicated Admin dashboard or Admin route shell. Admin status is used in existing auth/maintenance logic; inspect current role handling before changing it. Do not create an Admin dashboard unless explicitly requested.

### Shared navigation and app bar

| File | Responsibility |
|---|---|
| `mobile/lib/core/widgets/role_shell_scaffold.dart` | Shared role shell, bottom navigation and adaptive rail |
| `mobile/lib/core/widgets/saic_app_bar.dart` | Shared page/dashboard headers and layered surfaces |
| `mobile/lib/core/widgets/saic_cards.dart` | Shared cards, section headers, status chips and metric tiles |
| `mobile/lib/core/widgets/saic_states.dart` | Loading, empty, error and unavailable states |
| `mobile/lib/core/widgets/saic_lazy_list.dart` | Lazy list/loading helpers |
| `mobile/lib/core/widgets/saic_entrance.dart` | Entrance animation with reduced-motion support |

### Theme and tokens

| File | Responsibility |
|---|---|
| `mobile/lib/app/theme/saic_theme.dart` | Light and dark Material theme configuration |
| `mobile/lib/app/theme/saic_tokens.dart` | Shared colors, spacing, radii, motion and semantic tokens |
| `mobile/lib/app/theme/theme_controller.dart` | Theme preference/state controller |

Use the existing theme and token architecture. Do not introduce screen-specific hardcoded colors when a semantic token is appropriate.

### Localization

- Localization files are under `mobile/lib/l10n/`.
- Locale controller: `mobile/lib/core/localization/locale_controller.dart`.
- Supported locales identified by the audit: English (`en`) and Bangla (`bn`).

All new user-facing text must be localized. Check both languages for overflow, clipping, and layout issues.

## 5. Current UI Design System

The current mobile UI has been redesigned around:

- Solid-color, vector-decorated headers.
- Rounded lower header corners.
- A content surface that physically overlaps the header by approximately 30 dp.
- Scroll-responsive movement of the content surface and header decorations.
- Theme-aware surfaces.
- Floating pill bottom navigation.
- Adaptive NavigationRail at the existing 720 dp breakpoint.
- Edge-to-edge system bar backgrounds with theme-appropriate icon brightness.

### Light mode

Brand direction:

- Green — primary brand color.
- White — primary page and content surfaces.
- Orange — accent and caution color.
- Dark charcoal / neutral gray — readable text and secondary content.

Light mode should use clean, solid colors. Avoid unnecessary gradients, washed-out surfaces, and excessive transparency.

### Dark mode

Brand direction:

- Near-black — main background.
- Blue — primary accent.
- White — primary text.
- Muted gray — secondary text and subtle dividers.

Dark mode must be intentionally designed. Do not simply invert the light theme.

### Semantic status colors

Use status colors consistently and only when they communicate meaning:

| Meaning | Color direction |
|---|---|
| Warning / caution | Orange |
| Danger / delete / destructive | Red |
| Success / completed | Green |
| Information | Theme-appropriate blue |
| Disabled / neutral | Muted neutral |

### Navigation and full-screen behavior

- Floating navigation must remain a narrow rounded pill, not a full-width rectangular bar.
- Position it near the bottom while respecting SafeArea and system gesture insets.
- Reserve sufficient content space so lists are not hidden behind the dock.
- Keep the 720 dp NavigationRail breakpoint.
- Extend appropriate backgrounds behind system bars, but do not hide status or gesture indicators.
- Preserve keyboard behavior and safe content insets.

### Motion and accessibility

- Reuse the existing scroll behavior and animation components.
- Respect reduced-motion settings.
- Avoid nested scroll controllers or unnecessary animation systems.
- Avoid fixed heights that clip Bangla or larger accessibility text.
- Keep animation lightweight for mid-range Android devices.

## 6. Authentication and Demo Behavior

Known login implementation:

- `mobile/lib/features/authentication/presentation/login_screen.dart`
- Supports login, biometric sign-in, and local demo email detection.
- Demo addresses identified during the audit:
  - `student@saic.local`
  - `teacher@saic.local`
  - `admin@saic.local`
- The audited UI indicated that a non-empty password is accepted for those local demo accounts.

Preserve authentication services, validation, submit handlers, biometric behavior, and API integration during visual changes. Do not remove or hide production login UI unless explicitly requested.

## 7. Representative Feature Screens

Known paths from the UI audit:

| Feature | File |
|---|---|
| Routine | `mobile/lib/features/routine/presentation/routine_screen.dart` |
| Profile | `mobile/lib/features/profile/presentation/profile_screen.dart` |
| Study Materials | `mobile/lib/features/resources/presentation/study_materials_screen.dart` |
| Notices | `mobile/lib/features/notices/presentation/notices_screen.dart` |

Other feature routes may exist. Inspect `app_router.dart` and the current feature tree before claiming that all screens have been migrated.

## 8. Development Setup

### Requirements

Use the Flutter and Dart versions configured for the current repository and local environment. Check:

```bash
flutter --version
dart --version
flutter doctor -v
```

### Open the project

```bash
cd "$HOME/Documents/PROJECTS/SAIC-CAMPUS/mobile"
```

### Discover connected devices

```bash
flutter devices
```

### Run on a connected Android phone

```bash
flutter run -d DEVICE_ID
```

Replace `DEVICE_ID` with the identifier printed by `flutter devices`.

If only one device is available:

```bash
flutter run
```

USB debugging must be enabled on the phone, and the computer must be authorized if Android displays a debugging permission prompt.

### Analyze, test, and build

Run these from the `mobile/` directory:

```bash
flutter analyze
flutter test
flutter build apk --debug
```

Typical debug APK output:

```text
build/app/outputs/flutter-apk/app-debug.apk
```

Do not claim a command passed unless it was actually executed and completed successfully.

## 9. Latest Verified Mobile Status

The latest reported verification after the UI refinement pass:

| Check | Reported result |
|---|---|
| `flutter analyze` | No issues found |
| `flutter test` | 61 tests passed |
| `flutter build apk --debug` | Succeeded |
| `git diff --check` | Passed |

The widget tests include floating dock positioning with zero and simulated 24 dp bottom insets.

**Physical-device visual verification was not yet completed in the latest report.** A successful APK build and widget tests do not prove that the UI looks correct on the user's actual phone. Run the app on the USB-connected device and inspect real screen spacing, status/gesture bars, themes, and scroll behavior.

## 10. Git Identity and Verified SSH Commit Signing

The user's GitHub account is `MrhRafi3`.

Confirmed primary verified GitHub email:

```text
mrhrafi7@gmail.com
```

Existing SSH signing key:

```text
~/.ssh/id_ed25519_saic_signing
```

The key was already registered on GitHub as an SSH signing key titled `SAIC CAMPUS MacBook Signing Key`.

The following global Git configuration was set:

```bash
git config --global user.email "mrhrafi7@gmail.com"
git config --global gpg.format ssh
git config --global user.signingkey "/Users/rafi/.ssh/id_ed25519_saic_signing"
git config --global commit.gpgsign true
```

The key was loaded into the macOS SSH agent using:

```bash
ssh-add --apple-use-keychain ~/.ssh/id_ed25519_saic_signing
```

Check signing configuration:

```bash
git config --global --get user.email
git config --global --get gpg.format
git config --global --get user.signingkey
git config --global --get commit.gpgsign
ssh-add -l
```

Expected configuration:

- Email: `mrhrafi7@gmail.com`
- Format: `ssh`
- Signing key: `/Users/rafi/.ssh/id_ed25519_saic_signing`
- Commit signing: `true`

A push itself is not what receives the Verified label; GitHub verifies individual signed commits. Existing unsigned commits do not become verified automatically.

### Normal commit and push workflow

Run from the repository root:

```bash
cd "$HOME/Documents/PROJECTS/SAIC-CAMPUS"
git status
git add .
git status
git commit -m "update: describe your changes"
git push origin main
```

Replace the commit message with a short description of the actual work.

Review `git status` before staging and committing. Do not blindly include generated files, secrets, local environment files, build outputs, or unrelated changes. If unsure, stage specific paths instead of using `git add .`.

After pushing, check the commit on GitHub and confirm it displays **Verified**.

Do not amend, reset, force-push, or rewrite published history merely to change verification status unless explicitly requested and the consequences have been explained.

## 11. Coding Rules for AI Assistants

When Codex, Antigravity, or another assistant works in this repository:

1. Start by checking the current directory, Git branch, and working tree.
2. Read the relevant existing code before proposing changes.
3. Treat the current repository as the source of truth; do not assume old repository files or architecture exist here.
4. Keep changes focused on the requested task.
5. Prefer existing providers, widgets, tokens, routes, and patterns.
6. Avoid unnecessary dependencies, duplicate abstractions, and large rewrites.
7. Preserve API contracts, authentication, role handling, navigation, localization, and existing behavior unless explicitly asked to change them.
8. Use semantic theme tokens instead of hardcoded colors.
9. Check both English and Bangla layouts.
10. Respect SafeArea, keyboard insets, system bars, and accessibility settings.
11. Run relevant tests and report exact results.
12. Review `git diff` and `git diff --check`.
13. Do not commit, push, deploy, or change remote settings unless the user explicitly requests it.
14. Never claim physical-device verification without actually running and inspecting the app on a device.
15. Keep explanations and plans concise. Avoid unnecessary subagents and repeated planning loops.

## 12. Known Limitations / Items to Confirm

These details must be inspected rather than guessed when relevant:

- Exact backend framework, startup commands, database, and API contract in `backend/`.
- Exact purpose and status of `backend-php/`.
- Whether any web/admin interface exists outside the Flutter mobile app.
- Full current screen and route inventory.
- Whether the latest local changes have been committed or pushed.
- Actual visual result on the physical Android phone.

## 13. Quick Command Reference

From repository root:

```bash
cd "$HOME/Documents/PROJECTS/SAIC-CAMPUS"
git status
git diff --check
git add .
git commit -m "update: describe your changes"
git push origin main
```

From Flutter app directory:

```bash
cd "$HOME/Documents/PROJECTS/SAIC-CAMPUS/mobile"
flutter devices
flutter run
flutter analyze
flutter test
flutter build apk --debug
```

## 14. Team & Maintainers

| Name | Role | GitHub | Contact |
| :--- | :--- | :--- | :--- |
| **Md Nahidul Islam** | Co-Author & Core Developer | — | — |
| **Mrh Rafi** | Co-Author & Core Developer | [@MrhRafi3](https://github.com/MrhRafi3) | `mrhrafi7@gmail.com` |

---

## 15. Copyright & License

Copyright (c) 2026 **Md Nahidul Islam** and **Mrh Rafi**. All rights reserved.

See [LICENSE](LICENSE) for details.

---

**End of project reference.** Update this document when architecture, commands, supported features, or verified project status materially changes.
