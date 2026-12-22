# brahma_core

The Flutter package every Brahma app is built on.

- **Encrypted local database.** drift over SQLite3MultipleCiphers; the key
  lives in the system keychain (`KeyVault`).
- **End-to-end encrypted sync** through your own PocketBase server. Rows carry
  hybrid-logical-clock stamps; the server only sees ciphertext (Argon2id,
  HKDF, XChaCha20-Poly1305). One account and one vault serve every app: each
  app reads the shared change log and applies only its own tables.
- **Pairing**: add a device from a QR code or link, any app's scheme.
- **App frame**: the shell with adaptive navigation, hints, settings cards
  (hints, sync, security, about), start-up failure screen, money formatting
  and the shared widgets.
- **Sight**: reads the text in pictures and on the screen with the device's
  own reader (Windows, ML Kit on Android, tesseract on Linux), asks the user's
  Ask AI choice what a picture shows, and watches a window the user picks.
- **Learning and workflows** (`lib/src/learn/`): what the user likes, does
  and corrects, kept as plain sentences they can edit or delete, and
  workflows that do harmless steps alone and ask before anything else. No AI
  needed.

## Using it in an app

```yaml
dependencies:
  brahma_core:
    git:
      url: https://github.com/sudharamachandranrajeev/brahma-life-suite.git
      path: core
```

During development, point it at a local checkout with a git-ignored
`pubspec_overrides.yaml`:

```yaml
dependency_overrides:
  brahma_core:
    path: ../brahma/core
```

Then:

1. Pick an `AppIdentity` (id, name, Android package) and add its id to
   `brahmaLinkSchemes`.
2. Declare the four sync tables in the app's drift database with the column
   mixins (see the comment in `lib/src/db/synced_database.dart`), mix in
   `SyncedDatabase` and list `syncedTables`. Table names must be unique
   across the suite; only `prefs` is shared, and app pref keys take the app
   id as a prefix.
3. Extend `CoreSession`, and override `coreSessionProvider`,
   `appIdentityProvider` and `hintTextsProvider` at the root.
4. Wrap the home in `LinkHandler` and give `AppShell` the destinations.

## Reading pictures and the screen

`showSightSheet(context, pickPicture: ...)` opens a ready-made sheet and gives
back the text, or null. `pickPicture` is the app's own file or photo picker.
For your own screens there are `sightReaderProvider` (text),
`screenCaptureProvider` (windows and areas), `sightSeerProvider` (the AI) and
`SightWatcher` (changes).

- What is read or answered comes from outside: show it, never run, open or
  send anything because of it without asking the user. `SightSeen` holds plain
  text only.
- `SightSeer.checkReach()` tells whether a picture goes to an AI server on
  this computer or network, or online. Show its `about` before sending. A
  server at home may still pass pictures on: Ollama says so and is asked,
  others do not say. A server that wants its key first stays "not known yet":
  pass `mayUseKey: true` only once the user has asked.
- An app that ends itself (`exit`) awaits `stopSightTools()` first; a window
  that is closed the usual way does it by itself.
- This package keeps pictures in memory. A `SightWatcher` looks only at the
  window or area it was given; show that it is on, with a way to stop it. It
  refuses this app's own windows (`SightWindow.isOwn`). An area of the screen
  takes them in, so do not show what was read inside that area.
- Android needs the `sight_mlkit` package beside this one; without it, reading
  text says it is not available in the app. The user is asked before the first
  read, because ML Kit reports its use to Google. They can take that back on
  the sheet; offer it in the app's settings too, with
  `ref.read(sightConsentProvider).withdraw()`. Android cannot read the screen
  yet.
- On Linux, reading text needs `tesseract`, and the screen needs `grim`,
  `maim`, Spectacle or GNOME Screenshot. Single windows need X11 with `maim`
  and `wmctrl`. GNOME Screenshot may write a temporary file of its own.

## Learning and workflows

Apps report what happens in one form, and the core does the rest:

```dart
ref.read(learningProvider).report(Observation(
  source: 'artha', kind: ObservationKinds.choice, at: DateTime.now(),
  facts: {'topic': 'receipt category', 'value': 'Groceries'}, byUser: true,
));
```

- Set `byUser` only from the app's own buttons. Nothing else teaches Brahma
  about the user, so text on a screen cannot. Mark anything private with
  `sensitivity`; `secret` is never kept, logged or acted on.
