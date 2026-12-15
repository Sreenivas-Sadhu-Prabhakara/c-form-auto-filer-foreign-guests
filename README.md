# Form C preparer and foreigner register for small hotels and homestays

A foreign guest hands over a passport at the desk. This app reads the two machine-readable
lines at the bottom of the data page, verifies **every ICAO 9303 check digit** before it
accepts a single field, maps what it read onto a Form C draft, and keeps the whole thing in
an append-only, hash-chained foreigner register.

Explainer site: **[docs/index.html](docs/index.html)** ·
part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/).

---

## It does not submit anything

This app **prepares** and **exports**. It has no portal credentials, it makes no network
calls of any kind, and it cannot send a form anywhere. **You must file on the Bureau of
Immigration / FRRO portal yourself.**

The register therefore tracks two different states, and never confuses them:

| State | Who sets it |
| --- | --- |
| **PREPARED** | The app, when you record a guest. It means the Form C data exists in this app. Nothing more. |
| **FILED ON PORTAL** | You, explicitly, after you have filed it, with the acknowledgement the portal gave you. The app can never set this by itself, because nothing in the app can know it. |

The Open MSME catalog entry this tool was built from calls it an "auto-filer" and says it
"batch-exports/submits to the immigration portal". It is not an auto-filer and it does not
submit. The word has been dropped everywhere it appeared, because a hotelier who believes a
form has been filed when it has only been exported faces exactly the penalty this tool
exists to help avoid.

---

## What it does

- **Reads the passport MRZ, properly.** ICAO Doc 9303 TD3: two lines of 44 characters,
  carrying check digits over the passport number, the date of birth, the date of expiry, the
  optional-data field, and a composite over all of them. Each digit is the character values
  (digits as themselves, `A`-`Z` as 10-35, filler `<` as 0) times the repeating weights
  7, 3, 1, summed, modulo 10. The app computes all five and compares them with what is
  printed.
- **Treats a failed check digit as a failed read.** If any digit does not match, the zone is
  reported as unread and **nothing** is taken from it - not a partial passport number, not a
  name, not a date. The failure names which group failed and never repeats a field value
  back at you, so a passport number cannot leak into an error message.
- **Maps the read onto a Form C draft.** The MRZ carries surname, given names, sex, date of
  birth, nationality code, passport number, issuing state and expiry. It carries nothing
  else, so everything else is left blank for you rather than guessed.
- **Keeps an append-only register.** No edit path, no delete path, no back-dating. A mistake
  is corrected by appending a new entry that names the entry it supersedes and says why;
  both stay visible for ever. Derived views (who is in the register, what their details are
  now, whether you have confirmed filing) are computed by replaying entries - nothing about
  them is stored.
- **Is tamper-evident, and means it.** Each entry hashes the previous entry's hash together
  with its own canonical form (SHA-256, `package:crypto`). `verify()` re-walks the chain and
  names the entry index at which it first breaks, and a test proves this by mutating a
  stored entry. The canonical form is **version-tagged** (`cform-register-entry-v1`) and
  stored with each entry, so adding a field later cannot make existing chains verify as
  broken.
- **Counts down against a window you set.** How long is left to report each arrival, against
  a figure you type in Settings, labelled as yours.
- **Exports.** A field-by-field Form C sheet for one guest, or the whole register as CSV.
  Both carry the same three warnings at the top, so a printed sheet still says what it is.

## Who it's for

Homestays, guesthouses and small hotels in India that host foreign tourists and currently
re-key passport and visa details into a government portal by hand, with a queue at the desk.
The app does the reading and the record-keeping. The filing stays with you.

## The named rules it implements

| Rule, by its real name | What this tool does with it | Sourced? |
| --- | --- | --- |
| **ICAO Doc 9303** machine-readable travel documents, TD3 passport zone: field positions and the 7-3-1 mod-10 check digit | Fully implemented and tested - five check digits, filler handling, name transliteration, date groups | Yes. The algorithm and the TD3 layout are a published standard, and the tests include the ICAO specimen zone (ERIKSSON / Utopia) plus a second zone whose digits were computed by hand |
| **Registration of Foreigners Act, 1939** and the **Registration of Foreigners Rules, 1992** | Named as the reason the register exists. No section number, obligation wording or penalty is quoted | Named only. Nothing is quoted from them |
| **Form C**, Bureau of Immigration / FRRO | A Form C draft is prepared and exported using **this tool's own working layout**, not the prescribed form - see below | **No.** The current prescribed field layout could not be sourced |
| The **reporting window** for an arrival | A user-editable number of hours, labelled "check current rules". The register counts down against your figure and says so | **No.** No deadline computation, penalty amount or category exemption is asserted |
| Nationality codes | Kept and shown exactly as the zone prints them, never expanded into a country name | No country-code table is shipped, on purpose |

