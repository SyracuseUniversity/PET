# PET — Provable Evidence Tracing

PET is an ATAK-CIV plugin with a blockchain backend for recording supply-chain events as tamper-evident evidence. A field user records each stage of a batch on an Android device running ATAK. PET packages the stage's photo and details, fingerprints the package with SHA-256, and sends the fingerprint to the PET gateway, which writes it to a smart contract. Anyone can later check that a package has not changed since it was recorded.

PET is developed by the Dynamic Sustainability Lab (DSL) at Syracuse University as part of the USDA AMP Blockchain project. Its current pilot follows batches of tree seed through a nursery's stages: Collecting, Cleaning, Stored and Planting.

> **Status: research prototype (branch `PET-Update`, December 2026).** The plugin and the backend are connected: each saved stage's fingerprint goes over HTTPS to the gateway and is recorded on-chain. The backend uses a local Hardhat chain by default, and the Ethereum Sepolia testnet as an option. All labels and records are simulated test data. See [Known limitations](#known-limitations).

## How it works

```mermaid
flowchart LR
    subgraph Device["Android device (ATAK-CIV 5.8)"]
        A["PET plugin"] -->|"photo and stage details"| B[("Evidence package .zip")]
        B -->|"SHA-256"| C["Fingerprint, kept with the record"]
    end
    subgraph Host["Host (Linux containers)"]
        T["TAK Server 5.8"]
        subgraph Ledger["Ledger"]
            G["PET gateway (Flask, HTTPS)"] -->|"signs a transaction"| K["PET_Contract (Hardhat or Sepolia)"]
            D["Read-only dashboard"] --> G
        end
    end
    B -->|"ATAK's own Send"| T
    C -->|"POST /create-record with the phone's key"| G
```