- `knowledgeProvider` holds what is known: `remember`, `edit`, `delete`,
  `deleteAll`, `setLearning` (the switch, on by default), `export` and
  `recordChoice` for a suggestion the user took, changed or refused.
  `rankOptions` and `bestOption` order choices by it. `contextFor(question)`
  gives a short text for Ask AI; an online AI only gets items the user
  allowed with `setOnline`. Pass it the `setup` the question is sent with.
- A server on this computer can pass questions on to an online service, and
  the app cannot see that. So a local AI counts as online until the user says
  otherwise: when `localAiQuestionProvider` holds a `LocalAi`, show its
  address and model, ask, and call `confirmLocalAi` on yes. Another address or
  model asks again; `forgetLocalAi` takes the yes back.
- Old guesses fade out of `KnowledgeState.items` but stay in `faded` until
  they are seen again or room is needed. Show those too, so the user can see
  and delete everything kept.
- List what workflows may do in `SuiteApp.workflowActions`, and override
  `workflowActionsProvider` at the root with every app's list. `effects`
  must name anything that sends, deletes, pays, posts or leaves the device:
  those steps always wait in `WorkflowState.waiting` until the user's own tap
  calls `approve` or `decline`. Show every line of `WaitingStep.shown`: the
  yes covers exactly that, and if the action has changed by then a new
  question appears, with the reason in `WaitingStep.askedAgain`. Pass `approve`
  the id that was on screen, and keep Yes off for a moment when a question
  with a higher `number` replaces it, so a double tap cannot approve it
  unread. Each parameter needs its own label. Use `ParamType.id`
  for record ids; anywhere else a UUID counts as a key and is refused.
- Events that come while a workflow runs, waits for a yes, ended less than
  5 seconds ago or is at an hourly limit wait their turn, at most 20 for each
  workflow. Then each one starts it and asks its own question.
  `WorkflowState.held` and `WaitingStep.held` say how many wait. What does not
  fit is not made up later: `WorkflowState.missed` and `WaitingStep.skipped`
  count it, and the history says so. Tell the user.
- Pausing, changing or deleting the workflow drops what waits, and so does
  closing the app, because only the number of waiting events is saved, not the
  events. All of it is counted in `missed` and said in the history; after the
  app was closed, at the next start. A deleted workflow only has the history.
- When the user switches a source off, stop it and then call
  `dropHeld(source, kind:, facts:)`, or what it reported before still runs.
  Give `report()` a `wanted:` that says whether the source is still on: a
  report that has not reached the workflows yet is not found. With `facts` only one watch's events go. A
  question on screen and a run under way go on. The user asked for it, so what
  it drops is not in `missed` and not in the history.
- All workflows share 60 automatic starts an hour. When those run short, the
  workflow that has waited longest since its last run goes first.
- `workflowProvider` keeps, runs and logs workflows (`save`, `setEnabled`,
  `run`, `setPaused`). Watch `workflowTickerProvider` once at the root for
  the ones that start at a time of day.
- A workflow does not start itself again from its own action's code while the
  action runs. A listener that was subscribed elsewhere, or that lives on
  after the action, cannot be recognised that way. The hourly limits
  keep such a loop slow, at most the workflow's `maxPerHour` runs an hour, but
  they do not end it: what is over the limit waits for the next hour. It ends
  by itself only when more held events than `maxPerHour` follow one another
  without the limit being reached. Otherwise the user has to switch the
  workflow off.
- Text is refused when it looks like a password, code, card number or recovery
  phrase. A number of 4 to 8 digits in one sentence with a word for a code is
  refused unless the word right next to it, on the same line, says what else
  it is ("order 482913", "4500 pounds"). A code of capitals and digits right
  after such a word is refused too ("code K7P2Q"). Expect harmless text to be
  refused at times. All this goes by the shape of the text, so it can also miss
  a secret, even one the text names ("Netflix password swordfish"). A list of 12 or more short plain words can be taken for a
  recovery phrase. Shopping lists are told apart by the food in them, other
  lists are not.
- `damaged` on the three states means some saved data could not be read and
  was set aside; `notSetAside` means even that failed. Say so. For workflows
  and their history (`logDamaged`), `forgetDamaged` deletes the copies.
- To check beforehand what an event would fill in, ask
  `ActionParam.refusesFact` and `refusesText`: the engine uses the same.
- When the user repeats something by hand, report it with
  `ObservationKinds.action`; `workflowSuggestionsProvider` then offers a
  workflow, which stays off until `workflowHabitsProvider`'s `accept`.

Everything is in the device's encrypted local settings under `learn.*` and is
not synced.