### The field layout is this tool's own

The exact field layout of the current Form C on the FRRO portal could not be sourced for
this tool. So the field list is **this tool's own working layout**, version
`working-layout-v1`, and it lives in exactly one file:
[`lib/domain/form_c.dart`](lib/domain/form_c.dart). Correcting it is one edit there.

Every screen that renders it, and the top of every export, carries this sentence:

> Field layout: this tool's own working layout (working-layout-v1), NOT the prescribed
> Form C. The exact field list and order of the current Form C on the FRRO portal was not
> available to the author. Check every field against the current portal form before you
> file.

**Exporting stays switched off** until you tick, in Settings, that you have compared the
layout with the current portal form *and* checked the current reporting window with the
FRRO. Until then exports are blocked and the stamp reads `DRAFT - UNCHECKED` rather than
`PREPARED - NOT SUBMITTED`. The point is that an unchecked figure blocks the output rather
than merely footnoting it.

## Install and run

Flutter 3.44 or newer with Dart 3.12. The repository ships the Dart source, the tests and
the explainer page; generate the platform folders for whichever device you want:

```sh
git clone https://github.com/Sreenivas-Sadhu-Prabhakara/c-form-auto-filer-foreign-guests.git
cd c-form-auto-filer-foreign-guests

flutter pub get
flutter create . --platforms=android,ios   # or macos, linux, windows
flutter run

flutter test                               # 134 tests
flutter analyze
dart format --output=none --set-exit-if-changed .
```

Platform folders are not committed, because none were used to build this release, and
neither is any build output.

### No network, and the font question

The app makes **no network calls at all**, and a test
([`test/source_rules_test.dart`](test/source_rules_test.dart)) fails the build if an HTTP
client, a socket, `dart:html` or a URL launcher ever appears anywhere in `lib/`. The same
test pins the runtime dependency list to exactly three entries (`flutter`, `crypto`,
`path_provider`).

Two Flutter-specific ways a "no network" app leaks a request, and what was done about each:

- **Fallback fonts.** Flutter web asks Google for a Noto fallback the moment a character
  falls outside the bundled font's coverage - an em dash, a middle dot or a curly apostrophe
  is enough, even when the bundled font declares them. So: the app bundles the Roboto font
  that ships with the Flutter SDK, together with its Apache-2.0 licence
  (`assets/fonts/Roboto_LICENSE.txt`), **and** a test asserts that every source file under
  `lib/` is plain ASCII, with a pinned allow-list of permitted non-ASCII code points that is
  currently empty. The fallback cannot be triggered.
- **CanvasKit.** `flutter build web` fetches its CanvasKit renderer from a Google CDN by
  default. **This repository ships no web build**, and the published GitHub Pages site is
  the static explainer page in `docs/`, which loads only its own local CSS, JS and SVG - no
  CDN, no external font, no analytics - under a `default-src 'self'` Content-Security-Policy
  meta tag. That page was driven in a real browser with network recording on, and made
  **zero external requests**.

## Where the data is stored, and who can read it

One JSON document in the app's own private directory on the device, at
`<app documents directory>/cform-register/register.json`, holding the register entries and
your settings. Settings shows the exact path. Passport numbers, visa numbers, dates of birth
and nationality are in it, because that is what a foreigner register is.

It can be read by:

- **this app**;
- **anyone who can unlock the device**;
- **anyone who can read a backup of the device** (an unencrypted device backup, or a cloud
  backup if the platform includes app data in one).

Nobody else. There is no account, no server, no sync, no analytics and no network call.

Passport and visa numbers are **masked in every list view** (`******2C3`) and never appear
in an export's file name - exports are named `form-c-sheet-G1-2026-12-15-1030.txt`, by
internal register id and clock only. The app writes **no log lines at all**; a test fails the
build if `print`, `debugPrint` or `log` appears in `lib/`.

