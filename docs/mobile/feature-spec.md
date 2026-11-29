# Mobile feature specification

Status: implementation in progress; mobile protocol, app behavior and real-device acceptance remain incomplete. This is the product requirement source for [shared SDK #50](https://github.com/KatInBroek/shuttli/issues/50), [iOS #51](https://github.com/KatInBroek/shuttli/issues/51), and [Android #52](https://github.com/KatInBroek/shuttli/issues/52). The [shared SDK](shared-sdk.md), [iOS](ios.md), and [Android](android.md) specifications define technical and platform acceptance details.

## Goal and operating model

The [mobile design brief](../design/mobile.md) is the designer-facing requirement source. Designers own navigation, layout, controls and detailed interactions; screen and action examples in this engineering specification are illustrative. Preserve explicit clipboard consent, independent device permissions and the other behavioral requirements when adapting the presentation.

Shuttli on iPhone and Android lets a person briefly open the app, see recent retained copies from permitted computers in one history, and explicitly copy a chosen item to the phone clipboard. The person may also explicitly import a phone clipboard snapshot and send it to permitted computers. The first release supports text and supported images while the app is in the foreground. It uses the separately installed official Tailscale client, the existing Shuttli peer identity, and direct authenticated device connections. It requires no account, central clipboard server, QR code, or manually entered address.

| Decision | First-release behavior |
| --- | --- |
| Phone directions | No global send/receive switches. For each new peer, phone receive is on and phone send is off; the user may change either per device. Phone receive permits live reception into app history and foreground history queries; it never writes the OS clipboard. Phone send permits an explicit user-initiated transfer. |
| Computer directions | Existing global and per-device controls remain. A computer sends a phone its device-list hints and answers history queries only when its effective outgoing permission to that phone is on. A new peer is not allowed to receive from a computer until its user enables sending under the existing consent flow. |
| Clipboard actions | Opening, resuming, discovery, history refresh and preview never read or write the phone clipboard. Import, send, and copy to the phone clipboard require separate user actions. |
| Network behavior | Each eligible computer independently supplies device hints. The phone directly queries each permitted history source. Online permitted devices use the ordinary live OFFER/READY/body/APPLIED exchange. History pull additionally catches up retained copies after absence. No single computer coordinates the others. |
| Platform distinction | Negotiate operations such as `peer_hints`, `history_pull`, and `accept_live_offer`; no mobile/desktop device-type flag controls trust or delivery. |

One shared Rust SDK, independent native iOS and Android apps, and desktop protocol changes deliver this feature. Each platform has its own release and real-device acceptance gate.

## Discovery and trust across multiple computers

1. The user connects the official Tailscale client and opens Shuttli. An upgraded computer finds the foreground phone through its own Tailscale peer enumeration and starts a mutually authenticated Shuttli session. The mobile app cannot read the official Tailscale app's private peer list; at least one upgraded computer must find it on first use. Previously authenticated devices may be retried from the phone's saved Shuttli identity/endpoint information.
2. Both sides show the authenticated device. The phone's receive-on default does not authorize the computer to send. On a newly discovered phone, the computer's send-to-phone permission starts off under the existing desktop consent flow. The user enables sending on that computer before it can disclose device hints or history to the phone.
3. **Every computer** with a direct authenticated session, effective send-to-phone permission, and a phone peer advertising `peer_hints` sends its own bounded snapshot. It sends one on connection or permission enablement, coalesced replacements when its directly authenticated online Shuttli peers change, and a fresh snapshot after reconnect. It stops when permission is revoked. The phone's per-device receive switch controls history queries; it is not required for discovery hints.
4. A snapshot contains only the sender's directly authenticated, currently reachable Shuttli peers and the identity, endpoint, capability, and freshness needed to connect. It excludes the sender, recipient, raw tailnet inventory, clipboard metadata, and peers known only through somebody else's hints. Each computer supplies its own view, so no snapshot promises a complete tailnet roster.
5. The phone merges all snapshots by public-key identity, retains each hint's source and expiry, and tries the suggested endpoint directly. It shows a candidate as an authenticated device only after the candidate proves its own Shuttli identity. A name/address change keeps the identity's settings; a key change is a new device. Expiring a hint does not erase a separately authenticated device or its local consent settings.
6. Each newly contacted computer authenticates the phone and applies **its own** outgoing permission. An A-to-phone permission or A's hint about B never authorizes B's device list or history. If no computer is allowed to send to the phone, it receives no new device snapshots or history responses; the user can still see and authorize directly connected computers. The phone cannot force unknown computers to rescan on demand.

## Foreground history retrieval

1. Each computer retains its own bounded local-copy history under its existing history mode and quotas, regardless of whether the phone was online, known, or authorized at copy time. There is no per-phone offline eligibility ledger. A deliberate manual resend is a separate new local-origin event; a computer does not export another device's original received event as its own history.
2. On foreground connection, the phone asks **each** directly connected source for recent metadata when its receive-from-that-device permission is on. That source verifies the phone's identity and current effective outgoing, content-type, and history permissions. The same checks run again before it returns an exact body. The desktop automatic-send setting governs live clipboard publication; it does not restrict an otherwise authorized history query.
3. The phone merges replies from all sources with its own sent events by stable wire event ID, not by content or device name. Repeated results update one row; two distinct copies with identical bytes remain separate. It fetches recent bodies within the app's bounded session cache and may fetch further bodies on demand. A list result is **Listed**; a verified cached body is **Available in app**, not a network delivery receipt.
4. While the phone remains open, each permitted source may send a coalesced, body-free `HISTORY_CHANGED` hint. The phone then queries that source for changes. Reconnection, a missed hint, or an invalid cursor triggers a bounded reconciliation. The source never pushes a clipboard `OFFER` to a peer that does not advertise `accept_live_offer`.
5. The timeline shows source, copy time, type, availability, per-source last refresh, and partial or unavailable states. Cross-device clock skew makes the apparent order uncertain. An offline source, restart, disabled history, eviction, or a phone closed longer than retention can leave gaps; the app never claims a complete archive.
6. The user opens a remote item, previews it, and taps **Copy to this phone**. Only that action writes to the phone OS clipboard. History fetch, preview, permission enablement, and app open do not read or write it. Phone-origin sends appear in the same timeline with separate results for each destination.

## Explicit phone sending

1. The user copies text or an image in another app, returns to Shuttli, and invokes the platform paste/import control. Shuttli creates a bounded immutable draft and shows its preview, type, size, and currently allowed destination names. A later clipboard change cannot replace the draft.
2. The user taps **Send to N devices**. The SDK checks each phone-to-device send permission, content type, connection, and current policy before sending the frozen draft; it reports sending, success, failure, cancelled, or unknown separately per destination. If no target is eligible, the app explains why.
3. Backgrounding discards the draft. Reopening never imports or resends it. Explicit resend of a retained phone-origin item creates a new event and checks current permissions; a fetched remote item is never automatically forwarded.

## Product requirements

| ID | Requirement |
| --- | --- |
| MOB-01 | Reuse TLS peer identity and independent per-device directions. Phone defaults: receive from new peers on, send to them off, with no global direction switches. Computers retain their existing global/per-device controls. A computer's new-peer send-off default blocks its list and history until explicitly enabled. |
| MOB-02 | Every direct authenticated peer that advertises `peer_hints` receives a bounded snapshot from each source currently allowed to send to it. Send on connection/permission enablement, coalesced direct-peer changes, and reconnect; stop on revocation. The phone merges by identity and hint source, expires unverified endpoints, and directly verifies candidates. No leader, raw tailnet inventory, or hint relaying. |
| MOB-03 | The phone needs an upgraded desktop for first discovery under the external Tailscale-client model; it cannot enumerate that client's private peer list. Previously authenticated peers may be retried. A hint-only candidate is not trusted, and a source's permission never grants another peer's permission. |
| MOB-04 | Foreground history catch-up queries each source directly. Metadata and bodies are request/response data, never unsolicited clipboard offers or delivery receipts. Each source exports only its own retained local-origin events. |
| MOB-05 | List and body export each require the authenticated requester's current effective send, type, origin, and history policy; the phone checks its per-device receive permission before requesting. Revocation, History Off, eviction, or a missing body must not leak or substitute content. No offline recipient ledger. |
| MOB-06 | Merge by stable wire event ID, not by content. Repeated source queries form one row per event; separate copies with identical content remain separate. Phone-origin sends group their per-target outcomes. |
| MOB-07 | While open, use bounded body-free change hints and per-source incremental requests. After missed updates, reconcile the retained window. Stop network/content work in the background and never monitor the phone clipboard there. |
| MOB-08 | Show one newest-first history with source, copy time, type, availability, freshness and truthful outcomes; filter All / From devices / Sent from this phone / source device. Distinguish Listed, Available in app, explicit local OS copy, and desktop Applied for phone-origin sends. |
| MOB-09 | Explicit import creates a frozen draft; a second user action sends it. Explicit local copy is required for every remote item. Opening, resuming, discovering, querying and previewing never read or overwrite the phone clipboard. |
| MOB-10 | Defaults: manual phone sending, new-peer phone send off/receive on, recent history limit 20. Expose per-device direction/content and history Off/Status/Content, retention and clear controls; no global mobile direction toggles. Desktop global controls remain unchanged. |
| MOB-11 | Text/history bodies stay in process memory; image cache objects are encrypted with a session-only key and cleaned under bounded quotas. History Off disables phone queries and caching. Clearing local history does not recall remote deliveries or clear OS clipboards; authorized retained remote copies may appear again on a later query. Explain this in the clear action. |
| MOB-12 | Show Updating, last checked time per source, no connected computer, connected but not allowed to send to this phone, unavailable devices, incomplete history, expired bodies, permission denial, and unknown delivery honestly. A current retained window never proves that every offline-period copy was recovered. |
| MOB-13 | Use Home (merged history), item detail, Devices and Settings with native navigation, the shared brand, English/Dutch/German/French, accessibility and light/dark layouts. Content never appears in system notifications. |
| MOB-14 | Bound peer counts, message sizes, pagination, body transfers, cache, work queues and foreground resource use. Reuse the authenticated transport and version its peer-list, history-list/get and change messages. Capability negotiation, not OS kind, selects operations. |

## Platform-specific requirements

| Platform | Native responsibility | Release gate |
| --- | --- | --- |
| iOS | SwiftUI with the shared Rust SDK; native system paste control; foreground listener and lifecycle; independent clipboard copy/readback checks. | Real iPhone discovery, Tailscale routing, text/image cross-app paste, resume and bounded history tests in [iOS acceptance](ios.md). |
| Android | Jetpack Compose with the same Rust SDK; explicit foreground clipboard import; bounded ContentResolver reads; restricted image clipboard URI export whose OS-use lifetime is separate from history cache. | Real Android discovery, clipboard/provider security, cross-app text/image paste, rotation/process lifecycle and bounded history tests in [Android acceptance](android.md). |

## Privacy, reliability, and limits

- Connections remain end-to-end between devices on the authenticated Shuttli transport. Each eligible computer discloses a bounded view of peers it authenticated directly; the phone merges views as discovery hints and verifies every endpoint itself. This may be an incomplete view of the tailnet. A permitted source cannot grant access to another source's list or history.
- Enabling or re-enabling sending to a phone also permits that phone to request **all currently retained local-origin history** allowed by the present type/history settings, including copies made before permission was granted or while automatic sending was off. The device-permission UI must state this clearly. Automatic sending controls live publication of new copies; it does not restrict an authorized history request. Current revocation blocks new list/body requests. Re-enabling phone receiving permits the next foreground catch-up; no query writes the phone clipboard. Content already delivered to a phone cannot be recalled.
- The existing desktop session-history limits apply. A desktop restart, history Off, retention eviction, disconnection, or a phone remaining offline longer than retention may leave gaps. No server or durable text-history archive is added.
- The app makes no claim of automatic phone clipboard sync, background reception, complete tailnet discovery, or guaranteed delivery while closed. A requested phone copy is checked through the platform adapter and reported as verified or uncertain according to real evidence.
- Exclude file transfer, standalone LAN discovery, background services, push delivery, share extensions, shortcuts, embedded VPN, phone-only initial discovery, and store publication from this first release.

## History reception and status assessment

Foreground history reception remains the mobile operating model. A computer's
history-change hint prompts a query; metadata is merged by event identity and
only missing eligible bodies are retrieved. This updates app history without
changing the phone clipboard. Current transport rechecks the bounded recent
metadata window rather than requesting a strict revision delta. A fifteen-second
foreground reconciliation provides recovery from missed hints. They supplement the ordinary live publication path on every platform.

The implementation separates history reception from live clipboard delivery:

- Live sending and reception apply to every permitted online peer, including a
  foreground phone. The shared transport contains no OS or device-kind branch.
  A native reception adapter commits verified content to the desktop clipboard
  or the mobile app cache before APPLIED. Only explicit mobile Copy writes its
  OS clipboard. Retained history queries additionally fill missed events and
  merge with live events by the same event identity. A peer explicitly choosing
  pull-only operation remains supported without synthetic live cancellations.
- Shared SDK snapshots expose per-source metadata/body activity, last metadata
  check, incomplete results and the particular body currently being received.
  Native bindings expose these facts independently of connection status and
  cached item availability.
- History errors retain cached content and classify denied access, failed queries
  and stale-cursor reconciliation. A failed request is not a successful empty
  response. Diagnostics contain no clipboard payloads.
- Change hints received during a list/body request are coalesced and reconciled
  after pending work completes. Periodic reconciliation recovers missed hints.
  Partial control-frame reads survive cancellation by timer/command selection;
  foreground requests have bounded timeouts.

Use independent status facts rather than one overloaded synchronization result:

| Subject | Required meaning |
| --- | --- |
| Source query | Waiting, updating metadata, metadata checked, incomplete, unavailable, access denied or locally paused. Record freshness per source; one source's failure does not replace another's result. |
| Item body | Metadata only, receiving, verified content available in the app, or unavailable/failed. Metadata receipt does not prove body reception. Status-only history does not start a body transfer. |
| Phone clipboard action | Not requested, copying, verified copy, failed or unverified. App history reception does not change this fact. |
| Live outgoing transfer | Sending, receiver-applied, failed, genuinely cancelled or unknown, independently for each compatible destination. A pull-only peer never enters this operation merely because sending permission is enabled. |

Native UI and optional notifications must derive these meanings from shared SDK
or application snapshots. They must not reconstruct authority or infer success
from a timer, an authenticated connection or an item count. Backgrounding stops
active history work; a later foreground session reconciles retained history and
does not replay a phone send. Keep cached availability separate from remote
freshness and current permission.

Live APPLIED confirms the receiving adapter committed the content: a desktop
performs OS readback and its existing durable receipt; a mobile app validates and
accepts its bounded cache. Mobile confirmation is session-scoped and does not
claim an OS write or persistence after app restart. Eviction or clearing makes a
later receipt query Unknown. Never infer live success from a history response.

The computer has no history-body acknowledgement proving that the phone
validated and cached its response. Writing bytes to the connection cannot be
presented as confirmed mobile reception. If the computer must display that
confirmation, add a separately negotiated, bounded history-content
acknowledgement after phone validation/cache acceptance. Its meaning is
**available in the phone app**, never OS clipboard Applied; it must not create a
durable offline-delivery ledger or reuse the live-clipboard receipt contract.
The phone can report its own verified body reception using existing local
evidence without this protocol addition.

Acceptance must exercise metadata-before-body, already cached bodies, status-only
history, a hint during an in-flight request, a source denying a body after listing,
one failing source alongside a successful source, background interruption and
mixed live/pull-only destinations. No case may show false cancellation, false
body success, a permanently Sending banner after terminal results, or a silent
phone clipboard write. Verify that a retired v1 peer is listed as needing an update,
concurrent live sends and history requests, notices between READY/APPLIED,
reconnection, duplicates, permission revocation and mixed per-target results.

## Kernel and lower-layer change map

The desktop baseline already has `EventId`, per-device/global policy, mutual TLS, a bidirectional session on the application port, local-copy history, an encrypted temporary image cache, and bounded receipt recovery. Its original network frame was strict v1 (now retired), its history API is local to the daemon, and successful reception means an OS clipboard write. The mobile feature needs the following explicit changes; none is provided by native UI alone. Current code anchors: [model](../../crates/model/src/sync.rs), [core](../../crates/core/src/sync.rs), [application](../../crates/application/src/service.rs), [ports](../../crates/ports/src/sync.rs), [history cache](../../crates/adapters/src/recent.rs), [durable store](../../crates/adapters/src/storage.rs), [network](../../crates/adapters/src/network.rs), [discovery](../../crates/adapters/src/discovery.rs), and [local API](../../crates/api/src/control.rs).

| Layer | Reuse | Required addition or change | Requirement |
| --- | --- | --- | --- |
| `model` | `DeviceId`, `EventId`, content metadata, peer policy, history modes. | Add typed peer hints, per-source history metadata/cursor and source freshness, and negotiated operation capabilities such as `peer_hints`, `history_pull` and `accept_live_offer`. Track listed/cached/local-copy results without inventing a network `Received` receipt. Do not persist or branch on an OS/device-type marker. | MOB-01–03, MOB-06, MOB-08 |
| `core` | Existing publication and write permits, policy revision, no-forwarding rules. | Add a history-export decision using the authenticated requester, current global/per-peer send and type policy, source origin and history mode. Authorize peer-list disclosure separately under the same effective outgoing permission. Preserve desktop clipboard reception; pull-only peers do not enter that path. Explicit phone copy needs a fresh policy-aware local write permit and must not produce an outgoing publication. No copy-time recipient snapshot or offline eligibility permit. | MOB-01–05, MOB-09 |
| `application` and `ports` | Serial core decisions, pluggable network/store/clipboard ports and configuration generation. | Add frozen import draft, SendDraft, CopyToPhone, per-source catch-up and merge use cases. Add typed network events and store queries for event-ID history and revisions. Filter unsolicited publications by negotiated `accept_live_offer` before queueing, without checking whether a peer is a phone. Recheck authority after async yields, especially between history list and body transfer. | MOB-02–09 |
| `recent` history and durable store | RAM-only text, encrypted session image objects, retention quotas, persistent identity/policy/replay/receipts. | Index retained local events by `EventId` rather than exposing local numeric history IDs on the wire. Return metadata pages and exact retained bodies only after current policy checks; advance a bounded source revision on local history changes, clear and eviction. No per-target eligibility metadata, mobile inbox receipt, or new history archive is stored. Keep existing durable receipts for explicit phone-to-desktop sends. | MOB-04–08, MOB-10–12 |
| wire and network adapter | TLS 1.3 identity, one application port, bounded frames, session selection, Poll/Idle loop and payload integrity checks. | Negotiate history operation capabilities before parsing new messages. Add bounded `PEER_LIST`, `HISTORY_LIST`, `HISTORY_GET` and `HISTORY_CHANGED` handling on the existing session. A peer without `accept_live_offer` receives no unsolicited `OFFER`; history GET replies are request/response data, not delivery receipts. Wire v1 is retired: identify such a peer, list it as needing an update and open no session. Reject unsupported history capabilities clearly. | MOB-01–08, MOB-14 |
| discovery adapter | Desktop Tailscale peer enumeration and authenticated Shuttli sessions. | Export only currently reachable, directly authenticated Shuttli peer hints to each recipient currently allowed by global/per-device send and advertising `peer_hints`; cap count/age and reject self, duplicate or non-Tailscale endpoints. Reuse the existing discovery refresh when a newly connected phone needs a fresher roster, subject to rate limits. The phone may connect to a hinted endpoint, but validates that target's TLS identity before storing it or asking for history. A hint never imports another peer's consent. | MOB-01–03 |
| mobile SDK and FFI | Shared Rust source and the existing application/core boundaries. | Compile one mobile SDK instance per app; bind typed, bounded commands and subscriptions through UniFFI. Inject platform clipboard, lifecycle, storage and Tailscale route adapters. Cancel foreground tasks and stale callbacks on background/lock; keep image bytes out of repeated UI JSON/base64 snapshots. | MOB-06–14 |
| native adapters and UI | Shared brand and semantic language catalogs. | iOS uses native paste and clipboard APIs; Android uses focused clipboard import and a restricted image-export provider. Both render merged history and truthful per-source/transfer states through the SDK API only. | MOB-07–13 |

Implementation order: first prove real-device Tailscale routing and compile the shared SDK; then negotiate live plus history extensions on the v3 session (v1 is retired); then authenticated current-policy history queries over existing retained local events; then peer hints and foreground incremental updates; finally complete the native flows and independent device tests. Keep older v3 desktops working at each stage.

Lower-layer gates before UI acceptance: core tests prove no peer-list disclosure or history export to an unknown/disabled requester and grant retained local history after explicit allowance, regardless of copy-time permission or automatic-send state; authorization tests revoke list and body access even between metadata and `GET`; storage tests prove event-ID lookup, retention/clear and restart gaps without durable text; wire tests reject forged peer hints, wrong identities, stale cursors, oversized pages and wire-version confusion; capability tests prove a pull-only peer receives no unsolicited `OFFER` and ordinary desktop peers retain existing delivery; multi-device tests prove every eligible source sends its own roster, the phone merges overlapping hints, one source's revocation does not suppress another, and no hint is relayed as direct knowledge. Core production function, line and region coverage must each remain above 95%.

## Acceptance scenarios and issue ownership

| Scenario | Required observation | Owner |
| --- | --- | --- |
| MOB-T01 | A new phone is discovered by A. With A's outgoing permission off, the phone sees A after authentication but gets no roster or history. Enabling A-to-phone sending immediately provides A's bounded roster and permits current-policy queries; the phone's receive-on default alone never overrides A. | #50, #51, #52 |
| MOB-T02 | A and B make copies while the phone is closed, including before it was authorized or while automatic sending was off. After each source currently allows sending, the phone queries both and shows retained copies in one history; repeated results collapse by event ID and identical separate copies remain separate. Offline recovery uses requested bodies; while online the ordinary live path is also available. | #50, #51, #52 |
| MOB-T03 | During an open session, new retained local copies update the list incrementally for an allowed phone; rapid hints coalesce, reconnect reconciles missed changes, and background entry stops traffic. | #50, #51, #52 |
| MOB-T04 | Current permission denial, revocation, history-Off, eviction, and offline-source cases never expose bodies while denied or claim a complete history. Granting permission can reveal earlier retained copies, as stated in device settings. | #50, #51, #52 |
| MOB-T05 | Opening, listing, caching, and previewing do not change the phone OS clipboard or send its contents; explicit Copy and explicit Paste then Send work in real third-party apps. No global mobile direction switch is exposed. | #51, #52 |
| MOB-T06 | Text/image limits, old wire versions, lost receipts, duplicate events, three-node no-forwarding, cache clear, restart, and resource measurements produce truthful bounded results. | #50, #51, #52 |
| MOB-T07 | A and B both have permitted direct phone sessions and each sends its own roster. Overlapping hints for C collapse by public-key identity, with both hint sources and expiry retained. Revoking A stops A's updates without stopping B's; C is shown as trusted and queried only after its own direct authentication and C-to-phone permission. Hint-only peers are never re-advertised. | #50, #51, #52 |
| MOB-T08 | A peer advertising `peer_hints` and `history_pull` but not `accept_live_offer` gets rosters and queried history, no unsolicited clipboard body. An online mobile peer accepts the same live offers into its app cache; a v1-only peer is listed as needing an update and exchanges nothing. Session initiator and OS kind never change these rules. | #50, #51, #52 |

Issue [#50](https://github.com/KatInBroek/shuttli/issues/50) owns shared core/SDK/protocol and desktop changes. [#51](https://github.com/KatInBroek/shuttli/issues/51) and [#52](https://github.com/KatInBroek/shuttli/issues/52) own independent native apps and real-device acceptance. Simulator or core-only results do not complete a platform issue. Keep machine-specific test evidence outside the repository.

## Native UI implementation

The native applications use three tabs: Home (merged history), Devices and
Settings. Text/image previews and Copy are available on history cards; long text
expands and images open a larger preview. A fixed send panel reads the clipboard
only through Paste, freezes the imported snapshot, lists eligible destinations
without changing permissions, and requires a separate Send. Per-destination
results remain on the resulting local history card. Reusing local history is
retained as an explicit action.

Device details separate receiving, sending and content types. Enabling sending
requires comparison of the authenticated fingerprint. Content preferences apply
to new outgoing sends and history-body retrieval; metadata and already cached
copies remain visible. Settings expose this distinction, local identity,
retention, clear confirmation, system/English/Dutch/German/French language and
the actual application version. Manual refresh coalesces with active history
work without restarting sessions or replaying outgoing sends.

Android unit and emulator tests produce JaCoCo reports for all app-owned Kotlin.
The shared mobile SDK and native Rust boundary produce LLVM coverage alongside
the existing core >95% gate. Coverage reports distinguish history model, peer
policy, transport, encrypted cache and native boundary rather than presenting
core coverage as whole-app coverage. A simulator build does not substitute for
real-device clipboard acceptance on iOS.
