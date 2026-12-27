# 📒 Sara - Baby & Mom Tracker Changelog

> All notable changes to this project will be documented in this file.  
> This project follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html) and uses [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/).

---

## 📌 Guiding Principles

- 📖 Changelogs are for humans, not machines.
- 🔄 There should be an entry for every version.
- 📚 Changes should be grouped and clearly described.
- 🔗 Versions and sections should be linkable.
- 🆕 Latest version comes first.
- 📅 Each version includes a release date.

---

## 📂 Types of Changes

| Type | Description |
|------|-------------|
| ✨ `Added` | New features |
| 🔁 `Changed` | Updates to existing features |
| ⚠️ `Deprecated` | Features soon to be removed |
| ❌ `Removed` | Features that are now gone |
| 🐛 `Fixed` | Bug fixes |
| 🔒 `Security` | Security improvements |
| 🚀 `Performance` | Speed and performance improvements |
| 🎨 `Style` | Non-functional UI/code formatting changes |
| 📄 `Docs` | Documentation-only changes |
| 🧱 `Build` | Build system or dependency changes |

---

## 🎯 Commit Message Conventions (Conventional Commits)

- `feat`: ✨ new feature
- `fix`: 🐛 bug fix
- `docs`: 📄 documentation only
- `style`: 🎨 formatting, spacing, etc.
- `refactor`: 🔧 refactoring without feature change
- `perf`: 🚀 performance improvements
- `test`: ✅ adding or improving tests
- `build`: 🧱 affecting build system
- `chore`: 🔩 miscellaneous
- **BREAKING CHANGE**: 🛑 major API or logic breaking changes

---

# 🚀 Releases

## [Unreleased]

### ✨ Added
- History: date ranges (today, 7 days, 30 days, custom), activity type filter, daily totals, pull-to-refresh, and undo after deleting
- Every activity can be edited from History with the same sheet that is used to add it
- Feeding and sleep reminder switches on the Account page
- Security rules for Firestore and Storage (`firestore.rules`, `storage.rules`) with tests in `test_rules/`
- Unit tests for activity storage and summaries, and an end-to-end test in `integration_test/`
- Invited caregivers confirm their e-mail address before they can see the family's babies
- `--dart-define=USE_FIREBASE_EMULATOR=true` runs the app against the local Firebase emulators

### 🔁 Changed
- History, Account, baby profile, caregiver and password pages redesigned
- Date and time picker follows the app language
- Error messages are translated in all 11 languages

### 🐛 Fixed
- Records entered offline, or refused by the server, are kept on the phone and sent again later
- Adding a baby with a photo no longer fails when the photo cannot be uploaded
- Caregiver invitations: joining, listing and removing a caregiver
- A record deleted on one phone also disappears from the family's other phones
- Milk totals no longer add up ml and oz without converting them
- A running breastfeeding timer survives closing the app and no longer shows up as a pumping timer
- Signing in or signing up always ends on the home page
- Accounts whose sign-up stopped halfway can sign in; their profile is completed
- The notification page can be left on every screen size and in every language
- A missing birth date and an address that is already in use are explained
- Saving babies again after an error no longer adds them twice
- One account's baby is never carried over to the next account on the same phone
- The app asks for a rating after 10 records instead of after the first
- Editing a record no longer changes a running feeding, pumping or sleep timer

### 🔒 Security
- Deleting a baby also deletes all of its records and its photo from the cloud and from every family phone
- Deleting an account asks for the password (or Google) again, then deletes the profile, invitations, photos and the babies this person added
- Only parents can delete a baby; invited caregivers can delete the ones they added themselves
- People whose access was taken away cannot return with the old family key

### ❌ Removed
- `flutter_datetime_picker_plus` and unused widgets

---

## [0.0.1] – First Project Setup 

### ✨ Added


### 🔧 Setup
- 🔧 Configured pubspec.yaml, Firebase integration, and Git ignore rules

---

## [1.1.0] – First Release - June 24, 2025



@formatter:off
