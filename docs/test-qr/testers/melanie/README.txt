PET - SIMULATED TEST QR CODES FOR MELANIE
=========================================

SIMULATED LABELS - NOT REAL NURSERY LABELS. For Melanie's App v1 test plan only.
Species on every label: Northern red oak.
Format: PET1|id=<ID>|species=<species>|test=1 (docs/test-qr/README.txt, v1.1).

CONTENTS
  set_source.json   what each code holds and what the app should do with it
  PET_Test_QR_Manifest_Melanie.json   every code's exact text and expected result
  png/              labelled cards, for showing on a screen (teal frame: accepted;
                    orange frame: refused, or no code)
  png_bare/         the codes alone, for the unit test

THE CODES
  SAR-TEST-MEL-0001    Collection batch 1 - Northern red oak
                       expected: accepted as SAR-TEST-MEL-0001
  SAR-TEST-MEL-0002    Collection batch 2 - Northern red oak
                       expected: accepted as SAR-TEST-MEL-0002
  SAR-TEST-MEL-0003    Collection batch 3 - Northern red oak
                       expected: accepted as SAR-TEST-MEL-0003
  SAR-TEST-MEL-0004    Collection batch 4 - Northern red oak
                       expected: accepted as SAR-TEST-MEL-0004
  SAR-TEST-MEL-0005    Collection batch 5 - Northern red oak
                       expected: accepted as SAR-TEST-MEL-0005
  SAR-TEST-MEL-0006    Combined batch (from 1 and 2) - Northern red oak
                       expected: accepted as SAR-TEST-MEL-0006
  SAR-TEST-MEL-0007    Combined batch (from 3 and 4) - Northern red oak
                       expected: accepted as SAR-TEST-MEL-0007
  SAR-TEST-MEL-0008    Cleaned batch (from 5) - damaged label, type the ID
                       expected: no code can be read: type the ID SAR-TEST-MEL-0008
  SAR-TEST-MEL-0010    Combined at Stored (from 6, 7 and 8) - Northern red oak
                       expected: accepted as SAR-TEST-MEL-0010
  SAR-TEST-MEL-0011    Spare - Northern red oak
                       expected: accepted as SAR-TEST-MEL-0011
  SAR-TEST-MEL-0012    Spare - Northern red oak
                       expected: accepted as SAR-TEST-MEL-0012
  MEL-E1               Two codes in one photo
                       expected: refused: several codes in one photo
  MEL-E2               Not a PET label
                       expected: refused (not_pet_label)
  MEL-E3               Invalid batch ID
                       expected: refused (invalid_id)
  MEL-E4               Unsupported label version
                       expected: refused (unsupported_version)

Regenerate (offline, from the repo root):
  java -cp <core-3.5.4.jar from the Gradle cache> docs\test-qr\testers\generator\MakeTesterQr.java docs\test-qr\testers\melanie
Then run the plugin's unit tests: TesterQrSetsTest checks every image.
