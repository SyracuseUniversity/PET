PET - SIMULATED TEST QR CODES, VERSION 1.1
==========================================

SIMULATED LABELS - NOT REAL NURSERY LABELS.
The department's weatherproof labels, and what they contain, are still being
decided. These codes let App v1 be built and tested in the meantime.

WHAT CHANGED FROM VERSION 1
  - Scenario corrected. v1 combined batch 0005 at Stored without cleaning it,
    which breaks the scope's rule that nothing is Stored before it is Cleaned.
    Now 0005 is cleaned into a new label, SAR-TEST-0013, and 0004 and 0013 are
    combined at Stored into 0006.
  - New label SAR-TEST-0013. Labels 0001-0008 and E1-E7 contain exactly what
    they did; only the captions for 0005 and 0006 changed.
  - The format's rules are spelled out in full (incl. ASK-1), every refusal
    has a reason code, and the manifest adds 26 text-only rule cases.

CONTENTS
  PET_Test_QR_Codes_v1.1.pdf      Printable sheet (7 pages).
  png/                            Labelled images, for showing on a monitor.
  png_bare/                       Code-only images, for automated decode tests.
  PET_Test_QR_Manifest_v1.1.json  Every code's exact text, expected result and
                                  reason code, plus 26 text-only rule cases.

  png_bare/ and the manifest are for developers (the app's automated tests).
  Release folders for teammates hold only this README, the PDF and png/.

THE FORMAT (PROVISIONAL)
  PET1|id=SAR-TEST-0001|species=Red pine|test=1

  PET1|      Required start (format PET, version 1).
  key=value  Fields separated by | . Keys lower case. Unknown keys ignored.
  id         Required; the only field the app trusts.
  species    Optional convenience copy: recorded, never trusted.
  test       1 = simulated (show as TEST LABEL); absent or 0 = real;
             any other value is refused.

  Reading the id:
  - Trim the space character only. Tabs, non-breaking spaces and line breaks
    stay in, so the id is refused.
  - Upper-case ASCII a-z only. Any other non-ASCII character makes the id
    invalid, so two different labels can never become one id.
  - The whole result must match ^[A-Z0-9][A-Z0-9-]{2,38}[A-Z0-9]$
    (A-Z, 0-9, '-'; letter or digit at each end; 4-40 characters).

  Refused as malformed: a field with no '=', an empty field (including a
  trailing '|'), an empty key, or a key given twice. A value is split at its
  first '=', so a value may contain '='. Keys must match exactly ('ID=' is
  not 'id=').

  'PET' plus digits other than 1 (PET9, PET10): unsupported_version.
  Anything else not starting 'PET1|': not_pet_label.

  Reason codes: not_pet_label, unsupported_version, malformed, missing_id,
  invalid_id, invalid_test_value.

  Provisional because the real labels' content is an open nursery question
  (scope Q3). Keep the app's label reader in one place so a different format
  can replace this one.

THE SCENARIO
  1. Collecting: scan SAR-TEST-0001, 0002, 0003.
  2. Cleaning: merge 0001-0003 into SAR-TEST-0004 (new label). Parents close.
  3. Collecting: scan SAR-TEST-0005.
  4. Cleaning: clean 0005 into SAR-TEST-0013 (new label). 0005 closes.
  5. Stored: storage event on 0004; combine 0004 and 0013 into SAR-TEST-0006.
  6. Planting: planting event on 0006 (or 0004 if Combine-at-Stored is
     dropped). The batch closes.
  Must be refused: merging 0001 again; the same parent twice in one merge;
  Stored before Cleaning (e.g. 0007); combining 0005 at Stored before it is
  cleaned.

THE CODES
  SAR-TEST-0001..0003  Collection batches, merged into 0004 at Cleaning
  SAR-TEST-0004        Combined batch (new label at Cleaning)
  SAR-TEST-0005        Collection batch, cleaned into 0013
  SAR-TEST-0013        Cleaned batch (new label at Cleaning, from 0005)
  SAR-TEST-0006        Combined batch (new label at Stored, from 0004 + 0013)
  SAR-TEST-0007..0008  Spares (White spruce)
  E1, E2               Edge cases that must be ACCEPTED
  E3-E6                Edge cases that must be REFUSED
  E7_two_codes         Two codes in one photo: must be REFUSED

VERIFIED BEFORE RELEASE
  Every image and every PDF page decoded back to its exact text with two
  independent decoders, including shrunken and blurred copies. Every expected
  result, and all 26 rule cases, were checked against a reference reader
  implementing the rules above.
