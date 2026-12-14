PET - SIMULATED TEST QR CODES FOR DOMINICK
==========================================

SIMULATED LABELS - NOT REAL NURSERY LABELS. For Dominick's App v1 test plan only.
Species on every label: Eastern white pine.
Format: PET1|id=<ID>|species=<species>|test=1 (docs/test-qr/README.txt, v1.1).

CONTENTS
  set_source.json   what each code holds and what the app should do with it
  PET_Test_QR_Manifest_Dominick.json   every code's exact text and expected result
  png/              labelled cards, for showing on a screen (teal frame: accepted;
                    orange frame: refused, or no code)
  png_bare/         the codes alone, for the unit test

THE CODES
  SAR-TEST-DOM-0001    Collection batch 1 - Eastern white pine
                       expected: accepted as SAR-TEST-DOM-0001
  SAR-TEST-DOM-0002    Collection batch 2 - Eastern white pine
                       expected: accepted as SAR-TEST-DOM-0002
  SAR-TEST-DOM-0003    Collection batch 3 - Eastern white pine
                       expected: accepted as SAR-TEST-DOM-0003
  SAR-TEST-DOM-0004    Collection batch 4 - Eastern white pine
                       expected: accepted as SAR-TEST-DOM-0004
  SAR-TEST-DOM-0005    Collection batch 5 - Eastern white pine
                       expected: accepted as SAR-TEST-DOM-0005
  SAR-TEST-DOM-0006    Combined batch (from 1 to 4) - Eastern white pine
                       expected: accepted as SAR-TEST-DOM-0006
  SAR-TEST-DOM-0007    Cleaned batch (from 5) - Eastern white pine
                       expected: accepted as SAR-TEST-DOM-0007
  SAR-TEST-DOM-0008    Combined at Stored (from 6 and 7) - Eastern white pine
                       expected: accepted as SAR-TEST-DOM-0008
  SAR-TEST-DOM-0009    Spare - Eastern white pine
                       expected: accepted as SAR-TEST-DOM-0009
  SAR-TEST-DOM-0010    Spare - Eastern white pine
                       expected: accepted as SAR-TEST-DOM-0010
  SAR-TEST-DOM-0011    Extra collection batch - damaged label, type the ID
                       expected: no code can be read: type the ID SAR-TEST-DOM-0011
  DOM-E1               Two codes in one photo
                       expected: refused: several codes in one photo
  DOM-E2               Not a PET label
                       expected: refused (not_pet_label)
  DOM-E3               Invalid batch ID
                       expected: refused (invalid_id)
  DOM-E4               Unsupported label version
                       expected: refused (unsupported_version)

Regenerate (offline, from the repo root):
  java -cp <core-3.5.4.jar from the Gradle cache> docs\test-qr\testers\generator\MakeTesterQr.java docs\test-qr\testers\dominick
Then run the plugin's unit tests: TesterQrSetsTest checks every image.
