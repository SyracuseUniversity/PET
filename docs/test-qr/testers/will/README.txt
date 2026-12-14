PET - SIMULATED TEST QR CODES FOR WILL
======================================

SIMULATED LABELS - NOT REAL NURSERY LABELS. For Will's App v1 test plan only.
Species on every label: Sugar maple.
Format: PET1|id=<ID>|species=<species>|test=1 (docs/test-qr/README.txt, v1.1).

CONTENTS
  set_source.json   what each code holds and what the app should do with it
  PET_Test_QR_Manifest_Will.json   every code's exact text and expected result
  png/              labelled cards, for showing on a screen (teal frame: accepted;
                    orange frame: refused, or no code)
  png_bare/         the codes alone, for the unit test

THE CODES
  SAR-TEST-WIL-0001    Collection batch 1 - Sugar maple
                       expected: accepted as SAR-TEST-WIL-0001
  SAR-TEST-WIL-0002    Collection batch 2 - Sugar maple
                       expected: accepted as SAR-TEST-WIL-0002
  SAR-TEST-WIL-0003    Collection batch 3 - damaged label, type the ID
                       expected: no code can be read: type the ID SAR-TEST-WIL-0003
  SAR-TEST-WIL-0004    Cleaned batch (from 1) - Sugar maple
                       expected: accepted as SAR-TEST-WIL-0004
  SAR-TEST-WIL-0005    Combined batch (from 2 and 3) - species with "=": Sugar maple=Acer saccharum
                       expected: accepted as SAR-TEST-WIL-0005
  SAR-TEST-WIL-0006    Combined at Stored (from 4 and 5) - Sugar maple
                       expected: accepted as SAR-TEST-WIL-0006
  SAR-TEST-WIL-0007    Spare - Sugar maple
                       expected: accepted as SAR-TEST-WIL-0007
  SAR-TEST-WIL-0008    Spare - Sugar maple
                       expected: accepted as SAR-TEST-WIL-0008
  WIL-E1               Three codes in one photo
                       expected: refused: several codes in one photo
  WIL-E2               Not a PET label
                       expected: refused (not_pet_label)
  WIL-E3               Invalid batch ID
                       expected: refused (invalid_id)
  WIL-E4               Unsupported label version
                       expected: refused (unsupported_version)
  WIL-E5               Badly formed label
                       expected: refused (malformed)
  WIL-E6               No batch ID
                       expected: refused (missing_id)
  WIL-E7               Invalid test marker
                       expected: refused (invalid_test_value)

Regenerate (offline, from the repo root):
  java -cp <core-3.5.4.jar from the Gradle cache> docs\test-qr\testers\generator\MakeTesterQr.java docs\test-qr\testers\will
Then run the plugin's unit tests: TesterQrSetsTest checks every image.
