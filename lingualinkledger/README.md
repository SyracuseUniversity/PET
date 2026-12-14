Lingua Link Ledger (PET plugin, with its gateway client)

This README is for working on the code: what the plugin does, how it talks
to a PET gateway, the ports it uses, and how to build it.


_________________________________________________________________
PURPOSE AND CAPABILITIES

An ATAK plugin for PET (Provable Evidence Tracing, Dynamic Sustainability
Lab, Syracuse University). It records seed-batch evidence on the phone, at
four stages: Collecting, Cleaning, Stored and Planting. Each event starts
with a photo of the batch's QR label, from which the plugin reads the
batch ID (ZXing core), or the ID typed as printed on the label. It builds
a package of the photos and a metadata.json (stage, batch, the phone's
position by fixed rules, UTC time) and keeps its SHA-256. Cleaning, and
Combine batches at Stored, merge several batches into a new one as one
event; a stage table decides what each batch may take next. Saved batches
and Look up batch show what the phone holds. Beside the capture flow are
four tools: Create/Edit Data Package, Create Evidence Trace, Add Stage
Event and Send Data Package (ATAK's own sending).

Once a gateway is set up (see THE GATEWAY CLIENT), each stage recorded
after that is also sent to it as soon as it is saved: only its package's
SHA-256, never the photos or the position. The gateway writes it to the
PET_Contract smart contract. Every record also stays on the phone, in
atak/tools/lingualinkledger.

_________________________________________________________________
STATUS

A debug-signed test build (version 1.0), with simulated test labels; not
for real nursery records. With no gateway set up it sends nothing, and
every record stays on the phone.

_________________________________________________________________
POINT OF CONTACTS

None in this file. Questions and problems go to the repository's issue
tracker.

_________________________________________________________________
THE GATEWAY CLIENT

  Settings (the Settings button in the title bar) show three values:
    - the gateway's address: https:// and a host, with a port if needed,
      and nothing else. Any other form, or a retired host, is refused.
    - the gateway's certificate authority (one PEM certificate, a CA).
    The address and the CA come from the host's ATAK connection package:
    its .pref sets pet_gateway_address and pet_gateway_ca in ATAK's
    default preferences, read on every call, so no restart is needed.
    - this phone's key (pet_gateway_key: 16 to 128 letters and digits).
    It is never in a connection package. Settings takes it from a photo of
    the QR code the host's PC shows for this phone (tools\ShowPhoneKeyQr.java,
    through tools\show_phone_key_qr.py), or typed. It is kept in ATAK's
    private preferences, never shown, and the photo of the code is deleted
    at once.
  Empty by default: then nothing is sent and the records stay on the phone.

  HTTPS trusts only that CA: not Android's own CAs, nor any a user has
  added; the host name is still checked against the certificate. Writes
  carry the phone's key in the X-PET-Key header. The calls:
    GET  /health         Status's check: reachable or not, the chain's ID,
                         its current run and how many records it holds
    POST /create-record  each stage, once, straight after it is saved:
                         {"fileHash": "0x" and the package's SHA-256}
    GET  /get-record     before any second send of a record, since the
                         contract takes the same fingerprint twice
  Timeouts: 10 s to connect, 10 s to write, 30 s to read. The requests go
  through ATAK's own OkHttp, which is not packaged in the APK.

  Only events saved since this phone's gateway address was set are sent;
  another address starts the count again. The tools' records are never
  sent. sends.json, beside ledger.json, keeps each event's last outcome:
  sent (the record's number, the transaction, the chain's run, the host,
  the time), not sent (why), or unknown (no clear answer, an HTTP 500
  included), which is looked for on the chain before it is sent again.
  Status shows the gateway's host and the last check, never the key, and
  its Send unsent sends the rest in the order saved, checking the chain
  first, and stops at the first that is not sent. If the gateway reports a
  new run of its chain (a restarted local chain is empty), the records sent
  before are marked as needing to be sent again. Saved batches shows each
  event's state.

_________________________________________________________________
PORTS REQUIRED

  - Outbound HTTPS (TCP) to the gateway's address in Settings, and nothing
    else. PET's hosts serve the gateway on port 5443. A phone on a USB
    cable reaches a host's gateway with adb reverse tcp:5443 tcp:5443, as
    https://127.0.0.1:5443.
  - The plugin listens on no port.
  - Send Data Package hands a file to ATAK's own Send, which uses ATAK's
    connection to TAK Server (on PET's hosts, ports 8089 and 8443): that
    connection is ATAK's, not the plugin's.

_________________________________________________________________
EQUIPMENT REQUIRED

An Android phone with a camera and GPS, running the SDK build of ATAK-CIV
5.8 from the tak.gov developer kit (ATAK-CIV 5.8.0.6 needs Android 8.0 or
newer; the plugin's own minimum is API 21). The Play Store ATAK does not
load self-signed plugins. For sending: a PET gateway, its connection
package and this phone's key.

_________________________________________________________________
EQUIPMENT SUPPORTED

Tested on a Samsung Galaxy S21+ (Android 15, ATAK-CIV 5.8.0.5) and in
BlueStacks 5 (Android 11, and Android 9 64-bit, ATAK-CIV 5.8.0.6), in
landscape. Not yet tested on a 4 GB phone such as the Galaxy A15.

_________________________________________________________________
COMPILATION

  - The ATAK-CIV 5.8 SDK unpacked, and this folder exactly two levels
    below its root (<SDK>\<any folder>\lingualinkledger): app\build.gradle
    finds the build tool at ..\..\atak-gradle-takdev.jar.
  - JDK 21: set JAVA_HOME to it in the build shell. If gradle.properties
    names a JDK (org.gradle.java.home), point it at yours or remove it.
  - local.properties (not in git): sdk.dir=<the Android SDK>.

      gradlew.bat assembleCivDebug        the plugin APK, in
                                          app\build\outputs\apk\civ\debug\
      gradlew.bat testCivDebugUnitTest    the unit tests (JUnit, on the PC)

  Every build first runs checkForbiddenHosts, which fails if any source
  names a retired gateway host. Before every install:

      python -I tools\preinstall_scan.py <apk>     retired hosts, inside
                                                   the unpacked APK
      python -I tools\api_level_check.py <apk>     no Android API newer
                                                   than the APK's minSdk

  tools\show_phone_key_qr.py <phone> shows that phone's gateway key as a
  QR code on the PC's screen only (read from the host's secrets file,
  never printed or saved). tools\make_release.py makes the earlier App v1
  release folders and refuses any branch but master, so it does not
  release this build. Each tool has a --self-test.

_________________________________________________________________
DEVELOPER NOTES

  Code: app\src\main\java\com\atakmap\android\lingualinkledger\plugin\
    LinguaLinkLedger   the plugin and its main screen
    RecordStage        the four stage buttons and the merges
    StageRules         the stage table (the scope's assumptions, in one
                       place for the nursery walkthrough)
    Ledger, LedgerStore, LedgerRebuild, EventPackage, AtomicFile
                       the records: ledger.json saved whole by rename;
                       each package self-describing, so a damaged ledger
                       is rebuilt from the packages
    LabelReader        the PET1 label format (provisional)
    PositionPolicy, AtakPosition
                       the GPS rules; never 0,0 or the map's centre
    ToolRecords, ToolFlows
                       the tools' records and screens
    BatchView, SavedBatches, LookUpBatch
                       what the phone holds
    GatewaySettings, GatewayPrefs, GatewaySettingsDialog, GatewayKeyQr,
    GatewayTls         the gateway's settings, the key and HTTPS
    GatewayStatus, GatewayHealth
                       Status and its health check
    Sender, SendFlow, SendLog, SendStore, SendOutcome, SendText,
    RecordAnswer, GatewayLink
                       the sending, its log and what the app says
    BlockchainService  the HTTPS requests to the gateway
  Plain-Java classes are tested on the PC (app\src\test); Android and ATAK
  code is checked on the phone. Dialogs are AlertDialogs against ATAK's
  activity with scrolling content (PetDialogs), and pickers are ATAK's
  PluginSpinner; a plugin-context Spinner crashed ATAK. The test labels
  are in docs\test-qr\, one level above this folder.
