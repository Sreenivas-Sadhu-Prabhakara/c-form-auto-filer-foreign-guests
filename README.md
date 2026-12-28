# Form III (formerly Form C) preparer and foreigner register for small hotels and homestays

A foreign guest hands over a passport at the desk. This app reads the two machine-readable
lines at the bottom of the data page, verifies **every ICAO 9303 check digit** before it
accepts a single field, maps what it read onto a Form III draft, and keeps the whole thing in
an append-only, hash-chained foreigner register, arrivals and departures both.

**Form C no longer exists.** Since 1 September 2025 the Immigration and Foreigners Act 2025
and the Immigration and Foreigners Rules 2025 have replaced the Registration of Foreigners
Act 1939 and Rules 1992. Anyone who gives a foreigner a place to stay (hotel, homestay,
paying guest house, tent, rented room; hospitals under rule 18) sends **Form III** within
24 hours of arrival and the departure details within 24 hours of departure. Overseas
Citizen of India cardholders are included. The repository keeps its old name
(`c-form-auto-filer-foreign-guests`) so links do not break.

Explainer site: **[docs/index.html](docs/index.html)** ·
part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/).

---

## It does not submit anything

This app **prepares** and **exports**. It has no portal credentials, it makes no network
calls of any kind, and it cannot send a form anywhere. **You must file on the Bureau of
Immigration portal (indianfrro.gov.in) yourself.**

The register therefore tracks two different states, and never confuses them:

| State | Who sets it |
| --- | --- |
| **PREPARED** | The app, when you record a guest. It means the Form III data exists in this app. Nothing more. |
| **FILED ON PORTAL** | You, explicitly, after you have filed it, with the acknowledgement the portal gave you. The app can never set this by itself, because nothing in the app can know it. |
| **DEPARTED** | You, when the guest leaves, with the date and time. It starts the 24-hour departure countdown. |
| **DEPARTURE REPORTED** | You, explicitly, after you have sent the departure details on the portal, with its reference. |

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
- **Maps the read onto a Form III draft.** The MRZ carries surname, given names, sex, date of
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
- **Counts down to both reports.** How long is left of the 24 hours to send Form III after
  arrival (rule 17(5)), and of the 24 hours to send the departure details after departure
  (rule 17(6)). You may set a shorter target of your own for arrivals, never a longer one.
- **Picks the form by the arrival date.** A guest who arrived at the property before 1
  September 2025 is labelled Form C, under the law of that time; from that day, Form III.
  Old entries keep their old label.
- **Exports.** A field-by-field sheet for one guest (titled Form III or Form C by the stay),
  or the whole register as CSV with arrival and departure columns. Both carry the same three
  warnings at the top, so a printed sheet still says what it is.

## Who it's for

Homestays, guesthouses and small hotels in India that host foreign tourists and currently
re-key passport and visa details into a government portal by hand, with a queue at the desk.
The app does the reading and the record-keeping. The filing stays with you.

## The named rules it implements

| Rule, by its real name | What this tool does with it | Sourced? |
| --- | --- | --- |
| **ICAO Doc 9303** machine-readable travel documents, TD3 passport zone: field positions and the 7-3-1 mod-10 check digit | Fully implemented and tested - five check digits, filler handling, name transliteration, date groups | Yes. The algorithm and the TD3 layout are a published standard, and the tests include the ICAO specimen zone (ERIKSSON / Utopia) plus a second zone whose digits were computed by hand |
| **Immigration and Foreigners Act 2025** (13 of 2025) and **Immigration and Foreigners Rules 2025** (G.S.R. 596(E), published and in force 1 September 2025), **rule 17** (rule 18 for hospitals) | The report is Form III. Form III within 24 hours of arrival and departure details within 24 hours of departure are counted down as the law's limits. OCI cardholders are named as covered. The signed record must be kept electronically for at least one year, which Settings states | Yes. Read in the Gazette text on 28 December 2026: https://www.thc.nic.in/Central%20Governmental%20Rules/Immigration%20and%20Foreigners%20Rules,%202025..pdf . Effective 1 September 2025, all in `lib/domain/law.dart` |
| **Form III** | Drafted with this tool's working layout `working-layout-v2`, which covers every particular printed in Form III in the Gazette (premises and phone; name, nationality, passport, visa or OCI number and type, phone in India, email, remarks; arrived from, date and time of arrival, purpose, previous place of stay; departure date and time, next destination) | The Gazette's printed form, yes. The portal's online form may ask for more or in another order, so the layout is still labelled as the tool's own |
| **Registration of Foreigners Act, 1939**, **Registration of Foreigners Rules, 1992**, **Form C** | Used only to label stays whose guest arrived before 1 September 2025. No section, deadline or penalty is quoted | Named only. Repealed on 1 September 2025 |
| The reporting window for a **Form C** stay | Your own figure, labelled as yours | No |
| Nationality codes | Kept and shown exactly as the zone prints them, never expanded into a country name | No country-code table is shipped, on purpose |

