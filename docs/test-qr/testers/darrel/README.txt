PET - SIMULATED TEST QR CODES FOR DARREL
========================================

SIMULATED LABELS - NOT REAL NURSERY LABELS. For Darrel's App v1 test plan only.
Species on every label: Black cherry.
Format: PET1|id=<ID>|species=<species>|test=1 (docs/test-qr/README.txt, v1.1).

CONTENTS
  set_source.json   what each code holds and what the app should do with it
  PET_Test_QR_Manifest_Darrel.json   every code's exact text and expected result
  png/              labelled cards, for showing on a screen (teal frame: accepted;
                    orange frame: refused, or no code)
  png_bare/         the codes alone, for the unit test

THE CODES
  SAR-TEST-DAR-0001    Collection batch 1 (BlueStacks) - damaged label, type the ID
                       expected: no code can be read: type the ID SAR-TEST-DAR-0001
  SAR-TEST-DAR-0002    Collection batch 2 - Black cherry
                       expected: accepted as SAR-TEST-DAR-0002
  SAR-TEST-DAR-0003    Collection batch 3 - Black cherry
                       expected: accepted as SAR-TEST-DAR-0003
  SAR-TEST-DAR-0004    Collection batch 4 - Black cherry
                       expected: accepted as SAR-TEST-DAR-0004
  SAR-TEST-DAR-0005    Combined batch (from 2 and 3) - Black cherry
                       expected: accepted as SAR-TEST-DAR-0005
  SAR-TEST-DAR-0006    Cleaned batch (from 4) - Black cherry
                       expected: accepted as SAR-TEST-DAR-0006
  SAR-TEST-DAR-0007    Combined at Stored (from 6 alone) - Black cherry
                       expected: accepted as SAR-TEST-DAR-0007
  SAR-TEST-DAR-0008    Spare - Black cherry
                       expected: accepted as SAR-TEST-DAR-0008
  SAR-TEST-DAR-0009    Spare - Black cherry
                       expected: accepted as SAR-TEST-DAR-0009
  DAR-E1               Two codes in one photo
                       expected: refused: several codes in one photo
  DAR-E2               Not a PET label
                       expected: refused (not_pet_label)
  DAR-E3               Invalid batch ID
                       expected: refused (invalid_id)
  DAR-E4               Unsupported label version
                       expected: refused (unsupported_version)

Regenerate (offline, from the repo root):
  java -cp <core-3.5.4.jar from the Gradle cache> docs\test-qr\testers\generator\MakeTesterQr.java docs\test-qr\testers\darrel
Then run the plugin's unit tests: TesterQrSetsTest checks every image.
