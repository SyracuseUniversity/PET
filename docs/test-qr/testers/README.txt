PET - THE TESTERS' SIMULATED QR SETS (APP v1 TEAM TEST)
=======================================================

SIMULATED LABELS - NOT REAL NURSERY LABELS.

One set per tester, so that no two people's records can ever clash, and none
reuses the v1.1 set's IDs (SAR-TEST-0001 to 0013). Every label is in the v1.1
format, PET1|id=<ID>|species=<species>|test=1 (see ../README.txt).

  Folder     Tester     IDs                  Species
  dominick   Dominick   SAR-TEST-DOM-....    Eastern white pine
  melanie    Melanie    SAR-TEST-MEL-....    Northern red oak
  will       Will       SAR-TEST-WIL-....    Sugar maple
  darrel     Darrel     SAR-TEST-DAR-....    Black cherry

Each set holds the valid labels its tester's test plan needs, two spares, and
its own edge cases. Between them the sets cover every refusal the app's label
reader has (not_pet_label, unsupported_version, malformed, missing_id,
invalid_id, invalid_test_value), several codes in one photo, and a damaged
label whose code cannot be read, so its ID is typed.

In each folder:
  set_source.json                   what each code holds and what the app
                                    should do with it (the source)
  PET_Test_QR_Manifest_<Name>.json  every code's exact text and expected
                                    result, written by the generator
  README.txt                        the codes, in plain words
  png\                              labelled cards for a screen: a teal frame
                                    for a label the app accepts, an orange
                                    frame for one it refuses or cannot read
  png_bare\                         the codes alone, for the unit test

How they are made and proved:
  generator\MakeTesterQr.java makes every image offline with ZXing core
  3.5.4, the plugin's own pinned version, from the Gradle cache:
      java -cp <core-3.5.4.jar> docs\test-qr\testers\generator\MakeTesterQr.java docs\test-qr\testers\<folder>
  The plugin's unit test TesterQrSetsTest decodes every image (png\ and
  png_bare\, and smaller copies) with the app's own decoder, runs every text
  through the app's own label reader, and checks the result against the
  manifest: the exact text, and accepted or refused with its reason. It also
  checks that no batch ID is in two sets, that each set has its own species
  and two spares, and that no label could be taken for a real one (every
  accepted label has test=1).

A label with no test field is accepted as a REAL label, not a test one. Never
add one to a simulated set.

The printable sheets (PET_Test_QR_Codes_<Name>.pdf) are made from these
images for the share pack, outside the repo.