### The field layout is this tool's own

The field list is **this tool's own working layout**, version `working-layout-v2`, in
exactly one file: [`lib/domain/form_c.dart`](lib/domain/form_c.dart). v2 adds the Form III
particulars that the old Form C layout (v1) lacked. The file and its field keys keep the old
"form C" names, because every saved register entry stores those keys and hashes them:
renaming them would make every saved register fail to verify. The rule names, dates and
limits live in [`lib/domain/law.dart`](lib/domain/law.dart).

Every screen that renders the layout, and the top of every export, says it is the tool's
own layout and must be checked against the portal before you file.

**Exporting stays switched off** until you tick, in Settings, that you have compared the
layout with the current Form III on the portal *and* that you have read the reporting rules.
Until then exports are blocked and the stamp reads `DRAFT - UNCHECKED` rather than
`PREPARED - NOT SUBMITTED`.

### If you used the app before this update

Nothing you saved changes value, and the register still verifies: the new departure entries
use the same version-tagged canonical form. Two saved settings may be out of date, and the
home screen names each one:

- **A reporting window longer than 24 hours.** Since 1 September 2025 the law sets 24 hours,
  so Form III stays are counted against 24 hours; your figure still applies to Form C stays
  before that date. One button, **Use 24 hours**, replaces it.
- **The layout tick.** You ticked that you checked layout v1. The layout is now v2, so
  exports stay shut until you check it again and tick in Settings.

## Install and run

Flutter 3.44 or newer with Dart 3.12. The repository ships the Dart source, the tests and
the explainer page; generate the platform folders for whichever device you want:

```sh
git clone https://github.com/Sreenivas-Sadhu-Prabhakara/c-form-auto-filer-foreign-guests.git
cd c-form-auto-filer-foreign-guests

flutter pub get
flutter create . --platforms=android,ios   # or macos, linux, windows
flutter run

flutter test                               # 152 tests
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
in an export's file name - exports are named `form-iii-sheet-G1-2026-12-15-1030.txt`
(`form-c-sheet-...` for a stay before 1 September 2025) or
`foreign-guest-register-....csv`, by form, internal register id and clock only. The app writes **no log lines at all**; a test fails the
build if `print`, `debugPrint` or `log` appears in `lib/`.

**Retention.** Rule 17(1) requires the particulars, signed by the guest on arrival and at
departure, to be kept electronically for **at least one year**, and shown on demand to the
Registration Officer, a District Magistrate or a police officer not below Head Constable.
The app deletes nothing by itself, but it **does not capture the guest's signature**: keep
the signed record as well. Uninstalling the app removes the file, so keep a backup for at
least a year after the last guest left before you do.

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
| `domain/law.dart` | **Which form and which law** for a stay, by its arrival date; the 24-hour limits, retention and OCI wording, with the source. The only place the law is written down |
| `domain/form_c.dart` | **The report's working layout** (Form III fields; the name is kept for stored keys), its validation, masking, and the mapping from a verified MRZ. The only place the layout is written down |
| `domain/register.dart` | Append-only entries (prepared, correction, filed, departed, departure reported), the version-tagged canonical form, the SHA-256 chain, `verify()`, and the replay that derives the guest views |
| `domain/settings.dart` | The operator's establishment details, their own reporting target, the two confirmations that open exporting, saved figures the law has moved past, and the arrival and departure countdowns |
| `domain/export.dart` | The report sheet, the register CSV, CSV quoting, and the file names that carry no identifier |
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
- **The Form III field layout is this tool's own working layout.** It follows the form
  printed in the Gazette, but check it against the current portal form before you file.
- **It counts the 24-hour limits of rule 17 and nothing else.** It quotes no penalty
  amount and decides no exemption. For Form C stays before 1 September 2025 the window is
  your figure.
- **It does not capture the guest's signature**, which rule 17 requires on arrival and at
  departure. Keep the signed record yourself.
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
