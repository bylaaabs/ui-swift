# laaabs remote (a proposal)

status: **proposal, not adopted**. the security model below needs ángel and álvaro to validate it before any app takes it. nothing here changes an app until a pull request in that app moves it onto the kit.

why: paaad (trackpad gestures) needs to drive the other apps: open clipboaaard's palette, stop a caaapture recording, switch a swaaap account. today every app that takes urls reads them its own way, and some run things that change state from any url. one convention, one router, one security model.

## the convention

```
<app>://<verb>[/<object>][?name=value]
```

- `<app>` is the app's scheme, its name: `caaapture`, `clipboaaard`, `swaaap`.
- `<verb>` says what to do: lowercase letters, digits and `-`, starting with a letter, at most 32.
- `<object>`, when the verb takes one, is what it acts on: an id or a name (ascii letters, digits, `.`, `_`, `-`, at most 128). one path step, never more.
- at most 4 named values, each name once, each printable ascii, at most 128. a verb names the values it takes.
- the whole url at most 512 characters. no user, password, port or fragment.
- anything else is turned down whole, never half read. a verb an app does not register is not run, whoever asks.

examples: `clipboaaard://palette`, `caaapture://stop/recording`, `swaaap://switch/work`, `awaaake://extend?for=30m`.

## the kit: `LaaabsRemote`

a library of its own in ui-swift (foundation and security, no ui), so paaad and the apps import it without the design kit.

- `RemoteURL` reads and writes the form above.
- `RemoteVerb` / `RemoteRegistry`: each verb is `.harmless` or `.sensitive`, with its object rule (`none`, `optional`, `required`) and the names of its values.
- `LaaabsRemote.decide(url, from: origin) -> RemoteDecision`: `.run(command)` or `.rejected(reason)`. it runs nothing itself; the app switches on the command.
- `RemoteEventHandler` (macOS) installs the handlers for both apple events below and hands every decision to the app.
- `TeamSignatureCheck` (macOS) checks the sender of an apple event.
- `RemoteClient` (macOS) is what paaad sends with.
- app intents sit on top: an intent's `perform()` calls `decide(url, from: .appIntent)`, so a shortcut and a url run the same code.

```swift
let remote = LaaabsRemote(scheme: "clipboaaard", verbs: [
    .harmless("palette"), .harmless("gallery"), .harmless("settings"),
    .sensitive("pause"), .sensitive("resume"), .sensitive("paste", object: .required),
])
handler = RemoteEventHandler(remote: remote) { decision in
    guard case .run(let command) = decision else { return }
    switch command.verb.name { case "palette": palette.show() /* ... */ default: break }
}
handler.install()
```

## the security model

two kinds of verb:

| trust | what it may do | who may ask |
| --- | --- | --- |
| harmless | shows something, changes nothing that stays: the palette, settings, a window. closing it undoes it. | anyone: a link in a browser, a note, `open`, another app |
| sensitive | changes something that stays or reaches the person's data: stop a recording, end a session, switch an account, paste, start capturing | only an app signed by the studio's team, through the laaabs remote apple event, or an app intent the person runs |

the rule of thumb for the table: if a web page could do it by redirecting to the url and the person would mind, it is sensitive.

### two apple events, not one

a url reaches a mac app as an apple event. the router reads two:

1. **`GURL`** (`kInternetEventClass` / `kAEGetURL`): every plain url, from launch services (`open`, `NSWorkspace.open`, a link, swiftui's `onOpenURL`). it is always read as `.plainURL`, whoever its sender is, so **it can only run harmless verbs**.
2. **`lbRm` / `cmd `** (`LaaabsRemoteEvent`): the same url as its direct object, sent on purpose with `RemoteClient.send(url, to: bundleID)`. its sender is checked; only then may a sensitive verb run.

why not check the sender of `GURL` itself: launch services sends `GURL` from the process that opened the url. islaaand opens the url of a card's action, and a card is a manifest file any process of the person can write (`ManifestValidator` already limits those urls to the studio's schemes). if the sender of `GURL` counted, islaaand would lend its signature to whoever wrote the card, and a card's "stop" button could stop a recording or switch an account with no one asking. the same goes for any studio app that opens a url it was handed. a separate event class can only be sent on purpose, so that confused deputy is closed by construction.

### checking the sender

as awaaake checks the peer of its socket (`mac/Sources/System/SocketPeerCheck.swift`), against the running code, not a path or a name:

1. the apple event manager puts the sender's audit token on every event it delivers (`keySenderAuditTokenAttr`, `tokn`). the sender cannot set it: the tests show `setAttribute` does not take it.
2. `SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributeAudit: token])` gives the sender's running `SecCode` (an audit token, not a pid: a pid can be reused between the event and the check).
3. `SecCodeCheckValidity(code, [], requirement)` on the running code, then `SecStaticCodeCheckValidity` on its code on disk with `kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode`.
4. the requirement: `anchor apple generic and certificate leaf[subject.OU] = "3862GT8D5W"`, optionally `and (identifier "com.laaabs.paaad" or ...)` when an app wants only some studio apps to drive it.

an unsigned or ad hoc build has no team: it never passes, so a local build of paaad can only send harmless verbs to a released app (and a released paaad can drive a local build only through its harmless verbs). a developer who needs more signs both with the team.