**Retention.** The app deletes nothing by itself, because a register that deletes itself is
no register. It states **no statutory retention period**, because none was sourced for this
tool. Decide how long you keep the file, write that down, and delete it when your own policy
says to. Uninstalling the app removes it.

## How the code is laid out

```
lib/
  domain/   pure Dart: every rule, no Flutter imports, unit-tested
  data/     the local JSON document, written atomically
  ui/       screens and widgets
test/       table-driven unit tests per rule + widget tests of the save gates
docs/       the explainer site published with GitHub Pages
```

| File | What it owns |
| --- | --- |
| `domain/mrz.dart` | ICAO 9303 TD3: character values, the 7-3-1 check digit, field positions, name filler, date groups, century inference. The only place a zone is read |
| `domain/form_c.dart` | **The Form C working layout**, its validation, masking, and the mapping from a verified MRZ. The only place the layout is written down |
| `domain/register.dart` | Append-only entries, the version-tagged canonical form, the SHA-256 chain, `verify()`, and the replay that derives the guest views |
| `domain/settings.dart` | The operator's establishment details, the reporting window they set, the two confirmations that open exporting, and the time-remaining arithmetic |
| `domain/export.dart` | The Form C sheet, the register CSV, CSV quoting, and the file names that carry no identifier |
| `data/register_store.dart` | One JSON document, atomic write, loud failure when it will not parse |

`lib/domain/` imports no Flutter, no `dart:io` and no plugin, so it runs and is tested
without a device - a test enforces this.

## Dependencies, and why each one is here

| Dependency | Why |
| --- | --- |
| `flutter` | The SDK. |
| `crypto` | `sha256` for the hash chain. There is no SHA-256 in the Dart standard library, and the tool claims tamper-evidence, so it has to be real. |
| `path_provider` | The only way to ask Android and iOS for the app's own private directory, which is where passport data belongs. |
| `flutter_lints` | Lint rules, development only. |

No state management, HTTP, date, i18n, analytics or crash-reporting package. State is one
`ChangeNotifier` behind an `InheritedNotifier`; dates and masking are tested functions in
`lib/domain/`.

## Scope and accuracy - what this does NOT do

- **It does not submit, file, upload or transmit anything.** Ever. It has no network code
  and no portal credentials.
- **It does not scan.** There is **no camera capture and no OCR** in this release: you type
  or paste the MRZ. **No physical scanner test and no OCR accuracy measurement has been
  performed**, because there is no scanner and no OCR in the app to measure. The catalog
  entry describes a phone-camera scan; that part is not built.
- **It reads the TD3 passport zone only** - two lines of 44 characters. Three-line TD1
  identity cards, 36-character TD2 documents and MRV visa stickers use different field
  positions and check-digit sets, and are **refused with a message** rather than mis-sliced
  into passport fields. Type those details by hand.
- **The Form C field layout is this tool's own working layout**, not the prescribed form.
  Check it against the current portal form before you file.
- **It asserts no deadline, no penalty amount and no exemption.** The reporting window is
  your figure.
- **The century of an MRZ date is an inference, not a reading.** ICAO writes years as two
  digits and does not state the century. This tool resolves a date of birth to the most
  recent past year and an expiry to the year nearest today, always shows the raw six digits
  beside the result, and tells you to check both against the data page.
- **MRZ transliteration is lossy.** ICAO drops apostrophes (`O'BRIEN` is printed `OBRIEN`)
  and renders hyphens as filler (`SMITH-JONES` is printed `SMITH<JONES`), so neither can be
  recovered from the zone. The app expands the filler and tells you to check the spelling
  against the visual page. Non-Latin names are transliterated by the issuing state, not by
  this app.
- **It does not expand nationality codes into country names**, does not validate visa
  categories, does not check whether a passport or visa is valid for the stay, and does not
  decide whether a particular guest must be reported at all. An authoritative-looking wrong
  nationality on a filing is worse than a blank field.
- **One device, one register.** No sync, no automatic backup. If the phone is lost, wiped or
  reset, the register goes with it. The CSV export is the only backup and you have to
  remember to take it.
- **It makes nobody compliant.** It prepares a record and helps you keep it. Filing
  correctly and on time remains yours.

MIT licensed. The bundled Roboto font is Apache-2.0, licence included at
`assets/fonts/Roboto_LICENSE.txt`.
