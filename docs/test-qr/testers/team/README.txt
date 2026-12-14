PET - SIMULATED TEST QR CODES FOR TEAM
======================================

SIMULATED LABELS - NOT REAL NURSERY LABELS. For Team's App v1 test plan only.
Species on every label: Red pine.
Format: PET1|id=<ID>|species=<species>|test=1 (docs/test-qr/README.txt, v1.1).

CONTENTS
  set_source.json   what each code holds and what the app should do with it
  PET_Test_QR_Manifest_Team.json   every code's exact text and expected result
  png/              labelled cards, for showing on a screen (teal frame: accepted;
                    orange frame: refused, or no code)
  png_bare/         the codes alone, for the unit test

THE CODES
  SAR-TEST-TEAM-0001   Run 01 - label A
                       expected: accepted as SAR-TEST-TEAM-0001
  SAR-TEST-TEAM-0002   Run 01 - label B
                       expected: accepted as SAR-TEST-TEAM-0002
  SAR-TEST-TEAM-0003   Run 01 - label C
                       expected: accepted as SAR-TEST-TEAM-0003
  SAR-TEST-TEAM-0004   Run 02 - label A
                       expected: accepted as SAR-TEST-TEAM-0004
  SAR-TEST-TEAM-0005   Run 02 - label B
                       expected: accepted as SAR-TEST-TEAM-0005
  SAR-TEST-TEAM-0006   Run 02 - label C
                       expected: accepted as SAR-TEST-TEAM-0006
  SAR-TEST-TEAM-0007   Run 03 - label A
                       expected: accepted as SAR-TEST-TEAM-0007
  SAR-TEST-TEAM-0008   Run 03 - label B
                       expected: accepted as SAR-TEST-TEAM-0008
  SAR-TEST-TEAM-0009   Run 03 - label C
                       expected: accepted as SAR-TEST-TEAM-0009
  SAR-TEST-TEAM-0010   Run 04 - label A
                       expected: accepted as SAR-TEST-TEAM-0010
  SAR-TEST-TEAM-0011   Run 04 - label B
                       expected: accepted as SAR-TEST-TEAM-0011
  SAR-TEST-TEAM-0012   Run 04 - label C
                       expected: accepted as SAR-TEST-TEAM-0012
  SAR-TEST-TEAM-0013   Run 05 - label A
                       expected: accepted as SAR-TEST-TEAM-0013
  SAR-TEST-TEAM-0014   Run 05 - label B
                       expected: accepted as SAR-TEST-TEAM-0014
  SAR-TEST-TEAM-0015   Run 05 - label C
                       expected: accepted as SAR-TEST-TEAM-0015
  SAR-TEST-TEAM-0016   Run 06 - label A
                       expected: accepted as SAR-TEST-TEAM-0016
  SAR-TEST-TEAM-0017   Run 06 - label B
                       expected: accepted as SAR-TEST-TEAM-0017
  SAR-TEST-TEAM-0018   Run 06 - label C
                       expected: accepted as SAR-TEST-TEAM-0018
  SAR-TEST-TEAM-0019   Run 07 - label A
                       expected: accepted as SAR-TEST-TEAM-0019
  SAR-TEST-TEAM-0020   Run 07 - label B
                       expected: accepted as SAR-TEST-TEAM-0020
  SAR-TEST-TEAM-0021   Run 07 - label C
                       expected: accepted as SAR-TEST-TEAM-0021
  SAR-TEST-TEAM-0022   Run 08 - label A
                       expected: accepted as SAR-TEST-TEAM-0022
  SAR-TEST-TEAM-0023   Run 08 - label B
                       expected: accepted as SAR-TEST-TEAM-0023
  SAR-TEST-TEAM-0024   Run 08 - label C
                       expected: accepted as SAR-TEST-TEAM-0024
  SAR-TEST-TEAM-0025   Run 09 - label A
                       expected: accepted as SAR-TEST-TEAM-0025
  SAR-TEST-TEAM-0026   Run 09 - label B
                       expected: accepted as SAR-TEST-TEAM-0026
  SAR-TEST-TEAM-0027   Run 09 - label C
                       expected: accepted as SAR-TEST-TEAM-0027
  SAR-TEST-TEAM-0028   Run 10 - label A
                       expected: accepted as SAR-TEST-TEAM-0028
  SAR-TEST-TEAM-0029   Run 10 - label B
                       expected: accepted as SAR-TEST-TEAM-0029
  SAR-TEST-TEAM-0030   Run 10 - label C
                       expected: accepted as SAR-TEST-TEAM-0030

Regenerate (offline, from the repo root):
  java -cp <core-3.5.4.jar from the Gradle cache> docs\test-qr\testers\generator\MakeTesterQr.java docs\test-qr\testers\team
Then run the plugin's unit tests: TesterQrSetsTest checks every image.