### what else protects the person

- sending an apple event to another app asks the person once per pair ("paaad wants to control caaapture"): the sender needs `com.apple.security.automation.apple-events` and an `NSAppleEventsUsageDescription`. that consent is on top of the signature, not instead of it.
- every verb is registered, with its object rule and its values; nothing is parsed loosely.
- app intents run in the app's own process, from shortcuts, spotlight or siri: the person asked. they count as trusted (`.appIntent`). a shortcut can also open a plain url; that stays harmless.

### questions for ángel and álvaro

1. is the harmless / sensitive line right, and is the table below right verb by verb?
2. should a sensitive verb from a plain url be turned down (as here) or shown to the person to confirm? the router returns `.rejected(.notAllowed)` either way; an app could ask instead.
3. should any studio app pass, or only a list per receiving app (`TeamSignatureCheck(bundleIDs:)`)?
4. should app intents count as trusted for every sensitive verb?
5. the existing plain url verbs that change state (`awaaake://end`, `awaaake://extend`, `caaapture://recording/stop`, `clipboaaard://pause|resume`): keep them working from any url for a release (with a deprecation), or turn them down at once?
6. still to check on a signed build: that a delivered `lbRm` event carries `tokn` in every case (app launched by the event, app already running), and the cost of the static check on a large bundle (it hashes the bundle; fine for a sensitive verb, not for every event).

## per app: what exists today, and the proposed verbs

today, audited on 2026-12-29 from the local checkouts:

| app | url scheme | url handler today | other ways in today |
| --- | --- | --- | --- |
| awaaake | `awaaake` | `application(_:open:)`: `extend?minutes=\|for=` and `end`, strict parser (`AwakeCommand`), **no sender check** | app intents (start until agents finish, start for a time, extend, end, status) with app shortcuts; the `awaaake` cli over `awaaake.sock`, peer checked by signature; the root helper over xpc |
| baaar | none | none | `--render-settings`, `--diagnose` (debug builds); debug distributed notifications, compiled out of release |
| caaapture | `caaapture` | `GURL` handler: `capture/<uuid>/{copy,edit,reveal}` (the island card, with a one time uuid and 5 minutes to live) and `recording/stop` (**any url, no sender check**); `application(_:open:)` opens image files | global shortcuts; debug distributed notifications (debug only) |
| clipboaaard | `clipboaaard` | `application(_:open:)`: `palette`, `gallery`, `pause`, `resume` (**pause and resume from any url**) | global shortcuts |
| islaaand | `islaaand` | `GURL` handler: `settings`, `onboarding` | it opens other apps' urls from card actions (`ManifestValidator.allowedSchemes`); debug scripts post distributed notifications |
| speaaak | none | none | `speaaak-cli` (a stub: `hello`, `--version`) |
| swaaap | none | none | the `swaaap` cli and daemon (status, list, add, login, logout, rename, use, pause, unpause, remove, switch, run, rules, settings, doctor, history, log) over a unix socket |
| taaab | none | none | debug distributed notifications (debug only), `--diagnose` |
| usaaage | none | none | the `usaaage` cli and daemon (status, refresh, spend, doctor) over a unix socket |
| paaad | (new) | - | the sender: `RemoteClient` |

proposed (to validate with each app's owner):

| app | harmless (any url) | sensitive (studio apps, intents) | migration |
| --- | --- | --- | --- |
| awaaake | `open`, `settings`, `status` | `start` (`?for=`), `start/agents`, `extend` (`?for=`), `end` | small: `AwakeCommand` maps onto the registry; intents call `decide(.appIntent)`. breaking for anyone using `awaaake://end` or `extend` from a plain url (q5) |
| baaar | `settings`, `show` (the hidden items) | `hide/<item>`, `layout` changes | new: add the scheme and the handler |
| caaapture | `menu` (the capture bar), `settings`, `open` | `capture/<mode>` (`?delay=`), `record/<mode>`, `stop/recording`, `card/<uuid>` with `?do=copy\|edit\|reveal` (or keep the card's one time uuid as its own check and leave it harmless) | medium: the hand written `GURL` handler goes; `recording/stop` becomes `stop/recording` (old form as an alias, sensitive) |
| clipboaaard | `palette`, `gallery`, `settings` | `pause`, `resume`, `paste/<id>`, `copy/<id>` | small: the switch moves into the registry; pause and resume become sensitive (q5) |
| islaaand | `settings`, `onboarding`, `toggle` | `mute` (`?for=1h`) | small. and `ManifestValidator` should keep card actions to harmless verbs, or the cards stay plain urls (they are: `GURL` is always harmless) |
| speaaak | `settings`, `open` | `start/dictation`, `stop/dictation` | new |
| swaaap | `open`, `settings`, `status` | `switch/<account>`, `use/<account>`, `pause/<account>`, `unpause/<account>` | new in the app; the daemon and its cli stay as they are |
| taaab | `switcher`, `settings` | none yet | new, tiny |
| usaaage | `open`, `settings`, `refresh` | none yet | new, tiny |

app intents, where an app wants them, are a thin layer: one intent per verb, `perform()` builds the url and calls `decide(url, from: .appIntent)`.