| Step | Component | Status |
|---|---|---|
| Read the batch's QR label from a photo, or type its ID | Plugin | Working |
| Record a stage as an evidence package with its metadata | Plugin | Working |
| Fingerprint the package with SHA-256 and send it to the gateway | Plugin → Gateway | Working |
| Record the fingerprint on-chain and return a record ID | Gateway + contract | Working |
| Send the package itself to TAK Server | ATAK | Working (ATAK's own Send) |
| List the records on a read-only dashboard | Gateway | Working |
| Role-based verifications and chain-of-custody history | Gateway + contract | Working when called directly with a role the contract accepts; not from the plugin |

## Repository layout

```
PET/
├── lingualinkledger/   The ATAK-CIV plugin (Android, Java, Gradle): source, unit tests,
│                       build files and PC tools; README.md inside
├── witec-demo-main/    The smart contract, as a Hardhat project (contracts/, scripts/,
│                       test/), and the gateway (gateway/: the Flask server, its Sepolia
│                       support and the read-only dashboard with its vendored libraries)
├── deploy/             The servers in Linux containers, and the scripts around them:
│   ├── tak/            TAK Server and its PostgreSQL database
│   ├── ledger/         the chain, the gateway and the dashboard; the Sepolia
│   │                   deployment record; a test against a mock Sepolia
│   ├── scripts/        up, check, down and reset for TAK; ledger.sh for the ledger
│   ├── hosts/          one settings file per host, the secrets' names, and the
│   │                   scripts that prepare Ubuntu in WSL 2 (pc-wsl/)
│   ├── ca/             the scripts for a demo certificate authority, and for the
│   │                   certificates, connection packages and key sets it issues;
│   │                   the certificates, keys and key sets they make stay
│   │                   outside the repository
│   ├── maps/           ATAK map sources (USGS, NYS orthoimagery) and an
│   │                   offline map builder
│   ├── mackit/         the Mac kit's scripts, tests and guide
│   └── winkit/         the Windows kit's scripts, tests and guide
├── docs/test-qr/       Simulated QR test labels and their manifests: a v1.1 set, a team
│                       set, four per-tester sets, and the generator that makes them
├── indexer/            The code index for the project's chatbot: lists, summarizes
│                       and embeds the tracked files (see Code index for the chatbot)
├── chatbot/data/       The index itself (manifest.json, cards.jsonl), committed by
│                       the workflow below
├── .github/workflows/  update-code-index.yml, which runs the indexer on each push
│                       to main
├── .gitattributes, .gitignore, .dockerignore
├── README.md           This file
├── LICENSE             The license status: none chosen yet
├── CONTRIBUTING.md     How to contribute
└── SECURITY.md         Security model and known issues
```

## Getting started

**Plugin** (`lingualinkledger/`): requires the ATAK-CIV 5.8 SDK (from tak.gov), JDK 21, and an Android device or emulator with ATAK-CIV 5.8. The build loads the SDK's `atak-gradle-takdev.jar` from two folders up, so `lingualinkledger` must sit exactly two levels below the SDK's root. Point `JAVA_HOME` at a JDK 21, then run `gradlew assembleCivDebug testCivDebugUnitTest`. The plugin's README describes its gateway settings and the ports it uses.

**Servers** (`deploy/`, `witec-demo-main/`): run in Linux containers under Docker Engine (on Windows inside WSL 2, on a Mac inside Colima). Each host has a settings file in `deploy/hosts/`, and its secrets stay outside the repository (`deploy/hosts/secrets.env.example` lists their names; the scripts in `deploy/ca/` make them). `deploy/scripts/ledger.sh <host> build|up|check|down` runs the chain, the gateway and the dashboard, and `ledger.sh <host> switch hardhat|sepolia` moves a host between the local chain and Sepolia without changing anything on the phone. `deploy/scripts/up.sh <host>` builds and starts TAK Server 5.8-RELEASE-92 from tak.gov's signed core and database packages, which you download yourself. Both builds also read pinned downloads from folders named in the host's settings file (`deploy/hosts/`), which are not in this repository. The Mac and Windows kits' scripts are here; the downloads a kit is assembled from are not.

## Tech stack

| Component | Technologies |
|---|---|
| Plugin | Java, Android (min SDK 21, target SDK 34), ATAK-CIV 5.8 plugin API, Gradle 8.14.3, ZXing 3.5.4 |
| Smart contract | Solidity 0.8.28, Hardhat 2.29.1 (Node.js 24 in the chain image); a local Hardhat chain, or Ethereum Sepolia |
| Gateway and dashboard | Python 3.14, Flask, gunicorn, web3.py; HTTPS with a demo certificate authority |
| Servers | Docker Engine; TAK Server 5.8 with PostgreSQL 18 and PostGIS 3.6 |

## Component names

This repository combines two earlier repositories. Each keeps its original name as its folder, and the code still uses those names:

| Folder | Component | Where the name appears in the code |
|---|---|---|
| `lingualinkledger/` | PET plugin (app name **Lingua Link Ledger**) | Java package `com.atakmap.android.lingualinkledger`, on-device folder `atak/tools/lingualinkledger/` |
| `witec-demo-main/` | PET blockchain backend | the npm package's name; the contract, once `TimberDemo`, is now `PET_Contract` |

## Code index for the chatbot

The project's RAG chatbot answers questions about this code from an index kept in `chatbot/data/`. The chatbot itself is not in this repository. On every push to `main`, the workflow in `.github/workflows/update-code-index.yml`:

1. lists the files git tracks (`indexer/build_manifest.py`), leaving out the types that `indexer/config.json` excludes, such as images, archives, keys and vendored libraries;
2. sends each new or changed file to OpenAI for a short summary (`indexer/summarize_manifest.py`);
3. embeds those summaries with OpenAI (`indexer/embed_sync.py`);
4. commits `manifest.json` and `cards.jsonl` back to `main`.

The workflow needs the repository secret `OPENAI_API_KEY`. Anything merged into `main` is therefore sent to OpenAI as well as published here. Pushes to other branches are not indexed.

## Known limitations

PET is a prototype for demonstrations with simulated data. The most important limitations:

- **Demonstration security only.** The gateway uses HTTPS with a demo certificate authority, and every write needs the phone's own key; reads, including the dashboard, need none.
- **A single wallet signs every transaction.** On-chain, the creator and verifier addresses are the gateway's, not the field user's.
- **No access control in the contract.** Any caller can deactivate a record or add a role.
- **The local chain lives in memory.** Restarting the Hardhat chain empties it; the plugin then marks its records as needing to be sent again.
- **Not included:** TAK Server, the ATAK-CIV SDK and ATAK itself, which come from tak.gov under their own terms, and the files the kits are assembled from.

## License

No open-source license has been chosen yet. Until one is, all rights are reserved. See [`LICENSE`](LICENSE).

## Acknowledgments

- The plugin is built on the ATAK-CIV plugin template from the [TAK Product Center](https://github.com/TAK-Product-Center/atak-civ).
- This work by the Dynamic Sustainability Lab at Syracuse University is supported by the U.S. Department of Agriculture (USDA) through the Advancing Markets for Producers (AMP) program. The findings, conclusions and opinions expressed are those of the authors and do not necessarily reflect the views of the USDA.
